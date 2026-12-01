"""Information extraction: keyphrases, domain-agnostic topics, tags, and rule-fallback priority."""

from __future__ import annotations

import re
from collections import Counter
from dataclasses import dataclass

from ..ml.topic_modeler import discover_nmf_topics

_CRITICAL_TERMS = {
    "crash",
    "crashed",
    "crashes",
    "504",
    "timeout",
    "duplicate",
    "unusable",
    "broken",
    "lockout",
    "locked",
    "outage",
    "security",
    "fraud",
    "data loss",
    "declined",
    "failed",
    "failing",
    "defective",
    "poisoning",
    "fire",
    "hazard",
    "scam",
}

_HIGH_TERMS = {
    "slow",
    "freeze",
    "freezes",
    "delay",
    "delayed",
    "urgent",
    "error",
    "bug",
    "refund",
    "missing",
    "issue",
    "problem",
    "frustrating",
    "unable",
    "damaged",
    "spoiled",
    "stale",
    "rude",
    "overheat",
    "heating",
}

_REQUEST_PATTERNS = re.compile(
    r"\b(would love|please add|need|wish|should add|could add|request|improve|suggest)\b",
    re.IGNORECASE,
)


@dataclass(slots=True)
class ExtractedInfo:
    category: str
    priority: str
    tags: list[str]
    key_phrases: list[str]
    is_feature_request: bool


def extract_key_phrases(ml_tokens: list[str], cleaned_text: str) -> list[str]:
    """Extract informative unigrams and bigrams from normalized tokens."""
    if not ml_tokens:
        return []

    bigrams = [
        f"{ml_tokens[i]} {ml_tokens[i + 1]}"
        for i in range(len(ml_tokens) - 1)
        if ml_tokens[i] != ml_tokens[i + 1]
    ]
    counts = Counter(bigrams)
    top_phrases = [phrase for phrase, _ in counts.most_common(3)]

    seen = set(top_phrases)
    for token in ml_tokens:
        if len(top_phrases) >= 5:
            break
        if len(token) >= 4 and token not in seen:
            top_phrases.append(token)
            seen.add(token)

    return top_phrases[:5]


def assign_categories_batch(
    cleaned_texts: list[str],
    ml_ready_texts: list[str],
    explicit_categories: list[str | None] | None = None,
) -> list[str]:
    """Assign explicit dataset categories or discover domain-agnostic NMF topics."""
    assigned: list[str | None] = []
    unmatched_indices: list[int] = []

    for idx, _ in enumerate(cleaned_texts):
        explicit = (
            explicit_categories[idx].strip()
            if explicit_categories and idx < len(explicit_categories) and explicit_categories[idx]
            else ""
        )
        if explicit:
            assigned.append(explicit)
        else:
            assigned.append(None)
            unmatched_indices.append(idx)

    if unmatched_indices:
        corpus = [cleaned_texts[i] or ml_ready_texts[i] for i in unmatched_indices]
        topic_result = discover_nmf_topics(corpus)
        for idx, label in zip(unmatched_indices, topic_result.doc_categories):
            assigned[idx] = label

    return [c or "General Feedback" for c in assigned]


def extract_record_info(
    cleaned_text: str,
    ml_tokens: list[str],
    sentiment: str,
    compound: float,
    category: str,
    explicit_priority: str | None = None,
) -> ExtractedInfo:
    """Extract tags, keyphrases, request signal, and fallback triage priority."""
    lower = (cleaned_text or "").lower()
    key_phrases = extract_key_phrases(ml_tokens, cleaned_text)
    is_request = bool(_REQUEST_PATTERNS.search(lower)) or "request" in category.lower()

    tags: list[str] = []
    for phrase in key_phrases[:3]:
        slug = phrase.replace(" ", "-")
        if slug not in tags:
            tags.append(slug)
    if is_request and "improvement-request" not in tags:
        tags.append("improvement-request")

    if explicit_priority and explicit_priority.strip().capitalize() in {
        "Critical",
        "High",
        "Medium",
        "Low",
    }:
        priority = explicit_priority.strip().capitalize()
    else:
        has_critical = any(term in lower for term in _CRITICAL_TERMS)
        has_high = any(term in lower for term in _HIGH_TERMS)
        if sentiment == "Negative" and (has_critical or compound <= -0.65):
            priority = "Critical"
        elif sentiment == "Negative" and (has_high or compound <= -0.30):
            priority = "High"
        elif sentiment == "Negative" or is_request:
            priority = "Medium"
        else:
            priority = "Low"

    return ExtractedInfo(
        category=category,
        priority=priority,
        tags=tags[:4],
        key_phrases=key_phrases,
        is_feature_request=is_request,
    )
