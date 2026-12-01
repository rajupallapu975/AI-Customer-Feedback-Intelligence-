from __future__ import annotations

import json
import sys
from pathlib import Path

import httpx

BACKEND_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BACKEND_DIR))

from app.services import assistant_service, recommendations_service  # noqa: E402


def _sample_records() -> list[dict]:
    return [
        {
            "id": "FB-2001",
            "text": "The phone heats up while gaming and throttles frame rate.",
            "cleaned_text": "The phone heats up while gaming and throttles frame rate.",
            "sentiment": "Negative",
            "priority": "Critical",
            "vader_compound": -0.78,
            "category": "Phone Heating",
            "key_phrases": ["heats up", "while gaming"],
            "aspect_sentiments": [
                {"aspect": "Heating", "sentiment": "Negative", "confidence": 0.91, "score": -0.82, "evidence": "heats up while gaming"}
            ],
            "submitted_at": "2026-11-28T10:00:00Z",
        },
        {
            "id": "FB-2002",
            "text": "Device overheats badly when charging or playing games.",
            "cleaned_text": "Device overheats badly when charging or playing games.",
            "sentiment": "Negative",
            "priority": "High",
            "vader_compound": -0.72,
            "category": "Phone Heating",
            "key_phrases": ["overheats badly", "playing games"],
            "aspect_sentiments": [
                {"aspect": "Heating", "sentiment": "Negative", "confidence": 0.89, "score": -0.77, "evidence": "overheats badly"}
            ],
            "submitted_at": "2026-11-29T10:00:00Z",
        },
        {
            "id": "FB-2003",
            "text": "Display looks very crisp in sunlight.",
            "cleaned_text": "Display looks very crisp in sunlight.",
            "sentiment": "Positive",
            "priority": "Low",
            "vader_compound": 0.74,
            "category": "Display Quality",
            "key_phrases": ["very crisp"],
            "aspect_sentiments": [],
            "submitted_at": "2026-11-29T11:00:00Z",
        },
    ]


def test_recommendations_use_qwen_structured_json_when_available(monkeypatch) -> None:
    captured_payload: dict = {}

    class _FakeResp:
        status_code = 200

        def json(self) -> dict:
            payload = [
                {
                    "problem": "Phone Heating",
                    "evidence": "2 negative complaints out of 2 total (100.0% negative).",
                    "observed_complaints": "Users report overheating during gaming and charging (FB-2001, FB-2002).",
                    "ai_hypothesis_impact": "Hypothesis: thermal throttling during peak load may trigger dissatisfaction.",
                    "recommended_investigation": "Audit sustained-load SoC temperatures across gaming & charging.",
                    "suggested_actions": [
                        "Profile thermal throttling profiles during gaming.",
                        "Inspect battery charging current thermal handoffs.",
                    ],
                    "priority": "Critical",
                    "metric_to_monitor": "Share of negative reviews mentioning Heating.",
                }
            ]
            return {
                "choices": [
                    {"message": {"content": f"<think>internal</think>{json.dumps(payload)}"}}
                ]
            }

    def fake_post(url, headers=None, json=None, timeout=None):
        captured_payload.update(json or {})
        return _FakeResp()

    monkeypatch.setattr(assistant_service.httpx, "post", fake_post)

    res = recommendations_service.generate_business_recommendations(
        _sample_records(), date_range="all", dataset_name="phones.csv"
    )
    assert res["has_data"] is True
    assert res["generation_mode"] == "qwen_llm"
    assert res["model"] == "Qwen/Qwen3.5-9B"
    assert len(res["recommendations"]) == 1
    rec = res["recommendations"][0]
    assert rec["problem"] == "Phone Heating"
    assert rec["citations"] == ["FB-2001", "FB-2002"]
    assert "FB-2003" not in str(captured_payload["messages"][-1]["content"]) or "top_problems" in captured_payload["messages"][-1]["content"]
    # Compact payload check: should summarize top_problems rather than dumping all records blindly
    assert "top_problems" in captured_payload["messages"][-1]["content"]


def test_recommendations_fallback_gracefully_on_hf_402(monkeypatch) -> None:
    def fake_post(url, headers=None, json=None, timeout=None):
        return httpx.Response(
            402,
            json={"error": "You have depleted your monthly included credits."},
        )

    monkeypatch.setattr(assistant_service.httpx, "post", fake_post)

    res = recommendations_service.generate_business_recommendations(
        _sample_records(), date_range="all", dataset_name="phones.csv"
    )
    assert res["has_data"] is True
    assert res["generation_mode"] == "structured_evidence_fallback"
    assert "402" in (res["notice"] or "")
    assert len(res["recommendations"]) == 1
    rec = res["recommendations"][0]
    assert rec["problem"] == "Phone Heating"
    assert rec["negative_count"] == 2
    assert "Hypothesis" in rec["ai_hypothesis_impact"]
    assert len(rec["suggested_actions"]) >= 2
