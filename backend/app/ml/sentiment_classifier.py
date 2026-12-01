"""Cross-domain and workspace-adaptive sentiment classification & multi-model benchmarking."""

from __future__ import annotations

import pickle
import re
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from nltk.sentiment.vader import SentimentIntensityAnalyzer
from scipy.sparse import hstack
from sklearn.calibration import CalibratedClassifierCV
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    confusion_matrix,
    f1_score,
    precision_score,
    recall_score,
)
from sklearn.model_selection import StratifiedKFold, cross_val_predict
from sklearn.naive_bayes import ComplementNB
from sklearn.svm import LinearSVC

from .. import config

_SIA = SentimentIntensityAnalyzer()
_WORD_RE = re.compile(r"[a-zA-Z0-9']+")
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
    "hardly",
    "barely",
}

# Reusable cross-domain seed corpus across electronics, retail, dining, SaaS, and services.
_MULTI_DOMAIN_SEEDS: list[tuple[str, str]] = [
    # Positive
    ("outstanding product quality and great value for money", "Positive"),
    ("super fast delivery and packaging was neat and secure", "Positive"),
    ("food was hot delicious and waiter was very attentive", "Positive"),
    ("clean cozy ambiance and prompt friendly table service", "Positive"),
    ("smooth checkout workflow and intuitive user interface", "Positive"),
    ("customer support resolved my billing issue within minutes", "Positive"),
    ("battery backup easily lasts two full days on heavy use", "Positive"),
    ("camera takes sharp vibrant photos even at night", "Positive"),
    ("comfortable fit soft fabric and accurate sizing", "Positive"),
    ("hotel room was spotless and check in was effortless", "Positive"),
    ("not bad at all actually works better than expected", "Positive"),
    ("zero crashes and super responsive dashboard after update", "Positive"),
    ("technician arrived on time and fixed everything cleanly", "Positive"),
    ("worth every rupee completely satisfied with purchase", "Positive"),
    ("great bass clarity and stable bluetooth connection", "Positive"),
    ("love the quick turnaround and helpful team", "Positive"),
    # Negative
    ("terrible quality broke within two days of normal use", "Negative"),
    ("payment failed twice and checkout timed out with 504 error", "Negative"),
    ("food arrived cold tasteless and order was missing items", "Negative"),
    ("rude staff made us wait forty minutes for a table", "Negative"),
    ("app freezes constantly and crashes during file export", "Negative"),
    ("battery drains rapidly and device gets super hot", "Negative"),
    ("delivery delayed by a full week with damaged box", "Negative"),
    ("customer support ignored all emails and never refunded", "Negative"),
    ("overpriced and not worth the money at all", "Negative"),
    ("quality is not good and stopped working after one week", "Negative"),
    ("hotel room smelled bad and ac was broken all night", "Negative"),
    ("bluetooth keeps disconnecting during every phone call", "Negative"),
    ("confusing navigation impossible to find basic settings", "Negative"),
    ("worst customer experience total waste of time and money", "Negative"),
    ("charging speed is painfully slow and adapter stopped working", "Negative"),
    ("disappointing texture nothing like described in listing", "Negative"),
    # Neutral
    ("works fine for everyday tasks nothing extraordinary", "Neutral"),
    ("average food and standard portion size for the price", "Neutral"),
    ("delivered on the scheduled afternoon in standard box", "Neutral"),
    ("would appreciate dark mode support in future release", "Neutral"),
    ("please add pdf export and slack webhook notifications", "Neutral"),
    ("battery lasts about six hours which is okay for basic use", "Neutral"),
    ("room is basic but matches listed photos accurately", "Neutral"),
    ("monthly subscription renewed on the first as scheduled", "Neutral"),
    ("neither amazing nor terrible meets minimal expectations", "Neutral"),
    ("asked support about warranty terms and received policy link", "Neutral"),
    ("screen brightness is decent indoors and acceptable outside", "Neutral"),
    ("color matches website picture slightly tighter fit than usual", "Neutral"),
]

SENTIMENT_LABELS = ["Negative", "Neutral", "Positive"]


@dataclass(slots=True)
class SentimentModelBundle:
    word_vectorizer: TfidfVectorizer
    char_vectorizer: TfidfVectorizer
    classifier: Any
    algorithm: str
    classes: list[str]
    benchmark_comparison: list[dict[str, Any]]
    metadata: dict[str, Any]


def negation_normalize_text(text: str) -> str:
    """Annotate short negation scope tokens so 'not good' retains polarity signal."""
    tokens = _WORD_RE.findall((text or "").lower())
    out: list[str] = []
    neg_window = 0
    for tok in tokens:
        t = tok.strip("'")
        if not t:
            continue
        out.append(t)
        if t in _NEGATIONS:
            neg_window = 2
            continue
        if neg_window > 0:
            out.append(f"not_{t}")
            neg_window -= 1
    return " ".join(out)


def _compute_metrics_dict(
    y_true: np.ndarray,
    y_pred: np.ndarray,
    labels: list[str],
) -> dict[str, Any]:
    report = classification_report(
        y_true,
        y_pred,
        labels=labels,
        output_dict=True,
        zero_division=0,
    )
    cm = confusion_matrix(y_true, y_pred, labels=labels).tolist()
    return {
        "accuracy": round(float(accuracy_score(y_true, y_pred)), 4),
        "macro_f1": round(float(f1_score(y_true, y_pred, average="macro", zero_division=0)), 4),
        "weighted_f1": round(float(f1_score(y_true, y_pred, average="weighted", zero_division=0)), 4),
        "macro_precision": round(float(precision_score(y_true, y_pred, average="macro", zero_division=0)), 4),
        "macro_recall": round(float(recall_score(y_true, y_pred, average="macro", zero_division=0)), 4),
        "confusion_matrix": {"labels": labels, "matrix": cm},
        "per_class": {
            lbl: {
                "precision": round(float(report.get(lbl, {}).get("precision", 0.0)), 4),
                "recall": round(float(report.get(lbl, {}).get("recall", 0.0)), 4),
                "f1": round(float(report.get(lbl, {}).get("f1-score", 0.0)), 4),
                "support": int(report.get(lbl, {}).get("support", 0)),
            }
            for lbl in labels
        },
    }


def _make_candidates() -> list[tuple[str, Any]]:
    return [
        (
            "LogisticRegression",
            LogisticRegression(C=2.0, max_iter=600, class_weight="balanced", random_state=42),
        ),
        (
            "LinearSVM_Calibrated",
            CalibratedClassifierCV(
                LinearSVC(C=1.0, class_weight="balanced", random_state=42),
                cv=3,
                method="sigmoid",
            ),
        ),
        (
            "NaiveBayes_Complement",
            ComplementNB(alpha=0.5),
        ),
    ]


def train_and_benchmark_sentiment(
    texts: list[str],
    labels: list[str],
    *,
    gold_texts: list[str] | None = None,
    gold_labels: list[str] | None = None,
    training_source: str = "hybrid_bootstrap",
    include_seeds: bool = True,
    save_path: Path | None = None,
) -> SentimentModelBundle:
    """Train & benchmark LogReg, calibrated LinearSVC, and ComplementNB on text-only features."""
    all_texts = list(texts)
    all_labels = list(labels)

    if include_seeds:
        for seed_text, seed_lbl in _MULTI_DOMAIN_SEEDS:
            all_texts.append(seed_text)
            all_labels.append(seed_lbl)

    if not all_texts:
        all_texts = [t for t, _ in _MULTI_DOMAIN_SEEDS]
        all_labels = [l for _, l in _MULTI_DOMAIN_SEEDS]
        training_source = "global_seed_base"

    neg_texts = [negation_normalize_text(t) for t in all_texts]
    word_vec = TfidfVectorizer(
        ngram_range=(1, 2),
        max_features=8000,
        min_df=2 if len(neg_texts) >= 120 else 1,
        sublinear_tf=True,
    )
    char_vec = TfidfVectorizer(
        analyzer="char_wb",
        ngram_range=(3, 5),
        max_features=5000,
        min_df=2 if len(neg_texts) >= 120 else 1,
        sublinear_tf=True,
    )
    X_w = word_vec.fit_transform(neg_texts)
    X_c = char_vec.fit_transform(all_texts)
    X_all = hstack([X_w, X_c], format="csr")
    y_all = np.asarray(all_labels)

    present_labels = sorted(set(y_all.tolist()))
    min_class_count = int(min(np.unique(y_all, return_counts=True)[1])) if len(y_all) else 0

    X_gold = None
    y_gold = None
    has_gold = bool(gold_texts and gold_labels and len(gold_texts) == len(gold_labels) and len(gold_texts) >= 6)
    if has_gold and gold_texts and gold_labels:
        gold_neg = [negation_normalize_text(t) for t in gold_texts]
        X_gold = hstack([word_vec.transform(gold_neg), char_vec.transform(gold_texts)], format="csr")
        y_gold = np.asarray(gold_labels)

    benchmarks: list[dict[str, Any]] = []
    fitted_models: dict[str, Any] = {}
    best_name = "LogisticRegression"
    best_score = -1.0

    cv_splits = min(5, min_class_count) if min_class_count >= 2 else 0
    for algo_name, estimator in _make_candidates():
        t0 = time.perf_counter()
        # Cross-validated evaluation without peeking at rating or gold eval rows.
        cv_metrics: dict[str, Any] | None = None
        if cv_splits >= 2 and len(y_all) >= 15:
            try:
                skf = StratifiedKFold(n_splits=cv_splits, shuffle=True, random_state=42)
                # Ensure CalibratedClassifierCV inner CV never exceeds fold class counts.
                cv_est = (
                    CalibratedClassifierCV(
                        LinearSVC(C=1.0, class_weight="balanced", random_state=42),
                        cv=min(3, max(2, min_class_count - 1)),
                        method="sigmoid",
                    )
                    if algo_name == "LinearSVM_Calibrated"
                    else estimator
                )
                cv_preds = cross_val_predict(cv_est, X_all, y_all, cv=skf)
                cv_metrics = _compute_metrics_dict(y_all, cv_preds, present_labels)
            except Exception:
                cv_metrics = None

        # Fit final model for this candidate on full training split.
        final_est = (
            CalibratedClassifierCV(
                LinearSVC(C=1.0, class_weight="balanced", random_state=42),
                cv=min(3, max(2, min_class_count)),
                method="sigmoid",
            )
            if algo_name == "LinearSVM_Calibrated" and min_class_count >= 2
            else LogisticRegression(C=2.0, max_iter=600, class_weight="balanced", random_state=42)
            if algo_name == "LogisticRegression"
            else ComplementNB(alpha=0.5)
        )
        final_est.fit(X_all, y_all)
        fit_ms = round((time.perf_counter() - t0) * 1000, 1)

        t_pred0 = time.perf_counter()
        _ = final_est.predict_proba(X_all[: min(200, X_all.shape[0])])
        pred_sample_n = max(1, min(200, X_all.shape[0]))
        pred_ms_per_1k = round(((time.perf_counter() - t_pred0) / pred_sample_n) * 1000 * 1000, 2)

        gold_metrics: dict[str, Any] | None = None
        if has_gold and X_gold is not None and y_gold is not None:
            g_pred = final_est.predict(X_gold)
            g_labels = sorted(set(y_gold.tolist()) | set(present_labels))
            gold_metrics = _compute_metrics_dict(y_gold, g_pred, g_labels)

        primary_metrics = gold_metrics or cv_metrics or _compute_metrics_dict(
            y_all, final_est.predict(X_all), present_labels
        )
        sel_score = float(primary_metrics["macro_f1"])

        benchmarks.append(
            {
                "algorithm": algo_name,
                "eval_source": (
                    "human_gold"
                    if gold_metrics is not None
                    else (f"stratified_{cv_splits}fold_cv" if cv_metrics is not None else "training_fit_small")
                ),
                "train_count": int(len(y_all)),
                "eval_count": int(len(y_gold)) if gold_metrics is not None and y_gold is not None else int(len(y_all)),
                "accuracy": primary_metrics["accuracy"],
                "macro_f1": primary_metrics["macro_f1"],
                "weighted_f1": primary_metrics["weighted_f1"],
                "macro_precision": primary_metrics["macro_precision"],
                "macro_recall": primary_metrics["macro_recall"],
                "confusion_matrix": primary_metrics["confusion_matrix"],
                "per_class": primary_metrics["per_class"],
                "cv_metrics": cv_metrics,
                "gold_metrics": gold_metrics,
                "fit_ms": fit_ms,
                "predict_ms_per_1k": pred_ms_per_1k,
            }
        )
        fitted_models[algo_name] = final_est
        if sel_score > best_score:
            best_score = sel_score
            best_name = algo_name

    winner = fitted_models[best_name]
    winner_bench = next(b for b in benchmarks if b["algorithm"] == best_name)
    bundle = SentimentModelBundle(
        word_vectorizer=word_vec,
        char_vectorizer=char_vec,
        classifier=winner,
        algorithm=best_name,
        classes=[str(c) for c in winner.classes_],
        benchmark_comparison=benchmarks,
        metadata={
            "training_source": training_source,
            "eval_source": winner_bench["eval_source"],
            "train_count": int(len(y_all)),
            "eval_count": winner_bench["eval_count"],
            "vocab_size": int(len(word_vec.vocabulary_) + len(char_vec.vocabulary_)),
            "winning_algorithm": best_name,
            "metrics": {
                "accuracy": winner_bench["accuracy"],
                "macro_f1": winner_bench["macro_f1"],
                "weighted_f1": winner_bench["weighted_f1"],
                "macro_precision": winner_bench["macro_precision"],
                "macro_recall": winner_bench["macro_recall"],
                "confusion_matrix": winner_bench["confusion_matrix"],
                "per_class": winner_bench["per_class"],
            },
        },
    )

    if save_path is not None:
        save_path.parent.mkdir(parents=True, exist_ok=True)
        with open(save_path, "wb") as f:
            pickle.dump(bundle, f)

    return bundle


def get_global_base_sentiment_bundle() -> SentimentModelBundle:
    """Load or build the reusable cross-domain Sentiment classifier inside backend/data/global_models."""
    global_path = config.get_global_models_dir() / "global_sentiment_base.pkl"
    if global_path.exists():
        try:
            with open(global_path, "rb") as f:
                loaded = pickle.load(f)
            if isinstance(loaded, SentimentModelBundle):
                return loaded
        except Exception:
            pass
    return train_and_benchmark_sentiment(
        [],
        [],
        training_source="global_seed_base",
        include_seeds=True,
        save_path=global_path,
    )


def predict_sentiment_batch(
    texts: list[str],
    bundle: SentimentModelBundle,
    *,
    rating_norms: list[float | None] | None = None,
    explicit_labels: list[str | None] | None = None,
) -> list[dict[str, Any]]:
    """Predict calibrated sentiment probabilities, keeping rating signal & label provenance separate."""
    if not texts:
        return []
    neg_texts = [negation_normalize_text(t) for t in texts]
    X_w = bundle.word_vectorizer.transform(neg_texts)
    X_c = bundle.char_vectorizer.transform(texts)
    X = hstack([X_w, X_c], format="csr")
    probs = bundle.classifier.predict_proba(X)
    classes = bundle.classes
    idx_pos = classes.index("Positive") if "Positive" in classes else -1
    idx_neg = classes.index("Negative") if "Negative" in classes else -1
    idx_neu = classes.index("Neutral") if "Neutral" in classes else -1

    results: list[dict[str, Any]] = []
    for i, text in enumerate(texts):
        row_p = probs[i]
        p_pos = float(row_p[idx_pos]) if idx_pos >= 0 else 0.0
        p_neg = float(row_p[idx_neg]) if idx_neg >= 0 else 0.0
        p_neu = float(row_p[idx_neu]) if idx_neu >= 0 else 0.0
        ml_compound = round(p_pos - p_neg, 4)

        exp = (
            explicit_labels[i].strip().capitalize()
            if explicit_labels and i < len(explicit_labels) and explicit_labels[i]
            else ""
        )
        if exp in {"Positive", "Negative", "Neutral"}:
            final_lbl = exp
            conf = 0.99
            source = "explicit_upload"
        else:
            best_idx = int(np.argmax(row_p))
            final_lbl = classes[best_idx]
            conf = float(row_p[best_idx])
            source = f"ml:{bundle.algorithm}"

            # Calibrated rating nudge only when rating exists and text signal is genuinely borderline.
            r_norm = rating_norms[i] if rating_norms and i < len(rating_norms) else None
            if r_norm is not None and conf < 0.62:
                blended = 0.68 * ml_compound + 0.32 * float(r_norm)
                if blended >= 0.14:
                    final_lbl = "Positive"
                elif blended <= -0.14:
                    final_lbl = "Negative"
                else:
                    final_lbl = "Neutral"
                conf = max(conf, min(0.88, 0.55 + abs(blended) * 0.35))
                source = f"ml:{bundle.algorithm}+rating_calibrated"

        vader_comp = round(float(_SIA.polarity_scores(text)["compound"]), 4)
        results.append(
            {
                "sentiment": final_lbl,
                "confidence": round(conf, 3),
                "compound": vader_comp,
                "ml_polarity": ml_compound,
                "probs": {"Positive": round(p_pos, 4), "Neutral": round(p_neu, 4), "Negative": round(p_neg, 4)},
                "source": source,
            }
        )
    return results
