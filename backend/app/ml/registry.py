"""Workspace-isolated ML model evaluation, gold sampling, gated retraining & registry operations."""

from __future__ import annotations

import json
import pickle
import uuid
from collections import defaultdict
from typing import Any

import numpy as np

from .. import config
from ..database import (
    activate_model_version,
    fetch_all_feedback_rows,
    fetch_latest_dataset,
    get_active_model_version,
    get_connection,
    list_label_annotations,
    list_model_versions,
    register_model_version,
)
from ..nlp.aspect_sentiment import fit_and_predict_absa, summarize_absa_records
from .classifiers import (
    CategoryModelBundle,
    PriorityModelBundle,
    predict_categories_with_model,
    predict_priority_with_model,
    train_category_classifier,
    train_priority_classifier,
)
from .clustering import cluster_feedback_corpus
from .encoders import encode_texts_semantic
from .sentiment_classifier import (
    SentimentModelBundle,
    get_global_base_sentiment_bundle,
    predict_sentiment_batch,
    train_and_benchmark_sentiment,
)
from .topic_modeler import discover_nmf_topics


def build_stratified_gold_sample(
    records: list[dict[str, Any]],
    *,
    sample_size: int = 120,
    existing_annotated_ids: set[str] | None = None,
) -> list[dict[str, Any]]:
    """Sample diverse representative rows stratified by sentiment, cluster, and rating for human labeling."""
    excluded = existing_annotated_ids or set()
    pool = [r for r in records if r.get("id") not in excluded and (r.get("raw_text") or r.get("text"))]
    if not pool:
        return []

    buckets: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for r in pool:
        sent = str(r.get("sentiment") or "Neutral")
        cid = r.get("cluster_id")
        rating = r.get("rating_raw")
        rating_band = (
            "hi" if rating is not None and float(rating) >= 4 else (
                "lo" if rating is not None and float(rating) <= 2 else "mid"
            )
        )
        key = f"{sent}:{rating_band}:{cid if cid is not None else 'none'}"
        buckets[key].append(r)

    chosen: list[dict[str, Any]] = []
    bucket_keys = sorted(buckets.keys())
    cursor = {k: 0 for k in bucket_keys}
    while len(chosen) < min(sample_size, len(pool)):
        progressed = False
        for k in bucket_keys:
            idx = cursor[k]
            if idx < len(buckets[k]):
                chosen.append(buckets[k][idx])
                cursor[k] += 1
                progressed = True
                if len(chosen) >= sample_size:
                    break
        if not progressed:
            break

    return [
        {
            "feedback_id": r["id"],
            "dataset_id": r.get("dataset_id", ""),
            "text": r.get("text") or r.get("raw_text") or "",
            "rating_raw": r.get("rating_raw"),
            "rating_scale": r.get("rating_scale"),
            "predicted_sentiment": r.get("sentiment"),
            "predicted_category": r.get("category"),
            "predicted_priority": r.get("priority"),
            "cluster_label": r.get("cluster_label"),
        }
        for r in chosen
    ]


def get_workspace_ml_overview(
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    dataset_id: str | None = None,
) -> dict[str, Any]:
    """Summarize active workspace ML models, benchmarks, label provenance, and gold eval coverage."""
    ds = fetch_latest_dataset(workspace_id=workspace_id, dataset_id=dataset_id)
    versions = list_model_versions(workspace_id=workspace_id, include_global=True)
    annotations = list_label_annotations(workspace_id=workspace_id, dataset_id=ds["id"] if ds else None)

    gold_rows = [a for a in annotations if a["split_role"] == "gold_eval"]
    train_human = [a for a in annotations if a["split_role"] == "train_human"]

    by_task: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for v in versions:
        by_task[v["task_name"]].append(v)

    active_summary = {}
    for task_name in ("sentiment", "category", "priority", "absa", "clustering", "nmf_topics"):
        task_versions = [v for v in by_task.get(task_name, []) if v["workspace_id"] == workspace_id]
        if not task_versions:
            task_versions = by_task.get(task_name, [])
        active = next((v for v in task_versions if v["is_active"]), task_versions[0] if task_versions else None)
        active_summary[task_name] = active

    return {
        "workspace_id": workspace_id,
        "dataset_id": ds["id"] if ds else None,
        "dataset_name": ds["filename"] if ds else None,
        "capabilities": ds.get("capabilities", {}) if ds else {},
        "annotation_counts": {
            "total": len(annotations),
            "gold_eval": len(gold_rows),
            "train_human": len(train_human),
            "gold_with_priority": sum(1 for a in gold_rows if a.get("priority")),
            "gold_with_category": sum(1 for a in gold_rows if a.get("category")),
            "gold_with_sentiment": sum(1 for a in gold_rows if a.get("sentiment")),
        },
        "active_models": active_summary,
        "versions": versions,
        "absa_summary": ds.get("absa_summary", {}) if ds else {},
        "clustering_summary": ds.get("clustering_summary", {}) if ds else {},
    }


def retrain_workspace_models(
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    dataset_id: str | None = None,
    tasks: list[str] | None = None,
    force_promote: bool = False,
    refresh_predictions: bool = True,
) -> dict[str, Any]:
    """Retrain workspace ML models using human annotations + clean dataset rows with gated promotion."""
    ds = fetch_latest_dataset(workspace_id=workspace_id, dataset_id=dataset_id)
    if ds is None:
        raise ValueError("No dataset found in this workspace to retrain on.")
    resolved_ds_id = ds["id"]
    rows = fetch_all_feedback_rows(
        include_embeddings=True,
        workspace_id=workspace_id,
        dataset_id=resolved_ds_id,
    )
    if not rows:
        raise ValueError("Active dataset has no feedback records.")

    annotations = list_label_annotations(workspace_id=workspace_id, dataset_id=resolved_ds_id)
    gold_map = {a["feedback_id"]: a for a in annotations if a["split_role"] == "gold_eval"}
    human_train_map = {a["feedback_id"]: a for a in annotations if a["split_role"] == "train_human"}

    selected_tasks = set(tasks or ["sentiment", "category", "priority", "absa", "clustering"])
    results: dict[str, Any] = {}
    updates_by_id: dict[str, dict[str, Any]] = {
        r["id"]: {
            "sentiment": r["sentiment"],
            "sentiment_score": r["sentiment_score"],
            "category": r["category"],
            "priority": r["priority"],
            "cluster_id": r.get("cluster_id"),
            "cluster_label": r.get("cluster_label"),
            "aspect_sentiments": r.get("aspect_sentiments", []),
            "prediction_meta": dict(r.get("prediction_meta") or {}),
        }
        for r in rows
    }

    # 1. Sentiment Model Comparison & Gated Promotion (exclude gold_eval rows strictly from training!)
    if "sentiment" in selected_tasks:
        train_texts: list[str] = []
        train_labels: list[str] = []
        gold_texts: list[str] = []
        gold_labels: list[str] = []
        has_human_train = False

        for r in rows:
            fid = r["id"]
            text = str(r.get("cleaned_text") or r.get("text") or "")
            if not text:
                continue
            if fid in gold_map:
                if gold_map[fid].get("sentiment"):
                    gold_texts.append(text)
                    gold_labels.append(gold_map[fid]["sentiment"])
                continue
            if fid in human_train_map and human_train_map[fid].get("sentiment"):
                has_human_train = True
                # Upweight human-verified corrections modestly inside training set.
                train_texts.extend([text, text])
                train_labels.extend([human_train_map[fid]["sentiment"]] * 2)
                continue
            meta_src = str((r.get("prediction_meta") or {}).get("sentiment_source") or "")
            if meta_src == "explicit_upload":
                train_texts.append(text)
                train_labels.append(r["sentiment"])
            elif r.get("rating_norm") is not None:
                rn = float(r["rating_norm"])
                if rn >= 0.45:
                    train_texts.append(text)
                    train_labels.append("Positive")
                elif rn <= -0.45:
                    train_texts.append(text)
                    train_labels.append("Negative")
                elif -0.15 <= rn <= 0.15:
                    train_texts.append(text)
                    train_labels.append("Neutral")

        t_src = (
            "human_verified+hybrid"
            if has_human_train
            else ("rating_proxy+seeds" if train_texts else "global_seed_base")
        )
        ver_id = f"mdl-sent-{uuid.uuid4().hex[:8]}"
        art_path = config.get_workspace_models_dir(workspace_id, "sentiment") / f"{ver_id}.pkl"
        sent_bundle = train_and_benchmark_sentiment(
            train_texts,
            train_labels,
            gold_texts=gold_texts or None,
            gold_labels=gold_labels or None,
            training_source=t_src,
            include_seeds=True,
            save_path=art_path,
        )

        cand_f1 = float(sent_bundle.metadata["metrics"]["macro_f1"])
        active_prev = get_active_model_version("sentiment", workspace_id=workspace_id)
        prev_f1 = float((active_prev or {}).get("metrics", {}).get("macro_f1", -1.0))
        promoted = bool(force_promote or active_prev is None or cand_f1 >= prev_f1 - 0.005)

        reg = register_model_version(
            version_id=ver_id,
            workspace_id=workspace_id,
            dataset_id=resolved_ds_id,
            task_name="sentiment",
            algorithm=sent_bundle.algorithm,
            encoder_type="tfidf-word+char",
            training_source=sent_bundle.metadata["training_source"],
            eval_source=sent_bundle.metadata["eval_source"],
            train_count=sent_bundle.metadata["train_count"],
            eval_count=sent_bundle.metadata["eval_count"],
            metrics={
                **sent_bundle.metadata["metrics"],
                "benchmark_comparison": sent_bundle.benchmark_comparison,
            },
            is_active=promoted,
            artifact_path=str(art_path),
        )
        results["sentiment"] = {"promoted": promoted, "previous_macro_f1": prev_f1 if active_prev else None, "version": reg}

        if refresh_predictions and promoted:
            preds = predict_sentiment_batch(
                [str(r.get("cleaned_text") or r.get("text") or "") for r in rows],
                sent_bundle,
                rating_norms=[r.get("rating_norm") for r in rows],
            )
            for r, p in zip(rows, preds):
                fid = r["id"]
                if fid in human_train_map and human_train_map[fid].get("sentiment"):
                    updates_by_id[fid]["sentiment"] = human_train_map[fid]["sentiment"]
                    updates_by_id[fid]["sentiment_score"] = 0.99
                    updates_by_id[fid]["prediction_meta"]["sentiment_source"] = "human_verified"
                else:
                    updates_by_id[fid]["sentiment"] = p["sentiment"]
                    updates_by_id[fid]["sentiment_score"] = p["confidence"]
                    updates_by_id[fid]["prediction_meta"]["sentiment_source"] = p["source"]

    # 2. Category Classification & Clean NMF Discovery
    if "category" in selected_tasks:
        cat_train_texts: list[str] = []
        cat_train_labels: list[str] = []
        cat_gold_texts: list[str] = []
        cat_gold_labels: list[str] = []

        for r in rows:
            fid = r["id"]
            txt = str(r.get("cleaned_text") or r.get("text") or "")
            if fid in gold_map:
                if gold_map[fid].get("category"):
                    cat_gold_texts.append(txt)
                    cat_gold_labels.append(gold_map[fid]["category"])
                continue
            if fid in human_train_map and human_train_map[fid].get("category"):
                cat_train_texts.append(txt)
                cat_train_labels.append(human_train_map[fid]["category"])
            elif str((r.get("prediction_meta") or {}).get("category_source") or "") == "explicit_upload":
                cat_train_texts.append(txt)
                cat_train_labels.append(r["category"])

        cat_ver_id = f"mdl-cat-{uuid.uuid4().hex[:8]}"
        cat_art_path = config.get_workspace_models_dir(workspace_id, "category") / f"{cat_ver_id}.pkl"
        cat_bundle = train_category_classifier(
            cat_train_texts,
            cat_train_labels,
            gold_texts=cat_gold_texts or None,
            gold_labels=cat_gold_labels or None,
            training_source="human_verified" if any(fid in human_train_map for fid in human_train_map) else "explicit_upload",
            save_path=cat_art_path,
        )
        if cat_bundle is not None:
            active_cat = get_active_model_version("category", workspace_id=workspace_id)
            prev_cat_f1 = float((active_cat or {}).get("metrics", {}).get("macro_f1", -1.0))
            promoted_cat = bool(force_promote or active_cat is None or cat_bundle.metrics["macro_f1"] >= prev_cat_f1 - 0.005)
            cat_reg = register_model_version(
                version_id=cat_ver_id,
                workspace_id=workspace_id,
                dataset_id=resolved_ds_id,
                task_name="category",
                algorithm=cat_bundle.algorithm,
                encoder_type="tfidf-word-ngram",
                training_source=cat_bundle.training_source,
                eval_source=cat_bundle.eval_source,
                train_count=cat_bundle.train_count,
                eval_count=cat_bundle.eval_count,
                metrics=cat_bundle.metrics,
                is_active=promoted_cat,
                artifact_path=str(cat_art_path),
            )
            results["category"] = {"promoted": promoted_cat, "version": cat_reg}
            if refresh_predictions and promoted_cat:
                pred_cats, pred_confs = predict_categories_with_model(
                    [str(r.get("cleaned_text") or r.get("text") or "") for r in rows],
                    cat_bundle,
                )
                for r, c_lbl, c_conf in zip(rows, pred_cats, pred_confs):
                    fid = r["id"]
                    if fid in human_train_map and human_train_map[fid].get("category"):
                        updates_by_id[fid]["category"] = human_train_map[fid]["category"]
                        updates_by_id[fid]["prediction_meta"]["category_source"] = "human_verified"
                    else:
                        updates_by_id[fid]["category"] = c_lbl
                        updates_by_id[fid]["prediction_meta"]["category_confidence"] = c_conf
                        updates_by_id[fid]["prediction_meta"]["category_source"] = f"ml:{cat_bundle.algorithm}"
        else:
            topic_res = discover_nmf_topics([str(r.get("cleaned_text") or r.get("text") or "") for r in rows])
            nmf_reg = register_model_version(
                version_id=f"mdl-nmf-{uuid.uuid4().hex[:8]}",
                workspace_id=workspace_id,
                dataset_id=resolved_ds_id,
                task_name="nmf_topics",
                algorithm=topic_res.method,
                encoder_type="tfidf-noun-filtered",
                training_source="unsupervised",
                eval_source="unsupervised_reconstruction",
                train_count=len(rows),
                eval_count=len(rows),
                metrics={"n_topics": topic_res.n_topics, "reconstruction_error": topic_res.reconstruction_error, "topics": topic_res.topics_summary},
                is_active=True,
                artifact_path="",
            )
            results["category"] = {
                "promoted": True,
                "status": "unsupervised_topic_discovery",
                "note": "No verified/explicit category labels met supervised threshold; refreshed noise-filtered NMF topics.",
                "version": nmf_reg,
            }
            if refresh_predictions:
                for r, t_lbl in zip(rows, topic_res.doc_categories):
                    fid = r["id"]
                    if fid in human_train_map and human_train_map[fid].get("category"):
                        updates_by_id[fid]["category"] = human_train_map[fid]["category"]
                        updates_by_id[fid]["prediction_meta"]["category_source"] = "human_verified"
                    else:
                        updates_by_id[fid]["category"] = t_lbl
                        updates_by_id[fid]["prediction_meta"]["category_source"] = "unsupervised_nmf"

    # 3. Priority Predictor (Strictly Gated on Reliable Labels!)
    if "priority" in selected_tasks:
        pri_train_recs: list[dict[str, Any]] = []
        pri_train_lbls: list[str] = []
        pri_gold_recs: list[dict[str, Any]] = []
        pri_gold_lbls: list[str] = []
        t_src = "explicit_upload"

        for r in rows:
            fid = r["id"]
            if fid in gold_map:
                if gold_map[fid].get("priority"):
                    pri_gold_recs.append(r)
                    pri_gold_lbls.append(gold_map[fid]["priority"])
                continue
            if fid in human_train_map and human_train_map[fid].get("priority"):
                t_src = "human_verified"
                pri_train_recs.append(r)
                pri_train_lbls.append(human_train_map[fid]["priority"])
            elif str((r.get("prediction_meta") or {}).get("priority_source") or "") == "explicit_upload":
                pri_train_recs.append(r)
                pri_train_lbls.append(r["priority"])

        pri_ver_id = f"mdl-pri-{uuid.uuid4().hex[:8]}"
        pri_art_path = config.get_workspace_models_dir(workspace_id, "priority") / f"{pri_ver_id}.pkl"
        pri_bundle = train_priority_classifier(
            pri_train_recs,
            pri_train_lbls,
            gold_records=pri_gold_recs or None,
            gold_labels=pri_gold_lbls or None,
            training_source=t_src,
            save_path=pri_art_path,
        )
        if pri_bundle is not None:
            active_pri = get_active_model_version("priority", workspace_id=workspace_id)
            prev_pri_f1 = float((active_pri or {}).get("metrics", {}).get("macro_f1", -1.0))
            promoted_pri = bool(force_promote or active_pri is None or pri_bundle.metrics["macro_f1"] >= prev_pri_f1 - 0.005)
            pri_reg = register_model_version(
                version_id=pri_ver_id,
                workspace_id=workspace_id,
                dataset_id=resolved_ds_id,
                task_name="priority",
                algorithm=pri_bundle.algorithm,
                encoder_type="tfidf+sentiment+urgency",
                training_source=pri_bundle.training_source,
                eval_source=pri_bundle.eval_source,
                train_count=pri_bundle.train_count,
                eval_count=pri_bundle.eval_count,
                metrics=pri_bundle.metrics,
                is_active=promoted_pri,
                artifact_path=str(pri_art_path),
            )
            results["priority"] = {"promoted": promoted_pri, "version": pri_reg}
            if refresh_predictions and promoted_pri:
                pred_pris, pred_confs = predict_priority_with_model(rows, pri_bundle)
                for r, pr, pc in zip(rows, pred_pris, pred_confs):
                    fid = r["id"]
                    if fid in human_train_map and human_train_map[fid].get("priority"):
                        updates_by_id[fid]["priority"] = human_train_map[fid]["priority"]
                        updates_by_id[fid]["prediction_meta"]["priority_source"] = "human_verified"
                    else:
                        updates_by_id[fid]["priority"] = pr
                        updates_by_id[fid]["prediction_meta"]["priority_confidence"] = pc
                        updates_by_id[fid]["prediction_meta"]["priority_source"] = f"ml:{pri_bundle.algorithm}"
        else:
            results["priority"] = {
                "promoted": False,
                "status": "rule_fallback",
                "note": "Reliable verified priority labels (<16 verified samples or <2 classes with >=3 examples) not yet present; keeping transparent rule fallback rather than training on synthetic rules.",
                "verified_samples_found": len(pri_train_recs),
            }

    # 4. Feedback Clustering (Embeddings + SVD + K-Means)
    if "clustering" in selected_tasks:
        embs = [r.get("embedding") or [] for r in rows]
        if all(len(e) > 0 and len(e) == len(embs[0]) for e in embs):
            emb_mat = np.asarray(embs, dtype=np.float32)
            enc_used = config.DEFAULT_EMBEDDING_MODEL if emb_mat.shape[1] == 384 else f"tfidf-svd-{emb_mat.shape[1]}"
        else:
            emb_mat, enc_used = encode_texts_semantic(
                [str(r.get("cleaned_text") or r.get("text") or "") for r in rows]
            )

        cl_res = cluster_feedback_corpus(emb_mat, rows)
        cl_summary = {
            "n_clusters": cl_res.n_clusters,
            "silhouette_score": cl_res.silhouette_score,
            "svd_dims": cl_res.svd_dims,
            "method": cl_res.method,
            "encoder_type": enc_used,
            "clusters": cl_res.clusters,
        }
        cl_reg = register_model_version(
            version_id=f"mdl-cluster-{uuid.uuid4().hex[:8]}",
            workspace_id=workspace_id,
            dataset_id=resolved_ds_id,
            task_name="clustering",
            algorithm=cl_res.method,
            encoder_type=enc_used,
            training_source="unsupervised",
            eval_source="silhouette_cosine",
            train_count=len(rows),
            eval_count=len(rows),
            metrics={"n_clusters": cl_res.n_clusters, "silhouette_score": cl_res.silhouette_score, "svd_dims": cl_res.svd_dims},
            is_active=True,
            artifact_path="",
        )
        results["clustering"] = {"promoted": True, "summary": cl_summary, "version": cl_reg}
        for r, cid, clbl in zip(rows, cl_res.doc_cluster_ids, cl_res.doc_cluster_labels):
            updates_by_id[r["id"]]["cluster_id"] = cid
            updates_by_id[r["id"]]["cluster_label"] = clbl

        with get_connection() as conn:
            conn.execute(
                "UPDATE datasets SET clustering_summary_json = ? WHERE id = ? AND workspace_id = ?",
                (json.dumps(cl_summary), resolved_ds_id, workspace_id),
            )
            conn.commit()

    # 5. Audited ABSA Retraining
    if "absa" in selected_tasks:
        gold_clause_pairs: list[tuple[str, str]] = []
        for fid, ann in gold_map.items():
            for asp in ann.get("aspect_sentiments") or []:
                ev = str(asp.get("evidence") or "").strip()
                st = str(asp.get("sentiment") or "").strip()
                if ev and st in {"Positive", "Negative", "Neutral"}:
                    gold_clause_pairs.append((ev, st))

        absa_preds, absa_bundle = fit_and_predict_absa(
            rows,
            ratings=[r.get("rating_raw") for r in rows],
            explicit_sentiments=[
                updates_by_id[r["id"]]["sentiment"]
                if (r["id"] in human_train_map or str((r.get("prediction_meta") or {}).get("sentiment_source") or "") == "explicit_upload")
                else None
                for r in rows
            ],
            human_gold_clauses=gold_clause_pairs or None,
            workspace_id=workspace_id,
            persist=True,
        )
        for r, pred_asps in zip(rows, absa_preds):
            updates_by_id[r["id"]]["aspect_sentiments"] = pred_asps

        absa_summary = summarize_absa_records(
            [{**r, "aspect_sentiments": updates_by_id[r["id"]]["aspect_sentiments"]} for r in rows],
            absa_bundle.model_info,
            bundle=absa_bundle,
            workspace_id=workspace_id,
        )
        absa_reg = register_model_version(
            version_id=f"mdl-absa-{uuid.uuid4().hex[:8]}",
            workspace_id=workspace_id,
            dataset_id=resolved_ds_id,
            task_name="absa",
            algorithm=absa_bundle.model_info["model_type"],
            encoder_type="tfidf-word+char+lexicon",
            training_source="audited_weak+anchors",
            eval_source=absa_bundle.model_info.get("eval_source", "weak_and_anchor_holdout"),
            train_count=absa_bundle.model_info["training_samples"],
            eval_count=(absa_bundle.model_info.get("gold_eval_metrics") or {}).get("eval_count", absa_bundle.model_info["training_samples"]),
            metrics={
                "validation_accuracy": absa_bundle.model_info.get("validation_accuracy"),
                "validation_macro_f1": absa_bundle.model_info.get("validation_macro_f1"),
                "gold_eval_metrics": absa_bundle.model_info.get("gold_eval_metrics"),
                "label_quality_audit": absa_bundle.model_info.get("label_quality_audit"),
            },
            is_active=True,
            artifact_path="",
        )
        with get_connection() as conn:
            conn.execute(
                "UPDATE datasets SET absa_summary_json = ? WHERE id = ? AND workspace_id = ?",
                (json.dumps(absa_summary), resolved_ds_id, workspace_id),
            )
            conn.commit()
        results["absa"] = {"promoted": True, "version": absa_reg, "label_quality_audit": absa_bundle.model_info.get("label_quality_audit")}

    if refresh_predictions:
        with get_connection() as conn:
            conn.executemany(
                """
                UPDATE feedback_records
                SET sentiment = ?, sentiment_score = ?, category = ?, priority = ?,
                    cluster_id = ?, cluster_label = ?, aspect_sentiments_json = ?,
                    prediction_meta_json = ?
                WHERE id = ? AND workspace_id = ?
                """,
                [
                    (
                        u["sentiment"],
                        u["sentiment_score"],
                        u["category"],
                        u["priority"],
                        u["cluster_id"],
                        u["cluster_label"],
                        json.dumps(u["aspect_sentiments"]),
                        json.dumps(u["prediction_meta"]),
                        fid,
                        workspace_id,
                    )
                    for fid, u in updates_by_id.items()
                ],
            )
            conn.commit()

    return {
        "workspace_id": workspace_id,
        "dataset_id": resolved_ds_id,
        "tasks": results,
    }
