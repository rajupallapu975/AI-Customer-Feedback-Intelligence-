from __future__ import annotations

from datetime import datetime, timedelta, timezone

from app.services.analytics_service import (
    compute_dashboard_overview,
    compute_issue_investigation,
)


def _make_record(
    idx: int,
    *,
    category: str,
    sentiment: str,
    priority: str = "Medium",
    vader: float = 0.0,
    submitted_at: str = "2026-11-29T10:00:00Z",
) -> dict:
    return {
        "id": f"FB-{idx}",
        "text": f"Feedback about {category}",
        "cleaned_text": f"Feedback about {category}",
        "ml_tokens": [category.lower()],
        "key_phrases": [f"{category.lower()} issue" if sentiment == "Negative" else category.lower()],
        "vader_compound": vader,
        "customer_name": "Customer",
        "customer_company": "Acme",
        "customer_email": "user@acme.io",
        "source": "Reviews",
        "sentiment": sentiment,
        "sentiment_score": 0.9,
        "category": category,
        "priority": priority,
        "submitted_at": submitted_at,
        "tags": [],
        "status": "Open",
    }


def test_top_problems_never_rank_mostly_positive_popular_topic_above_negative_problem():
    records = []
    idx = 1
    # Category A: 1,000 Positive + 100 Negative (only ~9.1% negative)
    for _ in range(1000):
        records.append(
            _make_record(
                idx,
                category="Display Quality",
                sentiment="Positive",
                priority="Low",
                vader=0.8,
            )
        )
        idx += 1
    for _ in range(100):
        records.append(
            _make_record(
                idx,
                category="Display Quality",
                sentiment="Negative",
                priority="High",
                vader=-0.6,
            )
        )
        idx += 1

    # Category B: 100 Positive + 400 Negative (80% negative!)
    for _ in range(100):
        records.append(
            _make_record(
                idx,
                category="Battery Drain",
                sentiment="Positive",
                priority="Low",
                vader=0.5,
            )
        )
        idx += 1
    for _ in range(400):
        records.append(
            _make_record(
                idx,
                category="Battery Drain",
                sentiment="Negative",
                priority="Critical",
                vader=-0.85,
            )
        )
        idx += 1

    # Category C: 300 Positive only (must NOT appear as a problem)
    for _ in range(300):
        records.append(
            _make_record(
                idx,
                category="Packaging",
                sentiment="Positive",
                priority="Low",
                vader=0.9,
            )
        )
        idx += 1

    overview = compute_dashboard_overview(records, date_range="all")
    problems = overview["top_issues"]
    categories = [p["category"] for p in problems]

    assert categories[0] == "Battery Drain"
    assert problems[0]["negative_count"] == 400
    assert problems[0]["negative_rate"] == 80.0
    assert problems[0]["priority"] == "Critical"
    assert "Packaging" not in categories
    # Single-day synthetic timestamps must honestly report insufficient historical trend data
    assert problems[0]["trend_direction"] == "insufficient_data"
    assert problems[0]["trend_delta"] is None


def test_top_problems_detects_real_multi_day_complaint_growth():
    base = datetime(2026, 11, 1, 10, 0, tzinfo=timezone.utc)
    records = []
    idx = 1

    # Prior 2 weeks: low complaints (2 negatives)
    for day_offset in range(10):
        records.append(
            _make_record(
                idx,
                category="Phone Heating",
                sentiment="Positive" if day_offset >= 2 else "Negative",
                priority="High" if day_offset < 2 else "Low",
                vader=-0.75 if day_offset < 2 else 0.7,
                submitted_at=(base + timedelta(days=day_offset)).isoformat(),
            )
        )
        idx += 1

    # Recent 2 weeks: heavy spike (10 negatives)
    for day_offset in range(15, 25):
        records.append(
            _make_record(
                idx,
                category="Phone Heating",
                sentiment="Negative",
                priority="Critical",
                vader=-0.85,
                submitted_at=(base + timedelta(days=day_offset)).isoformat(),
            )
        )
        idx += 1

    overview = compute_dashboard_overview(records, date_range="all")
    heating = overview["top_issues"][0]
    assert heating["category"] == "Phone Heating"
    assert heating["trend_direction"] == "increasing"
    assert heating["trend_delta"] is not None and heating["trend_delta"] > 0

    investigation = compute_issue_investigation(
        records, issue_name="Phone Heating", kind="category", date_range="all"
    )
    assert investigation["found"] is True
    assert investigation["overview"]["total_reviews"] == 20
    assert investigation["overview"]["negative_reviews"] == 12
    assert investigation["trend_direction"] == "increasing"
    assert len(investigation["evidence_reviews"]) == 12
    assert len(investigation["trend_series"]) <= 8
    total_chart_points = sum(
        p["positive"] + p["negative"] + p["neutral"]
        for p in investigation["trend_series"]
    )
    assert total_chart_points == 20


def test_trend_bucket_capping_and_spike_detection():
    base = datetime(2026, 9, 1, 10, 0, tzinfo=timezone.utc)
    records = []
    idx = 1
    # 30 days: days 0-24 have 1 negative each; day 28 spikes to 12 negatives
    for day in range(30):
        neg_cnt = 12 if day == 28 else 1
        for _ in range(neg_cnt):
            records.append(
                _make_record(
                    idx,
                    category="Billing",
                    sentiment="Negative",
                    submitted_at=(base + timedelta(days=day)).isoformat(),
                )
            )
            idx += 1
        records.append(
            _make_record(
                idx,
                category="Onboarding",
                sentiment="Positive",
                submitted_at=(base + timedelta(days=day)).isoformat(),
            )
        )
        idx += 1

    overview = compute_dashboard_overview(records, date_range="all")
    assert len(overview["trend_series"]) <= 8
    total_binned = sum(
        p["positive"] + p["negative"] + p["neutral"] for p in overview["trend_series"]
    )
    assert total_binned == len(records)
    assert overview["negative_spike_alert"] is not None
    assert "spike" in overview["negative_spike_alert"].lower()
