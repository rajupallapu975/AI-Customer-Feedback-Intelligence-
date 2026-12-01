"""Customer feedback clustering using dense embeddings + SVD denoising + K-Means."""

from __future__ import annotations

from collections import Counter
from dataclasses import dataclass
from typing import Any

import numpy as np
from sklearn.cluster import KMeans, MiniBatchKMeans
from sklearn.decomposition import TruncatedSVD
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.metrics import silhouette_score
from sklearn.preprocessing import normalize

from .topic_modeler import _TOPIC_FILLER_WORDS, extract_content_noun_terms


@dataclass(slots=True)
class ClusteringResult:
    doc_cluster_ids: list[int]
    doc_cluster_labels: list[str]
    clusters: list[dict[str, Any]]
    n_clusters: int
    silhouette_score: float | None
    svd_dims: int
    method: str


def _label_clusters_ctfidf(
    texts: list[str],
    cluster_ids: list[int],
    n_clusters: int,
) -> tuple[dict[int, str], dict[int, list[str]]]:
    """Generate clean, non-redundant human-readable labels per cluster via class TF-IDF."""
    grouped_docs: list[str] = []
    cid_order: list[int] = list(range(n_clusters))
    for cid in cid_order:
        cluster_texts = [texts[i] for i, assigned in enumerate(cluster_ids) if assigned == cid]
        noun_tokens: list[str] = []
        for t in cluster_texts[:400]:
            noun_tokens.extend(extract_content_noun_terms(t))
        grouped_docs.append(" ".join(noun_tokens) if noun_tokens else "general feedback")

    vectorizer = TfidfVectorizer(
        ngram_range=(1, 2),
        max_features=800,
        stop_words=sorted(_TOPIC_FILLER_WORDS),
        sublinear_tf=True,
    )
    try:
        mat = vectorizer.fit_transform(grouped_docs)
        vocab = vectorizer.get_feature_names_out()
    except ValueError:
        return (
            {cid: f"Cluster {cid + 1}" for cid in cid_order},
            {cid: [] for cid in cid_order},
        )

    labels: dict[int, str] = {}
    keywords_map: dict[int, list[str]] = {}
    used_titles: set[str] = set()

    for idx, cid in enumerate(cid_order):
        row = mat.getrow(idx).toarray().ravel()
        top_indices = np.argsort(row)[::-1][:8]
        terms = [str(vocab[j]) for j in top_indices if row[j] > 0]
        keywords_map[cid] = terms[:5]

        chosen: list[str] = []
        seen_words: set[str] = set()
        for term in terms:
            words = [w for w in term.split() if w not in _TOPIC_FILLER_WORDS]
            if not words or all(w in seen_words for w in words):
                continue
            chosen.append(" ".join(words))
            seen_words.update(words)
            if len(chosen) >= 2:
                break

        if not chosen:
            title = f"Cluster {cid + 1}"
        elif len(chosen) == 1:
            title = chosen[0].title()
        else:
            title = f"{chosen[0].title()} & {chosen[1].title()}"

        if title in used_titles:
            title = f"{title} ({cid + 1})"
        used_titles.add(title)
        labels[cid] = title

    return labels, keywords_map


def cluster_feedback_corpus(
    embeddings: np.ndarray,
    records: list[dict[str, Any]],
    *,
    min_k: int = 3,
    max_k: int = 8,
    svd_components: int = 32,
) -> ClusteringResult:
    """Cluster feedback embeddings using TruncatedSVD reduction + auto-k K-Means."""
    n_docs = len(records)
    if n_docs == 0 or embeddings.size == 0:
        return ClusteringResult(
            doc_cluster_ids=[],
            doc_cluster_labels=[],
            clusters=[],
            n_clusters=0,
            silhouette_score=None,
            svd_dims=0,
            method="empty",
        )

    texts = [str(r.get("cleaned_text") or r.get("raw_text") or r.get("text") or "") for r in records]
    if n_docs < 4:
        return ClusteringResult(
            doc_cluster_ids=[0] * n_docs,
            doc_cluster_labels=["General Cluster"] * n_docs,
            clusters=[
                {
                    "cluster_id": 0,
                    "label": "General Cluster",
                    "count": n_docs,
                    "share_percent": 100.0,
                    "keywords": extract_content_noun_terms(" ".join(texts))[:5],
                    "negative_count": sum(1 for r in records if r.get("sentiment") == "Negative"),
                    "negative_rate": round(
                        sum(1 for r in records if r.get("sentiment") == "Negative") / max(1, n_docs) * 100,
                        1,
                    ),
                    "positive_count": sum(1 for r in records if r.get("sentiment") == "Positive"),
                    "neutral_count": sum(1 for r in records if r.get("sentiment") == "Neutral"),
                    "center_x": 0.0,
                    "center_y": 0.0,
                    "sample_quotes": [
                        {
                            "id": r.get("id", ""),
                            "sentiment": r.get("sentiment", "Neutral"),
                            "excerpt": str(r.get("raw_text") or r.get("text") or "")[:150],
                        }
                        for r in records[:3]
                    ],
                }
            ],
            n_clusters=1,
            silhouette_score=None,
            svd_dims=int(embeddings.shape[1]),
            method="single_cluster_small_corpus",
        )

    # Apply TruncatedSVD projection for compact noise-resistant K-Means coordinates.
    emb = np.asarray(embeddings, dtype=np.float32)
    orig_dims = int(emb.shape[1])
    if orig_dims > 2 and n_docs > 3:
        target_svd = max(2, min(svd_components, orig_dims - 1, n_docs - 1))
        svd = TruncatedSVD(n_components=target_svd, random_state=42)
        reduced = normalize(svd.fit_transform(emb)).astype(np.float32)
    else:
        target_svd = orig_dims
        reduced = normalize(emb).astype(np.float32)

    low_k = max(2, min(min_k, n_docs - 1))
    high_k = max(low_k, min(max_k, n_docs // 2))
    high_k = min(high_k, n_docs - 1)

    eval_sample_idx = (
        np.random.default_rng(42).choice(n_docs, size=min(1500, n_docs), replace=False)
        if n_docs > 1500
        else np.arange(n_docs)
    )
    eval_vecs = reduced[eval_sample_idx]

    best_k = low_k
    best_sil = -1.0
    best_model: KMeans | MiniBatchKMeans | None = None

    for k in range(low_k, high_k + 1):
        if n_docs > 3500:
            km = MiniBatchKMeans(
                n_clusters=k,
                random_state=42,
                batch_size=512,
                n_init=5,
            )
        else:
            km = KMeans(n_clusters=k, random_state=42, n_init=8)
        km.fit(reduced)
        sample_labels = km.predict(eval_vecs) if n_docs > 1500 else km.labels_
        if len(set(sample_labels)) < 2:
            continue
        try:
            sil = float(silhouette_score(eval_vecs, sample_labels, metric="cosine"))
        except Exception:
            sil = 0.0
        if sil > best_sil:
            best_sil = sil
            best_k = k
            best_model = km

    if best_model is None:
        best_model = KMeans(n_clusters=low_k, random_state=42, n_init=8).fit(reduced)
        best_sil = 0.0

    cluster_ids = [int(x) for x in best_model.predict(reduced)]
    labels_map, kw_map = _label_clusters_ctfidf(texts, cluster_ids, best_k)
    doc_labels = [labels_map.get(cid, f"Cluster {cid + 1}") for cid in cluster_ids]

    # Compute 2D scatter coords for UI visualization of cluster separation.
    if reduced.shape[1] >= 2:
        centers_2d = best_model.cluster_centers_[:, :2]
    else:
        centers_2d = np.zeros((best_k, 2), dtype=np.float32)

    clusters_out: list[dict[str, Any]] = []
    for cid in range(best_k):
        member_indices = [i for i, assigned in enumerate(cluster_ids) if assigned == cid]
        if not member_indices:
            continue
        members = [records[i] for i in member_indices]
        cnt = len(members)
        neg_items = [m for m in members if m.get("sentiment") == "Negative"]
        pos_cnt = sum(1 for m in members if m.get("sentiment") == "Positive")
        neu_cnt = sum(1 for m in members if m.get("sentiment") == "Neutral")
        neg_cnt = len(neg_items)

        top_aspects = Counter(
            str(a.get("aspect", ""))
            for m in members
            for a in (m.get("aspect_sentiments") or [])
            if a.get("aspect")
        ).most_common(3)

        # Pick representative quotes closest to centroid or negative impact.
        rep_pool = neg_items if neg_items else members
        quotes = [
            {
                "id": str(r.get("id", "")),
                "sentiment": str(r.get("sentiment", "Neutral")),
                "priority": str(r.get("priority", "Medium")),
                "excerpt": str(r.get("raw_text") or r.get("text") or "")[:160],
            }
            for r in rep_pool[:3]
        ]

        clusters_out.append(
            {
                "cluster_id": cid,
                "label": labels_map.get(cid, f"Cluster {cid + 1}"),
                "count": cnt,
                "share_percent": round((cnt / n_docs) * 100, 1),
                "keywords": kw_map.get(cid, []),
                "top_aspects": [a for a, _ in top_aspects],
                "negative_count": neg_cnt,
                "negative_rate": round((neg_cnt / cnt) * 100, 1),
                "positive_count": pos_cnt,
                "neutral_count": neu_cnt,
                "center_x": round(float(centers_2d[cid, 0]), 4),
                "center_y": round(float(centers_2d[cid, 1]), 4),
                "sample_quotes": quotes,
            }
        )

    clusters_out.sort(
        key=lambda c: (c["negative_rate"] * np.log1p(c["count"]), c["count"]),
        reverse=True,
    )

    return ClusteringResult(
        doc_cluster_ids=cluster_ids,
        doc_cluster_labels=doc_labels,
        clusters=clusters_out,
        n_clusters=len(clusters_out),
        silhouette_score=round(best_sil, 4) if best_sil >= -0.99 else None,
        svd_dims=target_svd,
        method="embeddings_svd_kmeans",
    )
