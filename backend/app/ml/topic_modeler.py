"""Domain-agnostic noise-filtered NMF topic modeling and clean topic naming."""

from __future__ import annotations

import re
from collections import Counter
from dataclasses import dataclass
from typing import Any

import nltk
import numpy as np
from nltk.corpus import stopwords
from sklearn.decomposition import NMF
from sklearn.feature_extraction.text import TfidfVectorizer

from .. import config  # noqa: F401  Ensure local NLTK data path is registered.

_EN_STOPWORDS = set(stopwords.words("english"))

# Generic sentiment adjectives, intensifiers, and filler words excluded before topic fitting
# so NMF discovers concrete themes (battery, delivery, pasta, billing) instead of "Good Product".
_TOPIC_FILLER_WORDS = _EN_STOPWORDS | {
    "good",
    "great",
    "best",
    "better",
    "nice",
    "awesome",
    "amazing",
    "excellent",
    "fantastic",
    "wonderful",
    "super",
    "superb",
    "perfect",
    "bad",
    "worst",
    "worse",
    "poor",
    "terrible",
    "terribly",
    "horrible",
    "awful",
    "pathetic",
    "disappointed",
    "disappointing",
    "love",
    "loved",
    "loving",
    "hate",
    "hated",
    "like",
    "liked",
    "dislike",
    "ok",
    "okay",
    "fine",
    "decent",
    "happy",
    "unhappy",
    "satisfied",
    "unsatisfied",
    "really",
    "very",
    "much",
    "many",
    "lot",
    "lots",
    "also",
    "even",
    "still",
    "just",
    "actually",
    "quite",
    "pretty",
    "well",
    "bit",
    "little",
    "overall",
    "product",
    "products",
    "item",
    "items",
    "thing",
    "things",
    "stuff",
    "one",
    "two",
    "get",
    "got",
    "make",
    "made",
    "use",
    "used",
    "using",
    "buy",
    "bought",
    "purchase",
    "purchased",
    "recommend",
    "recommended",
    "waste",
    "worth",
    "totally",
    "completely",
    "highly",
    "always",
    "never",
    "every",
    "everything",
    "nothing",
    "anything",
    "something",
    "please",
    "thank",
    "thanks",
    "flipkart",
    "amazon",
    "review",
    "star",
    "stars",
    "using",
    "day",
    "days",
    "time",
    "times",
    "first",
    "second",
}

_WORD_RE = re.compile(r"[a-zA-Z0-9']+")


@dataclass(slots=True)
class TopicDiscoveryResult:
    doc_categories: list[str]
    topics_summary: list[dict[str, Any]]
    n_topics: int
    reconstruction_error: float | None
    method: str


def extract_content_noun_terms(text: str) -> list[str]:
    """Filter stopwords/generic praise and prioritize domain nouns and noun phrases."""
    tokens = [t.strip("'") for t in _WORD_RE.findall((text or "").lower())]
    cleaned = [t for t in tokens if len(t) >= 3 and not t.isdigit() and t not in _TOPIC_FILLER_WORDS]
    if not cleaned:
        return []

    try:
        tagged = nltk.pos_tag(cleaned)
        nouns_and_mods: list[str] = []
        i = 0
        while i < len(tagged):
            w, tag = tagged[i]
            if tag.startswith("NN"):
                if i + 1 < len(tagged) and tagged[i + 1][1].startswith("NN"):
                    nouns_and_mods.append(f"{w} {tagged[i + 1][0]}")
                    i += 2
                    continue
                nouns_and_mods.append(w)
            elif tag.startswith("JJ") and i + 1 < len(tagged) and tagged[i + 1][1].startswith("NN"):
                nouns_and_mods.append(f"{w} {tagged[i + 1][0]}")
                i += 2
                continue
            i += 1
        if nouns_and_mods:
            return nouns_and_mods
    except Exception:
        pass
    return cleaned


def _format_clean_topic_label(terms: list[str]) -> str:
    """Turn top NMF terms into a crisp non-redundant title with zero repeated tokens."""
    chosen: list[str] = []
    seen_words: set[str] = set()
    for term in terms:
        clean = term.strip().lower()
        words = [w for w in clean.split() if w not in _TOPIC_FILLER_WORDS]
        if not words:
            continue
        # Reject phrases whose words are already fully represented in earlier chosen terms.
        if all(w in seen_words for w in words):
            continue
        candidate = " ".join(words)
        chosen.append(candidate)
        seen_words.update(words)
        if len(chosen) >= 2:
            break
    if not chosen:
        return "General Feedback"
    if len(chosen) == 1:
        return chosen[0].title()
    return f"{chosen[0].title()} & {chosen[1].title()}"


def discover_nmf_topics(
    texts: list[str],
    *,
    max_topics: int = 8,
    min_topics: int = 3,
) -> TopicDiscoveryResult:
    """Fit noise-filtered TF-IDF + NMF topic discovery for any business domain."""
    if not texts:
        return TopicDiscoveryResult(
            doc_categories=[],
            topics_summary=[],
            n_topics=0,
            reconstruction_error=None,
            method="empty",
        )

    noun_docs = [" ".join(extract_content_noun_terms(t)) for t in texts]
    fallback_docs = [
        " ".join(
            w
            for w in _WORD_RE.findall((t or "").lower())
            if len(w) >= 3 and w not in _TOPIC_FILLER_WORDS
        )
        for t in texts
    ]
    effective_docs = [nd if nd else fb for nd, fb in zip(noun_docs, fallback_docs)]
    non_empty = [d for d in effective_docs if d.strip()]

    if len(non_empty) < 12:
        # Small-corpus syntactic noun-phrase categorization (zero hardcoded domain rules).
        categories: list[str] = []
        for idx, terms in enumerate(effective_docs):
            parts = extract_content_noun_terms(texts[idx])
            label = _format_clean_topic_label(parts or terms.split())
            categories.append(label)
        counts = Counter(categories)
        topics_summary = [
            {
                "topic_id": i,
                "label": lbl,
                "keywords": lbl.lower().replace(" & ", ", ").split(", "),
                "doc_count": cnt,
            }
            for i, (lbl, cnt) in enumerate(counts.most_common())
        ]
        return TopicDiscoveryResult(
            doc_categories=categories,
            topics_summary=topics_summary,
            n_topics=len(topics_summary),
            reconstruction_error=None,
            method="syntactic_small_corpus",
        )

    n_docs = len(non_empty)
    min_df = 3 if n_docs >= 250 else (2 if n_docs >= 25 else 1)
    max_df = 0.65 if n_docs >= 30 else 0.95
    vectorizer = TfidfVectorizer(
        ngram_range=(1, 2),
        max_features=1200,
        min_df=min_df,
        max_df=max_df,
        sublinear_tf=True,
    )
    try:
        tfidf = vectorizer.fit_transform(effective_docs)
    except ValueError:
        tfidf = None

    if tfidf is None or tfidf.shape[1] < 3:
        categories = [_format_clean_topic_label(extract_content_noun_terms(t)) for t in texts]
        return TopicDiscoveryResult(
            doc_categories=categories,
            topics_summary=[],
            n_topics=len(set(categories)),
            reconstruction_error=None,
            method="noun_fallback",
        )

    adaptive_k = min(max_topics, max(min_topics, min(8, n_docs // 35 or min_topics)))
    n_components = min(adaptive_k, tfidf.shape[1], max(2, n_docs - 1))

    fit_mat = tfidf[:5000] if tfidf.shape[0] > 5000 else tfidf
    nmf = NMF(
        n_components=n_components,
        init="nndsvda",
        random_state=42,
        max_iter=250,
    )
    nmf.fit(fit_mat)
    doc_weights = nmf.transform(tfidf)
    feature_names = vectorizer.get_feature_names_out()

    topic_labels: list[str] = []
    topic_keywords: list[list[str]] = []
    used_labels: set[str] = set()

    for comp in nmf.components_:
        top_idx = comp.argsort()[-8:][::-1]
        terms = [str(feature_names[i]) for i in top_idx if comp[i] > 0]
        label = _format_clean_topic_label(terms)
        if label in used_labels:
            alt = next(
                (t.title() for t in terms if t.title() not in label and t not in _TOPIC_FILLER_WORDS),
                f"Theme {len(topic_labels) + 1}",
            )
            base_part = label.split(" & ")[0]
            label = f"{base_part} & {alt}" if alt.lower() not in base_part.lower() else f"{label} ({len(topic_labels) + 1})"
        used_labels.add(label)
        topic_labels.append(label)
        topic_keywords.append(terms[:6])

    assigned: list[str] = []
    counts_by_idx = Counter()
    for row_idx in range(len(texts)):
        if tfidf.getrow(row_idx).nnz == 0 or float(np.max(doc_weights[row_idx])) <= 0.005:
            parts = extract_content_noun_terms(texts[row_idx])
            assigned.append(_format_clean_topic_label(parts) if parts else "General Feedback")
            continue
        best_topic = int(np.argmax(doc_weights[row_idx]))
        assigned.append(topic_labels[best_topic])
        counts_by_idx[best_topic] += 1

    topics_summary = [
        {
            "topic_id": idx,
            "label": topic_labels[idx],
            "keywords": topic_keywords[idx],
            "doc_count": int(counts_by_idx.get(idx, 0)),
        }
        for idx in range(len(topic_labels))
    ]
    topics_summary.sort(key=lambda item: item["doc_count"], reverse=True)

    return TopicDiscoveryResult(
        doc_categories=assigned,
        topics_summary=topics_summary,
        n_topics=len(topic_labels),
        reconstruction_error=round(float(nmf.reconstruction_err_), 4),
        method="tfidf_nmf_noun_filtered",
    )
