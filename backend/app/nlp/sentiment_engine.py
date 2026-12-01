"""Sentiment and opinion scoring using NLTK VADER calibrated with optional star ratings."""

from __future__ import annotations

from dataclasses import dataclass
from nltk.sentiment.vader import SentimentIntensityAnalyzer

from .. import config  # noqa: F401  Ensure local NLTK path is registered.

_SIA = SentimentIntensityAnalyzer()


@dataclass(slots=True)
class SentimentPrediction:
    sentiment: str  # 'Positive' | 'Negative' | 'Neutral'
    confidence: float  # 0.50 .. 0.99
    compound: float  # -1.0 .. +1.0


def analyze_sentiment(
    cleaned_text: str,
    rating: float | None = None,
    explicit_label: str | None = None,
) -> SentimentPrediction:
    """Determine customer opinion polarity and confidence from text and optional rating."""
    scores = _SIA.polarity_scores(cleaned_text)
    compound = float(scores["compound"])

    # If the dataset contains an explicit 1-5 rating column, blend it gently when text is ambiguous.
    if rating is not None and 1.0 <= rating <= 5.0:
        rating_signal = (rating - 3.0) / 2.0  # maps 1..5 -> -1.0..+1.0
        compound = 0.72 * compound + 0.28 * rating_signal

    if explicit_label and explicit_label.strip().lower() in {
        "positive",
        "negative",
        "neutral",
    }:
        label = explicit_label.strip().capitalize()
    elif compound >= 0.08:
        label = "Positive"
    elif compound <= -0.08:
        label = "Negative"
    else:
        label = "Neutral"

    if label == "Neutral":
        confidence = max(0.52, min(0.92, 0.85 - abs(compound)))
    else:
        confidence = max(0.58, min(0.99, 0.55 + abs(compound) * 0.44))

    return SentimentPrediction(
        sentiment=label,
        confidence=round(confidence, 3),
        compound=round(compound, 4),
    )
