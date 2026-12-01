"""Real semantic vector search blending SentenceTransformer/SVD cosine similarity and lexical match."""

from __future__ import annotations

from typing import Any

import numpy as np

from .. import config
from ..nlp.ml_llm_preparer import transform_query_to_vector
from ..nlp.text_preprocessor import preprocess_feedback


def run_semantic_search(
    *,
    query: str,
    records: list[dict[str, Any]],
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    sentiment: str | None = None,
    category: str | None = None,
    source: str | None = None,
    cluster_id: int | None = None,
    min_similarity: float = 0.15,
    top_k: int = 20,
) -> list[dict[str, Any]]:
    trimmed = query.strip()
    if not trimmed or not records:
        return []

    sample_dim = next(
        (len(r.get("embedding") or []) for r in records if r.get("embedding")),
        None,
    )
    prep_query = preprocess_feedback(trimmed)
    q_vec = transform_query_to_vector(
        trimmed,
        workspace_id=workspace_id,
        expected_dim=sample_dim,
    )
    q_tokens = set(prep_query.ml_tokens or trimmed.lower().split())

    results: list[dict[str, Any]] = []
    for rec in records:
        if sentiment and rec["sentiment"].lower() != sentiment.lower():
            continue
        if category and category != "All" and rec["category"] != category:
            continue
        if source and rec["source"].lower() != source.lower():
            continue
        if cluster_id is not None and rec.get("cluster_id") != cluster_id:
            continue

        emb = rec.get("embedding") or []
        vec_sim = 0.0
        if q_vec is not None and len(emb) == len(q_vec):
            doc_vec = np.asarray(emb, dtype=np.float64)
            vec_sim = float(np.dot(q_vec, doc_vec))

        doc_tokens = set(rec.get("ml_tokens") or [])
        overlap = sorted(q_tokens & doc_tokens)
        lexical_sim = len(overlap) / max(1, len(q_tokens))

        # Strong semantic weight allows paraphrase retrieval even without shared words.
        score = max(0.0, min(0.99, 0.78 * max(0.0, vec_sim) + 0.22 * lexical_sim))
        if score < min_similarity and not overlap:
            continue
        if overlap and score < min_similarity:
            score = max(score, min_similarity)

        matched_concepts = overlap[:3] + [
            kp for kp in rec.get("key_phrases", []) if kp not in overlap
        ]
        matched_concepts = list(dict.fromkeys(matched_concepts))[:4]

        sim_pct = round(score * 100)
        explanation = (
            f"Semantic similarity {sim_pct}% with matched concepts: {', '.join(overlap[:3])}."
            if overlap
            else f"Paraphrase semantic similarity ({sim_pct}%) in {rec.get('cluster_label') or rec['category']}."
        )

        results.append(
            {
                "feedback": rec,
                "similarity_score": round(score, 3),
                "matched_concepts": matched_concepts,
                "explanation": explanation,
            }
        )

    results.sort(key=lambda r: r["similarity_score"], reverse=True)
    return results[:top_k]
