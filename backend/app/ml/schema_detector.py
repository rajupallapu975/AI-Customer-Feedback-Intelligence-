"""Dynamic multi-format schema parser, split-text combiner, rating scale detector & date validator."""

from __future__ import annotations

import io
import json
import re
from dataclasses import dataclass
from typing import Any

import pandas as pd

_TEXT_PRIMARY_CANDIDATES = (
    "text",
    "feedback",
    "feedback_text",
    "review",
    "review_text",
    "comment",
    "comments",
    "message",
    "body",
    "description",
    "content",
)
_TEXT_SECONDARY_CANDIDATES = (
    "title",
    "review_title",
    "summary",
    "headline",
    "subject",
    "pros",
    "cons",
)
_SOURCE_CANDIDATES = ("source", "channel", "platform", "origin", "marketplace")
_SENTIMENT_CANDIDATES = ("sentiment", "polarity", "sentiment_label", "label")
_CATEGORY_CANDIDATES = ("category", "topic", "theme", "tag", "department", "issue_type")
_PRIORITY_CANDIDATES = ("priority", "severity", "urgency")
_NAME_CANDIDATES = ("customer_name", "customer", "name", "user", "author", "reviewer")
_COMPANY_CANDIDATES = ("customer_company", "company", "organization", "org", "account")
_EMAIL_CANDIDATES = ("customer_email", "email")
_DATE_CANDIDATES = ("submitted_at", "date", "created_at", "review_date", "timestamp", "time")
_RATING_CANDIDATES = ("rating", "stars", "star_rating", "score", "rate")

_NUM_EXTRACT_RE = re.compile(r"(-?\d+(?:\.\d+)?)")


@dataclass(slots=True)
class ParsedSchemaResult:
    df: pd.DataFrame
    file_format: str
    columns: list[str]
    detected_columns: dict[str, str]
    text_columns: list[str]
    rating_scale: dict[str, Any]
    capabilities: dict[str, Any]


def parse_tabular_bytes(filename: str, raw_bytes: bytes) -> tuple[pd.DataFrame, str]:
    """Parse CSV, JSON, JSONL, or Excel (.xlsx) bytes cleanly without inventing fields."""
    if not raw_bytes or not raw_bytes.strip():
        raise ValueError("Uploaded file is empty.")

    lower_name = (filename or "").strip().lower()
    if lower_name.endswith(".xlsx") or lower_name.endswith(".xls"):
        try:
            df = pd.read_excel(io.BytesIO(raw_bytes), engine="openpyxl", keep_default_na=False)
            return df.fillna(""), "XLSX"
        except Exception as exc:
            raise ValueError(f"Could not read Excel workbook '{filename}': {exc}") from exc

    text_data = raw_bytes.decode("utf-8-sig", errors="replace").strip()
    if not text_data:
        raise ValueError("Uploaded file is empty.")

    if lower_name.endswith(".json") or text_data.startswith("[") or text_data.startswith("{"):
        return _parse_json_dataframe(text_data), "JSON"
    if lower_name.endswith(".jsonl"):
        rows = [json.loads(line) for line in text_data.splitlines() if line.strip()]
        return pd.DataFrame(rows).fillna(""), "JSONL"
    return _parse_csv_dataframe(text_data), "CSV"


def _parse_csv_dataframe(text_data: str) -> pd.DataFrame:
    return pd.read_csv(io.StringIO(text_data), keep_default_na=False).fillna("")


def _parse_json_dataframe(text_data: str) -> pd.DataFrame:
    try:
        parsed = json.loads(text_data)
    except json.JSONDecodeError:
        # Try line-delimited JSONL automatically.
        rows = [json.loads(line) for line in text_data.splitlines() if line.strip()]
        return pd.DataFrame(rows).fillna("")
    if isinstance(parsed, dict):
        for key in ("records", "data", "items", "feedback", "reviews", "rows"):
            if isinstance(parsed.get(key), list):
                parsed = parsed[key]
                break
        else:
            parsed = [parsed]
    return pd.DataFrame(parsed).fillna("")


def safe_str(value: Any) -> str:
    if value is None:
        return ""
    s = str(value).strip()
    return "" if s.lower() in {"nan", "none", "null"} else s


def safe_float_rating(value: Any) -> float | None:
    s = safe_str(value)
    if not s:
        return None
    try:
        return float(s)
    except ValueError:
        match = _NUM_EXTRACT_RE.search(s)
        if match:
            try:
                return float(match.group(1))
            except ValueError:
                return None
        return None


def detect_rating_scale(values: list[float | None]) -> dict[str, Any]:
    """Infer original rating scale without altering raw values."""
    valid = [v for v in values if v is not None]
    if not valid:
        return {"has_ratings": False, "min": None, "max": None, "label": None}

    vmin, vmax = min(valid), max(valid)
    if vmin >= 0.0 and vmax <= 1.0:
        scale_min, scale_max, label = 0.0, 1.0, "0-1"
    elif vmin >= 1.0 and vmax <= 5.0:
        scale_min, scale_max, label = 1.0, 5.0, "1-5"
    elif vmin >= 0.0 and vmax <= 5.0:
        scale_min, scale_max, label = 0.0, 5.0, "0-5"
    elif vmin >= 1.0 and vmax <= 10.0:
        scale_min, scale_max, label = 1.0, 10.0, "1-10"
    elif vmin >= 0.0 and vmax <= 10.0:
        scale_min, scale_max, label = 0.0, 10.0, "0-10"
    elif vmin >= 0.0 and vmax <= 100.0:
        scale_min, scale_max, label = 0.0, 100.0, "0-100"
    else:
        scale_min, scale_max, label = vmin, vmax if vmax > vmin else vmin + 1.0, f"{vmin:g}-{vmax:g}"

    return {
        "has_ratings": True,
        "min": scale_min,
        "max": scale_max,
        "observed_min": round(vmin, 3),
        "observed_max": round(vmax, 3),
        "label": label,
        "valid_count": len(valid),
    }


def normalize_rating_signal(val: float | None, scale: dict[str, Any]) -> float | None:
    """Linearly map raw rating onto [-1.0, +1.0] for ML calibration while keeping rating_raw untouched."""
    if val is None or not scale.get("has_ratings"):
        return None
    smin = float(scale["min"])
    smax = float(scale["max"])
    if smax <= smin:
        return 0.0
    clipped = max(smin, min(smax, float(val)))
    return round(((clipped - smin) / (smax - smin)) * 2.0 - 1.0, 4)


def detect_columns_dynamic(
    df: pd.DataFrame,
    *,
    overrides: dict[str, Any] | None = None,
) -> ParsedSchemaResult | tuple[dict[str, str], list[str], dict[str, Any], dict[str, Any]]:
    """Detect primary/secondary text fields, ratings scale, date validity, and optional labels."""
    columns = [str(c) for c in df.columns]
    lowered = {c.strip().lower(): c for c in columns}
    overrides = overrides or {}

    mapping: dict[str, str] = {}
    candidate_groups = {
        "source": _SOURCE_CANDIDATES,
        "sentiment": _SENTIMENT_CANDIDATES,
        "category": _CATEGORY_CANDIDATES,
        "priority": _PRIORITY_CANDIDATES,
        "customer_name": _NAME_CANDIDATES,
        "customer_company": _COMPANY_CANDIDATES,
        "customer_email": _EMAIL_CANDIDATES,
        "submitted_at": _DATE_CANDIDATES,
        "rating": _RATING_CANDIDATES,
    }

    for field, candidates in candidate_groups.items():
        if field in overrides:
            ov = safe_str(overrides.get(field))
            if ov and ov in columns:
                mapping[field] = ov
            continue
        for cand in candidates:
            if cand in lowered:
                mapping[field] = lowered[cand]
                break
        if field not in mapping:
            for col_lower, orig_col in lowered.items():
                if any(cand in col_lower for cand in candidates):
                    mapping[field] = orig_col
                    break

    # Detect single or split text columns (e.g., review_title + review_body).
    text_columns: list[str] = []
    if overrides.get("text_columns"):
        for col in overrides["text_columns"]:
            if col in columns and col not in text_columns:
                text_columns.append(col)
    elif safe_str(overrides.get("text")) in columns:
        text_columns.append(safe_str(overrides["text"]))
    else:
        primary_col = None
        for cand in _TEXT_PRIMARY_CANDIDATES:
            if cand in lowered:
                primary_col = lowered[cand]
                break
        if primary_col is None:
            for col_lower, orig_col in lowered.items():
                if any(cand in col_lower for cand in _TEXT_PRIMARY_CANDIDATES):
                    primary_col = orig_col
                    break
        if primary_col is None:
            primary_col = _fallback_text_column(df, excluded=set(mapping.values()))

        secondary_cols: list[str] = []
        for cand in _TEXT_SECONDARY_CANDIDATES:
            if cand in lowered and lowered[cand] != primary_col:
                col_orig = lowered[cand]
                # Ensure secondary column is actually natural language, not just numeric IDs.
                sample_vals = [safe_str(v) for v in df[col_orig].head(40).tolist() if safe_str(v)]
                if sample_vals and (sum(len(v) for v in sample_vals) / len(sample_vals)) >= 4:
                    secondary_cols.append(col_orig)

        if primary_col:
            # Put title/summary ahead of body when merging split fields cleanly.
            if secondary_cols and any(k in secondary_cols[0].lower() for k in ("title", "summary", "headline", "subject")):
                text_columns = [secondary_cols[0], primary_col, *secondary_cols[1:]]
            else:
                text_columns = [primary_col, *secondary_cols[:2]]
        elif secondary_cols:
            text_columns = secondary_cols[:2]

    if not text_columns:
        raise ValueError(
            "Could not locate a customer feedback text column. Map a column such as 'text', 'review', 'feedback', or 'comment'."
        )

    mapping["text"] = text_columns[0]
    if len(text_columns) > 1:
        mapping["text_combined"] = " + ".join(text_columns)

    # Evaluate ratings & true dates without ever inventing values.
    ratings_vals = (
        [safe_float_rating(v) for v in df[mapping["rating"]].tolist()]
        if "rating" in mapping
        else []
    )
    rating_scale = detect_rating_scale(ratings_vals)

    valid_date_count = 0
    total_rows = len(df)
    if "submitted_at" in mapping and total_rows > 0:
        parsed_dates = pd.to_datetime(df[mapping["submitted_at"]], errors="coerce", utc=True)
        valid_date_count = int(parsed_dates.notna().sum())

    valid_date_ratio = (valid_date_count / max(1, total_rows)) if total_rows else 0.0
    has_valid_dates = valid_date_count >= 2 and valid_date_ratio >= 0.15

    has_explicit_sent = bool(
        "sentiment" in mapping and any(safe_str(v) for v in df[mapping["sentiment"]].head(50).tolist())
    )
    has_explicit_cat = bool(
        "category" in mapping and any(safe_str(v) for v in df[mapping["category"]].head(50).tolist())
    )
    has_explicit_pri = bool(
        "priority" in mapping and any(safe_str(v) for v in df[mapping["priority"]].head(50).tolist())
    )

    capabilities = {
        "has_valid_dates": has_valid_dates,
        "valid_date_count": valid_date_count,
        "date_coverage_percent": round(valid_date_ratio * 100, 1),
        "has_ratings": bool(rating_scale.get("has_ratings")),
        "rating_scale": rating_scale.get("label"),
        "has_explicit_sentiment": has_explicit_sent,
        "has_explicit_category": has_explicit_cat,
        "has_explicit_priority": has_explicit_pri,
        "extra_metadata_columns": [
            c for c in columns if c not in set(mapping.values()) and c not in set(text_columns)
        ],
    }
    return mapping, text_columns, rating_scale, capabilities


def _fallback_text_column(df: pd.DataFrame, *, excluded: set[str] | None = None) -> str | None:
    excluded = excluded or set()
    best_col = None
    best_score = 0.0
    for col in df.columns:
        col_name = str(col)
        if col_name in excluded:
            continue
        vals = [safe_str(v) for v in df[col].head(60).tolist() if safe_str(v)]
        if not vals:
            continue
        # Require multi-character textual entries rather than emails/timestamps/IDs.
        avg_len = sum(len(v) for v in vals) / len(vals)
        space_ratio = sum(1 for v in vals if " " in v) / len(vals)
        score = avg_len * (0.5 + space_ratio)
        if avg_len > 10 and score > best_score:
            best_score = score
            best_col = col_name
    return best_col


def combine_feedback_text(
    row: pd.Series | dict[str, Any],
    text_columns: list[str],
) -> str:
    """Combine split feedback fields cleanly (e.g. Title + Review or Pros/Cons) while handling blanks."""
    if not text_columns:
        return ""
    if len(text_columns) == 1:
        return safe_str(row.get(text_columns[0]))

    parts: list[str] = []
    for col in text_columns:
        val = safe_str(row.get(col))
        if not val:
            continue
        lower = col.lower()
        if any(k in lower for k in ("pros", "cons", "good", "bad")) and col != text_columns[0]:
            parts.append(f"{col}: {val}")
        else:
            parts.append(val)
    return ". ".join(parts) if len(parts) > 1 else (parts[0] if parts else "")
