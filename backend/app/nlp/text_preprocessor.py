"""Fast text preprocessing, cleaning, tokenization, and cached lemmatization."""

from __future__ import annotations

import html
import re
from dataclasses import dataclass
from functools import lru_cache

import spacy
from nltk.corpus import stopwords
from nltk.stem import WordNetLemmatizer

from .. import config  # noqa: F401  Ensure local NLTK path is registered.

_URL_RE = re.compile(r"https?://\S+|www\.\S+", re.IGNORECASE)
_EMAIL_RE = re.compile(r"\b[\w\.-]+@[\w\.-]+\.\w+\b")
_HTML_TAG_RE = re.compile(r"<[^>]+>")
_NON_WORD_RE = re.compile(r"[^a-zA-Z0-9\s\-']")
_WHITESPACE_RE = re.compile(r"\s+")

_NEGATIONS = {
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
}

_NLP = spacy.blank("en")
_LEMMATIZER = WordNetLemmatizer()
_STOPWORDS = set(stopwords.words("english")) - _NEGATIONS

# Warm up WordNet once at module import so background threads don't race on lazy WordNet loading!
_LEMMATIZER.lemmatize("testing")


@lru_cache(maxsize=65536)
def _cached_lemmatize(word: str) -> str:
    return _LEMMATIZER.lemmatize(word)


@dataclass(slots=True)
class PreprocessedText:
    raw_text: str
    cleaned_text: str
    ml_tokens: list[str]
    ml_ready_text: str


def clean_raw_text(text: str) -> str:
    raw = text.strip()
    cleaned = html.unescape(raw)
    cleaned = _HTML_TAG_RE.sub(" ", cleaned)
    cleaned = _URL_RE.sub(" ", cleaned)
    cleaned = _EMAIL_RE.sub(" ", cleaned)
    return _WHITESPACE_RE.sub(" ", cleaned).strip()


def preprocess_feedback(text: str) -> PreprocessedText:
    """Clean raw customer text and normalize tokens for ML and LLM workflows."""
    raw = text.strip()
    cleaned = clean_raw_text(raw)
    normalized = _NON_WORD_RE.sub(" ", cleaned.lower())
    doc = _NLP(normalized)

    ml_tokens = _extract_tokens(doc)
    return PreprocessedText(
        raw_text=raw,
        cleaned_text=cleaned,
        ml_tokens=ml_tokens,
        ml_ready_text=" ".join(ml_tokens),
    )


def preprocess_batch(
    texts: list[str],
    *,
    on_progress=None,
) -> list[PreprocessedText]:
    """Batch-tokenize with spaCy pipe and cached WordNet lemmatization for high throughput."""
    total = len(texts)
    cleaned_list = [clean_raw_text(t) for t in texts]
    normalized_list = [_NON_WORD_RE.sub(" ", c.lower()) for c in cleaned_list]

    results: list[PreprocessedText] = []
    # spaCy pipe batches tokenization efficiently across large CSV/JSON corpora.
    for idx, (raw, cleaned, doc) in enumerate(
        zip(
            texts,
            cleaned_list,
            _NLP.pipe(normalized_list, batch_size=512),
        )
    ):
        ml_tokens = _extract_tokens(doc)
        results.append(
            PreprocessedText(
                raw_text=raw.strip(),
                cleaned_text=cleaned,
                ml_tokens=ml_tokens,
                ml_ready_text=" ".join(ml_tokens),
            )
        )
        if on_progress and (idx + 1 == total or (idx + 1) % 200 == 0):
            on_progress(idx + 1, total)

    return results


def _extract_tokens(doc) -> list[str]:
    ml_tokens: list[str] = []
    for token in doc:
        word = token.text.strip("'- ")
        if not word or len(word) < 2 or word in _STOPWORDS:
            continue
        lemma = _cached_lemmatize(word)
        if len(lemma) >= 2:
            ml_tokens.append(lemma)
    return ml_tokens
