"""End-to-end backend tests verifying async NLP progress jobs, optimization, analytics, search, and RAG Q&A."""

from __future__ import annotations

import sys
import time
from pathlib import Path

from fastapi.testclient import TestClient

BACKEND_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BACKEND_DIR))

from app.database import clear_all_dataset_data, init_db
from app.main import app


SAMPLE_CSV = """text,source,submitted_at,customer_name,customer_company,rating
"Checkout keeps failing with 504 timeout error when paying with Stripe.",Support Tickets,2026-11-29,Elena R,Northstar,1
"Love the clean interface and fast onboarding workflow!",G2 Reviews,2026-11-28,Marcus V,Vanguard,5
"App freezes and crashes during export on Android devices.",App Store,2026-11-27,Priya N,FinPulse,1
"Please add dark mode and customizable widgets to the dashboard.",In-App Survey,2026-11-26,Daniel P,LinearFlow,3
"Support ticket response took way too long over the weekend.",Zendesk,2026-11-25,Hannah B,Aether,2
"""


def test_full_nlp_backend_pipeline() -> None:
    init_db()
    clear_all_dataset_data()

    with TestClient(app) as client:
        # 1. Empty initial state
        status_resp = client.get("/api/v1/datasets/status")
        assert status_resp.status_code == 200
        assert status_resp.json()["has_dataset"] is False

        # 2. Async upload + job progress polling
        start_resp = client.post(
            "/api/v1/datasets/upload-text",
            json={
                "filename": "customer_reviews.csv",
                "content": SAMPLE_CSV,
                "mode": "replace",
            },
        )
        assert start_resp.status_code == 200
        job_id = start_resp.json()["job_id"]

        final_job = None
        for _ in range(40):
            poll = client.get(f"/api/v1/datasets/jobs/{job_id}")
            assert poll.status_code == 200
            body = poll.json()
            if body["status"] == "completed":
                final_job = body
                break
            assert body["status"] != "failed", body.get("error")
            time.sleep(0.05)

        assert final_job is not None
        assert final_job["progress"] == 1.0
        upload_data = final_job["result"]
        assert upload_data["dataset"]["row_count"] == 5
        assert upload_data["dataset"]["ml_feature_dims"] >= 2
        assert upload_data["dataset"]["llm_ready_count"] == 5

        # 3. Verify real analytics match uploaded rows
        overview = client.get("/api/v1/analytics/overview?date_range=all").json()
        assert overview["has_data"] is True
        assert overview["total_feedback"] == 5

        # 4. Verify Topics & Insights
        topics = client.get("/api/v1/topics?date_range=all").json()
        assert topics["has_data"] is True
        assert len(topics["topics"]) >= 3

        insights = client.get("/api/v1/insights").json()
        assert insights["has_data"] is True
        assert insights["summary"]["analyzed_count"] == 5

        # 5. Verify TF-IDF + SVD semantic search omits raw embeddings
        search_resp = client.post(
            "/api/v1/search/semantic",
            json={
                "query": "stripe checkout timeout payment error",
                "min_similarity": 0.05,
            },
        ).json()
        assert search_resp["total"] >= 1
        assert "embedding" not in search_resp["results"][0]["feedback"]

        # 6. Verify grounded AI Assistant RAG chat
        chat_resp = client.post(
            "/api/v1/assistant/chat",
            json={"message": "What are the biggest customer complaints?"},
        )
        assert chat_resp.status_code == 200
        messages = chat_resp.json()["messages"]
        assert messages[-1]["role"] == "assistant"
        assert "5" in messages[-1]["content"]

        # 7. Verify ML/LLM JSONL & CSV exports
        jsonl_resp = client.get("/api/v1/datasets/export/llm-jsonl")
        assert jsonl_resp.status_code == 200
        assert len(jsonl_resp.text.strip().splitlines()) == 5

        csv_resp = client.get("/api/v1/datasets/export/csv")
        assert csv_resp.status_code == 200
        assert "cleaned_text" in csv_resp.text

        # Clean up test data
        clear_resp = client.delete("/api/v1/datasets/current")
        assert clear_resp.status_code == 200
