"""Real analytics aggregation service computed strictly from uploaded & processed records."""

from __future__ import annotations

from collections import defaultdict
from datetime import datetime, timedelta, timezone
import math
from typing import Any

from .. import config
from ..nlp.aspect_sentiment import summarize_absa_records
from .business_knowledge_service import evaluate_issue_alignment, get_playbook


def try_parse_dt(iso_str: str | None) -> datetime | None:
    raw = str(iso_str or "").strip()
    if not raw:
        return None
    try:
        dt = datetime.fromisoformat(raw.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except Exception:
        return None


def parse_dt(iso_str: str) -> datetime:
    parsed = try_parse_dt(iso_str)
    if parsed is not None:
        return parsed
    return datetime(1970, 1, 1, tzinfo=timezone.utc)


def filter_records_by_range(
    records: list[dict[str, Any]],
    date_range: str,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Return (current_window_records, previous_window_records) without failing on undated rows."""
    if not records:
        return [], []

    dated = [(r, dt) for r in records if (dt := try_parse_dt(r.get("submitted_at"))) is not None]
    if not dated:
        return list(records), []

    latest_dt = max(dt for _, dt in dated)
    days = _days_for_range(date_range)
    if days is None:
        return list(records), []

    cutoff = latest_dt - timedelta(days=days)
    prev_cutoff = cutoff - timedelta(days=days)

    current = [r for r, dt in dated if dt >= cutoff]
    previous = [r for r, dt in dated if prev_cutoff <= dt < cutoff]

    if not current:
        current = list(records)

    return current, previous


def _compute_rating_summary(records: list[dict[str, Any]]) -> dict[str, Any]:
    rated = [
        float(r["rating_raw"])
        for r in records
        if r.get("rating_raw") is not None
    ]
    if not rated:
        return {"has_ratings": False, "count": 0, "average": None, "scale": None}
    scales = [str(r["rating_scale"]) for r in records if r.get("rating_scale")]
    scale = scales[0] if scales else None
    return {
        "has_ratings": True,
        "count": len(rated),
        "average": round(sum(rated) / len(rated), 2),
        "scale": scale,
    }


def _summarize_clusters_light(records: list[dict[str, Any]]) -> list[dict[str, Any]]:
    grouped: dict[tuple[int | None, str], list[dict[str, Any]]] = defaultdict(list)
    for r in records:
        cid = r.get("cluster_id")
        clbl = r.get("cluster_label")
        if cid is not None and clbl:
            grouped[(int(cid), str(clbl))].append(r)
    if not grouped:
        return []
    out: list[dict[str, Any]] = []
    for (cid, lbl), items in grouped.items():
        cnt = len(items)
        neg = sum(1 for i in items if i.get("sentiment") == "Negative")
        out.append(
            {
                "cluster_id": cid,
                "label": lbl,
                "count": cnt,
                "negative_count": neg,
                "negative_rate": round((neg / max(1, cnt)) * 100, 1),
            }
        )
    out.sort(key=lambda x: (x["negative_rate"] * math.log1p(x["count"]), x["count"]), reverse=True)
    return out[:6]


def compute_dashboard_overview(
    records: list[dict[str, Any]],
    date_range: str = "30d",
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> dict[str, Any]:
    current, previous = filter_records_by_range(records, date_range)

    total = len(current)
    pos = sum(1 for r in current if r["sentiment"] == "Positive")
    neg = sum(1 for r in current if r["sentiment"] == "Negative")
    neu = sum(1 for r in current if r["sentiment"] == "Neutral")

    prev_total = len(previous)
    prev_pos = sum(1 for r in previous if r["sentiment"] == "Positive")
    prev_neg = sum(1 for r in previous if r["sentiment"] == "Negative")
    prev_neu = sum(1 for r in previous if r["sentiment"] == "Neutral")

    distinct_dates = {
        dt.date()
        for r in current
        if (dt := try_parse_dt(r.get("submitted_at"))) is not None
    }
    has_valid_dates = len(distinct_dates) >= 2

    knowledge = get_playbook(workspace_id)
    trends = _build_trend_series(current) if has_valid_dates else []
    top_issues = _build_top_issues(current, previous, knowledge=knowledge)
    spike_alert = _detect_negative_spike(trends) if has_valid_dates else None

    return {
        "has_data": len(records) > 0,
        "has_valid_dates": has_valid_dates,
        "rating_summary": _compute_rating_summary(current),
        "clusters_overview": _summarize_clusters_light(current),
        "total_feedback": total,
        "positive_feedback": pos,
        "negative_feedback": neg,
        "neutral_feedback": neu,
        "total_delta_percent": _pct_delta(total, prev_total),
        "positive_delta_percent": _pct_delta(pos, prev_pos),
        "negative_delta_percent": _pct_delta(neg, prev_neg),
        "neutral_delta_percent": _pct_delta(neu, prev_neu),
        "previous_total": prev_total,
        "previous_positive": prev_pos,
        "previous_negative": prev_neg,
        "previous_neutral": prev_neu,
        "trend_series": trends,
        "negative_spike_alert": spike_alert,
        "top_issues": top_issues,
        "recent_feedback": current[:20],
    }


def _detect_negative_spike(trends: list[dict[str, Any]]) -> str | None:
    """Return an honest spike notice only when multi-period baseline supports one."""
    if len(trends) < 3:
        return None
    neg_values = [int(point.get("negative", 0)) for point in trends]
    peak_val = max(neg_values)
    if peak_val < 5:
        return None
    peak_idx = neg_values.index(peak_val)
    others = [v for idx, v in enumerate(neg_values) if idx != peak_idx]
    baseline = sum(others) / max(len(others), 1)
    if baseline <= 0:
        return None
    ratio = peak_val / baseline
    if ratio < 2.0:
        return None
    peak_label = trends[peak_idx].get("label", "")
    return (
        f"Negative spike observed at {peak_label}: {peak_val} complaints "
        f"({ratio:.1f}x above the {baseline:.1f} baseline across other periods)."
    )


def compute_sentiment_analytics(
    records: list[dict[str, Any]],
    date_range: str = "30d",
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> dict[str, Any]:
    current, previous = filter_records_by_range(records, date_range)
    total = len(current)
    pos = sum(1 for r in current if r["sentiment"] == "Positive")
    neg = sum(1 for r in current if r["sentiment"] == "Negative")
    neu = sum(1 for r in current if r["sentiment"] == "Neutral")

    prev_pos = sum(1 for r in previous if r["sentiment"] == "Positive")
    prev_neg = sum(1 for r in previous if r["sentiment"] == "Negative")
    prev_neu = sum(1 for r in previous if r["sentiment"] == "Neutral")

    safe_total = total if total > 0 else 1
    by_source_map: dict[str, dict[str, int]] = defaultdict(
        lambda: {"positive": 0, "negative": 0, "neutral": 0}
    )
    for r in current:
        bucket = by_source_map[r["source"]]
        bucket[r["sentiment"].lower()] += 1

    by_source = [
        {
            "source": src,
            "positive": counts["positive"],
            "negative": counts["negative"],
            "neutral": counts["neutral"],
        }
        for src, counts in sorted(
            by_source_map.items(),
            key=lambda kv: sum(kv[1].values()),
            reverse=True,
        )
    ]

    recent_negative = [r for r in current if r["sentiment"] == "Negative"][:8]
    distinct_dates = {dt.date() for r in current if (dt := try_parse_dt(r.get("submitted_at"))) is not None}

    return {
        "has_data": len(records) > 0,
        "has_valid_dates": len(distinct_dates) >= 2,
        "rating_summary": _compute_rating_summary(current),
        "positive_count": pos,
        "negative_count": neg,
        "neutral_count": neu,
        "positive_percent": round((pos / safe_total) * 100, 1) if total else 0.0,
        "negative_percent": round((neg / safe_total) * 100, 1) if total else 0.0,
        "neutral_percent": round((neu / safe_total) * 100, 1) if total else 0.0,
        "positive_delta": _pct_delta(pos, prev_pos),
        "negative_delta": _pct_delta(neg, prev_neg),
        "neutral_delta": _pct_delta(neu, prev_neu),
        "trends": _build_trend_series(current) if len(distinct_dates) >= 2 else [],
        "by_source": by_source,
        "recent_negative_feedback": recent_negative,
        "aspect_sentiment": summarize_absa_records(current, workspace_id=workspace_id),
    }


def compute_aspect_analytics(
    records: list[dict[str, Any]],
    date_range: str = "30d",
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> dict[str, Any]:
    current, _ = filter_records_by_range(records, date_range)
    return summarize_absa_records(current, workspace_id=workspace_id)


def compute_topics(
    records: list[dict[str, Any]],
    date_range: str = "30d",
) -> list[dict[str, Any]]:
    current, previous = filter_records_by_range(records, date_range)
    if not current:
        return []

    total = len(current)
    grouped: dict[str, list[dict[str, Any]]] = defaultdict(list)
    prev_grouped: dict[str, int] = defaultdict(int)

    for r in current:
        grouped[r["category"]].append(r)
    for r in previous:
        prev_grouped[r["category"]] += 1

    topics: list[dict[str, Any]] = []
    for cat, items in sorted(grouped.items(), key=lambda kv: len(kv[1]), reverse=True):
        count = len(items)
        pos = sum(1 for i in items if i["sentiment"] == "Positive")
        neg = sum(1 for i in items if i["sentiment"] == "Negative")
        neu = sum(1 for i in items if i["sentiment"] == "Neutral")

        phrase_counts: dict[str, int] = defaultdict(int)
        for item in items:
            for kp in item.get("key_phrases", []):
                phrase_counts[kp] += 1
        top_phrases = [
            p
            for p, _ in sorted(
                phrase_counts.items(), key=lambda kv: kv[1], reverse=True
            )[:5]
        ]

        pri_rank = {"Critical": 4, "High": 3, "Medium": 2, "Low": 1}
        crit_count = sum(1 for i in items if i["priority"] == "Critical")
        high_count = sum(1 for i in items if i["priority"] == "High")
        if crit_count > 0 or (neg / count) >= 0.6:
            priority = "Critical"
        elif high_count > 0 or (neg / count) >= 0.35:
            priority = "High"
        elif max(pri_rank[i["priority"]] for i in items) >= 2:
            priority = "Medium"
        else:
            priority = "Low"

        weekly_volume = _build_topic_buckets(items, buckets=5)
        prev_count = prev_grouped.get(cat, 0)
        trend_delta = _pct_delta(count, prev_count)

        topics.append(
            {
                "id": f"topic-{cat.lower().replace(' ', '-')}",
                "name": cat,
                "description": (
                    f"{count} processed records classified under {cat}. "
                    f"Top extracted concepts: {', '.join(top_phrases[:3]) or 'general feedback'}."
                ),
                "feedback_count": count,
                "percentage_of_total": round((count / total) * 100, 1),
                "positive_percent": round((pos / count) * 100, 1),
                "negative_percent": round((neg / count) * 100, 1),
                "neutral_percent": round((neu / count) * 100, 1),
                "priority": priority,
                "trend_change_percent": trend_delta,
                "key_phrases": top_phrases,
                "weekly_volume": weekly_volume,
            }
        )

    return topics


def _assess_negative_trend(
    items: list[dict[str, Any]],
    prev_neg_count: int | None = None,
    has_prev_window: bool = False,
) -> tuple[float | None, str]:
    """Compute honest complaint growth only when multiple distinct valid dates exist."""
    dated_items = [(r, dt) for r in items if (dt := try_parse_dt(r.get("submitted_at"))) is not None]
    dated_neg = [(r, dt) for r, dt in dated_items if r.get("sentiment") == "Negative"]
    all_dates = {dt.date() for _, dt in dated_items}
    if len(all_dates) < 2:
        return None, "insufficient_data"

    if has_prev_window and prev_neg_count is not None and prev_neg_count > 0:
        recent_neg = len(dated_neg)
        delta = round(((recent_neg - prev_neg_count) / prev_neg_count) * 100, 1)
        if abs(delta) < 8.0 and abs(recent_neg - prev_neg_count) <= 1:
            return delta, "stable"
        return delta, ("increasing" if delta > 0 else "decreasing")

    if len(all_dates) < 3 or len(dated_items) < 6 or not dated_neg:
        return None, "insufficient_data"

    all_dt = [dt for _, dt in dated_items]
    min_dt, max_dt = min(all_dt), max(all_dt)
    if (max_dt - min_dt).total_seconds() < 86400:
        return None, "insufficient_data"

    midpoint = min_dt + (max_dt - min_dt) / 2
    older_all = [r for r, dt in dated_items if dt < midpoint]
    recent_all = [r for r, dt in dated_items if dt >= midpoint]
    if len(older_all) < 2 or len(recent_all) < 2:
        return None, "insufficient_data"

    older_neg = sum(1 for r in older_all if r.get("sentiment") == "Negative")
    recent_neg = sum(1 for r in recent_all if r.get("sentiment") == "Negative")
    if older_neg == 0 and recent_neg == 0:
        return 0.0, "stable"
    delta = round(((recent_neg - older_neg) / max(older_neg, 1)) * 100, 1)
    if abs(delta) < 8.0 and abs(recent_neg - older_neg) <= 1:
        return delta, "stable"
    return delta, ("increasing" if delta > 0 else "decreasing")


def _build_top_issues(
    current: list[dict[str, Any]],
    previous: list[dict[str, Any]] | None = None,
    *,
    knowledge: dict[str, Any] | None = None,
) -> list[dict[str, Any]]:
    """Rank top 5 negative problem categories using volume, negative rate, severity, and reliable growth."""
    if not current:
        return []

    grouped: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for r in current:
        grouped[r["category"]].append(r)

    prev_neg_by_cat: dict[str, int] = defaultdict(int)
    has_prev_window = bool(previous)
    if previous:
        for r in previous:
            if r.get("sentiment") == "Negative":
                prev_neg_by_cat[r["category"]] += 1

    neg_categories = {
        cat: items
        for cat, items in grouped.items()
        if any(i.get("sentiment") == "Negative" for i in items)
    }
    if not neg_categories:
        return []

    max_neg_count = max(
        sum(1 for i in items if i.get("sentiment") == "Negative")
        for items in neg_categories.values()
    ) or 1
    total_negatives = sum(
        sum(1 for i in items if i.get("sentiment") == "Negative")
        for items in neg_categories.values()
    ) or 1

    priority_weights = {"Critical": 1.0, "High": 0.75, "Medium": 0.45, "Low": 0.2}
    ranked: list[dict[str, Any]] = []

    for cat, items in neg_categories.items():
        total_cnt = len(items)
        neg_items = [i for i in items if i.get("sentiment") == "Negative"]
        neg_cnt = len(neg_items)
        pos_cnt = sum(1 for i in items if i.get("sentiment") == "Positive")
        neu_cnt = sum(1 for i in items if i.get("sentiment") == "Neutral")

        neg_rate = neg_cnt / total_cnt
        smoothed_rate = (neg_cnt + 0.5) / (total_cnt + 1.0)
        vol_norm = math.log1p(neg_cnt) / math.log1p(max_neg_count)

        severities: list[float] = []
        phrase_counts: dict[str, int] = defaultdict(int)
        crit_cnt = 0
        high_cnt = 0
        for item in neg_items:
            pri = item.get("priority", "Medium")
            if pri == "Critical":
                crit_cnt += 1
            elif pri == "High":
                high_cnt += 1
            pw = priority_weights.get(pri, 0.45)
            vader = item.get("vader_compound")
            intensity = max(0.0, -float(vader)) if vader is not None else 0.65
            severities.append(0.6 * pw + 0.4 * min(1.0, intensity))
            for kp in item.get("key_phrases", []):
                phrase_counts[kp] += 1

        severity_score = round(sum(severities) / max(len(severities), 1), 3)
        trend_delta, trend_direction = _assess_negative_trend(
            items,
            prev_neg_count=prev_neg_by_cat.get(cat, 0),
            has_prev_window=has_prev_window,
        )
        growth_norm = (
            min(max(trend_delta, 0.0), 150.0) / 150.0
            if trend_delta is not None and trend_direction == "increasing"
            else 0.0
        )

        # Composite score balances negative rate heavily against raw topic size
        # and adjusts smoothly for seller Business Playbook focus/exclusion rules.
        base_score = (
            0.45 * smoothed_rate
            + 0.30 * vol_norm
            + 0.15 * severity_score
            + 0.10 * growth_norm
        ) * 100
        alignment = (
            evaluate_issue_alignment(
                f"{cat} {' '.join(phrase_counts.keys())}",
                knowledge,
            )
            if knowledge
            else {"multiplier": 1.0, "matched_goals": [], "matched_constraints": [], "excluded": False}
        )
        problem_score = round(base_score * alignment["multiplier"], 2)

        neg_share = neg_cnt / total_negatives
        crit_ratio = crit_cnt / neg_cnt
        high_plus_ratio = (crit_cnt + high_cnt) / neg_cnt
        if crit_ratio >= 0.25 or neg_rate >= 0.55 or (neg_share >= 0.30 and neg_rate >= 0.35):
            priority = "Critical"
        elif high_plus_ratio >= 0.35 or neg_rate >= 0.30 or neg_share >= 0.20:
            priority = "High"
        elif neg_rate >= 0.15 or severity_score >= 0.45:
            priority = "Medium"
        else:
            priority = "Low"

        common_phrases = [
            phrase
            for phrase, _ in sorted(
                phrase_counts.items(), key=lambda kv: kv[1], reverse=True
            )[:4]
        ]

        neg_rate_pct = round(neg_rate * 100, 1)
        ranked.append(
            {
                "title": cat,
                "category": cat,
                "count": neg_cnt,
                "percentage": neg_rate_pct,
                "negative_count": neg_cnt,
                "positive_count": pos_cnt,
                "neutral_count": neu_cnt,
                "total_count": total_cnt,
                "negative_rate": neg_rate_pct,
                "negative_share": round(neg_share * 100, 1),
                "severity_score": severity_score,
                "priority": priority,
                "problem_score": problem_score,
                "trend_delta": trend_delta,
                "trend_direction": trend_direction,
                "common_phrases": common_phrases,
            }
        )

    ranked.sort(
        key=lambda row: (row["problem_score"], row["negative_count"], row["negative_rate"]),
        reverse=True,
    )
    return ranked[:5]


def _build_trend_series(
    records: list[dict[str, Any]],
    *,
    max_buckets: int = 8,
) -> list[dict[str, Any]]:
    """Aggregate sentiment counts into at most `max_buckets` chronological points when dates exist."""
    if not records:
        return []

    dated = sorted(
        [(r, dt) for r in records if (dt := try_parse_dt(r.get("submitted_at"))) is not None],
        key=lambda x: x[1],
    )
    if len(dated) < 2:
        return []

    daily: dict[str, dict[str, Any]] = {}
    for r, dt in dated:
        key = dt.strftime("%Y-%m-%d")
        if key not in daily:
            daily[key] = {
                "label": dt.strftime("%b %d"),
                "positive": 0,
                "negative": 0,
                "neutral": 0,
            }
        sent = r.get("sentiment", "Neutral").lower()
        if sent in ("positive", "negative", "neutral"):
            daily[key][sent] += 1

    if len(daily) <= max_buckets:
        return list(daily.values())

    min_dt = dated[0][1]
    max_dt = dated[-1][1]
    span_seconds = max(1.0, (max_dt - min_dt).total_seconds())
    span_days = max(1, (max_dt - min_dt).days)
    bucket_count = max(2, min(max_buckets, len(daily)))
    step_seconds = span_seconds / bucket_count

    binned: list[dict[str, Any]] = []
    for idx in range(bucket_count):
        bucket_start = min_dt + timedelta(seconds=step_seconds * idx)
        fmt = "%b %d" if span_days <= 90 else "%b %d '%y"
        label = bucket_start.strftime(fmt)
        if binned and binned[-1]["label"] == label:
            label = bucket_start.strftime("%b %d '%y")
        binned.append(
            {
                "label": label,
                "positive": 0,
                "negative": 0,
                "neutral": 0,
            }
        )

    for r, dt in dated:
        rel = (dt - min_dt).total_seconds() / span_seconds
        b_idx = min(bucket_count - 1, max(0, int(rel * bucket_count)))
        sent = r.get("sentiment", "Neutral").lower()
        if sent in ("positive", "negative", "neutral"):
            binned[b_idx][sent] += 1

    return binned


def compute_issue_investigation(
    records: list[dict[str, Any]],
    issue_name: str,
    *,
    kind: str = "category",
    date_range: str = "all",
) -> dict[str, Any]:
    """Deep-dive evidence aggregation for a customer problem category or aspect."""
    if not records:
        return {
            "has_data": False,
            "found": False,
            "issue_name": issue_name,
            "kind": kind,
            "overview": {},
            "common_phrases": [],
            "aspect_breakdown": summarize_absa_records([]),
            "trend_series": [],
            "trend_direction": "insufficient_data",
            "trend_delta": None,
            "trend_note": "No dataset uploaded.",
            "evidence_reviews": [],
        }

    current, previous = filter_records_by_range(records, date_range)
    target = issue_name.strip().lower()
    use_aspect = kind.strip().lower() == "aspect"

    def _matches(row: dict[str, Any]) -> bool:
        if use_aspect:
            return any(
                str(a.get("aspect", "")).strip().lower() == target
                for a in row.get("aspect_sentiments", [])
            )
        return str(row.get("category", "")).strip().lower() == target

    matched = [r for r in current if _matches(r)]
    prev_matched = [r for r in previous if _matches(r)]

    if not matched:
        return {
            "has_data": True,
            "found": False,
            "issue_name": issue_name,
            "kind": "aspect" if use_aspect else "category",
            "overview": {
                "total_reviews": 0,
                "negative_reviews": 0,
                "positive_reviews": 0,
                "neutral_reviews": 0,
                "negative_percent": 0.0,
                "positive_percent": 0.0,
                "neutral_percent": 0.0,
                "priority": "Low",
                "date_span_start": None,
                "date_span_end": None,
                "distinct_dates": 0,
            },
            "common_phrases": [],
            "aspect_breakdown": summarize_absa_records([]),
            "trend_series": [],
            "trend_direction": "insufficient_data",
            "trend_delta": None,
            "trend_note": f'No feedback records matched "{issue_name}" in this date window.',
            "evidence_reviews": [],
        }

    total = len(matched)
    neg_items = [r for r in matched if r.get("sentiment") == "Negative"]
    neg_cnt = len(neg_items)
    pos_cnt = sum(1 for r in matched if r.get("sentiment") == "Positive")
    neu_cnt = sum(1 for r in matched if r.get("sentiment") == "Neutral")

    neg_rate = neg_cnt / total
    crit_cnt = sum(1 for r in neg_items if r.get("priority") == "Critical")
    high_cnt = sum(1 for r in neg_items if r.get("priority") == "High")
    if crit_cnt > 0 or neg_rate >= 0.55:
        priority = "Critical"
    elif high_cnt > 0 or neg_rate >= 0.30:
        priority = "High"
    elif neg_rate >= 0.15:
        priority = "Medium"
    else:
        priority = "Low"

    dated = sorted(dt for r in matched if (dt := try_parse_dt(r.get("submitted_at"))) is not None)
    distinct_dates = len({dt.date() for dt in dated})
    span_start = dated[0].isoformat() if dated else None
    span_end = dated[-1].isoformat() if dated else None

    phrase_counts: dict[str, int] = defaultdict(int)
    phrase_source = neg_items if neg_items else matched
    for item in phrase_source:
        for kp in item.get("key_phrases", []):
            clean_kp = str(kp).strip().lower()
            if clean_kp:
                phrase_counts[clean_kp] += 1
    common_phrases = [
        {"phrase": p, "count": cnt}
        for p, cnt in sorted(phrase_counts.items(), key=lambda kv: kv[1], reverse=True)[:8]
    ]

    prev_neg_cnt = sum(1 for r in prev_matched if r.get("sentiment") == "Negative")
    trend_delta, trend_direction = _assess_negative_trend(
        matched,
        prev_neg_count=prev_neg_cnt,
        has_prev_window=bool(previous),
    )
    trend_series = _build_trend_series(matched, max_buckets=8)

    if distinct_dates < 2:
        trend_note = (
            "Records for this issue share a single timestamp or lack multi-day date spread, "
            "so historical increase/decrease cannot be verified."
        )
    elif trend_direction == "insufficient_data":
        trend_note = (
            f"Only {distinct_dates} distinct dates ({total} records) exist in this slice; "
            "more historical dates are needed to confirm direction."
        )
    elif trend_direction == "increasing" and trend_delta is not None:
        trend_note = f"Complaints increased by +{abs(trend_delta):.1f}% vs the earlier period."
    elif trend_direction == "decreasing" and trend_delta is not None:
        trend_note = f"Complaints decreased by {trend_delta:.1f}% vs the earlier period."
    else:
        trend_note = "Complaint rate remained relatively stable across the recorded timeline."

    pri_rank = {"Critical": 4, "High": 3, "Medium": 2, "Low": 1}
    evidence_pool = sorted(
        neg_items if neg_items else matched,
        key=lambda r: (
            pri_rank.get(r.get("priority", "Medium"), 2),
            -(float(r.get("vader_compound")) if r.get("vader_compound") is not None else 0.0),
            r.get("submitted_at", ""),
        ),
        reverse=True,
    )[:15]

    return {
        "has_data": True,
        "found": True,
        "issue_name": issue_name,
        "kind": "aspect" if use_aspect else "category",
        "overview": {
            "total_reviews": total,
            "negative_reviews": neg_cnt,
            "positive_reviews": pos_cnt,
            "neutral_reviews": neu_cnt,
            "negative_percent": round((neg_cnt / total) * 100, 1),
            "positive_percent": round((pos_cnt / total) * 100, 1),
            "neutral_percent": round((neu_cnt / total) * 100, 1),
            "priority": priority,
            "date_span_start": span_start,
            "date_span_end": span_end,
            "distinct_dates": distinct_dates,
        },
        "common_phrases": common_phrases,
        "aspect_breakdown": summarize_absa_records(matched),
        "trend_series": trend_series,
        "trend_direction": trend_direction,
        "trend_delta": trend_delta,
        "trend_note": trend_note,
        "evidence_reviews": evidence_pool,
    }


def _build_topic_buckets(items: list[dict[str, Any]], buckets: int = 5) -> list[int]:
    if not items:
        return [0] * buckets
    dated = sorted(dt for i in items if (dt := try_parse_dt(i.get("submitted_at"))) is not None)
    if not dated:
        return [0] * buckets
    min_ts = dated[0].timestamp()
    max_ts = dated[-1].timestamp()
    if max_ts == min_ts:
        res = [0] * (buckets - 1) + [len(items)]
        return res
    counts = [0] * buckets
    span = max_ts - min_ts
    for ts in dated:
        pos = int(((ts.timestamp() - min_ts) / span) * (buckets - 1))
        counts[min(buckets - 1, max(0, pos))] += 1
    return counts


def _days_for_range(date_range: str) -> int | None:
    return {
        "7d": 7,
        "30d": 30,
        "90d": 90,
        "ytd": 365,
        "all": None,
    }.get(date_range.lower(), 30)


def _pct_delta(current: int, previous: int) -> float:
    if previous <= 0:
        return 0.0 if current == 0 else 100.0
    return round(((current - previous) / previous) * 100, 1)
