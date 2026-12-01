"""Machine-learning Aspect-Based Sentiment Analysis (ABSA) engine.

Combines:
1. Contrastive & sentence-level clause segmentation to isolate per-aspect opinions.
2. Unsupervised TF-IDF + NMF latent aspect discovery (filtering pure sentiment words)
   with automatic fallback extraction for small corpora or single-text inference.
3. Supervised scikit-learn LogisticRegression trained on stacked negation-aware TF-IDF
   n-grams and VADER lexicon intensity features, bootstrapped with balanced anchor
   clauses and dataset supervision (ratings/labels/high-confidence polarity).
"""

from __future__ import annotations

import pickle
import re
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from nltk.corpus import stopwords
from nltk.sentiment.vader import SentimentIntensityAnalyzer
from scipy.sparse import csr_matrix, hstack
from sklearn.decomposition import NMF
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, f1_score
from sklearn.model_selection import StratifiedKFold, cross_val_predict, train_test_split

from .. import config
from ..ml.topic_modeler import extract_content_noun_terms

DATA_DIR = config.DATA_DIR
ABSA_ARTIFACT_PATH = DATA_DIR / "absa_pipeline.pkl"

_SIA = SentimentIntensityAnalyzer()
_EN_STOPWORDS = set(stopwords.words("english"))

_SENTENCE_SPLIT_RE = re.compile(r"(?<=[.!?])\s+|\n+|;+")
_CONTRAST_SPLIT_RE = re.compile(
    r"(?:\b(?:but|however|although|though|yet|whereas|despite)\b|,\s*\bwhile\b)",
    re.IGNORECASE,
)
_WORD_RE = re.compile(r"[a-zA-Z0-9']+")
_REQUEST_RE = re.compile(
    r"\b(please add|would love|wish|feature request|should add|need support)\b",
    re.IGNORECASE,
)

_NEGATION_WORDS = {
    "no",
    "not",
    "nor",
    "never",
    "neither",
    "cannot",
    "cant",
    "can't",
    "won't",
    "wont",
    "don't",
    "dont",
    "didn't",
    "didnt",
    "isn't",
    "isnt",
    "aren't",
    "arent",
    "wasn't",
    "wasnt",
    "weren't",
    "werent",
    "haven't",
    "havent",
    "hasn't",
    "hasnt",
    "wouldn't",
    "wouldnt",
    "couldn't",
    "couldnt",
    "shouldn't",
    "shouldnt",
    "without",
    "hardly",
    "barely",
}

# Pure opinion/filler words excluded when discovering aspect nouns/themes with NMF.
_OPINION_AND_FILLER_WORDS = _EN_STOPWORDS | {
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
    "item",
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
    "order",
    "ordered",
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
    "keep",
    "keeps",
    "add",
    "adding",
    "clear",
    "low",
    "high",
    "fast",
    "slow",
    "quick",
    "quickly",
    "slowly",
    "work",
    "works",
    "working",
    "look",
    "looks",
    "feel",
    "feels",
    "expected",
    "slightly",
    "average",
    "defective",
    "damaged",
    "broken",
    "clean",
    "beautiful",
    "gorgeous",
    "stunning",
    "vibrant",
    "useless",
    "trash",
    "issue",
    "issues",
    "problem",
    "problems",
    "phone",
    "device",
    "mobile",
}

# Balanced domain-general anchor clauses so the ML classifier handles sentiment
# and negation cleanly even on small or unlabeled datasets.
_ANCHOR_TRAINING_CLAUSES: list[tuple[str, str]] = [
    # Positive
    ("checkout is super fast and smooth", "Positive"),
    ("payment went through immediately without issues", "Positive"),
    ("clean interface and intuitive navigation", "Positive"),
    ("onboarding workflow was quick and easy", "Positive"),
    ("customer support team responded promptly and solved it", "Positive"),
    ("helpful customer support representative resolved my ticket", "Positive"),
    ("battery life lasts all day long", "Positive"),
    ("battery backup is awesome and charges quickly", "Positive"),
    ("camera is sharp and clear", "Positive"),
    ("camera quality is impressive", "Positive"),
    ("display screen looks bright and crisp", "Positive"),
    ("build quality feels sturdy and premium", "Positive"),
    ("fast delivery and secure packaging", "Positive"),
    ("arrived early in great condition", "Positive"),
    ("great value for money at this price", "Positive"),
    ("affordable pricing and worth every penny", "Positive"),
    ("sound quality and bass are clear", "Positive"),
    ("app performance is fast and reliable", "Positive"),
    ("search and filtering work accurately", "Positive"),
    ("no issues with setup or installation", "Positive"),
    ("not bad at all actually quite impressive", "Positive"),
    ("love the dark mode and customization options", "Positive"),
    ("never had a crash since the latest update", "Positive"),
    ("comfortable design and lightweight feel", "Positive"),
    ("very responsive dashboard with zero lag", "Positive"),
    ("syncing across devices works seamlessly", "Positive"),
    ("great seller and authentic product", "Positive"),
    ("bluetooth connectivity is stable and reliable", "Positive"),
    ("microphone voice clarity during calls is excellent", "Positive"),
    ("easy to use and great user experience", "Positive"),
    ("export feature works fast and cleanly", "Positive"),
    # Negative
    ("checkout keeps failing with 504 timeout error", "Negative"),
    ("payment gateway declined my card and charged twice", "Negative"),
    ("billing invoice amount was wrong", "Negative"),
    ("app freezes and crashes during export", "Negative"),
    ("performance is terribly slow and laggy", "Negative"),
    ("page loading takes forever and times out", "Negative"),
    ("support ticket response took way too long", "Negative"),
    ("customer support never replied to my emails", "Negative"),
    ("customer support ignored my messages and no reply", "Negative"),
    ("rude customer support agent did not resolve the issue", "Negative"),
    ("battery drains too fast and overheats", "Negative"),
    ("battery backup is poor and barely lasts two hours", "Negative"),
    ("camera picture quality is blurry in low light", "Negative"),
    ("screen flickers and has dead pixels", "Negative"),
    ("cheap plastic build quality broke in a week", "Negative"),
    ("delivery was delayed by five days", "Negative"),
    ("damaged packaging and missing accessories", "Negative"),
    ("overpriced and not worth the money", "Negative"),
    ("sound quality is distorted and very low volume", "Negative"),
    ("ui layout is confusing and hard to navigate", "Negative"),
    ("search results are irrelevant and broken", "Negative"),
    ("login keeps failing and locked me out", "Negative"),
    ("quality is not good at all", "Negative"),
    ("delivery was not on time and poorly handled", "Negative"),
    ("does not work as advertised", "Negative"),
    ("worst experience and total waste of money", "Negative"),
    ("bluetooth keeps disconnecting constantly", "Negative"),
    ("microphone noise cancellation is terrible", "Negative"),
    ("not happy with the build quality", "Negative"),
    ("charging port stopped working after two days", "Negative"),
    ("charging speed is very slow and takes hours", "Negative"),
    ("slow charging and loses battery rapidly", "Negative"),
    ("subscription cancellation flow is broken", "Negative"),
    ("the phone heats up while gaming", "Negative"),
    ("device gets very hot and overheats during gaming", "Negative"),
    ("phone heating issue after ten minutes of use", "Negative"),
    ("gets unusually warm during charging", "Negative"),
    ("gaming lags with severe frame drops", "Negative"),
    ("camera quality is terrible in dim lighting", "Negative"),
    ("display screen has dull colors and low brightness", "Negative"),
    # Positive additions for display/thermal/gaming contrast balance
    ("the display is beautiful and crystal clear", "Positive"),
    ("camera quality is excellent and takes sharp photos", "Positive"),
    ("phone stays cool even while gaming", "Positive"),
    ("smooth gaming experience with zero lag", "Positive"),
    # Neutral
    ("please add dark mode to the settings panel", "Neutral"),
    ("would love customizable widgets on the dashboard", "Neutral"),
    ("display uses an amoled panel at 60hz", "Neutral"),
    ("device temperature is normal for casual browsing", "Neutral"),
    ("need better jira and slack integration support", "Neutral"),
    ("it works as expected for basic daily tasks", "Neutral"),
    ("delivery arrived on the scheduled date", "Neutral"),
    ("standard packaging with user manual inside", "Neutral"),
    ("price is average compared to similar options", "Neutral"),
    ("battery life is okay for moderate usage", "Neutral"),
    ("camera is decent in daylight", "Neutral"),
    ("interface uses a standard sidebar layout", "Neutral"),
    ("received the order yesterday afternoon", "Neutral"),
    ("setup steps took about ten minutes", "Neutral"),
    ("includes usb cable and power adapter in box", "Neutral"),
    ("color matches the listing description", "Neutral"),
    ("customer support asked for order number and logs", "Neutral"),
    ("customer support operates monday to friday", "Neutral"),
    ("export generates a csv file", "Neutral"),
    ("subscription renews monthly on the first", "Neutral"),
    ("size is slightly smaller than expected", "Neutral"),
    ("could use more filtering presets", "Neutral"),
    ("average sound quality nothing extraordinary", "Neutral"),
    ("regular shipping took four business days", "Neutral"),
    ("waiting for the next software update", "Neutral"),
    ("compatible with android and ios devices", "Neutral"),
    ("it is neither amazing nor terrible", "Neutral"),
    ("normal build quality for this price segment", "Neutral"),
    ("should add scheduled weekly email exports", "Neutral"),
    ("looking for multi user workspace permissions", "Neutral"),
    ("manual describes bluetooth pairing steps", "Neutral"),
    ("supports csv and json dataset formats", "Neutral"),
    ("charger cable length is one meter", "Neutral"),
    # Multi-domain Hospitality, Retail & Services anchors
    ("pasta tasted fresh and hot with rich flavor", "Positive"),
    ("waiter was attentive and seating was comfortable", "Positive"),
    ("hotel room was spotless and check in was smooth", "Positive"),
    ("fabric feels soft and stitching looks durable", "Positive"),
    ("technician arrived early and repaired the unit neatly", "Positive"),
    ("food arrived cold and portion was very small", "Negative"),
    ("rude waiter ignored our table for thirty minutes", "Negative"),
    ("hotel bathroom was dirty and wifi kept dropping", "Negative"),
    ("shirt shrank after first wash and color faded", "Negative"),
    ("technician missed appointment without calling ahead", "Negative"),
    ("menu offers vegetarian and vegan dishes", "Neutral"),
    ("hotel checkout time is eleven in the morning", "Neutral"),
]

_SEED_MODEL_CACHE: ABSAModelBundle | None = None


@dataclass(slots=True)
class ABSAModelBundle:
    sentiment_vectorizer: TfidfVectorizer
    char_vectorizer: TfidfVectorizer | None
    sentiment_classifier: LogisticRegression
    aspect_vectorizer: TfidfVectorizer | None
    aspect_nmf: NMF | None
    aspect_labels: list[str]
    aspect_keywords: list[list[str]]
    model_info: dict[str, Any]


def split_into_aspect_clauses(text: str) -> list[str]:
    """Segment feedback into aspect-focused clauses along punctuation and discourse pivots."""
    cleaned = " ".join((text or "").split()).strip()
    if not cleaned:
        return []

    raw_sentences = [s.strip() for s in _SENTENCE_SPLIT_RE.split(cleaned) if s.strip()]
    clauses: list[str] = []

    for sent in raw_sentences:
        # Split contrastive clauses (e.g. "Great camera but poor battery").
        contrast_parts = [p.strip(" ,") for p in _CONTRAST_SPLIT_RE.split(sent) if p.strip(" ,")]
        expanded: list[str] = []
        if len(contrast_parts) > 1 and all(len(p.split()) >= 2 for p in contrast_parts):
            expanded = contrast_parts
        else:
            expanded = [sent]

        for part in expanded:
            # Split multi-aspect comma lists (e.g. "Good sound, bad battery, fast delivery").
            comma_parts = [c.strip() for c in part.split(",") if c.strip()]
            if (
                len(comma_parts) > 1
                and sum(1 for c in comma_parts if len(c.split()) >= 2) >= 2
                and all(len(c.split()) >= 2 for c in comma_parts)
            ):
                sub_parts = comma_parts
            else:
                sub_parts = [part]

            for sub in sub_parts:
                # Split independent clauses joined by 'and' (e.g. "Battery is great and camera is sharp").
                and_parts = [
                    p.strip(" ,")
                    for p in re.split(r"\s+\band\b\s+", sub, flags=re.IGNORECASE)
                    if p.strip(" ,")
                ]
                if len(and_parts) > 1 and all(len(p.split()) >= 3 for p in and_parts):
                    clauses.extend(and_parts)
                else:
                    clauses.append(sub)

    return [c for c in clauses if len(_WORD_RE.findall(c)) >= 1]


def _negation_feature_text(text: str) -> str:
    """Create negation-aware token text so 'not good' becomes 'not good not_good'."""
    tokens = _WORD_RE.findall((text or "").lower())
    out: list[str] = []
    neg_window = 0
    for tok in tokens:
        clean_tok = tok.strip("'")
        if not clean_tok:
            continue
        out.append(clean_tok)
        if clean_tok in _NEGATION_WORDS:
            neg_window = 2
            continue
        if neg_window > 0:
            if clean_tok not in _EN_STOPWORDS:
                out.append(f"not_{clean_tok}")
            neg_window -= 1
    return " ".join(out)


def _aspect_filter_text(text: str) -> str:
    """Keep aspect-bearing nouns/themes while removing stopwords and pure sentiment adjectives."""
    tokens = _WORD_RE.findall((text or "").lower())
    kept = [
        t.strip("'")
        for t in tokens
        if len(t.strip("'")) >= 3 and t.strip("'") not in _OPINION_AND_FILLER_WORDS
    ]
    return " ".join(kept)


_VADER_NOUN_MASK_RE = re.compile(
    r"\b(?:customer\s+support|support\s+(?:team|ticket|tickets|agent|staff|desk|rep|representative|response))\b",
    re.IGNORECASE,
)
_DOMAIN_NEG_SIGNAL_RE = re.compile(
    r"\b(?:heats?\s+up|overheat\w*|gets?\s+hot|heating\s+issue|very\s+slow|too\s+slow|slow(?:er|est)?|lag\w*|drains?|drainage|disconnect\w*|blurry|flicker\w*|freez\w*|stutter\w*|dead\s+pixel\w*|declined|timed?\s+out|frame\s+drop\w*)\b",
    re.IGNORECASE,
)
_DOMAIN_NEG_EXEMPT_RE = re.compile(
    r"\b(?:no|zero|without|never|not)\s+(?:lag\w*|heat\w*|overheat\w*|stutter\w*|disconnect\w*|freez\w*|issue\w*|slow\w*)\b",
    re.IGNORECASE,
)
_DOMAIN_POS_SIGNAL_RE = re.compile(
    r"\b(?:snappy|responsive|vibrant|crystal\s+clear|stays?\s+cool|fast\s+charg\w*|quick\s+charg\w*|zero\s+lag|smooth\w*|super\s+fast)\b",
    re.IGNORECASE,
)


def _lexicon_feature_matrix(clauses: list[str]) -> csr_matrix:
    """Compute dense 6-dim lexicon & structural features aligned with TF-IDF scale."""
    rows = np.zeros((len(clauses), 6), dtype=np.float64)
    for idx, clause in enumerate(clauses):
        vader_input = _VADER_NOUN_MASK_RE.sub("helpdesk", clause)
        scores = _SIA.polarity_scores(vader_input)
        lower_tokens = {t.strip("'") for t in _WORD_RE.findall(clause.lower())}
        has_neg = 1.0 if (lower_tokens & _NEGATION_WORDS) else 0.0
        is_req = 1.0 if _REQUEST_RE.search(clause) else 0.0

        neg_score = scores["neg"]
        pos_score = scores["pos"]
        compound = scores["compound"]

        # Blend domain hardware/SaaS performance polarity absent from generic VADER.
        domain_neg_hits = len(_DOMAIN_NEG_SIGNAL_RE.findall(clause))
        exempt_hits = len(_DOMAIN_NEG_EXEMPT_RE.findall(clause))
        effective_neg = max(0, domain_neg_hits - exempt_hits)
        domain_pos_hits = len(_DOMAIN_POS_SIGNAL_RE.findall(clause)) + exempt_hits

        if effective_neg > 0:
            neg_score = max(neg_score, min(0.85, 0.35 * effective_neg))
            compound = min(compound, -min(0.75, 0.45 * effective_neg))
        if domain_pos_hits > 0 and effective_neg == 0:
            pos_score = max(pos_score, min(0.85, 0.35 * domain_pos_hits))
            compound = max(compound, min(0.75, 0.42 * domain_pos_hits))

        rows[idx, 0] = neg_score * 0.85
        rows[idx, 1] = scores["neu"] * 0.35
        rows[idx, 2] = pos_score * 0.85
        rows[idx, 3] = compound * 1.15
        rows[idx, 4] = has_neg * 0.75
        rows[idx, 5] = is_req * 0.90
    return csr_matrix(rows)


def _transform_sentiment_features(
    vectorizer: TfidfVectorizer,
    char_vectorizer: TfidfVectorizer | None,
    clauses: list[str],
) -> csr_matrix:
    neg_texts = [_negation_feature_text(c) for c in clauses]
    tfidf = vectorizer.transform(neg_texts)
    lex = _lexicon_feature_matrix(clauses)
    if char_vectorizer is not None:
        c_tfidf = char_vectorizer.transform(clauses)
        return hstack([tfidf, c_tfidf, lex], format="csr")
    return hstack([tfidf, lex], format="csr")


def _build_training_dataset(
    records: list[dict[str, Any]],
    ratings: list[float | None] | None = None,
    explicit_sentiments: list[str | None] | None = None,
    human_gold_clauses: list[tuple[str, str]] | None = None,
) -> tuple[list[str], list[str], dict[str, Any]]:
    """Combine balanced anchors with audited dataset clauses & track label provenance."""
    gold_text_set = {t.strip().lower() for t, _ in (human_gold_clauses or []) if t.strip()}
    texts: list[str] = [t for t, _ in _ANCHOR_TRAINING_CLAUSES]
    labels: list[str] = [lbl for _, lbl in _ANCHOR_TRAINING_CLAUSES]
    sources: list[str] = ["anchor"] * len(texts)

    buckets: dict[str, list[tuple[str, str]]] = {"Positive": [], "Negative": [], "Neutral": []}
    max_per_class = 1200
    rating_agreement_total = 0
    rating_agreement_hits = 0
    contrastive_recovered = 0
    discarded_conflict = 0

    for idx, rec in enumerate(records):
        if all(len(v) >= max_per_class for v in buckets.values()):
            break
        raw_text = str(rec.get("cleaned_text") or rec.get("raw_text") or rec.get("text") or "")
        if not raw_text:
            continue

        rating_norm = rec.get("rating_norm")
        rating = ratings[idx] if ratings and idx < len(ratings) else None
        exp_sent = (
            explicit_sentiments[idx].strip().capitalize()
            if explicit_sentiments and idx < len(explicit_sentiments) and explicit_sentiments[idx]
            else None
        )
        if exp_sent not in {"Positive", "Negative", "Neutral"}:
            exp_sent = None

        doc_target: str | None = exp_sent
        if doc_target is None and rating_norm is not None:
            if float(rating_norm) >= 0.35:
                doc_target = "Positive"
            elif float(rating_norm) <= -0.35:
                doc_target = "Negative"
            else:
                doc_target = "Neutral"
        elif doc_target is None and rating is not None and 1.0 <= rating <= 5.0:
            if rating >= 4.0:
                doc_target = "Positive"
            elif rating <= 2.0:
                doc_target = "Negative"
            else:
                doc_target = "Neutral"

        if doc_target in {"Positive", "Negative"}:
            doc_comp = _SIA.polarity_scores(raw_text)["compound"]
            rating_agreement_total += 1
            if (doc_target == "Positive" and doc_comp >= 0.05) or (doc_target == "Negative" and doc_comp <= -0.05):
                rating_agreement_hits += 1

        clauses = split_into_aspect_clauses(raw_text)
        has_contrastive_split = len(clauses) > 1 and bool(_CONTRAST_SPLIT_RE.search(raw_text))

        for clause in clauses:
            if len(clause.split()) < 2 or clause.strip().lower() in gold_text_set:
                continue
            comp = _SIA.polarity_scores(clause)["compound"]
            clause_words = {t.strip("'") for t in _WORD_RE.findall(clause.lower())}
            has_neg = bool(clause_words & _NEGATION_WORDS)
            label: str | None = None
            src = "weak_vader"

            if doc_target == "Positive" and comp >= 0.0 and not has_neg:
                label = "Positive"
                src = "weak_rating_aligned"
            elif doc_target == "Negative" and (comp <= -0.10 or (comp <= 0.0 and has_neg)):
                label = "Negative"
                src = "weak_rating_aligned"
            elif doc_target == "Neutral" and abs(comp) <= 0.10:
                label = "Neutral"
                src = "weak_rating_aligned"
            elif has_contrastive_split:
                # Recover contrasting clause opinions inside mixed-sentiment reviews safely.
                if comp >= 0.35 and not has_neg:
                    label = "Positive"
                    src = "contrastive_clause"
                    contrastive_recovered += 1
                elif comp <= -0.35 or (comp < 0.0 and has_neg):
                    label = "Negative"
                    src = "contrastive_clause"
                    contrastive_recovered += 1
                else:
                    discarded_conflict += 1
            elif doc_target is None:
                if comp >= 0.42:
                    label = "Positive"
                elif comp <= -0.42:
                    label = "Negative"
                elif abs(comp) <= 0.05 and _REQUEST_RE.search(clause):
                    label = "Neutral"
            else:
                discarded_conflict += 1

            if label and len(buckets[label]) < max_per_class:
                buckets[label].append((clause, src))

    for lbl in ("Positive", "Negative", "Neutral"):
        for clause_txt, src in buckets[lbl]:
            texts.append(clause_txt)
            labels.append(lbl)
            sources.append(src)

    src_counts = defaultdict(int)
    for s in sources:
        src_counts[s] += 1
    cls_counts = defaultdict(int)
    for l in labels:
        cls_counts[l] += 1

    audit = {
        "total_training_clauses": len(texts),
        "source_breakdown": dict(src_counts),
        "class_distribution": dict(cls_counts),
        "rating_vader_agreement_rate": (
            round(rating_agreement_hits / rating_agreement_total, 4)
            if rating_agreement_total > 0
            else None
        ),
        "contrastive_clauses_recovered": contrastive_recovered,
        "discarded_ambiguous_clauses": discarded_conflict,
    }
    return texts, labels, audit


def _clean_aspect_label(terms: list[str]) -> str:
    """Turn top NMF terms into a crisp non-redundant aspect title."""
    selected: list[str] = []
    for term in terms:
        words = term.strip().split()
        if not words:
            continue
        # Skip if already subsumed by a chosen term or vice-versa.
        if any(term in prev or prev in term for prev in selected):
            continue
        selected.append(term)
        if len(selected) >= 2:
            break
    if not selected:
        return "General Experience"
    if len(selected) == 1:
        return selected[0].title()
    return f"{selected[0].title()} & {selected[1].title()}"


def _fit_aspect_discovery(
    all_clauses: list[str],
) -> tuple[TfidfVectorizer | None, NMF | None, list[str], list[list[str]]]:
    """Fit domain-agnostic TF-IDF + NMF model using syntactic nouns & filler filtering."""
    filtered = [
        " ".join(extract_content_noun_terms(c)) or _aspect_filter_text(c)
        for c in all_clauses
    ]
    non_empty = [f for f in filtered if f]
    if len(non_empty) < 20:
        return None, None, [], []

    n_samples = len(non_empty)
    min_df = 3 if n_samples >= 200 else (2 if n_samples >= 30 else 1)
    vectorizer = TfidfVectorizer(
        ngram_range=(1, 2),
        max_features=800,
        min_df=min_df,
        sublinear_tf=True,
    )
    try:
        tfidf = vectorizer.fit_transform(non_empty)
    except ValueError:
        return None, None, [], []

    n_features = tfidf.shape[1]
    if n_features < 3:
        return None, None, [], []

    target_k = min(8, max(3, min(n_samples // 12, 8)))
    n_components = min(target_k, n_features)
    if n_components < 2:
        return None, None, [], []

    fit_matrix = tfidf[:5000] if tfidf.shape[0] > 5000 else tfidf
    nmf = NMF(
        n_components=n_components,
        random_state=42,
        init="nndsvda",
        max_iter=200,
    )
    nmf.fit(fit_matrix)
    feature_names = vectorizer.get_feature_names_out()

    labels: list[str] = []
    keywords: list[list[str]] = []
    used_labels: set[str] = set()

    for comp in nmf.components_:
        top_idx = comp.argsort()[-6:][::-1]
        terms = [str(feature_names[i]) for i in top_idx]
        keywords.append(terms[:5])
        label = _clean_aspect_label(terms)
        if label in used_labels:
            # Disambiguate with next distinct keyword if two components share top terms.
            alt = next(
                (t.title() for t in terms if t.title() not in label),
                f"Topic {len(labels) + 1}",
            )
            label = f"{label.split(' & ')[0]} & {alt}"
        used_labels.add(label)
        labels.append(label)

    return vectorizer, nmf, labels, keywords


_CANONICAL_ASPECT_RULES: list[tuple[str, re.Pattern[str]]] = [
    ("Heating", re.compile(r"\b(heat|heats|heating|overheat|overheating|overheats|thermal|warms?\s+up|gets?\s+hot)\b", re.IGNORECASE)),
    ("Charging", re.compile(r"\b(charg(?:e|er|ing|ed)|fast\s+charge|adapter|usb\s+cable)\b", re.IGNORECASE)),
    ("Battery", re.compile(r"\b(battery|backup|drain|drains|mah)\b", re.IGNORECASE)),
    ("Camera", re.compile(r"\b(camera|selfie|shutter|photo|photos|picture|low\s+light|lens)\b", re.IGNORECASE)),
    ("Display", re.compile(r"\b(display|screen|amoled|lcd|brightness|refresh\s+rate|dead\s+pixel|flicker)\b", re.IGNORECASE)),
    ("Gaming", re.compile(r"\b(gaming|games?|fps|frame\s+drop)\b", re.IGNORECASE)),
    ("Sound & Audio", re.compile(r"\b(sound|audio|speaker|speakers|bass|treble|mic|microphone|call\s+clarity|volume|headphone|earbuds)\b", re.IGNORECASE)),
    ("Checkout & Payment", re.compile(r"\b(checkout|payment|billing|invoice|refund|card|gateway|charged)\b", re.IGNORECASE)),
    ("Customer Support", re.compile(r"\b(support|helpdesk|ticket|agent|customer\s+care|service\s+center|warranty|representative)\b", re.IGNORECASE)),
    ("Delivery & Packaging", re.compile(r"\b(delivery|shipping|packaging|package|courier|arrived|box)\b", re.IGNORECASE)),
    ("Performance", re.compile(r"\b(performance|lag|laggy|slow|freezes|freeze|crash|crashing|stutter|snappy|responsive|hang)\b", re.IGNORECASE)),
    ("UI & Design", re.compile(r"\b(ui|ux|interface|design|layout|dark\s+mode|navigation|onboarding|ergonomic)\b", re.IGNORECASE)),
    ("Build Quality", re.compile(r"\b(build|material|plastic|sturdy|durable|durability|hinge|strap|metal)\b", re.IGNORECASE)),
    ("Pricing & Value", re.compile(r"\b(price|pricing|cost|overpriced|value|money|expensive|cheap|worth|budget|discount)\b", re.IGNORECASE)),
    ("Connectivity", re.compile(r"\b(bluetooth|wifi|wi-fi|network|signal|5g|pairing|disconnect|disconnecting)\b", re.IGNORECASE)),
]


def _canonical_aspect_for_clause(clause: str) -> str | None:
    """Match an explicit canonical aspect name when clear domain cues appear."""
    for label, pattern in _CANONICAL_ASPECT_RULES:
        if pattern.search(clause):
            return label
    return None


def _fallback_aspect_from_clause(clause: str, fallback_category: str | None = None) -> str:
    """Derive a clean domain-agnostic aspect label via canonical cues or syntactic noun phrases."""
    canonical = _canonical_aspect_for_clause(clause)
    if canonical is not None:
        return canonical
    noun_terms = extract_content_noun_terms(clause)
    if noun_terms:
        first = noun_terms[0].strip()
        if first:
            return first.title()
    filtered = _aspect_filter_text(clause)
    words = [w for w in filtered.split() if not w.isdigit()]
    if len(words) >= 2:
        return f"{words[0].title()} {words[1].title()}"
    if len(words) == 1:
        return words[0].title()
    if fallback_category and fallback_category != "General Feedback":
        return fallback_category
    return "Overall Experience"


def _assign_clause_aspects(
    clauses: list[str],
    bundle: ABSAModelBundle,
    fallback_categories: list[str] | None = None,
) -> list[str]:
    """Assign each clause to its highest-activating NMF aspect or clean fallback aspect."""
    if not clauses:
        return []

    if (
        bundle.aspect_vectorizer is None
        or bundle.aspect_nmf is None
        or not bundle.aspect_labels
    ):
        return [
            _fallback_aspect_from_clause(
                c,
                fallback_categories[i] if fallback_categories and i < len(fallback_categories) else None,
            )
            for i, c in enumerate(clauses)
        ]

    aspect_texts = [_aspect_filter_text(c) for c in clauses]
    tfidf = bundle.aspect_vectorizer.transform(aspect_texts)
    weights = bundle.aspect_nmf.transform(tfidf)

    assigned: list[str] = []
    for i, clause in enumerate(clauses):
        fallback_cat = (
            fallback_categories[i]
            if fallback_categories and i < len(fallback_categories)
            else None
        )
        if tfidf.getrow(i).nnz == 0:
            assigned.append(_fallback_aspect_from_clause(clause, fallback_cat))
            continue
        row_w = weights[i]
        best_idx = int(np.argmax(row_w))
        if float(row_w[best_idx]) <= 0.025:
            assigned.append(_fallback_aspect_from_clause(clause, fallback_cat))
        else:
            assigned.append(bundle.aspect_labels[best_idx])
    return assigned


def _resolve_absa_path(workspace_id: str) -> Path:
    if workspace_id == config.DEFAULT_WORKSPACE_ID:
        ABSA_ARTIFACT_PATH.parent.mkdir(parents=True, exist_ok=True)
        return ABSA_ARTIFACT_PATH
    path = config.get_workspace_absa_path(workspace_id)
    path.parent.mkdir(parents=True, exist_ok=True)
    return path


def train_absa_bundle(
    records: list[dict[str, Any]],
    ratings: list[float | None] | None = None,
    explicit_sentiments: list[str | None] | None = None,
    *,
    human_gold_clauses: list[tuple[str, str]] | None = None,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    persist: bool = True,
) -> ABSAModelBundle:
    """Train ML aspect discovery (noun-filtered NMF) and audited clause sentiment classifier."""
    train_texts, train_labels, label_audit = _build_training_dataset(
        records,
        ratings=ratings,
        explicit_sentiments=explicit_sentiments,
        human_gold_clauses=human_gold_clauses,
    )

    sent_vectorizer = TfidfVectorizer(
        ngram_range=(1, 2),
        sublinear_tf=True,
        min_df=1 if len(train_texts) < 150 else 2,
        max_features=6000,
    )
    char_vectorizer = TfidfVectorizer(
        analyzer="char_wb",
        ngram_range=(3, 5),
        sublinear_tf=True,
        min_df=2,
        max_features=4000,
    )
    neg_train = [_negation_feature_text(t) for t in train_texts]
    X_tfidf = sent_vectorizer.fit_transform(neg_train)
    X_char = char_vectorizer.fit_transform(train_texts)
    X_lex = _lexicon_feature_matrix(train_texts)
    X_all = hstack([X_tfidf, X_char, X_lex], format="csr")
    y_all = np.asarray(train_labels)

    val_accuracy: float | None = None
    val_macro_f1: float | None = None
    eval_source = "insufficient_samples"
    unique_labels, counts = np.unique(y_all, return_counts=True)
    if len(y_all) >= 30 and len(unique_labels) >= 2 and counts.min() >= 4:
        X_tr, X_val, y_tr, y_val = train_test_split(
            X_all,
            y_all,
            test_size=0.2,
            random_state=42,
            stratify=y_all,
        )
        eval_clf = LogisticRegression(
            max_iter=600,
            C=2.5,
            class_weight="balanced",
            random_state=42,
        )
        eval_clf.fit(X_tr, y_tr)
        val_pred = eval_clf.predict(X_val)
        val_accuracy = round(float(accuracy_score(y_val, val_pred)), 4)
        val_macro_f1 = round(float(f1_score(y_val, val_pred, average="macro", zero_division=0)), 4)
        eval_source = "weak_and_anchor_holdout"

    clf = LogisticRegression(
        max_iter=600,
        C=2.5,
        class_weight="balanced",
        random_state=42,
    )
    clf.fit(X_all, y_all)

    # Leakage-free evaluation on independent human-verified clauses when supplied.
    gold_metrics: dict[str, Any] | None = None
    if human_gold_clauses and len(human_gold_clauses) >= 4:
        g_texts = [t for t, _ in human_gold_clauses]
        g_labels = np.asarray([l for _, l in human_gold_clauses])
        X_g = _transform_sentiment_features(sent_vectorizer, char_vectorizer, g_texts)
        g_pred = clf.predict(X_g)
        gold_metrics = {
            "eval_source": "human_gold",
            "eval_count": len(g_texts),
            "accuracy": round(float(accuracy_score(g_labels, g_pred)), 4),
            "macro_f1": round(float(f1_score(g_labels, g_pred, average="macro", zero_division=0)), 4),
        }

    all_clauses: list[str] = []
    for rec in records:
        txt = str(rec.get("cleaned_text") or rec.get("raw_text") or rec.get("text") or "")
        all_clauses.extend(split_into_aspect_clauses(txt))

    aspect_vec, aspect_nmf, aspect_labels, aspect_keywords = _fit_aspect_discovery(
        all_clauses
    )

    model_info = {
        "absa_version": 3,
        "workspace_id": workspace_id,
        "model_type": "TF-IDF (Word+Char) + Lexicon LogisticRegression",
        "aspect_extractor": (
            "Syntactic Noun-Filtered TF-IDF + NMF Latent Aspect Discovery"
            if aspect_nmf is not None
            else "Syntactic Noun-Phrase + Canonical Aspect Extraction"
        ),
        "training_samples": int(len(train_texts)),
        "vocab_size": int(len(sent_vectorizer.vocabulary_) + len(char_vectorizer.vocabulary_)),
        "num_aspects": int(len(aspect_labels)),
        "validation_accuracy": gold_metrics["accuracy"] if gold_metrics else val_accuracy,
        "validation_macro_f1": gold_metrics["macro_f1"] if gold_metrics else val_macro_f1,
        "eval_source": gold_metrics["eval_source"] if gold_metrics else eval_source,
        "gold_eval_metrics": gold_metrics,
        "label_quality_audit": label_audit,
    }

    bundle = ABSAModelBundle(
        sentiment_vectorizer=sent_vectorizer,
        char_vectorizer=char_vectorizer,
        sentiment_classifier=clf,
        aspect_vectorizer=aspect_vec,
        aspect_nmf=aspect_nmf,
        aspect_labels=aspect_labels,
        aspect_keywords=aspect_keywords,
        model_info=model_info,
    )

    if persist:
        out_path = _resolve_absa_path(workspace_id)
        with open(out_path, "wb") as f:
            pickle.dump(bundle, f)

    return bundle


def load_or_seed_absa_bundle(workspace_id: str = config.DEFAULT_WORKSPACE_ID) -> ABSAModelBundle:
    """Load persisted workspace ABSA bundle or return cached anchor-trained ML bundle."""
    global _SEED_MODEL_CACHE
    path = _resolve_absa_path(workspace_id)
    if path.exists():
        try:
            with open(path, "rb") as f:
                loaded = pickle.load(f)
            if isinstance(loaded, ABSAModelBundle) and loaded.model_info.get("absa_version", 1) >= 2:
                return loaded
        except Exception:
            pass

    if _SEED_MODEL_CACHE is None:
        _SEED_MODEL_CACHE = train_absa_bundle([], workspace_id=config.GLOBAL_WORKSPACE_SCOPE, persist=False)
    return _SEED_MODEL_CACHE


def predict_records_absa(
    records: list[dict[str, Any]],
    bundle: ABSAModelBundle,
) -> list[list[dict[str, Any]]]:
    """Predict per-aspect ML sentiments for a batch of feedback records."""
    if not records:
        return []

    flat_clauses: list[str] = []
    flat_rec_indices: list[int] = []
    flat_fallback_cats: list[str] = []

    for rec_idx, rec in enumerate(records):
        txt = str(rec.get("cleaned_text") or rec.get("raw_text") or rec.get("text") or "")
        cat = str(rec.get("category") or "General Feedback")
        clauses = split_into_aspect_clauses(txt)
        if not clauses and txt.strip():
            clauses = [txt.strip()]
        for c in clauses:
            flat_clauses.append(c)
            flat_rec_indices.append(rec_idx)
            flat_fallback_cats.append(cat)

    if not flat_clauses:
        return [[] for _ in records]

    aspects = _assign_clause_aspects(
        flat_clauses,
        bundle,
        fallback_categories=flat_fallback_cats,
    )
    X_clauses = _transform_sentiment_features(
        bundle.sentiment_vectorizer,
        bundle.char_vectorizer,
        flat_clauses,
    )
    probs = bundle.sentiment_classifier.predict_proba(X_clauses)
    classes = list(bundle.sentiment_classifier.classes_)
    idx_pos = classes.index("Positive") if "Positive" in classes else -1
    idx_neg = classes.index("Negative") if "Negative" in classes else -1

    # Aggregate multiple clauses targeting the same aspect inside a single feedback item.
    per_record_map: list[dict[str, dict[str, Any]]] = [defaultdict(dict) for _ in records]

    for c_idx, rec_idx in enumerate(flat_rec_indices):
        aspect_name = aspects[c_idx]
        row_probs = probs[c_idx]
        best_class_idx = int(np.argmax(row_probs))
        pred_label = str(classes[best_class_idx])
        confidence = float(row_probs[best_class_idx])
        p_pos = float(row_probs[idx_pos]) if idx_pos >= 0 else 0.0
        p_neg = float(row_probs[idx_neg]) if idx_neg >= 0 else 0.0
        polarity_score = p_pos - p_neg
        clause_text = flat_clauses[c_idx]

        existing = per_record_map[rec_idx].get(aspect_name)
        if existing is None:
            per_record_map[rec_idx][aspect_name] = {
                "aspect": aspect_name,
                "sentiment": pred_label,
                "confidence": round(confidence, 3),
                "score": round(polarity_score, 4),
                "evidence": clause_text[:180],
                "_scores": [polarity_score],
                "_confs": [confidence],
                "_probs": [row_probs],
            }
        else:
            existing["_scores"].append(polarity_score)
            existing["_confs"].append(confidence)
            existing["_probs"].append(row_probs)
            avg_probs = np.mean(existing["_probs"], axis=0)
            b_idx = int(np.argmax(avg_probs))
            existing["sentiment"] = str(classes[b_idx])
            existing["confidence"] = round(float(avg_probs[b_idx]), 3)
            existing["score"] = round(float(np.mean(existing["_scores"])), 4)
            if len(clause_text) > len(existing["evidence"]):
                existing["evidence"] = clause_text[:180]

    results: list[list[dict[str, Any]]] = []
    for rec_aspects in per_record_map:
        cleaned_list = [
            {
                "aspect": item["aspect"],
                "sentiment": item["sentiment"],
                "confidence": item["confidence"],
                "score": item["score"],
                "evidence": item["evidence"],
            }
            for item in rec_aspects.values()
        ]
        cleaned_list.sort(key=lambda x: abs(float(x["score"])), reverse=True)
        results.append(cleaned_list[:6])

    return results


def fit_and_predict_absa(
    records: list[dict[str, Any]],
    ratings: list[float | None] | None = None,
    explicit_sentiments: list[str | None] | None = None,
    *,
    human_gold_clauses: list[tuple[str, str]] | None = None,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    persist: bool = True,
) -> tuple[list[list[dict[str, Any]]], ABSAModelBundle]:
    """Train ABSA ML models on the corpus and predict per-record aspect sentiments."""
    bundle = train_absa_bundle(
        records,
        ratings=ratings,
        explicit_sentiments=explicit_sentiments,
        human_gold_clauses=human_gold_clauses,
        workspace_id=workspace_id,
        persist=persist,
    )
    predictions = predict_records_absa(records, bundle)
    return predictions, bundle


def analyze_text_aspects(
    text: str,
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> dict[str, Any]:
    """Analyze a single piece of feedback text using the trained ML ABSA model."""
    bundle = load_or_seed_absa_bundle(workspace_id=workspace_id)
    clean = " ".join((text or "").split()).strip()
    if not clean:
        return {
            "text": text,
            "aspects": [],
            "model_info": bundle.model_info,
        }
    # For standalone single-review inspection, use syntactic noun/canonical aspect labeling
    # while still scoring sentiment with the trained ML classifier.
    seed_aspect_bundle = ABSAModelBundle(
        sentiment_vectorizer=bundle.sentiment_vectorizer,
        char_vectorizer=bundle.char_vectorizer,
        sentiment_classifier=bundle.sentiment_classifier,
        aspect_vectorizer=None,
        aspect_nmf=None,
        aspect_labels=[],
        aspect_keywords=[],
        model_info=bundle.model_info,
    )
    preds = predict_records_absa([{"cleaned_text": clean}], seed_aspect_bundle)
    return {
        "text": clean,
        "aspects": preds[0] if preds else [],
        "model_info": bundle.model_info,
    }


def summarize_absa_records(
    records: list[dict[str, Any]],
    model_info: dict[str, Any] | None = None,
    bundle: ABSAModelBundle | None = None,
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> dict[str, Any]:
    """Aggregate per-aspect sentiment distributions, scores, and evidence quotes."""
    active_bundle = bundle or load_or_seed_absa_bundle(workspace_id=workspace_id)
    if not records:
        return {
            "has_data": False,
            "total_records": 0,
            "records_with_aspects": 0,
            "total_aspect_mentions": 0,
            "model_info": model_info or active_bundle.model_info,
            "aspects": [],
        }

    keyword_lookup = {
        lbl: kws
        for lbl, kws in zip(active_bundle.aspect_labels, active_bundle.aspect_keywords)
    }

    agg: dict[str, dict[str, Any]] = {}
    records_with_aspects = 0
    total_mentions = 0

    for rec in records:
        rec_aspects = rec.get("aspect_sentiments") or []
        if rec_aspects:
            records_with_aspects += 1
        for item in rec_aspects:
            aspect = str(item.get("aspect") or "Overall Experience")
            sent = str(item.get("sentiment") or "Neutral")
            score = float(item.get("score") or 0.0)
            conf = float(item.get("confidence") or 0.5)
            evidence = str(item.get("evidence") or rec.get("text") or "")

            total_mentions += 1
            bucket = agg.get(aspect)
            if bucket is None:
                bucket = {
                    "aspect": aspect,
                    "total_mentions": 0,
                    "positive": 0,
                    "negative": 0,
                    "neutral": 0,
                    "score_sum": 0.0,
                    "conf_sum": 0.0,
                    "sample_positive": [],
                    "sample_negative": [],
                }
                agg[aspect] = bucket

            bucket["total_mentions"] += 1
            if sent == "Positive":
                bucket["positive"] += 1
                if evidence and len(bucket["sample_positive"]) < 2 and evidence not in bucket["sample_positive"]:
                    bucket["sample_positive"].append(evidence)
            elif sent == "Negative":
                bucket["negative"] += 1
                if evidence and len(bucket["sample_negative"]) < 2 and evidence not in bucket["sample_negative"]:
                    bucket["sample_negative"].append(evidence)
            else:
                bucket["neutral"] += 1

            bucket["score_sum"] += score
            bucket["conf_sum"] += conf

    aspects_out: list[dict[str, Any]] = []
    for aspect, b in sorted(
        agg.items(),
        key=lambda kv: kv[1]["total_mentions"],
        reverse=True,
    )[:12]:
        cnt = b["total_mentions"] or 1
        pos_pct = round((b["positive"] / cnt) * 100, 1)
        neg_pct = round((b["negative"] / cnt) * 100, 1)
        neu_pct = round((b["neutral"] / cnt) * 100, 1)
        aspects_out.append(
            {
                "aspect": aspect,
                "total_mentions": b["total_mentions"],
                "positive": b["positive"],
                "negative": b["negative"],
                "neutral": b["neutral"],
                "positive_percent": pos_pct,
                "negative_percent": neg_pct,
                "neutral_percent": neu_pct,
                "avg_score": round(b["score_sum"] / cnt, 3),
                "avg_confidence": round(b["conf_sum"] / cnt, 3),
                "net_sentiment": round(pos_pct - neg_pct, 1),
                "keywords": keyword_lookup.get(aspect, []),
                "sample_positive": b["sample_positive"],
                "sample_negative": b["sample_negative"],
            }
        )

    return {
        "has_data": len(records) > 0,
        "total_records": len(records),
        "records_with_aspects": records_with_aspects,
        "total_aspect_mentions": total_mentions,
        "model_info": model_info or active_bundle.model_info,
        "aspects": aspects_out,
    }
