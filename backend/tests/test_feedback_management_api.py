from __future__ import annotations

import json
import sys
from pathlib import Path

from fastapi.testclient import TestClient

BACKEND_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BACKEND_DIR))

from app import config, database, main  # noqa: E402


def _isolate_storage(monkeypatch, tmp_path: Path) -> Path:
    db_path = tmp_path / "test_feedback_mgmt.db"
    monkeypatch.setattr(config, "DATA_DIR", tmp_path)
    monkeypatch.setattr(config, "DB_PATH", db_path)
    monkeypatch.setattr(database, "DB_PATH", db_path)
    return db_path


def _seed_sample_records() -> None:
    database.init_db()
    rows = [
        (
            "FB-3001",
            "ds-test",
            "The camera quality is excellent, but battery backup is terrible.",
            "camera quality excellent battery backup terrible",
            json.dumps(["camera", "excellent", "battery", "terrible"]),
            json.dumps([0.1, 0.2]),
            "Alice Johnson",
            "Northstar",
            "alice@northstar.io",
            "App Store",
            "Negative",
            0.88,
            -0.42,
            "Battery & Power",
            "High",
            "2026-11-30T12:00:00+00:00",
            json.dumps(["battery-backup"]),
            json.dumps(["battery backup", "camera quality"]),
            json.dumps(
                [
                    {
                        "aspect": "Camera",
                        "sentiment": "Positive",
                        "confidence": 0.94,
                        "score": 0.89,
                        "evidence": "The camera quality is excellent",
                    },
                    {
                        "aspect": "Battery",
                        "sentiment": "Negative",
                        "confidence": 0.95,
                        "score": -0.91,
                        "evidence": "battery backup is terrible",
                    },
                ]
            ),
            "Open",
            None,
        ),
        (
            "FB-3002",
            "ds-test",
            "Delivery arrived fast and packaging was super sturdy.",
            "delivery arrived fast packaging sturdy",
            json.dumps(["delivery", "fast", "packaging"]),
            json.dumps([0.3, 0.4]),
            "Bob Smith",
            "RetailCo",
            "bob@retailco.com",
            "Reviews",
            "Positive",
            0.93,
            0.81,
            "Delivery & Packaging",
            "Low",
            "2026-11-28T10:00:00+00:00",
            json.dumps(["fast-delivery"]),
            json.dumps(["fast delivery"]),
            json.dumps(
                [
                    {
                        "aspect": "Delivery",
                        "sentiment": "Positive",
                        "confidence": 0.92,
                        "score": 0.86,
                        "evidence": "Delivery arrived fast",
                    }
                ]
            ),
            "Resolved",
            None,
        ),
        (
            "FB-3003",
            "ds-test",
            "Checkout throws 504 timeout error every time.",
            "checkout throws 504 timeout error",
            json.dumps(["checkout", "504", "timeout"]),
            json.dumps([0.5, 0.6]),
            "Cara Lee",
            "CloudOps",
            "cara@cloudops.dev",
            "Support Tickets",
            "Negative",
            0.96,
            -0.85,
            "Payment Problems",
            "Critical",
            "2026-10-15T09:00:00+00:00",
            json.dumps(["504-timeout"]),
            json.dumps(["504 timeout"]),
            json.dumps([]),
            "Open",
            "Escalated to payments team",
        ),
        (
            "FB-3004",
            "ds-test",
            "Monthly renewal notice arrived via email.",
            "monthly renewal notice arrived email",
            json.dumps(["monthly", "renewal"]),
            json.dumps([0.0, 0.1]),
            "Dan Kim",
            "FinHub",
            "dan@finhub.io",
            "In-App Survey",
            "Neutral",
            0.79,
            0.02,
            "Billing Notifications",
            "Medium",
            "2026-11-20T08:00:00+00:00",
            json.dumps([]),
            json.dumps(["monthly renewal"]),
            json.dumps([]),
            "Open",
            None,
        ),
    ]
    with database.get_connection() as conn:
        conn.execute(
            """
            INSERT INTO datasets (
                id, filename, file_format, row_count,
                ml_feature_dims, llm_ready_count, detected_columns_json,
                absa_summary_json, uploaded_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                "ds-test",
                "sample.csv",
                "CSV",
                4,
                2,
                4,
                "{}",
                "{}",
                "2026-11-30T12:00:00+00:00",
            ),
        )
        conn.executemany(
            """
            INSERT INTO feedback_records (
                id, dataset_id, raw_text, cleaned_text, ml_tokens_json, embedding_json,
                customer_name, customer_company, customer_email, source,
                sentiment, sentiment_score, vader_compound, category, priority,
                submitted_at, tags_json, key_phrases_json, aspect_sentiments_json,
                status, internal_note
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            rows,
        )
        conn.commit()


def test_feedback_management_filters_sorting_stats_and_detail(monkeypatch, tmp_path: Path) -> None:
    _isolate_storage(monkeypatch, tmp_path)
    _seed_sample_records()

    with TestClient(main.app) as client:
        # 1. Paginated listing + accurate sentiment counts + sort by priority DESC
        page1 = client.get(
            "/api/v1/feedback",
            params={"page": 1, "page_size": 2, "sort_by": "priority", "sort_order": "desc"},
        )
        assert page1.status_code == 200
        body = page1.json()
        assert body["has_data"] is True
        assert body["dataset_total"] == 4
        assert body["total"] == 4
        assert body["sentiment_counts"] == {
            "total": 4,
            "Positive": 1,
            "Negative": 2,
            "Neutral": 1,
        }
        assert len(body["items"]) == 2
        assert body["items"][0]["priority"] == "Critical"
        assert body["items"][1]["priority"] == "High"

        # 2. Priority filter + Sentiment counts preserve search/non-sentiment filter context
        neg_only = client.get(
            "/api/v1/feedback",
            params={"page": 1, "page_size": 10, "sentiment": "Negative", "priority": "High"},
        ).json()
        assert neg_only["total"] == 1
        assert neg_only["items"][0]["id"] == "FB-3001"
        assert neg_only["sentiment_counts"]["total"] == 1
        assert neg_only["sentiment_counts"]["Negative"] == 1

        # 3. Aspect filter finds camera inside FB-3001 even though overall sentiment is Negative
        camera_only = client.get(
            "/api/v1/feedback",
            params={"page": 1, "page_size": 10, "aspect": "Camera"},
        ).json()
        assert camera_only["total"] == 1
        assert camera_only["items"][0]["id"] == "FB-3001"

        # 4. Date range filter anchored to latest dataset date (2026-11-30) excludes 2026-10-15
        recent_30d = client.get(
            "/api/v1/feedback",
            params={"page": 1, "page_size": 10, "date_range": "30d"},
        ).json()
        assert recent_30d["total"] == 3
        assert all(i["id"] != "FB-3003" for i in recent_30d["items"])

        # 5. Feedback detail endpoint & fast PATCH update
        detail = client.get("/api/v1/feedback/FB-3001")
        assert detail.status_code == 200
        assert len(detail.json()["aspect_sentiments"]) == 2

        missing = client.get("/api/v1/feedback/FB-9999")
        assert missing.status_code == 404

        patched = client.patch(
            "/api/v1/feedback/FB-3001",
            json={"priority": "Critical", "status": "In Review", "internal_note": "Investigating thermal battery"},
        )
        assert patched.status_code == 200
        assert patched.json()["priority"] == "Critical"
        assert patched.json()["status"] == "In Review"
        assert patched.json()["internal_note"] == "Investigating thermal battery"
