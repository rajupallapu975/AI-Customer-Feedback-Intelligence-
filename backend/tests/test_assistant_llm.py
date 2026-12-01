"""Isolated tests for Qwen/Qwen3.5-9B Hugging Face RAG + Tavily Web Search integration."""

from __future__ import annotations

import sys
import time
from pathlib import Path

from fastapi.testclient import TestClient

BACKEND_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BACKEND_DIR))

from app import config, database, main  # noqa: E402
from app.nlp import aspect_sentiment, ml_llm_preparer  # noqa: E402
from app.services import assistant_service  # noqa: E402


class _FakeResponse:
    def __init__(self, status_code: int, payload: dict) -> None:
        self.status_code = status_code
        self._payload = payload
        self.text = str(payload)

    def json(self) -> dict:
        return self._payload


def _isolate_env(monkeypatch, tmp_path: Path) -> None:
    db_path = tmp_path / "test_llm.db"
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

    monkeypatch.setenv("HF_API_TOKEN", "hf_test_secret_token_123456")
    monkeypatch.setenv("HF_LLM_MODEL", "Qwen/Qwen3.5-9B")
    monkeypatch.setenv("TAVILY_API_KEY", "tvly-test-key-abcdef1234")


def _upload_sample_dataset(client: TestClient) -> None:
    csv_data = """text,source,submitted_at,rating
"Checkout keeps failing with 504 timeout error when paying with Stripe.",Support Tickets,2026-11-29,1
"Battery life is amazing, though delivery was delayed by three days.",App Store,2026-11-28,3
"Clean interface and fast onboarding workflow!",G2 Reviews,2026-11-27,5
"""
    start = client.post(
        "/api/v1/datasets/upload-text",
        json={"filename": "chat_test.csv", "content": csv_data, "mode": "replace"},
    )
    assert start.status_code == 200
    job_id = start.json()["job_id"]
    for _ in range(50):
        poll = client.get(f"/api/v1/datasets/jobs/{job_id}").json()
        if poll["status"] == "completed":
            return
        assert poll["status"] != "failed", poll.get("error")
        time.sleep(0.05)
    raise AssertionError("Dataset ingestion timed out")


def test_qwen_rag_with_tavily_web_search(monkeypatch, tmp_path: Path) -> None:
    _isolate_env(monkeypatch, tmp_path)
    database.init_db()

    calls: list[dict] = []

    def fake_post(url, headers=None, json=None, timeout=None):
        calls.append({"url": url, "headers": headers, "json": json})
        if "tavily.com" in url:
            return _FakeResponse(
                200,
                {
                    "answer": "Industry Stripe checkout 504 timeouts are typically below 0.5%.",
                    "results": [
                        {
                            "title": "Stripe API Timeout Benchmark",
                            "url": "https://example.com/stripe-timeouts",
                            "content": "Gateway timeouts occur when upstream webhooks exceed 30s.",
                        }
                    ],
                },
            )
        return _FakeResponse(
            200,
            {
                "choices": [
                    {
                        "message": {
                            "content": "<think>Combining FB-1001 and [W1].</think>\n"
                            "• **Internal dataset:** Stripe checkout 504 timeout reported in FB-1001.\n"
                            "• **Web context [W1]:** Industry Stripe timeout rates are typically under 0.5%."
                        }
                    }
                ]
            },
        )

    monkeypatch.setattr(assistant_service.httpx, "post", fake_post)

    with TestClient(main.app) as client:
        _upload_sample_dataset(client)
        convs = client.get("/api/v1/assistant/conversations").json()
        assert convs["llm_status"]["configured"] is True
        assert convs["llm_status"]["web_search_configured"] is True
        assert "abcdef" not in convs["llm_status"]["masked_tavily_key"]
        assert convs["llm_status"]["masked_tavily_key"] == "tvly-t...1234"

        chat = client.post(
            "/api/v1/assistant/chat",
            json={
                "message": "What are the main complaints and industry benchmarks?",
                "use_web_search": True,
            },
        )
        assert chat.status_code == 200
        last_msg = chat.json()["messages"][-1]
        assert last_msg["llm_mode"] == "huggingface"
        assert "<think>" not in last_msg["content"]
        assert "FB-1001" in last_msg["citations"]
        assert len(last_msg["web_sources"]) == 1
        assert last_msg["web_sources"][0]["title"] == "Stripe API Timeout Benchmark"

        hf_call = next(c for c in calls if "huggingface.co" in c["url"])
        user_prompt = hf_call["json"]["messages"][-1]["content"]
        assert "ML ASPECT-BASED SENTIMENT SUMMARY" in user_prompt
        assert "LIVE WEB SEARCH RESULTS (Tavily)" in user_prompt

        # Disabling web search skips Tavily cleanly
        calls.clear()
        chat_no_web = client.post(
            "/api/v1/assistant/chat",
            json={"message": "Summarize complaints only.", "use_web_search": False},
        )
        assert chat_no_web.status_code == 200
        assert not any("tavily.com" in c["url"] for c in calls)
        assert chat_no_web.json()["messages"][-1]["web_sources"] == []


def test_qwen_402_fallback_retains_tavily_web_and_config_updates(monkeypatch, tmp_path: Path) -> None:
    _isolate_env(monkeypatch, tmp_path)
    database.init_db()

    def fake_post(url, headers=None, json=None, timeout=None):
        if "tavily.com" in url:
            return _FakeResponse(
                200,
                {
                    "answer": "Average wireless earbud battery backup ranges from 5 to 8 hours.",
                    "results": [
                        {
                            "title": "Wireless Audio Battery Guide",
                            "url": "https://example.com/audio-battery",
                            "content": "Most budget neckbands deliver 6-8 hours playback.",
                        }
                    ],
                },
            )
        return _FakeResponse(
            402,
            {"error": "Purchase pre-paid credits to continue using Inference Providers."},
        )

    monkeypatch.setattr(assistant_service.httpx, "post", fake_post)

    with TestClient(main.app) as client:
        _upload_sample_dataset(client)

        chat = client.post(
            "/api/v1/assistant/chat",
            json={
                "message": "What are the biggest customer complaints?",
                "use_web_search": True,
            },
        )
        assert chat.status_code == 200
        last_msg = chat.json()["messages"][-1]
        assert last_msg["llm_mode"] == "local_rag_fallback"
        assert "402" in last_msg["llm_status_note"]
        assert "Live Web Context (Tavily)" in last_msg["content"]
        assert len(last_msg["web_sources"]) == 1

        upd = client.post(
            "/api/v1/assistant/llm-config",
            json={
                "api_key": "hf_updated_token_987654",
                "model": "Qwen/Qwen3.5-9B",
                "tavily_api_key": "tvly-new-key-5678",
            },
        )
        assert upd.status_code == 200
        upd_json = upd.json()
        assert upd_json["masked_api_key"] == "hf_upd...7654"
        assert upd_json["masked_tavily_key"] == "tvly-n...5678"
        assert (tmp_path / ".env").exists()

        test_res = client.post("/api/v1/assistant/llm-test").json()
        assert test_res["ok"] is False
        assert test_res["status_code"] == 402
        assert test_res["web_ok"] is True
        assert test_res["web_status_code"] == 200


def test_assistant_stores_full_workspace_history_and_searches(monkeypatch, tmp_path: Path) -> None:
    _isolate_env(monkeypatch, tmp_path)
    database.init_db()

    def fake_post(url, headers=None, json=None, timeout=None):
        return _FakeResponse(
            200,
            {"choices": [{"message": {"content": "Grounded test reply."}}]},
        )

    monkeypatch.setattr(assistant_service.httpx, "post", fake_post)

    with TestClient(main.app) as client:
        _upload_sample_dataset(client)

        c1 = client.post(
            "/api/v1/assistant/chat",
            json={"message": "First checkout timeout question", "use_web_search": False},
        ).json()

        created2 = client.post("/api/v1/assistant/conversations").json()
        c2 = client.post(
            "/api/v1/assistant/chat",
            json={
                "conversation_id": created2["id"],
                "message": "Second battery delay question",
                "use_web_search": False,
            },
        ).json()

        created3 = client.post("/api/v1/assistant/conversations").json()
        convs = client.get("/api/v1/assistant/conversations").json()["conversations"]
        ids = [c["id"] for c in convs]
        assert len(ids) == 3
        assert c1["id"] in ids and c2["id"] in ids and created3["id"] in ids

        filtered = client.get(
            "/api/v1/assistant/conversations", params={"q": "battery"}
        ).json()["conversations"]
        assert len(filtered) == 1
        assert filtered[0]["id"] == c2["id"]

        created3_reset = client.post("/api/v1/assistant/conversations").json()
        assert created3_reset["id"] == created3["id"]
