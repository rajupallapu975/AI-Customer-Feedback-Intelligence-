"""Adaptive product complaint category classifier and label-gated priority classifier."""

from __future__ import annotations

import pickle
import re
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from scipy.sparse import csr_matrix, hstack
from sklearn.calibration import CalibratedClassifierCV
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import StratifiedKFold, cross_val_predict
from sklearn.svm import LinearSVC

from .sentiment_classifier import _compute_metrics_dict, negation_normalize_text

_URGENT_PATTERNS = re.compile(
    r"\b(crash\w*|broken|defective|unusable|timeout|504|outage|fraud|security|data loss|double charged|refund|damaged|worst|terrible|fail\w*|urgent)\b",
    re.IGNORECASE,
)


@dataclass(slots=True)
class CategoryModelBundle:
    vectorizer: TfidfVectorizer
    classifier: Any
    algorithm: str
    classes: list[str]
    metrics: dict[str, Any]
    training_source: str
    eval_source: str
    train_count: int
    eval_count: int


@dataclass(slots=True)
class PriorityModelBundle:
    vectorizer: TfidfVectorizer
    classifier: Any
    algorithm: str
    classes: list[str]
    metrics: dict[str, Any]
    training_source: str
    eval_source: str
    train_count: int
    eval_count: int


def train_category_classifier(
    texts: list[str],
    labels: list[str],
    *,
    gold_texts: list[str] | None = None,
    gold_labels: list[str] | None = None,
    training_source: str = "human_verified",
    save_path: Path | None = None,
) -> CategoryModelBundle | None:
    """Train supervised category classifier ONLY when reliable labels exist (>=2 classes, >=3/class)."""
    clean_pairs = [(t, l.strip()) for t, l in zip(texts, labels) if t and l and l.strip()]
    if len(clean_pairs) < 8:
        return None
    counts = Counter(l for _, l in clean_pairs)
    valid_labels = {lbl for lbl, cnt in counts.items() if cnt >= 3}
    if len(valid_labels) < 2:
        return None
    filtered = [(t, l) for t, l in clean_pairs if l in valid_labels]
    X_texts = [t for t, _ in filtered]
    y_all = np.asarray([l for _, l in filtered])

    vec = TfidfVectorizer(
        ngram_range=(1, 2),
        max_features=5000,
        min_df=2 if len(X_texts) >= 40 else 1,
        sublinear_tf=True,
    )
    X_all = vec.fit_transform([negation_normalize_text(t) for t in X_texts])
    present = sorted(valid_labels)
    min_cnt = int(min(Counter(y_all.tolist()).values()))
    cv_k = min(5, min_cnt) if min_cnt >= 2 else 0

    best_est = None
    best_algo = "LogisticRegression"
    best_metrics: dict[str, Any] = {}
    best_f1 = -1.0

    for algo, est in [
        ("LogisticRegression", LogisticRegression(C=2.0, max_iter=600, class_weight="balanced", random_state=42)),
        (
            "LinearSVM_Calibrated",
            CalibratedClassifierCV(
                LinearSVC(C=1.0, class_weight="balanced", random_state=42),
                cv=min(3, max(2, min_cnt - 1)) if min_cnt >= 3 else 2,
                method="sigmoid",
            ),
        ),
    ]:
        cv_m = None
        if cv_k >= 2 and len(y_all) >= 10:
            try:
                skf = StratifiedKFold(n_splits=cv_k, shuffle=True, random_state=42)
                cv_pred = cross_val_predict(est, X_all, y_all, cv=skf)
                cv_m = _compute_metrics_dict(y_all, cv_pred, present)
            except Exception:
                cv_m = None

        est_final = (
            LogisticRegression(C=2.0, max_iter=600, class_weight="balanced", random_state=42)
            if algo == "LogisticRegression"
            else CalibratedClassifierCV(
                LinearSVC(C=1.0, class_weight="balanced", random_state=42),
                cv=min(3, max(2, min_cnt)),
                method="sigmoid",
            )
        )
        est_final.fit(X_all, y_all)

        gold_m = None
        if gold_texts and gold_labels and len(gold_texts) == len(gold_labels):
            gold_pairs = [(gt, gl) for gt, gl in zip(gold_texts, gold_labels) if gl in valid_labels]
            if len(gold_pairs) >= 4:
                X_g = vec.transform([negation_normalize_text(gt) for gt, _ in gold_pairs])
                y_g = np.asarray([gl for _, gl in gold_pairs])
                gold_m = _compute_metrics_dict(y_g, est_final.predict(X_g), present)

        chosen_m = gold_m or cv_m or _compute_metrics_dict(y_all, est_final.predict(X_all), present)
        if chosen_m["macro_f1"] > best_f1:
            best_f1 = chosen_m["macro_f1"]
            best_est = est_final
            best_algo = algo
            best_metrics = chosen_m
            best_eval_src = (
                "human_gold"
                if gold_m is not None
                else (f"stratified_{cv_k}fold_cv" if cv_m is not None else "training_fit_small")
            )
            best_eval_cnt = (
                len(gold_labels or [])
                if gold_m is not None
                else len(y_all)
            )

    bundle = CategoryModelBundle(
        vectorizer=vec,
        classifier=best_est,
        algorithm=best_algo,
        classes=[str(c) for c in best_est.classes_],
        metrics=best_metrics,
        training_source=training_source,
        eval_source=best_eval_src,
        train_count=len(X_texts),
        eval_count=best_eval_cnt,
    )
    if save_path is not None:
        save_path.parent.mkdir(parents=True, exist_ok=True)
        with open(save_path, "wb") as f:
            pickle.dump(bundle, f)
    return bundle


def predict_categories_with_model(
    texts: list[str],
    bundle: CategoryModelBundle,
) -> tuple[list[str], list[float]]:
    X = bundle.vectorizer.transform([negation_normalize_text(t) for t in texts])
    probs = bundle.classifier.predict_proba(X)
    idx = np.argmax(probs, axis=1)
    cats = [bundle.classes[int(i)] for i in idx]
    confs = [round(float(probs[r, int(i)]), 3) for r, i in enumerate(idx)]
    return cats, confs


def _priority_structural_features(
    records: list[dict[str, Any]],
) -> csr_matrix:
    rows = np.zeros((len(records), 7), dtype=np.float64)
    for i, rec in enumerate(records):
        txt = str(rec.get("cleaned_text") or rec.get("raw_text") or rec.get("text") or "")
        sent = rec.get("sentiment", "Neutral")
        comp = float(rec.get("vader_compound") or 0.0)
        r_norm = rec.get("rating_norm")
        aspects = rec.get("aspect_sentiments") or []
        neg_aspects = sum(1 for a in aspects if a.get("sentiment") == "Negative")
        urgent_hits = len(_URGENT_PATTERNS.findall(txt))

        rows[i, 0] = 1.0 if sent == "Negative" else 0.0
        rows[i, 1] = 1.0 if sent == "Neutral" else 0.0
        rows[i, 2] = max(0.0, -comp)
        rows[i, 3] = max(0.0, -float(r_norm)) if r_norm is not None else 0.0
        rows[i, 4] = min(1.0, neg_aspects / 3.0)
        rows[i, 5] = min(1.0, urgent_hits / 3.0)
        rows[i, 6] = min(1.0, len(txt) / 500.0)
    return csr_matrix(rows)


def train_priority_classifier(
    records: list[dict[str, Any]],
    labels: list[str],
    *,
    gold_records: list[dict[str, Any]] | None = None,
    gold_labels: list[str] | None = None,
    training_source: str = "human_verified",
    save_path: Path | None = None,
) -> PriorityModelBundle | None:
    """Train Priority ML strictly when reliable ground-truth labels exist (never from rules)."""
    if training_source not in {"human_verified", "explicit_upload"}:
        return None

    clean = [
        (r, str(l).strip().capitalize())
        for r, l in zip(records, labels)
        if l and str(l).strip().capitalize() in {"Critical", "High", "Medium", "Low"}
    ]
    if len(clean) < 16:
        return None
    counts = Counter(l for _, l in clean)
    valid = {lbl for lbl, cnt in counts.items() if cnt >= 3}
    if len(valid) < 2:
        return None
    clean = [(r, l) for r, l in clean if l in valid]

    recs = [r for r, _ in clean]
    y_all = np.asarray([l for _, l in clean])
    texts = [str(r.get("cleaned_text") or r.get("raw_text") or r.get("text") or "") for r in recs]

    vec = TfidfVectorizer(ngram_range=(1, 2), max_features=3000, min_df=2 if len(texts) >= 40 else 1, sublinear_tf=True)
    X_text = vec.fit_transform([negation_normalize_text(t) for t in texts])
    X_struct = _priority_structural_features(recs)
    X_all = hstack([X_text, X_struct], format="csr")

    present = sorted(valid)
    min_cnt = int(min(Counter(y_all.tolist()).values()))
    cv_k = min(5, min_cnt) if min_cnt >= 2 else 0

    est = LogisticRegression(C=1.5, max_iter=600, class_weight="balanced", random_state=42)
    cv_m = None
    if cv_k >= 2:
        try:
            skf = StratifiedKFold(n_splits=cv_k, shuffle=True, random_state=42)
            cv_pred = cross_val_predict(est, X_all, y_all, cv=skf)
            cv_m = _compute_metrics_dict(y_all, cv_pred, present)
        except Exception:
            cv_m = None

    est.fit(X_all, y_all)
    gold_m = None
    if gold_records and gold_labels and len(gold_records) == len(gold_labels):
        g_clean = [(gr, str(gl).strip().capitalize()) for gr, gl in zip(gold_records, gold_labels) if str(gl).strip().capitalize() in valid]
        if len(g_clean) >= 4:
            g_recs = [gr for gr, _ in g_clean]
            g_texts = [str(gr.get("cleaned_text") or gr.get("raw_text") or gr.get("text") or "") for gr in g_recs]
            X_g = hstack(
                [vec.transform([negation_normalize_text(t) for t in g_texts]), _priority_structural_features(g_recs)],
                format="csr",
            )
            y_g = np.asarray([gl for _, gl in g_clean])
            gold_m = _compute_metrics_dict(y_g, est.predict(X_g), present)

    metrics = gold_m or cv_m or _compute_metrics_dict(y_all, est.predict(X_all), present)
    bundle = PriorityModelBundle(
        vectorizer=vec,
        classifier=est,
        algorithm="LogisticRegression_Balanced",
        classes=[str(c) for c in est.classes_],
        metrics=metrics,
        training_source=training_source,
        eval_source="human_gold" if gold_m is not None else (f"stratified_{cv_k}fold_cv" if cv_m is not None else "training_fit_small"),
        train_count=len(recs),
        eval_count=len(gold_labels or []) if gold_m is not None else len(recs),
    )
    if save_path is not None:
        save_path.parent.mkdir(parents=True, exist_ok=True)
        with open(save_path, "wb") as f:
            pickle.dump(bundle, f)
    return bundle


def predict_priority_with_model(
    records: list[dict[str, Any]],
    bundle: PriorityModelBundle,
) -> tuple[list[str], list[float]]:
    texts = [str(r.get("cleaned_text") or r.get("raw_text") or r.get("text") or "") for r in records]
    X = hstack(
        [
            bundle.vectorizer.transform([negation_normalize_text(t) for t in texts]),
            _priority_structural_features(records),
        ],
        format="csr",
    )
    probs = bundle.classifier.predict_proba(X)
    idx = np.argmax(probs, axis=1)
    pris = [bundle.classes[int(i)] for i in idx]
    confs = [round(float(probs[r, int(i)]), 3) for r, i in enumerate(idx)]
    return pris, confs
