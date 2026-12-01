"""Pluggable text embedding encoders supporting CPU Sentence Transformers and TF-IDF+SVD fallback."""

from __future__ import annotations

import logging
import os
import threading
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from sklearn.decomposition import TruncatedSVD
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.preprocessing import normalize

from .. import config

logger = logging.getLogger(__name__)

_ST_MODEL_LOCK = threading.Lock()
_ST_MODEL_CACHE: dict[str, Any] = {}


def _resolve_local_transformer_source(model_name: str) -> tuple[str, Path, bool]:
    """Always use persistent backend/data/hf_cache regardless of temp test DATA_DIR overrides."""
    hf_cache = config.BACKEND_ROOT / "data" / "hf_cache"
    hf_cache.mkdir(parents=True, exist_ok=True)
    os.environ["HF_HOME"] = str(hf_cache)
    os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")

    short_name = model_name.split("/")[-1]
    local_dir = hf_cache / short_name
    if (local_dir / "config.json").exists():
        return str(local_dir), hf_cache, True
    return model_name, hf_cache, False


def get_sentence_transformer(model_name: str = config.DEFAULT_EMBEDDING_MODEL):
    """Lazily load and cache SentenceTransformer on CPU without redundant network checks."""
    with _ST_MODEL_LOCK:
        cached = _ST_MODEL_CACHE.get(model_name)
        if cached is not None:
            return cached
        source, hf_cache, is_local = _resolve_local_transformer_source(model_name)
        if is_local:
            os.environ.setdefault("HF_HUB_OFFLINE", "1")
        from sentence_transformers import SentenceTransformer

        model = SentenceTransformer(
            source,
            device="cpu",
            cache_folder=str(hf_cache),
            local_files_only=is_local,
        )
        _ST_MODEL_CACHE[model_name] = model
        return model


@dataclass(slots=True)
class EncodedCorpus:
    embeddings: np.ndarray  # shape (N, D), L2-normalized float32
    encoder_type: str
    feature_dims: int
    top_terms_per_doc: list[list[str]]
    tfidf_vectorizer: TfidfVectorizer | None = None
    svd_model: TruncatedSVD | None = None


def extract_top_tfidf_terms(
    docs: list[str],
    *,
    max_features: int = 2048,
    top_k: int = 4,
) -> tuple[TfidfVectorizer | None, Any, list[list[str]]]:
    """Compute crisp per-document TF-IDF keywords for interpretability and lexical augmentation."""
    if not docs or not any(d.strip() for d in docs):
        return None, None, [[] for _ in docs]
    vectorizer = TfidfVectorizer(
        ngram_range=(1, 2),
        max_features=max_features,
        min_df=2 if len(docs) >= 25 else 1,
        sublinear_tf=True,
    )
    try:
        tfidf = vectorizer.fit_transform(docs)
    except ValueError:
        return None, None, [[] for _ in docs]

    vocab = vectorizer.get_feature_names_out()
    top_terms: list[list[str]] = []
    for row_idx in range(tfidf.shape[0]):
        row = tfidf.getrow(row_idx)
        if row.nnz == 0:
            top_terms.append([])
            continue
        order = np.argsort(row.data)[::-1][:top_k]
        top_terms.append([str(vocab[row.indices[i]]) for i in order])
    return vectorizer, tfidf, top_terms


def encode_texts_semantic(
    texts: list[str],
    *,
    prefer_transformer: bool = True,
    batch_size: int = 64,
    model_name: str = config.DEFAULT_EMBEDDING_MODEL,
    max_transformer_docs: int = 8000,
) -> tuple[np.ndarray, str]:
    """Encode feedback or prototype texts into L2-normalized dense embeddings on CPU."""
    if not texts:
        return np.zeros((0, 0), dtype=np.float32), "none"

    safe_texts = [t.strip() if t and t.strip() else "empty" for t in texts]
    if prefer_transformer and len(safe_texts) <= max_transformer_docs:
        try:
            st_model = get_sentence_transformer(model_name)
            vecs = st_model.encode(
                safe_texts,
                batch_size=batch_size,
                normalize_embeddings=True,
                convert_to_numpy=True,
                show_progress_bar=False,
            )
            return np.asarray(vecs, dtype=np.float32), model_name
        except Exception as exc:
            logger.warning("SentenceTransformer unavailable, falling back to TF-IDF+SVD: %s", exc)
    elif prefer_transformer and len(safe_texts) > max_transformer_docs:
        logger.info(
            "Corpus size (%d) exceeds CPU SentenceTransformer cap (%d); using TF-IDF+SVD fast path.",
            len(safe_texts),
            max_transformer_docs,
        )

    vectorizer, tfidf, _ = extract_top_tfidf_terms(safe_texts, max_features=1024)
    if vectorizer is None or tfidf is None or tfidf.shape[1] == 0:
        return np.zeros((len(texts), 2), dtype=np.float32), "tfidf-empty"

    n_samples, n_features = tfidf.shape
    if n_samples >= 2 and n_features >= 3:
        n_comp = max(2, min(32, n_features - 1, n_samples))
        svd = TruncatedSVD(n_components=n_comp, n_iter=3, random_state=42)
        dense = svd.fit_transform(tfidf)
    else:
        dense = tfidf.toarray()[:, : min(32, n_features)]
    dense = normalize(dense).astype(np.float32)
    return dense, "tfidf-svd-32"


def encode_corpus_bundle(
    docs: list[str],
    *,
    prefer_transformer: bool = True,
    batch_size: int = 64,
) -> EncodedCorpus:
    """Fit lexical TF-IDF keywords alongside dense semantic embeddings."""
    if not docs:
        return EncodedCorpus(
            embeddings=np.zeros((0, 0), dtype=np.float32),
            encoder_type="none",
            feature_dims=0,
            top_terms_per_doc=[],
        )

    vectorizer, tfidf, top_terms = extract_top_tfidf_terms(docs, max_features=2048)
    dense, enc_type = encode_texts_semantic(
        docs,
        prefer_transformer=prefer_transformer,
        batch_size=batch_size,
    )
    svd_model: TruncatedSVD | None = None
    if enc_type.startswith("tfidf") and tfidf is not None and tfidf.shape[0] >= 2 and tfidf.shape[1] >= 3:
        n_comp = max(2, min(32, tfidf.shape[1] - 1, tfidf.shape[0]))
        svd_model = TruncatedSVD(n_components=n_comp, n_iter=3, random_state=42)
        dense = normalize(svd_model.fit_transform(tfidf)).astype(np.float32)
        enc_type = f"tfidf-svd-{dense.shape[1]}"

    return EncodedCorpus(
        embeddings=dense,
        encoder_type=enc_type,
        feature_dims=int(dense.shape[1]) if dense.ndim == 2 else 0,
        top_terms_per_doc=top_terms,
        tfidf_vectorizer=vectorizer,
        svd_model=svd_model,
    )


def encode_query_vector(
    query: str,
    *,
    encoder_type: str = config.DEFAULT_EMBEDDING_MODEL,
) -> np.ndarray | None:
    """Encode a natural-language query compatible with stored workspace embeddings."""
    trimmed = (query or "").strip()
    if not trimmed:
        return None
    prefer_st = "sentence-transformers" in encoder_type or "MiniLM" in encoder_type
    if prefer_st:
        try:
            vecs, _ = encode_texts_semantic([trimmed], prefer_transformer=True)
            if vecs.shape[0] == 1 and vecs.shape[1] > 0:
                return vecs[0]
        except Exception:
            return None
    return None
