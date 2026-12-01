"""Hybrid Analyst + Evidence-Verified RAG AI Assistant powered by Qwen3.5-9B + Tavily Web Search."""

from __future__ import annotations

import json
import os
import re
import uuid
from collections import Counter
from datetime import datetime, timezone
from typing import Any

import httpx

from .. import config
from ..config import (
    DEFAULT_HF_LLM_MODEL,
    DEFAULT_HF_ROUTER_URL,
    DEFAULT_TAVILY_API_URL,
    load_local_env,
    mask_secret,
)
from ..database import (
    fetch_latest_dataset,
    fetch_workspace_settings,
    get_connection,
    save_workspace_settings,
)
from ..nlp.aspect_sentiment import summarize_absa_records
from .analytics_service import try_parse_dt
from .business_knowledge_service import (
    detect_conversational_rule_proposal,
    format_knowledge_prompt_block,
)
from .search_service import run_semantic_search

# Legacy module global kept for pytest monkeypatching compatibility.
ENV_PATH = config.ENV_PATH

_THINK_BLOCK_RE = re.compile(r"<think>.*?</think>\s*", re.DOTALL | re.IGNORECASE)
_THINK_OPEN_RE = re.compile(r"<think>.*$", re.DOTALL | re.IGNORECASE)
_FB_ID_RE = re.compile(r"\bFB-\d+\b")

_FOLLOW_UP_RE = re.compile(
    r"\b(it|that|those|them|these|they|this|second|first|third|more detail|elaborate|examples|what about|how about|why so)\b",
    re.IGNORECASE,
)
_QUANT_INTENT_RE = re.compile(
    r"\b(how many|count|total|percentage|percent|average|avg|rating|stars|trend|increasing|decreasing|over time|breakdown|distribution|by source|by category|cluster|compare|worst|top issue)\b",
    re.IGNORECASE,
)


def get_llm_runtime_config(workspace_id: str = config.DEFAULT_WORKSPACE_ID) -> dict[str, str]:
    """Resolve active Hugging Face LLM & Tavily Web Search credentials and URLs."""
    load_local_env()
    ws_settings = fetch_workspace_settings(workspace_id)
    default_settings = (
        fetch_workspace_settings(config.DEFAULT_WORKSPACE_ID)
        if workspace_id != config.DEFAULT_WORKSPACE_ID
        else ws_settings
    )
    token = str(
        ws_settings.get("hf_api_token")
        or default_settings.get("hf_api_token")
        or os.environ.get("HF_API_TOKEN")
        or ""
    ).strip()
    model = str(
        ws_settings.get("hf_llm_model")
        or default_settings.get("hf_llm_model")
        or os.environ.get("HF_LLM_MODEL")
        or DEFAULT_HF_LLM_MODEL
    ).strip()
    router_url = str(
        ws_settings.get("hf_router_url")
        or default_settings.get("hf_router_url")
        or os.environ.get("HF_ROUTER_URL")
        or DEFAULT_HF_ROUTER_URL
    ).strip()
    tavily_key = str(
        ws_settings.get("tavily_api_key")
        or default_settings.get("tavily_api_key")
        or os.environ.get("TAVILY_API_KEY")
        or ""
    ).strip()
    tavily_url = str(
        ws_settings.get("tavily_api_url")
        or default_settings.get("tavily_api_url")
        or os.environ.get("TAVILY_API_URL")
        or DEFAULT_TAVILY_API_URL
    ).strip()
    return {
        "api_key": token,
        "model": model or DEFAULT_HF_LLM_MODEL,
        "router_url": router_url or DEFAULT_HF_ROUTER_URL,
        "tavily_api_key": tavily_key,
        "tavily_url": tavily_url or DEFAULT_TAVILY_API_URL,
    }


def get_public_llm_status(workspace_id: str = config.DEFAULT_WORKSPACE_ID) -> dict[str, Any]:
    """Return non-secret LLM & web search configuration metadata safe for frontend responses."""
    cfg = get_llm_runtime_config(workspace_id=workspace_id)
    token = cfg["api_key"]
    tavily_key = cfg["tavily_api_key"]
    return {
        "configured": bool(token),
        "masked_api_key": mask_secret(token),
        "model": cfg["model"],
        "endpoint": cfg["router_url"],
        "provider": "Hugging Face Inference Providers",
        "web_search_configured": bool(tavily_key),
        "masked_tavily_key": mask_secret(tavily_key),
        "web_search_provider": "Tavily Web Search",
    }


def update_llm_config(
    *,
    api_key: str | None = None,
    model: str | None = None,
    tavily_api_key: str | None = None,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> dict[str, Any]:
    """Persist updated Hugging Face / Tavily credentials into SQLite settings and .env."""
    settings = fetch_workspace_settings(workspace_id)
    if api_key is not None:
        cleaned_key = api_key.strip()
        if cleaned_key:
            settings["hf_api_token"] = cleaned_key
            os.environ["HF_API_TOKEN"] = cleaned_key
        else:
            settings.pop("hf_api_token", None)
            os.environ.pop("HF_API_TOKEN", None)

    if model is not None and model.strip():
        cleaned_model = model.strip()
        settings["hf_llm_model"] = cleaned_model
        os.environ["HF_LLM_MODEL"] = cleaned_model

    if tavily_api_key is not None:
        cleaned_tavily = tavily_api_key.strip()
        if cleaned_tavily:
            settings["tavily_api_key"] = cleaned_tavily
            os.environ["TAVILY_API_KEY"] = cleaned_tavily
        else:
            settings.pop("tavily_api_key", None)
            os.environ.pop("TAVILY_API_KEY", None)

    save_workspace_settings(settings, workspace_id=workspace_id)
    cfg = get_llm_runtime_config(workspace_id=workspace_id)
    _sync_env_file(
        api_key=cfg["api_key"] or None,
        model=cfg["model"],
        tavily_api_key=cfg["tavily_api_key"] or None,
    )
    return get_public_llm_status(workspace_id=workspace_id)


def _sync_env_file(
    *,
    api_key: str | None,
    model: str,
    tavily_api_key: str | None,
) -> None:
    lines: list[str] = []
    if api_key:
        lines.append(f"HF_API_TOKEN={api_key}")
    lines.append(f"HF_LLM_MODEL={model}")
    lines.append(f"HF_ROUTER_URL={DEFAULT_HF_ROUTER_URL}")
    if tavily_api_key:
        lines.append(f"TAVILY_API_KEY={tavily_api_key}")
    lines.append(f"TAVILY_API_URL={DEFAULT_TAVILY_API_URL}")
    ENV_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")


def test_llm_connection(workspace_id: str = config.DEFAULT_WORKSPACE_ID) -> dict[str, Any]:
    """Check connectivity against both Hugging Face LLM and Tavily Web Search."""
    cfg = get_llm_runtime_config(workspace_id=workspace_id)
    token = cfg["api_key"]
    model = cfg["model"]

    hf_ok = False
    hf_code = 0
    hf_msg = "No Hugging Face API key is configured."
    if token:
        try:
            resp = httpx.post(
                cfg["router_url"],
                headers={"Authorization": f"Bearer {token}"},
                json={
                    "model": model,
                    "messages": [{"role": "user", "content": "Reply OK."}],
                    "max_tokens": 16,
                    "temperature": 0.0,
                },
                timeout=15.0,
            )
            hf_code = resp.status_code
            if resp.status_code == 200:
                hf_ok = True
                hf_msg = f"Connected to {model} successfully."
            else:
                hf_msg = _extract_hf_error_detail(resp)
        except Exception as exc:
            hf_msg = f"Connection error: {exc}"

    web_ok = False
    web_code = 0
    web_msg = "No Tavily API key is configured."
    tavily_key = cfg["tavily_api_key"]
    if tavily_key:
        try:
            w_resp = httpx.post(
                cfg["tavily_url"],
                json={
                    "api_key": tavily_key,
                    "query": "customer feedback analytics benchmark",
                    "search_depth": "basic",
                    "max_results": 1,
                    "include_answer": False,
                },
                timeout=12.0,
            )
            web_code = w_resp.status_code
            if w_resp.status_code == 200:
                web_ok = True
                web_msg = "Tavily web search connected successfully."
            else:
                web_msg = _extract_hf_error_detail(w_resp)
        except Exception as exc:
            web_msg = f"Tavily error: {exc}"

    return {
        "ok": hf_ok,
        "status_code": hf_code,
        "model": model,
        "message": hf_msg,
        "web_ok": web_ok,
        "web_status_code": web_code,
        "web_message": web_msg,
    }


def suggested_questions_for_dataset(records: list[dict[str, Any]]) -> list[str]:
    if not records:
        return []
    neg = [r for r in records if r.get("sentiment") == "Negative"]
    cats = Counter(r["category"] for r in (neg or records))
    top_cat = cats.most_common(1)[0][0]
    clusters = Counter(r.get("cluster_label") for r in (neg or records) if r.get("cluster_label"))
    cluster_hint = clusters.most_common(1)[0][0] if clusters else top_cat
    return [
        "What are the biggest customer complaints?",
        "Which product aspects have the most negative sentiment?",
        f"Why are customers complaining about {cluster_hint}?",
        "What issues should we prioritize first based on our business goals?",
    ]


def _has_user_messages(messages: list[dict[str, Any]]) -> bool:
    return any(str(m.get("role", "")).lower() == "user" for m in messages)


def list_conversations(
    records: list[dict[str, Any]],
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    search: str | None = None,
) -> list[dict[str, Any]]:
    """Return full searchable conversation history isolated to one seller workspace."""
    with get_connection() as conn:
        if search and search.strip():
            q = f"%{search.strip()}%"
            rows = conn.execute(
                """
                SELECT * FROM chat_conversations
                WHERE workspace_id = ? AND (title LIKE ? OR messages_json LIKE ? OR summary_text LIKE ?)
                ORDER BY updated_at DESC
                """,
                (workspace_id, q, q, q),
            ).fetchall()
        else:
            rows = conn.execute(
                """
                SELECT * FROM chat_conversations
                WHERE workspace_id = ?
                ORDER BY updated_at DESC
                """,
                (workspace_id,),
            ).fetchall()

    if rows:
        return [
            {
                "id": r["id"],
                "workspace_id": r["workspace_id"],
                "dataset_id": r["dataset_id"],
                "title": r["title"],
                "updated_at": r["updated_at"],
                "summary": r["summary_text"] if "summary_text" in r.keys() else "",
                "messages": json.loads(r["messages_json"]),
            }
            for r in rows
        ]

    if search and search.strip():
        return []

    if not records:
        return []

    latest_ds = fetch_latest_dataset(workspace_id=workspace_id)
    cfg = get_llm_runtime_config(workspace_id=workspace_id)
    now = datetime.now(timezone.utc).isoformat()
    web_label = " + Tavily Web Search" if cfg["tavily_api_key"] else ""
    domain_lbl = (
        f" ({latest_ds.get('detected_domain', 'General')} · {latest_ds.get('detected_subdomain', '')})"
        if latest_ds
        else ""
    )
    welcome = {
        "id": f"conv-{uuid.uuid4().hex[:8]}",
        "workspace_id": workspace_id,
        "dataset_id": latest_ds["id"] if latest_ds else None,
        "title": "Dataset Analysis Thread",
        "updated_at": now,
        "summary": "",
        "messages": [
            {
                "id": f"msg-{uuid.uuid4().hex[:8]}",
                "role": "assistant",
                "content": (
                    f"Your workspace dataset ({len(records)} processed records{domain_lbl}) is ready for analysis with **{cfg['model']}**{web_label}. "
                    "Ask questions about complaints, counts, ratings, recurring clusters, or teach me your business rules and constraints."
                ),
                "timestamp": now,
                "citations": [],
                "web_sources": [],
                "suggested_follow_ups": suggested_questions_for_dataset(records),
                "model": cfg["model"],
                "llm_mode": "ready",
            }
        ],
    }
    _save_conversation(welcome)
    return [welcome]


def create_conversation(
    records: list[dict[str, Any]],
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    dataset_id: str | None = None,
) -> dict[str, Any]:
    existing = list_conversations(records, workspace_id=workspace_id)
    latest_ds = fetch_latest_dataset(workspace_id=workspace_id, dataset_id=dataset_id)
    cfg = get_llm_runtime_config(workspace_id=workspace_id)
    now = datetime.now(timezone.utc).isoformat()
    web_label = " + Tavily Web Search" if cfg["tavily_api_key"] else ""

    reuse_id = None
    if existing and not _has_user_messages(existing[0].get("messages", [])):
        reuse_id = existing[0]["id"]

    conv = {
        "id": reuse_id or f"conv-{uuid.uuid4().hex[:8]}",
        "workspace_id": workspace_id,
        "dataset_id": latest_ds["id"] if latest_ds else None,
        "title": "New Conversation",
        "updated_at": now,
        "summary": "",
        "messages": [
            {
                "id": f"msg-{uuid.uuid4().hex[:8]}",
                "role": "assistant",
                "content": (
                    f"Started a new workspace thread grounded on {len(records)} records (model: **{cfg['model']}**{web_label})."
                ),
                "timestamp": now,
                "citations": [],
                "web_sources": [],
                "suggested_follow_ups": suggested_questions_for_dataset(records),
                "model": cfg["model"],
                "llm_mode": "ready",
            }
        ],
        "llm_status": get_public_llm_status(workspace_id=workspace_id),
    }
    _save_conversation(conv)
    return conv


def delete_conversation(
    conversation_id: str,
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> bool:
    with get_connection() as conn:
        cur = conn.execute(
            "DELETE FROM chat_conversations WHERE id = ? AND workspace_id = ?",
            (conversation_id, workspace_id),
        )
        conn.commit()
        return cur.rowcount > 0


def _rewrite_follow_up_query(
    prompt: str,
    history: list[dict[str, Any]],
) -> str:
    """Resolve pronouns and ordinal follow-ups against recent user/assistant turns."""
    clean = prompt.strip()
    if not history or (len(clean.split()) > 10 and not _FOLLOW_UP_RE.search(clean)):
        return clean

    prior_user_msgs = [
        str(m.get("content") or "").strip()
        for m in history[-6:]
        if m.get("role") == "user" and m.get("content")
    ]
    prior_assistant_msgs = [
        str(m.get("content") or "").strip()
        for m in history[-4:]
        if m.get("role") == "assistant" and m.get("content")
    ]

    context_hints: list[str] = []
    if prior_user_msgs:
        context_hints.append(prior_user_msgs[-1][:140])
    if prior_assistant_msgs:
        # Extract bold topic/category names from previous assistant response.
        bold_terms = re.findall(r"\*\*([^*]{3,45})\*\*", prior_assistant_msgs[-1])
        cleaned_terms = [
            b for b in bold_terms
            if not b.lower().startswith(("internal dataset", "web context", "live web", "verified evidence", "ai hypothesis"))
        ]
        if cleaned_terms:
            context_hints.append(" ".join(cleaned_terms[:3]))

    if not context_hints:
        return clean
    return f"{clean} [Context: {' ; '.join(context_hints)}]"


def _run_structured_analytics_tool(
    query: str,
    records: list[dict[str, Any]],
    dataset_meta: dict[str, Any] | None,
) -> dict[str, Any]:
    """Compute exact mathematical counts, ratings, slices & missing-field flags over workspace records."""
    lower = query.lower()
    caps = (dataset_meta or {}).get("capabilities") or {}
    has_valid_dates = bool(
        caps.get("has_valid_dates", True)
        and sum(1 for r in records if try_parse_dt(r.get("submitted_at")) is not None) >= 2
    )
    has_ratings = any(r.get("rating_raw") is not None for r in records)

    # Apply natural slice filters mentioned in query.
    filtered = list(records)
    applied_filters: list[str] = []
    if "negative" in lower or "complaint" in lower:
        if "positive" not in lower:
            filtered = [r for r in filtered if r.get("sentiment") == "Negative"]
            applied_filters.append("sentiment=Negative")
    elif "positive" in lower and "negative" not in lower:
        filtered = [r for r in filtered if r.get("sentiment") == "Positive"]
        applied_filters.append("sentiment=Positive")
    elif "neutral" in lower:
        filtered = [r for r in filtered if r.get("sentiment") == "Neutral"]
        applied_filters.append("sentiment=Neutral")

    if "critical" in lower:
        filtered = [r for r in filtered if r.get("priority") == "Critical"]
        applied_filters.append("priority=Critical")
    elif "high priority" in lower or "high-priority" in lower:
        filtered = [r for r in filtered if r.get("priority") in {"Critical", "High"}]
        applied_filters.append("priority=High/Critical")

    # Match specific category or cluster term if referenced in the question.
    distinct_cats = {r["category"] for r in records if r.get("category")}
    for cat in distinct_cats:
        if len(cat) >= 4 and cat.lower() in lower:
            filtered = [r for r in filtered if r.get("category") == cat]
            applied_filters.append(f"category={cat}")
            break

    total_all = len(records)
    slice_count = len(filtered)
    slice_pct = round((slice_count / max(1, total_all)) * 100, 1)

    rated_slice = [float(r["rating_raw"]) for r in filtered if r.get("rating_raw") is not None]
    scales = [str(r["rating_scale"]) for r in filtered if r.get("rating_scale")]
    avg_rating = round(sum(rated_slice) / len(rated_slice), 2) if rated_slice else None

    cat_dist = Counter(r["category"] for r in filtered).most_common(6)
    cluster_dist = Counter(
        r["cluster_label"] for r in filtered if r.get("cluster_label")
    ).most_common(6)
    source_dist = Counter(r["source"] for r in filtered).most_common(5)

    missing_notices: list[str] = []
    if not has_valid_dates and any(w in lower for w in ("trend", "month", "week", "november", "december", "over time", "date", "yesterday", "last week")):
        missing_notices.append("Date-based trend unavailable: this dataset has no valid timestamps.")
    if not has_ratings and any(w in lower for w in ("rating", "star", "score")):
        missing_notices.append("Numeric star ratings unavailable: this dataset does not include a ratings column.")

    return {
        "triggered": bool(_QUANT_INTENT_RE.search(lower) or applied_filters),
        "applied_filters": applied_filters,
        "matched_count": slice_count,
        "dataset_total": total_all,
        "matched_share_percent": slice_pct,
        "has_valid_dates": has_valid_dates,
        "has_ratings": has_ratings,
        "avg_rating_raw": avg_rating,
        "rating_scale": scales[0] if scales else None,
        "top_categories": cat_dist,
        "top_clusters": cluster_dist,
        "top_sources": source_dist,
        "missing_notices": missing_notices,
        "sample_ids": [r["id"] for r in filtered[:8]],
        "sample_records": filtered[:6],
    }


def _select_cluster_diverse_records(
    retrieved_items: list[dict[str, Any]],
    all_records: list[dict[str, Any]],
    *,
    limit: int = 8,
) -> list[dict[str, Any]]:
    """Combine top semantic matches with representative complaints from distinct clusters."""
    seen_ids: set[str] = set()
    chosen: list[dict[str, Any]] = []
    for item in retrieved_items:
        if item["id"] not in seen_ids:
            chosen.append(item)
            seen_ids.add(item["id"])
        if len(chosen) >= 6:
            break

    neg_pool = [r for r in all_records if r.get("sentiment") == "Negative"]
    used_clusters = {r.get("cluster_id") for r in chosen if r.get("cluster_id") is not None}
    for r in neg_pool:
        if len(chosen) >= limit:
            break
        cid = r.get("cluster_id")
        if cid is not None and cid not in used_clusters and r["id"] not in seen_ids:
            chosen.append(r)
            seen_ids.add(r["id"])
            used_clusters.add(cid)

    return chosen[:limit]


def answer_question(
    *,
    conversation_id: str | None,
    prompt: str,
    records: list[dict[str, Any]],
    use_web_search: bool = True,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> dict[str, Any]:
    if not records:
        raise ValueError(
            "Upload a feedback dataset first before asking the AI Assistant."
        )

    conversations = list_conversations(records, workspace_id=workspace_id)
    conv = next(
        (c for c in conversations if c["id"] == conversation_id),
        conversations[0],
    )

    now = datetime.now(timezone.utc).isoformat()
    clean_prompt = prompt.strip()
    user_msg = {
        "id": f"user-{uuid.uuid4().hex[:8]}",
        "role": "user",
        "content": clean_prompt,
        "timestamp": now,
        "citations": [],
        "web_sources": [],
        "suggested_follow_ups": [],
    }

    standalone_query = _rewrite_follow_up_query(clean_prompt, conv.get("messages", []))
    latest_ds = fetch_latest_dataset(workspace_id=workspace_id)

    sql_stats = _run_structured_analytics_tool(standalone_query, records, latest_ds)
    retrieved = run_semantic_search(
        query=standalone_query,
        records=records,
        workspace_id=workspace_id,
        min_similarity=0.06,
        top_k=8,
    )
    retrieved_items = _select_cluster_diverse_records(
        [r["feedback"] for r in retrieved],
        records,
        limit=8,
    )
    if sql_stats["applied_filters"] and sql_stats["sample_records"]:
        # Ensure slice evidence IDs appear alongside semantic matches.
        seen_ev = {r["id"] for r in retrieved_items}
        for sr in sql_stats["sample_records"][:4]:
            if sr["id"] not in seen_ev:
                retrieved_items.append(sr)
                seen_ev.add(sr["id"])

    valid_record_ids = {r["id"] for r in records}
    proposed_rule = detect_conversational_rule_proposal(clean_prompt)

    cfg = get_llm_runtime_config(workspace_id=workspace_id)
    web_sources: list[dict[str, Any]] = []
    web_answer: str | None = None
    web_error_note: str | None = None

    if use_web_search and cfg["tavily_api_key"]:
        web_query = _build_web_query(standalone_query, records)
        web_sources, web_answer, web_error_note = _search_tavily_web(
            query=web_query,
            api_key=cfg["tavily_api_key"],
            tavily_url=cfg["tavily_url"],
        )

    reply: dict[str, Any] | None = None
    fallback_note: str | None = None

    if cfg["api_key"]:
        rag_context = _build_rag_context(
            records,
            retrieved_items,
            workspace_id=workspace_id,
            dataset_meta=latest_ds,
            sql_stats=sql_stats,
            conv_summary=conv.get("summary") or "",
            web_sources=web_sources,
            web_answer=web_answer,
        )
        llm_text, err_note = _call_huggingface_qwen(
            prompt=clean_prompt,
            history=conv.get("messages", []),
            rag_context=rag_context,
            api_key=cfg["api_key"],
            model=cfg["model"],
            router_url=cfg["router_url"],
        )
        if llm_text:
            mentioned_ids = [
                fb_id for fb_id in _FB_ID_RE.findall(llm_text) if fb_id in valid_record_ids
            ]
            fallback_ids = [item["id"] for item in retrieved_items[:4]]
            citations = list(dict.fromkeys([*mentioned_ids, *fallback_ids]))[:6]
            reply = {
                "id": f"assistant-{uuid.uuid4().hex[:8]}",
                "role": "assistant",
                "content": llm_text,
                "timestamp": datetime.now(timezone.utc).isoformat(),
                "citations": citations,
                "web_sources": web_sources,
                "suggested_follow_ups": suggested_questions_for_dataset(records)[:2],
                "model": cfg["model"],
                "llm_mode": "huggingface",
                "llm_status_note": web_error_note,
                "proposed_knowledge_rule": proposed_rule,
            }
        else:
            fallback_note = err_note
    else:
        fallback_note = (
            "Hugging Face API key is not configured; answered using local Hybrid SQL+Semantic RAG fallback."
        )

    if reply is None:
        reply = _build_grounded_rag_reply(
            clean_prompt,
            records,
            workspace_id=workspace_id,
            retrieved_items=retrieved_items,
            sql_stats=sql_stats,
            proposed_rule=proposed_rule,
            web_sources=web_sources,
            web_answer=web_answer,
        )
        notes = [n for n in (fallback_note, web_error_note) if n]
        reply["model"] = cfg["model"]
        reply["llm_mode"] = "local_rag_fallback"
        reply["llm_status_note"] = " | ".join(notes) if notes else None

    if conv["title"] == "New Conversation":
        conv["title"] = (
            clean_prompt[:36] + "..." if len(clean_prompt) > 36 else clean_prompt
        )
    conv["updated_at"] = reply["timestamp"]
    conv["messages"].extend([user_msg, reply])
    conv["summary"] = _condense_conversation_summary(conv["messages"])
    _save_conversation(conv)
    return {
        **conv,
        "llm_status": get_public_llm_status(workspace_id=workspace_id),
    }


def _condense_conversation_summary(messages: list[dict[str, Any]]) -> str:
    user_qs = [
        str(m.get("content") or "").strip()[:80]
        for m in messages
        if m.get("role") == "user"
    ]
    if len(user_qs) <= 2:
        return ""
    return "Earlier topics discussed: " + " | ".join(user_qs[:-1][-4:])


def _build_web_query(prompt: str, records: list[dict[str, Any]]) -> str:
    lower = prompt.lower()
    needs_domain = any(
        term in lower
        for term in ("our dataset", "these reviews", "these feedbacks", "our product", "our users")
    ) or len(prompt.split()) < 5
    if not needs_domain or not records:
        return prompt[:350]
    top_cat = Counter(r["category"] for r in records).most_common(1)[0][0]
    if top_cat.lower() in lower or top_cat == "General Feedback":
        return prompt[:350]
    return f"{prompt} ({top_cat})"[:350]


def _search_tavily_web(
    *,
    query: str,
    api_key: str,
    tavily_url: str,
) -> tuple[list[dict[str, Any]], str | None, str | None]:
    try:
        resp = httpx.post(
            tavily_url,
            json={
                "api_key": api_key,
                "query": query,
                "search_depth": "basic",
                "max_results": 4,
                "include_answer": True,
            },
            timeout=15.0,
        )
    except Exception as exc:
        return [], None, f"Tavily web search error: {exc}"

    if resp.status_code != 200:
        detail = _extract_hf_error_detail(resp)
        return [], None, f"Tavily API returned HTTP {resp.status_code}: {detail}"

    try:
        payload = resp.json()
        raw_results = payload.get("results") or []
        sources: list[dict[str, Any]] = []
        for item in raw_results[:4]:
            url = str(item.get("url") or "").strip()
            if not url:
                continue
            title = str(item.get("title") or url).strip()
            snippet = str(item.get("content") or "").strip()[:280]
            sources.append({"title": title, "url": url, "snippet": snippet})
        answer = str(payload.get("answer") or "").strip() or None
        return sources, answer, None
    except Exception as exc:
        return [], None, f"Could not parse Tavily response: {exc}"


def _build_rag_context(
    records: list[dict[str, Any]],
    retrieved_items: list[dict[str, Any]],
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    dataset_meta: dict[str, Any] | None = None,
    sql_stats: dict[str, Any] | None = None,
    conv_summary: str = "",
    web_sources: list[dict[str, Any]] | None = None,
    web_answer: str | None = None,
) -> str:
    total = len(records)
    pos = sum(1 for r in records if r["sentiment"] == "Positive")
    neg = sum(1 for r in records if r["sentiment"] == "Negative")
    neu = sum(1 for r in records if r["sentiment"] == "Neutral")
    crit = sum(1 for r in records if r["priority"] == "Critical")
    high = sum(1 for r in records if r["priority"] == "High")

    top_cats = ", ".join(
        f"{cat} ({cnt})"
        for cat, cnt in Counter(r["category"] for r in records).most_common(6)
    )
    top_clusters = ", ".join(
        f"{clbl} ({cnt})"
        for clbl, cnt in Counter(
            r.get("cluster_label") for r in records if r.get("cluster_label")
        ).most_common(5)
    ) or "Not clustered yet"

    absa = summarize_absa_records(records, workspace_id=workspace_id)
    aspect_lines = [
        (
            f"- {a['aspect']}: {a['total_mentions']} mentions "
            f"(+{a['positive']} pos, ~{a['neutral']} neu, -{a['negative']} neg, "
            f"avg ML score {a['avg_score']:+.2f})"
        )
        for a in absa.get("aspects", [])[:6]
    ]
    aspect_block = "\n".join(aspect_lines) if aspect_lines else "- No aspect summaries yet."

    evidence_pool = retrieved_items or records[:6]
    evidence_lines: list[str] = []
    for rec in evidence_pool[:8]:
        aspects_str = ", ".join(
            f"{a['aspect']}={a['sentiment']}"
            for a in (rec.get("aspect_sentiments") or [])[:3]
        )
        aspect_suffix = f" | Aspects: {aspects_str}" if aspects_str else ""
        rating_suffix = (
            f" | Rating: {rec['rating_raw']} ({rec.get('rating_scale', '')})"
            if rec.get("rating_raw") is not None
            else ""
        )
        cluster_suffix = f" | Cluster: {rec['cluster_label']}" if rec.get("cluster_label") else ""
        snippet = str(rec.get("text") or rec.get("cleaned_text") or "")[:240]
        evidence_lines.append(
            f"[{rec['id']}] ({rec['sentiment']} | {rec['category']} | {rec['priority']} | {rec['source']}{rating_suffix}{cluster_suffix}{aspect_suffix}): \"{snippet}\""
        )

    sql_section = ""
    if sql_stats:
        notices = "\n".join(f"  * ALERT: {n}" for n in sql_stats.get("missing_notices", []))
        sql_section = (
            "\n\nEXACT SQL/AGGREGATE ANALYTICS MATCH:\n"
            f"- Applied filters: {sql_stats.get('applied_filters') or 'None (full active dataset)'}\n"
            f"- Matching records: {sql_stats['matched_count']} of {sql_stats['dataset_total']} ({sql_stats['matched_share_percent']}%)\n"
            f"- Has valid dates: {sql_stats['has_valid_dates']} | Has ratings: {sql_stats['has_ratings']}\n"
            + (
                f"- Average rating in slice: {sql_stats['avg_rating_raw']} (scale: {sql_stats.get('rating_scale')})\n"
                if sql_stats.get("avg_rating_raw") is not None
                else ""
            )
            + f"- Slice top categories: {sql_stats.get('top_categories', [])[:4]}\n"
            + f"- Slice top clusters: {sql_stats.get('top_clusters', [])[:4]}\n"
            + (notices + "\n" if notices else "")
        )

    web_section = ""
    if web_answer or web_sources:
        web_lines: list[str] = []
        if web_answer:
            web_lines.append(f"Summary: {web_answer}")
        for idx, src in enumerate(web_sources or [], start=1):
            web_lines.append(f"[W{idx}] {src['title']} ({src['url']}): {src['snippet']}")
        web_section = "\n\nLIVE WEB SEARCH RESULTS (Tavily):\n" + "\n".join(web_lines)

    domain_info = (
        f"{dataset_meta.get('detected_domain', 'General')} / {dataset_meta.get('detected_subdomain', 'Customer Feedback')}"
        if dataset_meta
        else "General"
    )
    caps = (dataset_meta or {}).get("capabilities") or {}

    return (
        f"DATASET OVERVIEW:\n"
        f"- Domain: {domain_info} | Total records: {total}\n"
        f"- Data capabilities: has_valid_dates={caps.get('has_valid_dates', True)}, has_ratings={caps.get('has_ratings', False)} (scale={caps.get('rating_scale')})\n"
        f"- Sentiment breakdown: Positive {pos} ({round(pos / max(1, total) * 100, 1)}%), "
        f"Negative {neg} ({round(neg / max(1, total) * 100, 1)}%), "
        f"Neutral {neu} ({round(neu / max(1, total) * 100, 1)}%)\n"
        f"- Priority alerts: {crit} Critical, {high} High\n"
        f"- Top categories: {top_cats}\n"
        f"- Recurring semantic clusters: {top_clusters}\n"
        + (f"- Prior conversation context: {conv_summary}\n" if conv_summary else "")
        + f"\nSELLER BUSINESS KNOWLEDGE PLAYBOOK:\n{format_knowledge_prompt_block(workspace_id)}"
        + sql_section
        + f"\n\nML ASPECT-BASED SENTIMENT SUMMARY:\n{aspect_block}\n\n"
        f"TOP SEMANTICALLY RETRIEVED FEEDBACK RECORDS:\n"
        + "\n".join(evidence_lines)
        + web_section
    )


def _call_huggingface_qwen(
    *,
    prompt: str,
    history: list[dict[str, Any]],
    rag_context: str,
    api_key: str,
    model: str,
    router_url: str,
    system_prompt: str | None = None,
    max_tokens: int = 750,
) -> tuple[str | None, str | None]:
    """Query Qwen/Qwen3.5-9B via Hugging Face Router chat completions API."""
    resolved_system_prompt = system_prompt or (
        "You are the Feedback Intelligence AI Analyst powered by Qwen 3.5 9B with live web access. "
        "STRICT GROUNDING RULES: "
        "1) Cite only exact statistics from DATASET OVERVIEW / EXACT SQL ANALYTICS and actual review IDs like FB-1001 from RETRIEVED RECORDS. "
        "2) Respect the SELLER BUSINESS KNOWLEDGE PLAYBOOK (goals, policies, and operational constraints). "
        "3) Explicitly separate Verified Customer Evidence (FB-xxxx) from Live Web Context ([W1], [W2]) and AI Hypotheses (mark interpretations clearly as 'AI Hypothesis:'). "
        "4) If has_valid_dates=False or has_ratings=False and the user asks about trends/ratings, explicitly state the dataset lacks those fields instead of inventing numbers."
    )

    messages: list[dict[str, str]] = [
        {"role": "system", "content": resolved_system_prompt}
    ]
    for msg in history[-6:]:
        role = msg.get("role")
        content = str(msg.get("content") or "").strip()
        if role in {"user", "assistant"} and content:
            messages.append({"role": role, "content": content[:600]})

    user_content = (
        f"{rag_context}\n\nUSER QUESTION:\n{prompt}" if rag_context else prompt
    )
    messages.append({"role": "user", "content": user_content})

    try:
        resp = httpx.post(
            router_url,
            headers={"Authorization": f"Bearer {api_key}"},
            json={
                "model": model,
                "messages": messages,
                "temperature": 0.22,
                "max_tokens": max_tokens,
            },
            timeout=35.0,
        )
    except Exception as exc:
        return None, f"Hugging Face request failed ({exc}); answered with local RAG fallback."

    if resp.status_code != 200:
        detail = _extract_hf_error_detail(resp)
        return (
            None,
            f"Hugging Face API returned HTTP {resp.status_code}: {detail} Answered with local RAG fallback.",
        )

    try:
        data = resp.json()
        raw_content = str(data["choices"][0]["message"]["content"]).strip()
        cleaned = _THINK_BLOCK_RE.sub("", raw_content).strip()
        cleaned = _THINK_OPEN_RE.sub("", cleaned).strip()
        if not cleaned:
            return None, "Model returned an empty response; answered with local RAG fallback."
        return cleaned, None
    except Exception as exc:
        return None, f"Could not parse Hugging Face response ({exc}); answered with local RAG fallback."


def _extract_hf_error_detail(resp: httpx.Response) -> str:
    try:
        payload = resp.json()
        err = payload.get("error") or payload.get("detail")
        if isinstance(err, dict):
            return str(err.get("message") or err)
        if err:
            return str(err)
    except Exception:
        pass
    return resp.text[:180].strip() or f"HTTP {resp.status_code}"


def _build_grounded_rag_reply(
    prompt: str,
    records: list[dict[str, Any]],
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    retrieved_items: list[dict[str, Any]] | None = None,
    sql_stats: dict[str, Any] | None = None,
    proposed_rule: dict[str, Any] | None = None,
    web_sources: list[dict[str, Any]] | None = None,
    web_answer: str | None = None,
) -> dict[str, Any]:
    lower = prompt.lower()
    total = len(records)
    neg_records = [r for r in records if r["sentiment"] == "Negative"]
    pos_records = [r for r in records if r["sentiment"] == "Positive"]

    if retrieved_items is None:
        retrieved = run_semantic_search(
            query=prompt,
            records=records,
            workspace_id=workspace_id,
            min_similarity=0.08,
            top_k=5,
        )
        retrieved_items = [r["feedback"] for r in retrieved]
    citations = [item["id"] for item in retrieved_items[:5]]

    missing_notices = (sql_stats or {}).get("missing_notices") or []
    if missing_notices:
        content = "**Insufficient Dataset Fields:**\n" + "\n".join(f"• {m}" for m in missing_notices)
    elif sql_stats and sql_stats.get("triggered") and ("how many" in lower or "count" in lower or "average" in lower or "rating" in lower or "percent" in lower):
        rating_line = (
            f"\n• **Average Rating:** {sql_stats['avg_rating_raw']} (original scale `{sql_stats.get('rating_scale')}`)"
            if sql_stats.get("avg_rating_raw") is not None
            else ""
        )
        cat_str = ", ".join(f"{c} ({n})" for c, n in sql_stats.get("top_categories", [])[:4]) or "N/A"
        evidence = "\n".join(
            f"• **{r['id']}**: \"{r['text'][:120]}\"" for r in (sql_stats.get("sample_records") or retrieved_items)[:3]
        )
        content = (
            f"**Verified Dataset Metrics:**\n"
            f"• **Matched Records:** {sql_stats['matched_count']} of {total} ({sql_stats['matched_share_percent']}%){rating_line}\n"
            f"• **Top Categories in Slice:** {cat_str}\n\n"
            f"**Sample Customer Evidence:**\n{evidence}"
        )
        citations = [r["id"] for r in (sql_stats.get("sample_records") or retrieved_items)[:4]]
    elif "complaint" in lower or "biggest" in lower or "unhappy" in lower or "problem" in lower:
        cat_counts = Counter(r["category"] for r in (neg_records or records))
        lines = []
        for cat, cnt in cat_counts.most_common(4):
            base = len(neg_records) or total
            pct = round((cnt / base) * 100, 1)
            sample = next((r["text"] for r in (neg_records or records) if r["category"] == cat), "")
            lines.append(f"• **{cat} ({cnt} records · {pct}%):** \"{sample[:115]}...\"")
        content = (
            f"**Verified Customer Evidence ({len(neg_records)} negative out of {total} records):**\n\n"
            + "\n".join(lines)
        )
        if not citations:
            citations = [r["id"] for r in (neg_records or records)[:3]]
    elif "aspect" in lower:
        absa = summarize_absa_records(records, workspace_id=workspace_id)
        top_aspects = absa.get("aspects", [])[:5]
        lines = [
            f"• **{a['aspect']}** — {a['total_mentions']} mentions (+{a['positive']} / ~{a['neutral']} / -{a['negative']}, avg ML score {a['avg_score']:+.2f})"
            for a in top_aspects
        ]
        content = (
            f"**ML Aspect-Based Sentiment across {total} records:**\n\n"
            + ("\n".join(lines) if lines else "No aspect mentions extracted yet.")
        )
    elif "prioritize" in lower or "roadmap" in lower or "fix" in lower or "goal" in lower:
        crit = [r for r in records if r["priority"] in {"Critical", "High"}]
        cat_counts = Counter(r["category"] for r in (crit or neg_records or records))
        steps = [
            f"{i + 1}. **{cat}** — {cnt} high/critical priority records"
            for i, (cat, cnt) in enumerate(cat_counts.most_common(4))
        ]
        kb_block = format_knowledge_prompt_block(workspace_id)
        content = (
            f"**Priority Ranking across {total} records:**\n\n"
            + "\n".join(steps)
            + f"\n\n**Business Knowledge Considered:**\n{kb_block}"
        )
        if not citations:
            citations = [r["id"] for r in (crit or records)[:3]]
    else:
        top_cats = Counter(r["category"] for r in (retrieved_items or records)).most_common(3)
        cat_str = ", ".join(f"{c} ({n})" for c, n in top_cats)
        evidence = "\n".join(
            f"• **{r['id']}** ({r['sentiment']}, {r['category']}): \"{r['text'][:130]}\""
            for r in (retrieved_items or records)[:3]
        )
        content = (
            f"Across {total} processed records ({len(pos_records)} positive, {len(neg_records)} negative), "
            f"your query aligns most closely with {cat_str}.\n\n"
            f"**Verified Customer Evidence:**\n{evidence}"
        )
        if not citations:
            citations = [r["id"] for r in records[:3]]

    if proposed_rule:
        content += (
            f"\n\n**Business Knowledge Suggestion:** Detected a {proposed_rule['label']} rule "
            f"(\"*{proposed_rule['text']}*\"). Click **Save to Playbook** to store it in your workspace."
        )

    if web_answer or web_sources:
        web_bullets = []
        if web_answer:
            web_bullets.append(web_answer)
        for idx, src in enumerate(web_sources or [], start=1):
            web_bullets.append(f"• **[W{idx}] {src['title']}** — {src['snippet'][:140]} ({src['url']})")
        content += "\n\n**Live Web Context (Tavily):**\n" + "\n".join(web_bullets)

    return {
        "id": f"assistant-{uuid.uuid4().hex[:8]}",
        "role": "assistant",
        "content": content,
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "citations": citations,
        "web_sources": web_sources or [],
        "suggested_follow_ups": suggested_questions_for_dataset(records)[:2],
        "proposed_knowledge_rule": proposed_rule,
    }


def _save_conversation(conv: dict[str, Any]) -> None:
    ws_id = conv.get("workspace_id") or config.DEFAULT_WORKSPACE_ID
    with get_connection() as conn:
        conn.execute(
            """
            INSERT INTO chat_conversations (id, workspace_id, dataset_id, title, updated_at, messages_json, summary_text)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                workspace_id = excluded.workspace_id,
                dataset_id = COALESCE(excluded.dataset_id, chat_conversations.dataset_id),
                title = excluded.title,
                updated_at = excluded.updated_at,
                messages_json = excluded.messages_json,
                summary_text = excluded.summary_text
            """,
            (
                conv["id"],
                ws_id,
                conv.get("dataset_id"),
                conv["title"],
                conv["updated_at"],
                json.dumps(conv["messages"]),
                conv.get("summary", ""),
            ),
        )
        conn.commit()
