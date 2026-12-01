"""Dynamic multi-format dataset ingestion, domain detection & async hybrid NLP/ML orchestration."""

from __future__ import annotations

import json
import threading
import time
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd

from .. import config
from ..database import (
    ensure_workspace_exists,
    fetch_all_feedback_rows,
    fetch_latest_dataset,
    get_connection,
    get_workspace,
    register_model_version,
)
from ..ml.classifiers import PriorityModelBundle, predict_priority_with_model
from ..ml.clustering import cluster_feedback_corpus
from ..ml.domain_detector import detect_business_domain
from ..ml.encoders import encode_corpus_bundle
from ..ml.schema_detector import (
    combine_feedback_text,
    detect_columns_dynamic,
    normalize_rating_signal,
    parse_tabular_bytes,
    safe_float_rating,
    safe_str,
)
from ..ml.sentiment_classifier import (
    SentimentModelBundle,
    get_global_base_sentiment_bundle,
    predict_sentiment_batch,
    train_and_benchmark_sentiment,
)
from ..ml.topic_modeler import discover_nmf_topics
from ..nlp.aspect_sentiment import fit_and_predict_absa, summarize_absa_records
from ..nlp.info_extractor import extract_record_info
from ..nlp.ml_llm_preparer import build_llm_record, fit_ml_vectors_and_export_llm
from ..nlp.text_preprocessor import preprocess_batch

_JOBS_LOCK = threading.Lock()
_JOBS: dict[str, dict[str, Any]] = {}
_DRAFTS_LOCK = threading.Lock()
_UPLOAD_DRAFTS: dict[str, dict[str, Any]] = {}


def preview_dataset_bytes(
    *,
    filename: str,
    raw_bytes: bytes,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    mapping_overrides: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Inspect .csv/.json/.xlsx structure, rating scales, date coverage & domain without mutating DB."""
    ws_id = ensure_workspace_exists(workspace_id)
    ws_info = get_workspace(ws_id) or {}
    df, file_format = parse_tabular_bytes(filename, raw_bytes)
    if df.empty:
        raise ValueError("No rows found in the uploaded file.")

    mapping, text_columns, rating_scale, capabilities = detect_columns_dynamic(
        df, overrides=mapping_overrides
    )

    sample_texts = [
        combine_feedback_text(df.iloc[i], text_columns)
        for i in range(min(len(df), 120))
    ]
    sample_texts = [t for t in sample_texts if t]
    domain_info = detect_business_domain(
        sample_texts,
        columns=[str(c) for c in df.columns],
        workspace_default_domain=ws_info.get("default_domain"),
        workspace_default_subdomain=ws_info.get("default_subdomain"),
    )

    draft_id = f"draft-{uuid.uuid4().hex[:10]}"
    with _DRAFTS_LOCK:
        # Keep draft cache bounded so RAM stays light.
        if len(_UPLOAD_DRAFTS) > 16:
            oldest_key = next(iter(_UPLOAD_DRAFTS))
            _UPLOAD_DRAFTS.pop(oldest_key, None)
        _UPLOAD_DRAFTS[draft_id] = {
            "workspace_id": ws_id,
            "filename": filename,
            "raw_bytes": raw_bytes,
            "created_at": time.time(),
        }

    sample_rows = []
    for i in range(min(len(df), 5)):
        row_dict = {str(k): safe_str(v) for k, v in df.iloc[i].to_dict().items()}
        row_dict["_combined_preview"] = combine_feedback_text(df.iloc[i], text_columns)[:220]
        sample_rows.append(row_dict)

    return {
        "draft_id": draft_id,
        "workspace_id": ws_id,
        "filename": filename,
        "file_format": file_format,
        "row_count": int(len(df)),
        "columns": [str(c) for c in df.columns],
        "detected_columns": mapping,
        "text_columns": text_columns,
        "combine_split_fields": len(text_columns) > 1,
        "rating_scale": rating_scale,
        "capabilities": capabilities,
        "domain_detection": domain_info,
        "sample_rows": sample_rows,
    }


def start_confirmed_draft_job(
    *,
    draft_id: str,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    mode: str = "replace",
    mapping_overrides: dict[str, Any] | None = None,
    confirmed_domain: str | None = None,
    confirmed_subdomain: str | None = None,
    domain_confirmed: bool = True,
) -> dict[str, Any]:
    with _DRAFTS_LOCK:
        draft = _UPLOAD_DRAFTS.get(draft_id)
        if draft is not None and draft["workspace_id"] == workspace_id:
            _UPLOAD_DRAFTS.pop(draft_id, None)
        else:
            draft = None
    if draft is None:
        raise ValueError("Upload preview draft expired or not found. Please select the file again.")
    return start_ingestion_job(
        filename=draft["filename"],
        raw_bytes=draft["raw_bytes"],
        mode=mode,
        workspace_id=workspace_id,
        mapping_overrides=mapping_overrides,
        confirmed_domain=confirmed_domain,
        confirmed_subdomain=confirmed_subdomain,
        domain_confirmed=domain_confirmed,
    )


def start_ingestion_job(
    *,
    filename: str,
    raw_bytes: bytes,
    mode: str = "replace",
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    mapping_overrides: dict[str, Any] | None = None,
    confirmed_domain: str | None = None,
    confirmed_subdomain: str | None = None,
    domain_confirmed: bool = False,
) -> dict[str, Any]:
    """Create a background NLP/ML ingestion job isolated to a seller workspace."""
    if not raw_bytes or not raw_bytes.strip():
        raise ValueError("Uploaded file is empty.")
    ws_id = ensure_workspace_exists(workspace_id)

    job_id = f"job-{uuid.uuid4().hex[:10]}"
    initial = {
        "job_id": job_id,
        "workspace_id": ws_id,
        "filename": filename,
        "status": "queued",
        "stage_index": 0,
        "stage_name": "Queued",
        "stage_detail": "Preparing dataset for multi-domain NLP/ML processing...",
        "progress": 0.02,
        "processed_rows": 0,
        "total_rows": 0,
        "live_sentiment": {"Positive": 0, "Negative": 0, "Neutral": 0},
        "elapsed_seconds": 0.0,
        "result": None,
        "error": None,
    }
    with _JOBS_LOCK:
        _JOBS[job_id] = initial

    thread = threading.Thread(
        target=_run_job_worker,
        args=(
            job_id,
            ws_id,
            filename,
            raw_bytes,
            mode,
            mapping_overrides,
            confirmed_domain,
            confirmed_subdomain,
            domain_confirmed,
        ),
        daemon=True,
    )
    thread.start()
    return dict(initial)


def get_job_status(job_id: str) -> dict[str, Any] | None:
    with _JOBS_LOCK:
        job = _JOBS.get(job_id)
        if not job:
            return None
        return {
            **job,
            "live_sentiment": dict(job["live_sentiment"]),
        }


def _update_job(job_id: str, **fields: Any) -> None:
    with _JOBS_LOCK:
        if job_id in _JOBS:
            _JOBS[job_id].update(fields)


def _run_job_worker(
    job_id: str,
    workspace_id: str,
    filename: str,
    raw_bytes: bytes,
    mode: str,
    mapping_overrides: dict[str, Any] | None,
    confirmed_domain: str | None,
    confirmed_subdomain: str | None,
    domain_confirmed: bool,
) -> None:
    started = time.perf_counter()
    try:
        result = ingest_dataset_bytes(
            filename=filename,
            raw_bytes=raw_bytes,
            mode=mode,
            workspace_id=workspace_id,
            mapping_overrides=mapping_overrides,
            confirmed_domain=confirmed_domain,
            confirmed_subdomain=confirmed_subdomain,
            domain_confirmed=domain_confirmed,
            progress_cb=lambda payload: _update_job(
                job_id,
                elapsed_seconds=round(time.perf_counter() - started, 2),
                **payload,
            ),
        )
        _update_job(
            job_id,
            status="completed",
            stage_index=4,
            stage_name="Completed",
            stage_detail=f"Processed {result['dataset']['row_count']} feedback records.",
            progress=1.0,
            processed_rows=result["dataset"].get("newly_processed_count")
            or result["dataset"]["row_count"],
            elapsed_seconds=round(time.perf_counter() - started, 2),
            result=result,
        )
    except Exception as exc:
        _update_job(
            job_id,
            status="failed",
            stage_name="Failed",
            stage_detail=str(exc),
            elapsed_seconds=round(time.perf_counter() - started, 2),
            error=str(exc),
        )


def ingest_dataset_bytes(
    *,
    filename: str,
    raw_bytes: bytes,
    mode: str = "replace",
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    mapping_overrides: dict[str, Any] | None = None,
    confirmed_domain: str | None = None,
    confirmed_subdomain: str | None = None,
    domain_confirmed: bool = False,
    progress_cb=None,
) -> dict[str, Any]:
    """Parse CSV/JSON/XLSX upload, preserve raw file & previous datasets, and run CPU ML pipeline."""
    ws_id = ensure_workspace_exists(workspace_id)
    ws_info = get_workspace(ws_id) or {}

    def emit(
        *,
        stage_index: int,
        stage_name: str,
        stage_detail: str,
        progress: float,
        processed_rows: int = 0,
        total_rows: int = 0,
        live_sentiment: dict[str, int] | None = None,
    ) -> None:
        if progress_cb is None:
            return
        payload: dict[str, Any] = {
            "status": "processing",
            "stage_index": stage_index,
            "stage_name": stage_name,
            "stage_detail": stage_detail,
            "progress": round(min(0.99, max(0.02, progress)), 3),
            "processed_rows": processed_rows,
            "total_rows": total_rows,
        }
        if live_sentiment is not None:
            payload["live_sentiment"] = dict(live_sentiment)
        progress_cb(payload)

    emit(
        stage_index=1,
        stage_name="Reading Dataset",
        stage_detail=f"Parsing {filename} and detecting schema & domain...",
        progress=0.05,
    )

    df, file_format = parse_tabular_bytes(filename, raw_bytes)
    if df.empty:
        raise ValueError("No feedback rows found in the uploaded dataset.")

    col_map, text_columns, rating_scale, capabilities = detect_columns_dynamic(
        df, overrides=mapping_overrides
    )

    # Combine split feedback columns non-destructively and filter non-empty entries.
    row_dicts = df.to_dict(orient="records")
    raw_texts_all = [combine_feedback_text(row, text_columns) for row in row_dicts]
    valid_indices = [i for i, t in enumerate(raw_texts_all) if t]
    if not valid_indices:
        raise ValueError("Dataset contained no non-empty feedback text entries.")

    valid_rows_orig = [row_dicts[i] for i in valid_indices]
    raw_texts = [raw_texts_all[i] for i in valid_indices]
    total_rows = len(raw_texts)

    # Honest date handling: NEVER invent synthetic dates when absent or invalid.
    has_valid_dates = bool(capabilities.get("has_valid_dates"))
    date_iso_list: list[str] = [""] * total_rows
    if has_valid_dates and "submitted_at" in col_map:
        valid_series = pd.Series([row.get(col_map["submitted_at"]) for row in valid_rows_orig])
        parsed_dates = pd.to_datetime(valid_series, errors="coerce", utc=True)
        date_iso_list = [
            ts.to_pydatetime().isoformat() if pd.notna(ts) else ""
            for ts in parsed_dates
        ]

    # Preserve original raw ratings + scale alongside normalized internal score.
    ratings_raw: list[float | None] = (
        [safe_float_rating(row.get(col_map["rating"])) for row in valid_rows_orig]
        if "rating" in col_map
        else [None] * total_rows
    )
    ratings_norm: list[float | None] = [
        normalize_rating_signal(rv, rating_scale) for rv in ratings_raw
    ]
    rating_scale_label = rating_scale.get("label")

    sources_col = (
        [_normalize_source(safe_str(row.get(col_map["source"]))) for row in valid_rows_orig]
        if "source" in col_map
        else [f"Uploaded {file_format}"] * total_rows
    )
    explicit_sent_col = (
        [safe_str(row.get(col_map["sentiment"])) for row in valid_rows_orig]
        if "sentiment" in col_map
        else [None] * total_rows
    )
    explicit_cat_col = (
        [safe_str(row.get(col_map["category"])) for row in valid_rows_orig]
        if "category" in col_map
        else [None] * total_rows
    )
    explicit_pri_col = (
        [safe_str(row.get(col_map["priority"])) for row in valid_rows_orig]
        if "priority" in col_map
        else [None] * total_rows
    )
    names_col = (
        [safe_str(row.get(col_map["customer_name"])) for row in valid_rows_orig]
        if "customer_name" in col_map
        else [""] * total_rows
    )
    companies_col = (
        [safe_str(row.get(col_map["customer_company"])) for row in valid_rows_orig]
        if "customer_company" in col_map
        else [""] * total_rows
    )
    emails_col = (
        [safe_str(row.get(col_map["customer_email"])) for row in valid_rows_orig]
        if "customer_email" in col_map
        else [""] * total_rows
    )

    known_consumed = set(col_map.values()) | set(text_columns)
    metadata_col: list[dict[str, Any]] = []
    orig_json_col: list[dict[str, Any]] = []
    for orig in valid_rows_orig:
        clean_orig = {str(k): safe_str(v) for k, v in orig.items() if safe_str(v) != ""}
        extra = {k: v for k, v in clean_orig.items() if k not in known_consumed}
        orig_json_col.append(clean_orig)
        metadata_col.append(extra)

    # Detect business domain & subdomain (or honor seller confirmation/override).
    domain_info = detect_business_domain(
        raw_texts[:120],
        columns=[str(c) for c in df.columns],
        workspace_default_domain=ws_info.get("default_domain"),
        workspace_default_subdomain=ws_info.get("default_subdomain"),
    )
    final_domain = (confirmed_domain or "").strip() or domain_info["detected_domain"]
    final_subdomain = (confirmed_subdomain or "").strip() or domain_info["detected_subdomain"]
    domain_conf = 1.0 if (confirmed_domain or domain_confirmed) else float(domain_info["confidence"])

    # Determine target dataset_id WITHOUT ever deleting previously uploaded datasets!
    existing_active = fetch_latest_dataset(workspace_id=ws_id)
    is_append = mode == "append" and existing_active is not None
    dataset_id = existing_active["id"] if is_append else f"ds-{uuid.uuid4().hex[:10]}"
    existing_rows = (
        fetch_all_feedback_rows(
            include_embeddings=False,
            workspace_id=ws_id,
            dataset_id=dataset_id,
        )
        if is_append
        else []
    )
    next_num = _global_next_id_number()

    # Preserve the raw uploaded file inside backend/data/workspaces/<ws>/raw/.
    safe_fname = config.sanitize_identifier(filename, fallback="dataset")
    raw_file_path = config.get_workspace_raw_dir(ws_id) / f"{dataset_id}_{safe_fname}"
    raw_file_path.write_bytes(raw_bytes)

    # Stage 1: Batch NLP Preprocessing (reusing shared spaCy + negation stopwords + WordNet).
    emit(
        stage_index=1,
        stage_name="1. Text Preprocessing",
        stage_detail=f"Cleaning & lemmatizing {total_rows} records ({final_domain})...",
        progress=0.12,
        processed_rows=0,
        total_rows=total_rows,
    )
    preprocessed = preprocess_batch(
        raw_texts,
        on_progress=lambda done, tot: emit(
            stage_index=1,
            stage_name="1. Text Preprocessing",
            stage_detail=f"Cleaned & tokenized {done} of {tot} records",
            progress=0.12 + (done / tot) * 0.22,
            processed_rows=done,
            total_rows=tot,
        ),
    )

    # Stage 2: ML Sentiment Classification (Hybrid Cross-Domain Base or Benchmarked Workspace Model)
    emit(
        stage_index=2,
        stage_name="2. Opinion Scoring",
        stage_detail="Running ML sentiment models across cleaned feedback...",
        progress=0.36,
        processed_rows=0,
        total_rows=total_rows,
    )
    cleaned_texts = [p.cleaned_text for p in preprocessed]
    sent_bundle, sent_training_note = _resolve_or_train_sentiment_model(
        workspace_id=ws_id,
        dataset_id=dataset_id,
        texts=cleaned_texts,
        ratings_norm=ratings_norm,
        explicit_labels=explicit_sent_col,
    )
    sent_preds = predict_sentiment_batch(
        cleaned_texts,
        sent_bundle,
        rating_norms=ratings_norm,
        explicit_labels=explicit_sent_col,
    )

    sentiment_counts = {"Positive": 0, "Negative": 0, "Neutral": 0}
    raw_items: list[dict[str, Any]] = []
    for idx, (prep, spred) in enumerate(zip(preprocessed, sent_preds)):
        sentiment_counts[spred["sentiment"]] += 1
        cust_name = names_col[idx] or f"Customer #{next_num}"
        cust_company = companies_col[idx] or final_subdomain
        cust_email = emails_col[idx] or f"{cust_name.lower().replace(' ', '.')}@customer.io"

        raw_items.append(
            {
                "id": f"FB-{next_num}",
                "workspace_id": ws_id,
                "dataset_id": dataset_id,
                "raw_text": prep.raw_text,
                "cleaned_text": prep.cleaned_text,
                "ml_tokens": prep.ml_tokens,
                "customer_name": cust_name,
                "customer_company": cust_company,
                "customer_email": cust_email,
                "source": sources_col[idx],
                "sentiment": spred["sentiment"],
                "sentiment_score": spred["confidence"],
                "vader_compound": spred["compound"],
                "explicit_priority": explicit_pri_col[idx],
                "submitted_at": date_iso_list[idx],
                "rating_raw": ratings_raw[idx],
                "rating_scale": rating_scale_label,
                "rating_norm": ratings_norm[idx],
                "metadata": metadata_col[idx],
                "original_record": orig_json_col[idx],
                "status": "Open",
                "internal_note": None,
                "prediction_meta": {
                    "sentiment_source": spred["source"],
                    "sentiment_training": sent_training_note,
                    "ml_polarity": spred["ml_polarity"],
                },
            }
        )
        next_num += 1

    emit(
        stage_index=2,
        stage_name="2. Opinion Scoring",
        stage_detail=f"Scored ML sentiment for {total_rows} records",
        progress=0.56,
        processed_rows=total_rows,
        total_rows=total_rows,
        live_sentiment=sentiment_counts,
    )

    # Stage 3: Domain-Agnostic Topics, Embeddings (Sentence Transformers) & K-Means Clustering
    emit(
        stage_index=3,
        stage_name="3. Topic Discovery & Semantic Clustering",
        stage_detail="Encoding semantic meaning & discovering product problem clusters...",
        progress=0.60,
        processed_rows=total_rows,
        total_rows=total_rows,
        live_sentiment=sentiment_counts,
    )

    # Categorize via explicit uploaded labels OR cleaned noise-filtered NMF (never SaaS rules!).
    has_any_explicit_cat = any(bool(c) for c in explicit_cat_col)
    if has_any_explicit_cat and all(bool(c) for c in explicit_cat_col):
        categories = [str(c).strip() for c in explicit_cat_col]
        cat_source = "explicit_upload"
        topic_result = None
    else:
        topic_result = discover_nmf_topics(cleaned_texts)
        categories = []
        for idx, auto_cat in enumerate(topic_result.doc_categories):
            exp_cat = explicit_cat_col[idx]
            categories.append(exp_cat.strip() if exp_cat else auto_cat)
        cat_source = f"unsupervised:{topic_result.method}"

    if topic_result is not None:
        register_model_version(
            version_id=f"mdl-nmf-{uuid.uuid4().hex[:8]}",
            workspace_id=ws_id,
            dataset_id=dataset_id,
            task_name="nmf_topics",
            algorithm=topic_result.method,
            encoder_type="tfidf-noun-filtered",
            training_source="unsupervised",
            eval_source="unsupervised_reconstruction",
            train_count=len(cleaned_texts),
            eval_count=len(cleaned_texts),
            metrics={
                "n_topics": topic_result.n_topics,
                "reconstruction_error": topic_result.reconstruction_error,
                "topics": topic_result.topics_summary,
            },
            is_active=True,
            artifact_path="",
        )

    # Extract Priority: ONLY use supervised Priority ML if pre-trained on reliable verified labels;
    # otherwise remain honest with rule_fallback.
    active_pri_bundle = _load_active_priority_bundle(ws_id)
    has_explicit_pri = any(bool(p) for p in explicit_pri_col)

    newly_processed: list[dict[str, Any]] = []
    category_counts: dict[str, int] = {}
    for item, cat in zip(raw_items, categories):
        info = extract_record_info(
            cleaned_text=item["cleaned_text"],
            ml_tokens=item["ml_tokens"],
            sentiment=item["sentiment"],
            compound=item["vader_compound"],
            category=cat,
            explicit_priority=item["explicit_priority"],
        )
        item["category"] = info.category
        item["priority"] = info.priority
        item["tags"] = info.tags
        item["key_phrases"] = info.key_phrases
        if explicit_cat_col and item["category"] in {c.strip() for c in explicit_cat_col if c}:
            item["prediction_meta"]["category_source"] = "explicit_upload"
        else:
            item["prediction_meta"]["category_source"] = cat_source
        item["prediction_meta"]["priority_source"] = (
            "explicit_upload" if (item["explicit_priority"] or "").strip() else "rule_fallback"
        )
        newly_processed.append(item)
        category_counts[info.category] = category_counts.get(info.category, 0) + 1

    # Stage 4: ABSA, SentenceTransformer Embeddings, SVD+K-Means Clustering & LLM JSONL Export
    emit(
        stage_index=4,
        stage_name="4. ML ABSA, Clustering & LLM Prep",
        stage_detail="Training audited ABSA model, computing semantic embeddings & K-Means clusters...",
        progress=0.78,
        processed_rows=total_rows,
        total_rows=total_rows,
        live_sentiment=sentiment_counts,
    )

    combined_raw = newly_processed + existing_rows
    combined_ratings = ratings_raw + [r.get("rating_raw") for r in existing_rows]
    combined_explicit_sent = explicit_sent_col + [
        r.get("sentiment") if (r.get("prediction_meta") or {}).get("sentiment_source") == "explicit_upload" else None
        for r in existing_rows
    ]

    absa_preds, absa_bundle = fit_and_predict_absa(
        combined_raw,
        ratings=combined_ratings,
        explicit_sentiments=combined_explicit_sent,
        workspace_id=ws_id,
        persist=True,
    )
    for idx, item in enumerate(combined_raw):
        item["aspect_sentiments"] = absa_preds[idx]

    if active_pri_bundle is not None and not has_explicit_pri:
        pri_preds, pri_confs = predict_priority_with_model(newly_processed, active_pri_bundle)
        for item, p_lbl, p_conf in zip(newly_processed, pri_preds, pri_confs):
            if not (item["explicit_priority"] or "").strip():
                item["priority"] = p_lbl
                item["prediction_meta"]["priority_source"] = f"ml:{active_pri_bundle.algorithm}"
                item["prediction_meta"]["priority_confidence"] = p_conf

    absa_summary = summarize_absa_records(
        combined_raw,
        absa_bundle.model_info,
        bundle=absa_bundle,
        workspace_id=ws_id,
    )
    register_model_version(
        version_id=f"mdl-absa-{uuid.uuid4().hex[:8]}",
        workspace_id=ws_id,
        dataset_id=dataset_id,
        task_name="absa",
        algorithm=absa_bundle.model_info["model_type"],
        encoder_type="tfidf-word+char+lexicon",
        training_source="audited_weak+anchors",
        eval_source=absa_bundle.model_info.get("eval_source", "weak_and_anchor_holdout"),
        train_count=absa_bundle.model_info["training_samples"],
        eval_count=absa_bundle.model_info["training_samples"],
        metrics={
            "validation_accuracy": absa_bundle.model_info.get("validation_accuracy"),
            "validation_macro_f1": absa_bundle.model_info.get("validation_macro_f1"),
            "label_quality_audit": absa_bundle.model_info.get("label_quality_audit"),
        },
        is_active=True,
        artifact_path="",
    )

    combined_texts = [
        str(r.get("cleaned_text") or r.get("raw_text") or r.get("text") or "")
        for r in combined_raw
    ]
    enc_bundle = encode_corpus_bundle(combined_texts, prefer_transformer=True)
    cl_res = cluster_feedback_corpus(enc_bundle.embeddings, combined_raw)
    clustering_summary = {
        "n_clusters": cl_res.n_clusters,
        "silhouette_score": cl_res.silhouette_score,
        "svd_dims": cl_res.svd_dims,
        "method": cl_res.method,
        "encoder_type": enc_bundle.encoder_type,
        "clusters": cl_res.clusters,
    }
    for item, cid, clbl in zip(combined_raw, cl_res.doc_cluster_ids, cl_res.doc_cluster_labels):
        item["cluster_id"] = cid
        item["cluster_label"] = clbl

    register_model_version(
        version_id=f"mdl-cluster-{uuid.uuid4().hex[:8]}",
        workspace_id=ws_id,
        dataset_id=dataset_id,
        task_name="clustering",
        algorithm=cl_res.method,
        encoder_type=enc_bundle.encoder_type,
        training_source="unsupervised",
        eval_source="silhouette_cosine",
        train_count=len(combined_raw),
        eval_count=len(combined_raw),
        metrics={
            "n_clusters": cl_res.n_clusters,
            "silhouette_score": cl_res.silhouette_score,
            "svd_dims": cl_res.svd_dims,
        },
        is_active=True,
        artifact_path="",
    )

    ml_corpus = fit_ml_vectors_and_export_llm(
        combined_raw,
        workspace_id=ws_id,
        precomputed_embeddings=enc_bundle.embeddings,
        precomputed_encoder_type=enc_bundle.encoder_type,
    )
    all_embeddings = ml_corpus.embeddings
    all_terms = ml_corpus.top_terms_per_doc

    emit(
        stage_index=4,
        stage_name="4. ML ABSA, Clustering & LLM Prep",
        stage_detail=f"Saving {len(newly_processed)} records into workspace SQLite store...",
        progress=0.92,
        processed_rows=total_rows,
        total_rows=total_rows,
        live_sentiment=sentiment_counts,
    )

    new_count = len(newly_processed)
    uploaded_at = datetime.now(timezone.utc).isoformat()
    capabilities["encoder_type"] = enc_bundle.encoder_type

    insert_rows = []
    for idx, item in enumerate(newly_processed):
        emb = all_embeddings[idx]
        terms = all_terms[idx]
        llm_obj = build_llm_record(item, terms)
        insert_rows.append(
            (
                item["id"],
                ws_id,
                dataset_id,
                item["raw_text"],
                item["cleaned_text"],
                json.dumps(item["ml_tokens"]),
                item["customer_name"],
                item["customer_company"],
                item["customer_email"],
                item["source"],
                item["sentiment"],
                item["sentiment_score"],
                item["vader_compound"],
                item["category"],
                item["priority"],
                item["submitted_at"],
                json.dumps(item["tags"]),
                json.dumps(item["key_phrases"]),
                json.dumps(item["aspect_sentiments"]),
                item["status"],
                item["internal_note"],
                json.dumps(emb),
                json.dumps(llm_obj),
                item["rating_raw"],
                item["rating_scale"],
                item["rating_norm"],
                json.dumps(item["metadata"], ensure_ascii=False),
                json.dumps(item["original_record"], ensure_ascii=False),
                item.get("cluster_id"),
                item.get("cluster_label"),
                json.dumps(item["prediction_meta"]),
            )
        )

    with get_connection() as conn:
        if not is_append:
            # Mark prior workspace datasets inactive while preserving ALL data intact!
            conn.execute(
                "UPDATE datasets SET is_active = 0 WHERE workspace_id = ?",
                (ws_id,),
            )
            conn.execute(
                """
                INSERT INTO datasets (
                    id, workspace_id, filename, file_format, row_count,
                    ml_feature_dims, llm_ready_count, detected_columns_json,
                    absa_summary_json, uploaded_at, is_active, raw_file_path,
                    detected_domain, detected_subdomain, domain_confidence, domain_confirmed,
                    rating_scale_json, capabilities_json, column_mapping_json, clustering_summary_json
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    dataset_id,
                    ws_id,
                    filename,
                    file_format,
                    len(combined_raw),
                    ml_corpus.feature_dims,
                    len(combined_raw),
                    json.dumps(col_map),
                    json.dumps(absa_summary),
                    uploaded_at,
                    str(raw_file_path),
                    final_domain,
                    final_subdomain,
                    domain_conf,
                    1 if (confirmed_domain or domain_confirmed) else 0,
                    json.dumps(rating_scale),
                    json.dumps(capabilities),
                    json.dumps(col_map),
                    json.dumps(clustering_summary),
                ),
            )
        else:
            conn.execute(
                """
                UPDATE datasets
                SET row_count = ?, ml_feature_dims = ?, llm_ready_count = ?,
                    absa_summary_json = ?, clustering_summary_json = ?,
                    capabilities_json = ?, uploaded_at = ?
                WHERE id = ? AND workspace_id = ?
                """,
                (
                    len(combined_raw),
                    ml_corpus.feature_dims,
                    len(combined_raw),
                    json.dumps(absa_summary),
                    json.dumps(clustering_summary),
                    json.dumps(capabilities),
                    uploaded_at,
                    dataset_id,
                    ws_id,
                ),
            )

        conn.executemany(
            """
            INSERT INTO feedback_records (
                id, workspace_id, dataset_id, raw_text, cleaned_text, ml_tokens_json,
                customer_name, customer_company, customer_email,
                source, sentiment, sentiment_score, vader_compound,
                category, priority, submitted_at, tags_json, key_phrases_json,
                aspect_sentiments_json, status, internal_note,
                embedding_json, llm_prompt_json, rating_raw, rating_scale, rating_norm,
                metadata_json, original_record_json, cluster_id, cluster_label, prediction_meta_json
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            insert_rows,
        )

        if is_append and existing_rows:
            update_rows = []
            for offset, existing in enumerate(existing_rows):
                emb = all_embeddings[new_count + offset]
                terms = all_terms[new_count + offset]
                llm_obj = build_llm_record(existing, terms)
                update_rows.append(
                    (
                        json.dumps(existing["aspect_sentiments"]),
                        existing.get("cluster_id"),
                        existing.get("cluster_label"),
                        json.dumps(emb),
                        json.dumps(llm_obj),
                        existing["id"],
                        ws_id,
                    )
                )
            conn.executemany(
                """
                UPDATE feedback_records
                SET aspect_sentiments_json = ?, cluster_id = ?, cluster_label = ?,
                    embedding_json = ?, llm_prompt_json = ?
                WHERE id = ? AND workspace_id = ?
                """,
                update_rows,
            )

        conn.commit()

    return {
        "dataset": {
            "id": dataset_id,
            "workspace_id": ws_id,
            "filename": filename,
            "file_format": file_format,
            "row_count": len(combined_raw),
            "newly_processed_count": new_count,
            "ml_feature_dims": ml_corpus.feature_dims,
            "llm_ready_count": len(combined_raw),
            "detected_columns": col_map,
            "detected_domain": final_domain,
            "detected_subdomain": final_subdomain,
            "domain_confidence": domain_conf,
            "rating_scale": rating_scale,
            "capabilities": capabilities,
            "absa_summary": absa_summary,
            "clustering_summary": clustering_summary,
            "uploaded_at": uploaded_at,
        },
        "sentiment_breakdown": sentiment_counts,
        "category_breakdown": category_counts,
        "absa_summary": absa_summary,
        "clustering_summary": clustering_summary,
        "sample_processed": [
            {
                "id": r["id"],
                "raw_text": r["raw_text"],
                "cleaned_text": r["cleaned_text"],
                "ml_tokens": r["ml_tokens"][:12],
                "sentiment": r["sentiment"],
                "sentiment_score": r["sentiment_score"],
                "category": r["category"],
                "priority": r["priority"],
                "cluster_id": r.get("cluster_id"),
                "cluster_label": r.get("cluster_label"),
                "rating_raw": r.get("rating_raw"),
                "rating_scale": r.get("rating_scale"),
                "metadata": r.get("metadata", {}),
                "key_phrases": r["key_phrases"],
                "aspect_sentiments": r["aspect_sentiments"],
            }
            for r in newly_processed[:5]
        ],
    }


def _resolve_or_train_sentiment_model(
    *,
    workspace_id: str,
    dataset_id: str,
    texts: list[str],
    ratings_norm: list[float | None],
    explicit_labels: list[str | None],
) -> tuple[SentimentModelBundle, str]:
    """Use active workspace Sentiment ML if trained, else benchmark rating-proxy/explicit or global base."""
    from ..database import get_active_model_version
    import pickle

    active = get_active_model_version("sentiment", workspace_id=workspace_id)
    if active and active.get("artifact_path"):
        p = Path(active["artifact_path"])
        if p.exists():
            try:
                with open(p, "rb") as f:
                    loaded = pickle.load(f)
                if isinstance(loaded, SentimentModelBundle):
                    return loaded, str(active.get("training_source") or "workspace_active")
            except Exception:
                pass

    proxy_texts: list[str] = []
    proxy_labels: list[str] = []
    explicit_used = False
    for t, rn, exp in zip(texts, ratings_norm, explicit_labels):
        if not t:
            continue
        clean_exp = (exp or "").strip().capitalize()
        if clean_exp in {"Positive", "Negative", "Neutral"}:
            proxy_texts.append(t)
            proxy_labels.append(clean_exp)
            explicit_used = True
        elif rn is not None:
            if float(rn) >= 0.45:
                proxy_texts.append(t)
                proxy_labels.append("Positive")
            elif float(rn) <= -0.45:
                proxy_texts.append(t)
                proxy_labels.append("Negative")
            elif -0.15 <= float(rn) <= 0.15:
                proxy_texts.append(t)
                proxy_labels.append("Neutral")

    if len(proxy_texts) >= 40 and len(set(proxy_labels)) >= 2:
        t_src = "explicit_upload" if explicit_used else "rating_proxy+seeds"
        ver_id = f"mdl-sent-{uuid.uuid4().hex[:8]}"
        art_path = config.get_workspace_models_dir(workspace_id, "sentiment") / f"{ver_id}.pkl"
        bundle = train_and_benchmark_sentiment(
            proxy_texts,
            proxy_labels,
            training_source=t_src,
            include_seeds=True,
            save_path=art_path,
        )
        register_model_version(
            version_id=ver_id,
            workspace_id=workspace_id,
            dataset_id=dataset_id,
            task_name="sentiment",
            algorithm=bundle.algorithm,
            encoder_type="tfidf-word+char",
            training_source=bundle.metadata["training_source"],
            eval_source=bundle.metadata["eval_source"],
            train_count=bundle.metadata["train_count"],
            eval_count=bundle.metadata["eval_count"],
            metrics={
                **bundle.metadata["metrics"],
                "benchmark_comparison": bundle.benchmark_comparison,
            },
            is_active=True,
            artifact_path=str(art_path),
        )
        return bundle, t_src

    base = get_global_base_sentiment_bundle()
    register_model_version(
        version_id=f"mdl-sent-base-{uuid.uuid4().hex[:6]}",
        workspace_id=workspace_id,
        dataset_id=dataset_id,
        task_name="sentiment",
        algorithm=base.algorithm,
        encoder_type="tfidf-word+char",
        training_source="global_seed_base",
        eval_source=base.metadata.get("eval_source", "stratified_cv"),
        train_count=base.metadata.get("train_count", 0),
        eval_count=base.metadata.get("eval_count", 0),
        metrics={
            **base.metadata.get("metrics", {}),
            "benchmark_comparison": base.benchmark_comparison,
        },
        is_active=True,
        artifact_path="",
    )
    return base, "global_seed_base"


def _load_active_priority_bundle(workspace_id: str) -> PriorityModelBundle | None:
    from ..database import get_active_model_version
    import pickle

    active = get_active_model_version("priority", workspace_id=workspace_id)
    if not active or not active.get("artifact_path"):
        return None
    p = Path(active["artifact_path"])
    if not p.exists():
        return None
    try:
        with open(p, "rb") as f:
            loaded = pickle.load(f)
        return loaded if isinstance(loaded, PriorityModelBundle) else None
    except Exception:
        return None


def _normalize_source(raw: str) -> str:
    if not raw:
        return "Uploaded CSV"
    lower = raw.lower()
    if "app" in lower or "play" in lower or "ios" in lower:
        return "App Store"
    if "ticket" in lower:
        return "Support Tickets"
    if "intercom" in lower:
        return "Intercom"
    if "g2" in lower:
        return "G2 Reviews"
    if "zendesk" in lower:
        return "Zendesk"
    if "survey" in lower:
        return "In-App Survey"
    return raw.strip()


def _global_next_id_number() -> int:
    with get_connection() as conn:
        row = conn.execute(
            "SELECT MAX(CAST(SUBSTR(id, 4) AS INTEGER)) FROM feedback_records WHERE id LIKE 'FB-%' AND GLOB('FB-[0-9]*', id)"
        ).fetchone()
    max_num = int(row[0]) if row and row[0] is not None else 1000
    return max(1000, max_num) + 1
