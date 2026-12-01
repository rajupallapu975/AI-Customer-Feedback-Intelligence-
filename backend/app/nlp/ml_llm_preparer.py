"""Prepares processed feedback text into semantic ML embeddings and enriched LLM JSONL datasets."""

from __future__ import annotations

import json
import pickle
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from sklearn.decomposition import TruncatedSVD
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.preprocessing import normalize

from .. import config
from ..ml.encoders import encode_corpus_bundle, encode_query_vector

# Legacy module globals kept for test monkeypatching backward compatibility.
DATA_DIR = config.DATA_DIR
LLM_JSONL_PATH = config.LLM_JSONL_PATH
PIPELINE_ARTIFACT_PATH = DATA_DIR / "vectorizer_pipeline.pkl"


@dataclass(slots=True)
class PreparedMlCorpus:
    embeddings: list[list[float]]
    feature_dims: int
    top_terms_per_doc: list[list[str]]
    encoder_type: str = config.DEFAULT_EMBEDDING_MODEL


def _resolve_artifact_paths(workspace_id: str) -> tuple[Path, Path]:
    if workspace_id == config.DEFAULT_WORKSPACE_ID:
        pipe_path = PIPELINE_ARTIFACT_PATH
        jsonl_path = LLM_JSONL_PATH
    else:
        pipe_path = config.get_workspace_vectorizer_path(workspace_id)
        jsonl_path = config.get_workspace_llm_jsonl_path(workspace_id)
    pipe_path.parent.mkdir(parents=True, exist_ok=True)
    jsonl_path.parent.mkdir(parents=True, exist_ok=True)
    return pipe_path, jsonl_path


def fit_ml_vectors_and_export_llm(
    records: list[dict[str, Any]],
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    precomputed_embeddings: np.ndarray | None = None,
    precomputed_encoder_type: str | None = None,
    prefer_transformer: bool = True,
) -> PreparedMlCorpus:
    """Fit dense semantic embeddings (SentenceTransformer or TF-IDF+SVD fallback) and export LLM JSONL."""
    if not records:
        return PreparedMlCorpus(embeddings=[], feature_dims=0, top_terms_per_doc=[], encoder_type="none")

    docs = [
        (
            str(r.get("cleaned_text") or r.get("raw_text") or r.get("text") or "")
            + " "
            + " ".join(r.get("ml_tokens") or [])
        ).strip()
        for r in records
    ]
    raw_texts = [
        str(r.get("cleaned_text") or r.get("raw_text") or r.get("text") or "").strip()
        for r in records
    ]

    bundle = encode_corpus_bundle(
        raw_texts,
        prefer_transformer=prefer_transformer and precomputed_embeddings is None,
    )
    if precomputed_embeddings is not None and precomputed_embeddings.size > 0:
        dense = np.asarray(precomputed_embeddings, dtype=np.float32)
        enc_type = precomputed_encoder_type or config.DEFAULT_EMBEDDING_MODEL
    else:
        dense = bundle.embeddings
        enc_type = bundle.encoder_type

    pipe_path, jsonl_path = _resolve_artifact_paths(workspace_id)
    with open(pipe_path, "wb") as f:
        pickle.dump(
            {
                "vectorizer": bundle.tfidf_vectorizer,
                "svd": bundle.svd_model,
                "encoder_type": enc_type,
                "feature_dims": int(dense.shape[1]) if dense.ndim == 2 else 0,
            },
            f,
        )

    embeddings = np.round(dense, 4).tolist()

    with open(jsonl_path, "w", encoding="utf-8") as out:
        for rec, terms in zip(records, bundle.top_terms_per_doc):
            llm_obj = build_llm_record(rec, terms)
            out.write(json.dumps(llm_obj, ensure_ascii=False) + "\n")

    return PreparedMlCorpus(
        embeddings=embeddings,
        feature_dims=int(dense.shape[1]) if dense.ndim == 2 else 0,
        top_terms_per_doc=bundle.top_terms_per_doc,
        encoder_type=enc_type,
    )


def build_llm_record(rec: dict[str, Any], top_terms: list[str]) -> dict[str, Any]:
    """Create structured instruction/RAG document enriched with ML & metadata provenance."""
    return {
        "id": rec["id"],
        "instruction": "Analyze the customer feedback and summarize sentiment, category, priority, cluster theme, and key aspects.",
        "input": rec.get("cleaned_text") or rec.get("text") or "",
        "metadata": {
            "workspace_id": rec.get("workspace_id", config.DEFAULT_WORKSPACE_ID),
            "dataset_id": rec.get("dataset_id", ""),
            "source": rec.get("source", ""),
            "submitted_at": rec.get("submitted_at", ""),
            "customer_company": rec.get("customer_company", ""),
            "rating_raw": rec.get("rating_raw"),
            "rating_scale": rec.get("rating_scale"),
            "ml_tokens": rec.get("ml_tokens", []),
            "tfidf_terms": top_terms,
            "extra_fields": rec.get("metadata", {}),
        },
        "output": {
            "sentiment": rec["sentiment"],
            "confidence": rec["sentiment_score"],
            "category": rec["category"],
            "priority": rec["priority"],
            "cluster_id": rec.get("cluster_id"),
            "cluster_label": rec.get("cluster_label"),
            "key_phrases": rec.get("key_phrases", []),
            "aspect_sentiments": rec.get("aspect_sentiments", []),
            "prediction_meta": rec.get("prediction_meta", {}),
        },
    }


def transform_query_to_vector(
    query: str,
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    expected_dim: int | None = None,
) -> np.ndarray | None:
    """Transform a search query or chat prompt matching the active workspace embedding space."""
    trimmed = (query or "").strip()
    if not trimmed:
        return None

    pipe_path, _ = _resolve_artifact_paths(workspace_id)
    enc_type = config.DEFAULT_EMBEDDING_MODEL
    bundle: dict[str, Any] | None = None
    if pipe_path.exists():
        try:
            with open(pipe_path, "rb") as f:
                bundle = pickle.load(f)
            enc_type = str(bundle.get("encoder_type") or config.DEFAULT_EMBEDDING_MODEL)
        except Exception:
            bundle = None

    use_transformer = (
        ("sentence-transformers" in enc_type or "MiniLM" in enc_type)
        and (expected_dim is None or expected_dim == 384)
    )
    if use_transformer:
        vec = encode_query_vector(trimmed, encoder_type=enc_type)
        if vec is not None:
            return vec

    if bundle and bundle.get("vectorizer") is not None:
        vectorizer: TfidfVectorizer = bundle["vectorizer"]
        svd: TruncatedSVD | None = bundle.get("svd")
        q_tfidf = vectorizer.transform([trimmed])
        if q_tfidf.nnz == 0:
            return None
        if svd is not None:
            dense = svd.transform(q_tfidf)
        else:
            dense = q_tfidf.toarray()
            if dense.shape[1] > 32:
                dense = dense[:, :32]
        return normalize(dense)[0]

    # Fallback directly to transformer if workspace vector artifact isn't present yet.
    return encode_query_vector(trimmed, encoder_type=config.DEFAULT_EMBEDDING_MODEL)
