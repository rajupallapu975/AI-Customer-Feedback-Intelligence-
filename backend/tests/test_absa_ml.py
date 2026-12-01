"""Isolated tests for ML Aspect-Based Sentiment Analysis (ABSA) and FastAPI integration."""

from __future__ import annotations

import json
import sys
import time
from pathlib import Path

from fastapi.testclient import TestClient

BACKEND_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BACKEND_DIR))

from app import config, database, main  # noqa: E402
from app.nlp import aspect_sentiment, ml_llm_preparer  # noqa: E402
from app.services import ingestion_service  # noqa: E402


def _isolate_storage(monkeypatch, tmp_path: Path) -> Path:
    db_path = tmp_path / "test_absa.db"
    llm_path = tmp_path / "llm_prepared.jsonl"
    vec_path = tmp_path / "ml_features.npz"
    pipe_path = tmp_path / "vectorizer_pipeline.pkl"
    absa_path = tmp_path / "absa_pipeline.pkl"

    monkeypatch.setattr(config, "DATA_DIR", tmp_path)
    monkeypatch.setattr(config, "DB_PATH", db_path)
    monkeypatch.setattr(config, "LLM_JSONL_PATH", llm_path)
    monkeypatch.setattr(config, "VECTOR_ARTIFACT_PATH", vec_path)

    monkeypatch.setattr(database, "DB_PATH", db_path)
    monkeypatch.setattr(ml_llm_preparer, "DATA_DIR", tmp_path)
    monkeypatch.setattr(ml_llm_preparer, "LLM_JSONL_PATH", llm_path)
    monkeypatch.setattr(ml_llm_preparer, "PIPELINE_ARTIFACT_PATH", pipe_path)
    monkeypatch.setattr(aspect_sentiment, "ABSA_ARTIFACT_PATH", absa_path)

    monkeypatch.setattr(main, "LLM_JSONL_PATH", llm_path)
    monkeypatch.setattr(main, "VECTOR_ARTIFACT_PATH", vec_path)
    monkeypatch.setattr(main, "PIPELINE_ARTIFACT_PATH", pipe_path)
    monkeypatch.setattr(main, "ABSA_ARTIFACT_PATH", absa_path)
    return db_path


def test_ml_absa_mixed_clauses_and_negation() -> None:
    samples = [
        {
            "cleaned_text": "Checkout keeps failing with 504 timeout error, though the clean UI design is awesome.",
            "category": "Payment Problems",
        },
        {
            "cleaned_text": "Battery life is amazing, but delivery was terribly delayed.",
            "category": "General Feedback",
        },
        {
            "cleaned_text": "Quality is not good at all and customer support never replied.",
            "category": "Customer Support",
        },
        {
            "cleaned_text": "Please add dark mode to the settings panel.",
            "category": "Feature Requests",
        },
    ]

    preds, bundle = aspect_sentiment.fit_and_predict_absa(samples, persist=False)
    assert "LogisticRegression" in bundle.model_info["model_type"]
    assert bundle.model_info["training_samples"] >= 80

    # Mixed feedback #1: negative checkout + positive design
    p0 = preds[0]
    assert len(p0) == 2
    neg_checkout = next(a for a in p0 if "checkout" in a["aspect"].lower())
    pos_design = next(a for a in p0 if "design" in a["aspect"].lower())
    assert neg_checkout["sentiment"] == "Negative"
    assert pos_design["sentiment"] == "Positive"

    # Mixed feedback #2: positive battery + negative delivery
    p1 = preds[1]
    assert len(p1) == 2
    pos_battery = next(a for a in p1 if "battery" in a["aspect"].lower())
    neg_delivery = next(a for a in p1 if "delivery" in a["aspect"].lower())
    assert pos_battery["sentiment"] == "Positive"
    assert neg_delivery["sentiment"] == "Negative"

    # Negation handling: both clauses negative
    p2 = preds[2]
    assert len(p2) == 2
    assert all(a["sentiment"] == "Negative" for a in p2)

    # Feature request clause: neutral
    p3 = preds[3]
    assert p3[0]["sentiment"] == "Neutral"


def test_ml_absa_manual_benchmark_accuracy() -> None:
    """Verify ABSA extraction + sentiment accuracy across manually labeled multi-aspect examples."""
    aspect_sentiment._SEED_MODEL_CACHE = None

    benchmark = [
        (
            "The camera quality is excellent, but battery backup is terrible.",
            {"Camera": "Positive", "Battery": "Negative"},
        ),
        (
            "The display is beautiful, but the phone heats up while gaming.",
            {"Display": "Positive", "Heating": "Negative"},
        ),
        (
            "Sound quality is clear and rich, however charging speed is very slow.",
            {"Sound & Audio": "Positive", "Charging": "Negative"},
        ),
        (
            "Build quality feels sturdy, though customer support never replied.",
            {"Build Quality": "Positive", "Customer Support": "Negative"},
        ),
        (
            "Bluetooth keeps disconnecting, yet pricing is fair for daily commuting.",
            {"Connectivity": "Negative", "Pricing & Value": "Positive"},
        ),
        (
            "Checkout keeps failing with gateway timeout, although onboarding UI design is clean.",
            {"Checkout & Payment": "Negative", "UI & Design": "Positive"},
        ),
    ]

    correct_pairs = 0
    total_pairs = 0
    for text, expected in benchmark:
        res = aspect_sentiment.analyze_text_aspects(text)
        by_aspect = {item["aspect"]: item["sentiment"] for item in res["aspects"]}
        for exp_aspect, exp_sent in expected.items():
            total_pairs += 1
            if by_aspect.get(exp_aspect) == exp_sent:
                correct_pairs += 1

    accuracy = correct_pairs / total_pairs
    assert accuracy >= 0.90, f"ABSA manual accuracy too low: {accuracy:.2%}"


def test_ml_absa_nmf_discovery_on_multi_topic_corpus(monkeypatch, tmp_path: Path) -> None:
    _isolate_storage(monkeypatch, tmp_path)

    rows = []
    for i in range(12):
        rows.append(
            {
                "cleaned_text": f"Battery backup is awesome and charges fast #{i}",
                "category": "General Feedback",
                "sentiment": "Positive",
            }
        )
        rows.append(
            {
                "cleaned_text": f"Delivery was delayed and packaging arrived damaged #{i}",
                "category": "General Feedback",
                "sentiment": "Negative",
            }
        )
        rows.append(
            {
                "cleaned_text": f"Checkout payment keeps failing with timeout error #{i}",
                "category": "Payment Problems",
                "sentiment": "Negative",
            }
        )

    preds, bundle = aspect_sentiment.fit_and_predict_absa(
        rows,
        explicit_sentiments=[r["sentiment"] for r in rows],
        persist=True,
    )
    assert bundle.aspect_nmf is not None
    assert bundle.model_info["num_aspects"] >= 3
    assert bundle.model_info["validation_accuracy"] is not None
    assert bundle.model_info["validation_accuracy"] >= 0.85
    assert (tmp_path / "absa_pipeline.pkl").exists()

    for r, p in zip(rows, preds):
        r["aspect_sentiments"] = p
    summary = aspect_sentiment.summarize_absa_records(
        rows, bundle.model_info, bundle=bundle
    )
    assert summary["has_data"] is True
    assert summary["records_with_aspects"] == len(rows)
    assert summary["total_aspect_mentions"] >= len(rows)
    assert len(summary["aspects"]) >= 3


def test_absa_api_end_to_end_and_backfill(monkeypatch, tmp_path: Path) -> None:
    _isolate_storage(monkeypatch, tmp_path)
    database.init_db()

    csv_data = """text,source,submitted_at,rating
"Checkout keeps failing with 504 timeout error, though the clean UI design is awesome.",Support Tickets,2026-11-29,2
"Battery life is amazing, but delivery was terribly delayed.",App Store,2026-11-28,3
"Quality is not good at all and customer support never replied.",Zendesk,2026-11-27,1
"Please add dark mode to the settings panel.",In-App Survey,2026-11-26,3
"Fast onboarding workflow and super helpful support team.",G2 Reviews,2026-11-25,5
"""

    with TestClient(main.app) as client:
        start_resp = client.post(
            "/api/v1/datasets/upload-text",
            json={
                "filename": "absa_sample.csv",
                "content": csv_data,
                "mode": "replace",
            },
        )
        assert start_resp.status_code == 200
        job_id = start_resp.json()["job_id"]

        final_job = None
        for _ in range(60):
            poll = client.get(f"/api/v1/datasets/jobs/{job_id}")
            assert poll.status_code == 200
            body = poll.json()
            if body["status"] == "completed":
                final_job = body
                break
            assert body["status"] != "failed", body.get("error")
            time.sleep(0.05)

        assert final_job is not None
        result = final_job["result"]
        assert "absa_summary" in result
        assert len(result["sample_processed"][0]["aspect_sentiments"]) >= 2

        # Status endpoint should be fast and report dataset
        status = client.get("/api/v1/datasets/status").json()
        assert status["has_dataset"] is True
        assert status["total_records"] == 5

        # Sentiment analytics embeds aspect_sentiment
        sent = client.get("/api/v1/analytics/sentiment?date_range=all").json()
        assert sent["aspect_sentiment"]["has_data"] is True
        assert sent["aspect_sentiment"]["total_aspect_mentions"] >= 5

        # Dedicated aspect analytics & recompute endpoints
        aspects = client.get("/api/v1/analytics/aspects?date_range=all").json()
        assert aspects["has_data"] is True
        assert aspects["model_info"]["training_samples"] >= 80

        recomputed = client.post(
            "/api/v1/analytics/aspects/recompute?date_range=all"
        ).json()
        assert recomputed["has_data"] is True

        # Live single-text inference endpoint
        probe = client.post(
            "/api/v1/absa/analyze",
            json={"text": "Great camera quality, but delivery was terribly delayed."},
        )
        assert probe.status_code == 200
        probe_data = probe.json()
        assert len(probe_data["aspects"]) >= 2

        # Feedback items & exports include aspect_sentiments + aspect/date filters work
        fb_page = client.get("/api/v1/feedback?page=1&page_size=10").json()
        assert len(fb_page["items"][0]["aspect_sentiments"]) >= 1

        fb_asc = client.get("/api/v1/feedback?page=1&page_size=10&sort_order=asc").json()
        assert fb_asc["items"][0]["submitted_at"] <= fb_asc["items"][-1]["submitted_at"]

        target_aspect = aspects["aspects"][0]["aspect"]
        fb_by_aspect = client.get(
            "/api/v1/feedback",
            params={"aspect": target_aspect},
        ).json()
        assert fb_by_aspect["total"] >= 1
        assert all(
            any(a["aspect"].lower() == target_aspect.lower() for a in item["aspect_sentiments"])
            for item in fb_by_aspect["items"]
        )

        csv_export = client.get("/api/v1/datasets/export/csv")
        assert csv_export.status_code == 200
        assert "aspect_sentiments" in csv_export.text

        jsonl_export = client.get("/api/v1/datasets/export/llm-jsonl")
        assert jsonl_export.status_code == 200
        first_jsonl = json.loads(jsonl_export.text.splitlines()[0])
        assert "aspect_sentiments" in first_jsonl["output"]

        # Simulate legacy rows missing aspect_sentiments_json and verify automatic backfill
        with database.get_connection() as conn:
            conn.execute("UPDATE feedback_records SET aspect_sentiments_json = '[]'")
            conn.commit()
        backfilled = client.get("/api/v1/analytics/aspects?date_range=all").json()
        assert backfilled["total_aspect_mentions"] >= 5
        fb_after = client.get("/api/v1/feedback?page=1&page_size=5").json()
        assert len(fb_after["items"][0]["aspect_sentiments"]) >= 1
