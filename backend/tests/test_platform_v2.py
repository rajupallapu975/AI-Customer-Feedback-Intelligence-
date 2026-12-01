"""Comprehensive tests for Multi-Workspace isolation, .xlsx/preview, domain detection, ML comparison, gating & Playbook."""

from __future__ import annotations

import io
import json
import sys
import time
from pathlib import Path

import pandas as pd
from fastapi.testclient import TestClient

BACKEND_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BACKEND_DIR))

from app import config, database, main  # noqa: E402
from app.nlp import aspect_sentiment, ml_llm_preparer  # noqa: E402
from app.services import assistant_service  # noqa: E402


def _isolate(monkeypatch, tmp_path: Path) -> None:
    db_path = tmp_path / "test_v2.db"
    env_path = tmp_path / ".env"
    llm_path = tmp_path / "llm_prepared.jsonl"
    vec_path = tmp_path / "ml_features.npz"
    pipe_path = tmp_path / "vectorizer_pipeline.pkl"
    absa_path = tmp_path / "absa_pipeline.pkl"

    monkeypatch.setattr(config, "DATA_DIR", tmp_path)
    monkeypatch.setattr(config, "DB_PATH", db_path)
    monkeypatch.setattr(config, "ENV_PATH", env_path)
    monkeypatch.setattr(config, "LLM_JSONL_PATH", llm_path)
    monkeypatch.setattr(config, "VECTOR_ARTIFACT_PATH", vec_path)

    monkeypatch.setattr(database, "DB_PATH", db_path)
    monkeypatch.setattr(ml_llm_preparer, "DATA_DIR", tmp_path)
    monkeypatch.setattr(ml_llm_preparer, "LLM_JSONL_PATH", llm_path)
    monkeypatch.setattr(ml_llm_preparer, "PIPELINE_ARTIFACT_PATH", pipe_path)
    monkeypatch.setattr(aspect_sentiment, "ABSA_ARTIFACT_PATH", absa_path)
    monkeypatch.setattr(assistant_service, "ENV_PATH", env_path)

    monkeypatch.setattr(main, "LLM_JSONL_PATH", llm_path)
    monkeypatch.setattr(main, "VECTOR_ARTIFACT_PATH", vec_path)
    monkeypatch.setattr(main, "PIPELINE_ARTIFACT_PATH", pipe_path)
    monkeypatch.setattr(main, "ABSA_ARTIFACT_PATH", absa_path)


def _poll_job(client: TestClient, job_id: str) -> dict:
    for _ in range(120):
        res = client.get(f"/api/v1/datasets/jobs/{job_id}")
        assert res.status_code == 200
        body = res.json()
        if body["status"] == "completed":
            return body
        assert body["status"] != "failed", body.get("error")
        time.sleep(0.05)
    raise AssertionError("Job polling timed out")


def test_multi_workspace_isolation_and_multi_dataset_preservation(monkeypatch, tmp_path: Path) -> None:
    _isolate(monkeypatch, tmp_path)
    database.init_db()

    with TestClient(main.app) as client:
        # Create two independent workspaces
        ws_food = client.post(
            "/api/v1/workspaces",
            json={"name": "Bistro Group", "default_domain": "Hospitality & Food Service"},
        ).json()["workspace"]["id"]
        ws_tech = client.post(
            "/api/v1/workspaces",
            json={"name": "Phone Retail", "default_domain": "Consumer Electronics & Hardware"},
        ).json()["workspace"]["id"]

        # Upload Restaurant CSV (no dates, 1-10 rating scale!) via .xlsx preview & confirm
        df_food = pd.DataFrame(
            [
                {"title": "Cold Pasta", "review": "The pasta arrived cold and the waiter forgot our water.", "score": 2, "branch": "Downtown"},
                {"title": "Slow Service", "review": "We waited forty minutes for menus and food was bland.", "score": 3, "branch": "Downtown"},
                {"title": "Great Tiramisu", "review": "Dessert was delicious and seating felt super cozy.", "score": 9, "branch": "Uptown"},
                {"title": "Tasty Garlic Bread", "review": "Garlic bread tasted fresh and crispy out of oven.", "score": 10, "branch": "Uptown"},
                {"title": "Cold Soup", "review": "Tomato soup arrived lukewarm and tables were sticky.", "score": 2, "branch": "Downtown"},
                {"title": "Friendly Staff", "review": "Waiter checked on us regularly and coffee was hot.", "score": 9, "branch": "Uptown"},
            ]
        )
        xlsx_buf = io.BytesIO()
        df_food.to_excel(xlsx_buf, index=False, engine="openpyxl")

        preview = client.post(
            "/api/v1/datasets/preview",
            headers={"X-Workspace-Id": ws_food},
            files={"file": ("bistro_reviews.xlsx", xlsx_buf.getvalue(), "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")},
        )
        assert preview.status_code == 200
        p_json = preview.json()
        assert p_json["file_format"] == "XLSX"
        assert p_json["combine_split_fields"] is True
        assert p_json["rating_scale"]["label"] == "1-10"
        assert p_json["capabilities"]["has_valid_dates"] is False
        assert "branch" in p_json["capabilities"]["extra_metadata_columns"]
        assert "Hospitality" in p_json["domain_detection"]["detected_domain"]

        job = client.post(
            "/api/v1/datasets/confirm",
            headers={"X-Workspace-Id": ws_food},
            json={
                "draft_id": p_json["draft_id"],
                "mode": "replace",
                "confirmed_domain": p_json["domain_detection"]["detected_domain"],
                "confirmed_subdomain": p_json["domain_detection"]["detected_subdomain"],
            },
        )
        assert job.status_code == 200
        _poll_job(client, job.json()["job_id"])

        # Upload Phone dataset into ws_tech
        phone_csv = """review,rating,submitted_at
"Battery drains very rapidly and phone gets super hot when gaming.",1,2026-11-28
"Camera takes crystal clear night shots and display is super crisp.",5,2026-11-29
"Charging port stopped working after two days of normal charging.",1,2026-11-30
"Sound quality and bass are rich with zero bluetooth dropout.",5,2026-12-01
"""
        job_tech = client.post(
            "/api/v1/datasets/upload-text",
            headers={"X-Workspace-Id": ws_tech},
            json={"filename": "phones_q4.csv", "content": phone_csv, "mode": "replace"},
        ).json()
        _poll_job(client, job_tech["job_id"])

        # Verify strict isolation between ws_food and ws_tech
        ov_food = client.get("/api/v1/analytics/overview?date_range=all", headers={"X-Workspace-Id": ws_food}).json()
        ov_tech = client.get("/api/v1/analytics/overview?date_range=all", headers={"X-Workspace-Id": ws_tech}).json()
        assert ov_food["total_feedback"] == 6
        assert ov_food["has_valid_dates"] is False
        assert ov_food["trend_series"] == []
        assert ov_food["rating_summary"]["scale"] == "1-10"
        assert ov_tech["total_feedback"] == 4
        assert ov_tech["has_valid_dates"] is True

        # Verify raw metadata preserved cleanly on Bistro rows & NO fake SaaS categories
        fb_food = client.get("/api/v1/feedback?page=1&page_size=10", headers={"X-Workspace-Id": ws_food}).json()
        assert fb_food["items"][0]["metadata"].get("branch") in {"Downtown", "Uptown"}
        assert fb_food["items"][0]["submitted_at"] == ""
        assert not any(
            item["category"] in {"Application Performance", "Payment Problems"}
            for item in fb_food["items"]
        )

        # Upload a SECOND dataset inside ws_food and ensure first dataset is NOT deleted!
        second_food_csv = "review,rating\n\"Drinks took 20 minutes to arrive\",3\n\"Amazing wood-fired pizza!\",10\n"
        j2 = client.post(
            "/api/v1/datasets/upload-text",
            headers={"X-Workspace-Id": ws_food},
            json={"filename": "patio_bar.csv", "content": second_food_csv, "mode": "replace"},
        ).json()
        _poll_job(client, j2["job_id"])

        ds_list = client.get("/api/v1/datasets", headers={"X-Workspace-Id": ws_food}).json()["datasets"]
        assert len(ds_list) == 2
        old_ds_id = next(d["id"] for d in ds_list if d["filename"] == "bistro_reviews.xlsx")
        client.post(f"/api/v1/datasets/{old_ds_id}/activate", headers={"X-Workspace-Id": ws_food})
        restored = client.get("/api/v1/analytics/overview?date_range=all", headers={"X-Workspace-Id": ws_food}).json()
        assert restored["total_feedback"] == 6

        # Paraphrase semantic search test: zero-overlap phrasing finds battery/charging complaints
        sem = client.post(
            "/api/v1/search/semantic",
            headers={"X-Workspace-Id": ws_tech},
            json={"query": "device power runs out way too quickly", "min_similarity": 0.10},
        ).json()
        assert sem["total"] >= 1
        top_texts = " ".join(r["feedback"]["text"].lower() for r in sem["results"][:2])
        assert "battery" in top_texts or "charging" in top_texts

        # Verify workspace rename & delete work cleanly without touching the other workspace
        renamed = client.patch(f"/api/v1/workspaces/{ws_tech}", json={"name": "Smartphones Flagship"}).json()
        assert renamed["workspace"]["name"] == "Smartphones Flagship"
        deleted = client.delete(f"/api/v1/workspaces/{ws_tech}")
        assert deleted.status_code == 200
        assert len(client.get("/api/v1/datasets", headers={"X-Workspace-Id": ws_food}).json()["datasets"]) == 2


def test_ml_benchmark_gold_gating_playbook_and_hybrid_rag(monkeypatch, tmp_path: Path) -> None:
    _isolate(monkeypatch, tmp_path)
    database.init_db()

    # Build a synthetic multi-class corpus with noisy product words to confirm NMF filters filler words,
    # LogReg vs LinearSVC vs ComplementNB compare, priority stays guarded until human labels exist,
    # and playbook + conversational rule teaching shape chatbot & recommendations.
    rows_csv = ["review,rating"]
    for i in range(18):
        rows_csv.append(f'"Good product nice product awesome battery drains fast and overheats #{i}",1')
        rows_csv.append(f'"Very good product nice delivery was delayed and damaged packaging #{i}",2')
        rows_csv.append(f'"Nice product awesome product camera clarity and screen brightness amazing #{i}",5')
    csv_text = "\n".join(rows_csv)

    with TestClient(main.app) as client:
        ws_id = client.post(
            "/api/v1/workspaces",
            json={"name": "Electronics QA", "default_domain": "Consumer Electronics & Hardware"},
        ).json()["workspace"]["id"]

        j = client.post(
            "/api/v1/datasets/upload-text",
            headers={"X-Workspace-Id": ws_id},
            json={"filename": "phones_mix.csv", "content": csv_text, "mode": "replace"},
        ).json()
        _poll_job(client, j["job_id"])

        # 1. Check ML Overview & Model Comparison (LogReg vs LinearSVM vs NaiveBayes)
        ml_ov = client.get("/api/v1/ml/overview", headers={"X-Workspace-Id": ws_id}).json()
        sent_model = ml_ov["active_models"]["sentiment"]
        assert sent_model is not None
        algos = {b["algorithm"] for b in sent_model["metrics"]["benchmark_comparison"]}
        assert {"LogisticRegression", "LinearSVM_Calibrated", "NaiveBayes_Complement"}.issubset(algos)

        # 2. Check NMF noise filter: must NOT produce "Good Product" / "Nice Product" filler topics
        topics = client.get("/api/v1/topics?date_range=all", headers={"X-Workspace-Id": ws_id}).json()["topics"]
        assert len(topics) >= 2
        for t in topics:
            assert "good product" not in t["name"].lower()
            assert "nice product" not in t["name"].lower()

        # 3. Check Clusters & Priority Gate (must NOT train ML priority without real priority ground truth!)
        clusters = client.get("/api/v1/ml/clusters", headers={"X-Workspace-Id": ws_id}).json()
        assert clusters["n_clusters"] >= 2
        retrain_no_pri = client.post(
            "/api/v1/ml/retrain",
            headers={"X-Workspace-Id": ws_id},
            json={"tasks": ["priority"]},
        ).json()
        assert retrain_no_pri["tasks"]["priority"]["status"] == "rule_fallback"

        # 4. Supply Human-Verified train + held-out gold_eval annotations -> Priority ML activates & evaluates on gold!
        fb_items = client.get("/api/v1/feedback?page=1&page_size=50", headers={"X-Workspace-Id": ws_id}).json()["items"]
        anns = []
        for idx, item in enumerate(fb_items[:28]):
            pri = "Critical" if "overheats" in item["text"].lower() else ("High" if "damaged" in item["text"].lower() else "Low")
            split = "gold_eval" if idx >= 20 else "train_human"
            anns.append(
                {
                    "feedback_id": item["id"],
                    "sentiment": item["sentiment"],
                    "priority": pri,
                    "split_role": split,
                }
            )
        save_anns = client.post(
            "/api/v1/ml/annotations",
            headers={"X-Workspace-Id": ws_id},
            json={"annotations": anns},
        )
        assert save_anns.status_code == 200 and save_anns.json()["saved_count"] == 28

        retrained = client.post(
            "/api/v1/ml/retrain",
            headers={"X-Workspace-Id": ws_id},
            json={"tasks": ["sentiment", "priority", "absa"], "force_promote": True},
        ).json()
        assert retrained["tasks"]["sentiment"]["version"]["eval_source"] == "human_gold"
        assert retrained["tasks"]["priority"]["version"]["eval_source"] == "human_gold"
        assert retrained["tasks"]["absa"]["label_quality_audit"]["total_training_clauses"] > 0

        # 5. Business Knowledge Playbook + Conversational Teaching + SQL RAG Chatbot
        kb = client.put(
            "/api/v1/knowledge",
            headers={"X-Workspace-Id": ws_id},
            json={
                "goals": ["Reduce battery overheating complaints by fixing thermal firmware"],
                "constraints": ["Cannot switch third-party courier pricing directly"],
            },
        ).json()
        assert len(kb["goals"]) == 1

        chat1 = client.post(
            "/api/v1/assistant/chat",
            headers={"X-Workspace-Id": ws_id},
            json={
                "message": "How many negative battery reviews do we have and are there date trends?",
                "use_web_search": False,
            },
        ).json()
        last1 = chat1["messages"][-1]
        # No dates exist in CSV, so SQL router refuses to invent trends cleanly!
        assert "no valid timestamps" in last1["content"].lower() or "insufficient" in last1["content"].lower()

        chat_rule = client.post(
            "/api/v1/assistant/chat",
            headers={"X-Workspace-Id": ws_id},
            json={
                "conversation_id": chat1["id"],
                "message": "Remember that we cannot replace hardware charger adapters before Q3.",
                "use_web_search": False,
            },
        ).json()
        proposal = chat_rule["messages"][-1].get("proposed_knowledge_rule")
        assert proposal is not None and proposal["kind"] == "constraint"

        saved_rule = client.post(
            "/api/v1/knowledge/rules",
            headers={"X-Workspace-Id": ws_id},
            json={"kind": proposal["kind"], "text": proposal["text"]},
        ).json()
        assert len(saved_rule["constraints"]) >= 2

        recs = client.get("/api/v1/analytics/recommendations?date_range=all", headers={"X-Workspace-Id": ws_id}).json()
        assert recs["has_data"] is True
        assert any("AI Hypothesis" in r["ai_hypothesis_impact"] for r in recs["recommendations"])
