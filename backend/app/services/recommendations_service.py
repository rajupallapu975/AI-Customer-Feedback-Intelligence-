"""Evidence-grounded business recommendations powered by Qwen3.5-9B, Business Knowledge & Fact/Hypothesis separation."""

from __future__ import annotations

import json
import re
from datetime import datetime, timezone
from typing import Any

from .. import config
from ..database import fetch_latest_dataset
from .analytics_service import (
    compute_dashboard_overview,
    compute_issue_investigation,
    try_parse_dt,
)
from .assistant_service import _call_huggingface_qwen, get_llm_runtime_config
from .business_knowledge_service import (
    evaluate_issue_alignment,
    format_knowledge_prompt_block,
    get_playbook,
)

_JSON_ARRAY_RE = re.compile(r"\[.*\]", re.DOTALL)


def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _heuristic_guidance_for_problem(
    problem: str,
    phrases: list[str],
    top_aspects: list[str],
    *,
    constraints: list[str] | None = None,
) -> tuple[str, str, list[str], str]:
    """Return problem-specific (hypothesis, investigation, actions, metric) respecting constraints."""
    combined = f"{problem} {' '.join(phrases)} {' '.join(top_aspects)}".lower()
    constraints_lower = " ".join(constraints or []).lower()

    if any(k in combined for k in ("heat", "overheat", "thermal", "warm", "gaming")):
        return (
            "Sustained CPU/GPU workload or charging thermal throttling may degrade comfort and trigger negative reviews.",
            "Profile device surface temperatures and SoC throttling curves under sustained load and fast charging.",
            [
                "Audit thermal throttling thresholds and background CPU wake-locks during heavy workloads.",
                "Validate heatsink / vapor-chamber contact and firmware thermal tuning on recent batches.",
                "Publish thermal optimization guidance for demanding usage sessions.",
            ],
            "Weekly negative review share mentioning heating/thermal aspects.",
        )
    if any(k in combined for k in ("battery", "drain", "backup", "charg")):
        return (
            "Shorter-than-expected runtime or slow charging often drives buyer dissatisfaction and early returns.",
            "Compare battery discharge telemetry across firmware builds and inspect charger/cable power negotiation logs.",
            [
                "Identify top background power-draining processes or standby wakeups.",
                "Verify fast-charging handshake tolerances across included adapters and cables.",
            ],
            "Negative sentiment rate on Battery & Charging aspects after the next update.",
        )
    if any(k in combined for k in ("food", "dish", "meal", "taste", "flavor", "cold food", "portion", "kitchen", "waiter", "menu")):
        return (
            "Inconsistent kitchen prep temperature, portion consistency, or table pacing may be lowering dining satisfaction.",
            "Audit ticket-to-table kitchen pass times and dish temperature checks during peak dining hours.",
            [
                "Tighten pass-window holding checks for hot items before server pickup.",
                "Standardize portion scales and inspect prep consistency across peak shifts.",
            ],
            "Negative review share citing dish quality, temperature, or wait time.",
        )
    if any(k in combined for k in ("room", "clean", "housekeeping", "hotel", "check-in", "bed", "noise")):
        return (
            "Housekeeping gaps or check-in friction disproportionately hurt first impressions during stays.",
            "Cross-check negative room reviews against housekeeping inspection logs and shift handoffs.",
            [
                "Introduce a targeted final inspection checklist for high-turnover rooms.",
                "Streamline pre-arrival check-in readiness notifications.",
            ],
            "Negative share across Room Cleanliness & Check-in mentions.",
        )
    if any(k in combined for k in ("payment", "checkout", "billing", "timeout", "gateway", "card", "504", "invoice")):
        return (
            "Checkout failures or gateway timeouts directly block conversions and increase urgent support escalations.",
            "Correlate 504/payment error spikes in gateway logs against retry latency and idempotency handling.",
            [
                "Add resilient gateway retries with idempotency keys and clear inline recovery states.",
                "Instrument checkout step timeouts and reconcile failed vs duplicate charges proactively.",
            ],
            "Payment/checkout negative review volume and gateway timeout error rate.",
        )
    if any(k in combined for k in ("camera", "blur", "photo", "lens", "display", "screen")):
        return (
            "Inconsistent optical/display output hurts perceived product quality even when core specs look strong.",
            "Compare QA sample variance in low-light capture, autofocus locks, or panel calibration.",
            [
                "Tune image/autofocus pipeline parameters for low-light and motion scenes.",
                "Tighten incoming display/camera module QC inspection tolerances.",
            ],
            "Negative share across Camera & Display aspect mentions.",
        )
    if any(k in combined for k in ("delivery", "shipping", "packag", "courier", "damaged", "missing")):
        carrier_locked = any(k in constraints_lower for k in ("courier", "carrier", "shipping price", "third-party"))
        actions = [
            "Upgrade protective inner packaging on high-damage SKUs.",
            "Send proactive delay notifications when shipment tracking stalls beyond SLA.",
        ]
        if not carrier_locked:
            actions.append("Audit regional courier SLA misses and shift volume away from chronic late hubs.")
        return (
            "Fulfillment delays and transit damage erode first-impression trust before customers experience the product.",
            "Audit carrier SLA misses and damaged-box incidents by warehouse and packaging type.",
            actions,
            "Negative review count citing delivery delays or damaged packaging.",
        )
    if any(k in combined for k in ("support", "ticket", "reply", "agent", "service", "warranty")):
        return (
            "Unresolved or slow support responses amplify frustration over otherwise recoverable issues.",
            "Measure first-response SLA, ticket reopen rate, and escalation bottlenecks by category.",
            [
                "Auto-route Critical negative tickets to prioritized triage queues.",
                "Provide clearer resolution playbooks for recurring warranty and refund requests.",
            ],
            "Negative mentions of Customer Support responsiveness and ticket reopen rate.",
        )
    if any(k in combined for k in ("crash", "lag", "slow", "freeze", "bug", "performance", "bluetooth", "connect")):
        return (
            "Reliability stutters, crashes, or dropouts interrupt everyday usage and drive Critical severity ratings.",
            "Inspect crash reports, ANR traces, and reconnection telemetry matching reported user flows.",
            [
                "Reproduce top failing user journeys under memory and weak-network constraints.",
                "Prioritize stability hotfixes before shipping unrelated feature work.",
            ],
            "Stability/Performance negative mention rate per release.",
        )

    return (
        f"Elevated complaint concentration in {problem} suggests a systemic product or service friction point.",
        f"Sample and tag representative negative complaints under {problem} to separate root operational causes.",
        [
            f"Assign an owner to triage recurring complaint clusters under {problem}.",
            "Track resolution impact across newly arriving customer feedback.",
        ],
        f"Negative review share under {problem}.",
    )


def _build_structured_evidence(
    records: list[dict[str, Any]],
    *,
    date_range: str,
    dataset_name: str | None = None,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    overview = compute_dashboard_overview(records, date_range=date_range, workspace_id=workspace_id)
    top_issues = overview.get("top_issues", [])[:4]
    total_neg = int(overview.get("negative_feedback", 0))
    total_all = int(overview.get("total_feedback", 0))
    has_valid_dates = bool(overview.get("has_valid_dates"))
    knowledge = get_playbook(workspace_id)

    bundles: list[dict[str, Any]] = []
    for idx, issue in enumerate(top_issues):
        cat = str(issue.get("category") or issue.get("title") or f"Problem {idx + 1}")
        inv = compute_issue_investigation(
            records, cat, kind="category", date_range=date_range
        )
        inv_overview = inv.get("overview", {})
        phrases = [str(p.get("phrase", "")) for p in inv.get("common_phrases", [])[:5]]
        aspects = [
            f"{a['aspect']} ({a['negative']} neg / {a['positive']} pos)"
            for a in inv.get("aspect_breakdown", {}).get("aspects", [])[:4]
        ]
        evidence_rows = inv.get("evidence_reviews", [])[:3]
        citations = [str(r.get("id", "")) for r in evidence_rows if r.get("id")]
        quotes = [
            {
                "id": str(r.get("id", "")),
                "priority": str(r.get("priority", "Medium")),
                "excerpt": str(r.get("text", "")).strip()[:160],
            }
            for r in evidence_rows
        ]
        alignment = evaluate_issue_alignment(f"{cat} {' '.join(phrases)} {' '.join(aspects)}", knowledge)
        trend_note = (
            str(inv.get("trend_note", ""))
            if has_valid_dates
            else "Time trend unavailable (dataset has no valid date column)."
        )
        bundles.append(
            {
                "category": cat,
                "negative_count": int(issue.get("negative_count", issue.get("count", 0))),
                "total_count": int(issue.get("total_count", inv_overview.get("total_reviews", 0))),
                "negative_rate": float(issue.get("negative_rate", issue.get("percentage", 0.0))),
                "priority": str(issue.get("priority", "Medium")),
                "trend_direction": str(inv.get("trend_direction", "insufficient_data")),
                "trend_note": trend_note,
                "common_phrases": phrases,
                "aspect_signals": aspects,
                "citations": citations,
                "sample_quotes": quotes,
                "matched_goals": alignment["matched_goals"],
                "matched_constraints": alignment["matched_constraints"],
                "excluded_by_policy": alignment["excluded"],
            }
        )

    latest_ds = fetch_latest_dataset(workspace_id=workspace_id)
    summary_context = {
        "dataset": dataset_name or (latest_ds or {}).get("filename") or "Active Customer Feedback Dataset",
        "domain": (latest_ds or {}).get("detected_domain", "General"),
        "subdomain": (latest_ds or {}).get("detected_subdomain", "Customer Feedback"),
        "date_range": date_range,
        "has_valid_dates": has_valid_dates,
        "total_feedback": total_all,
        "negative_feedback": total_neg,
        "positive_feedback": int(overview.get("positive_feedback", 0)),
        "business_knowledge_playbook": format_knowledge_prompt_block(workspace_id),
        "top_problems": bundles,
    }
    return summary_context, bundles


def _fallback_recommendation_for_bundle(
    bundle: dict[str, Any],
    index: int,
    *,
    knowledge: dict[str, Any] | None = None,
) -> dict[str, Any]:
    cat = bundle["category"]
    neg_cnt = bundle["negative_count"]
    total_cnt = bundle["total_count"]
    neg_rate = bundle["negative_rate"]
    phrases = bundle["common_phrases"]
    aspects = bundle["aspect_signals"]
    quotes = bundle["sample_quotes"]
    citations = bundle["citations"]

    hypothesis, investigation, actions, metric = _heuristic_guidance_for_problem(
        cat,
        phrases,
        aspects,
        constraints=(knowledge or {}).get("constraints", []),
    )

    phrase_str = ", ".join(phrases[:3]) if phrases else "general negative reports"
    quote_preview = (
        f'Example {quotes[0]["id"]}: "{quotes[0]["excerpt"]}"'
        if quotes
        else "See Feedback Explorer for individual complaints."
    )

    matched_goals = bundle.get("matched_goals") or []
    matched_constraints = bundle.get("matched_constraints") or []
    why_parts = [
        f"Accounts for {neg_cnt} negative reviews ({neg_rate:.1f}% negative across {total_cnt} records in {cat})."
    ]
    if matched_goals:
        why_parts.append(f"Directly impacts workspace goal(s): {', '.join(matched_goals)}.")
    if matched_constraints:
        constraint_note = f"Constrained by workspace policy/limit: {', '.join(matched_constraints)}."
    else:
        constraint_note = None

    return {
        "id": f"rec-{index + 1}-{cat.lower().replace(' ', '-')}",
        "problem": cat,
        "evidence": (
            f"{neg_cnt} negative reviews out of {total_cnt} total ({neg_rate:.1f}% negative). "
            f"{bundle['trend_note']}"
        ),
        "observed_complaints": f"Frequent signals: {phrase_str}. {quote_preview}",
        "why_it_matters": " ".join(why_parts),
        "ai_hypothesis_impact": f"AI Hypothesis (Requires Verification): {hypothesis}",
        "constraint_notes": constraint_note,
        "goal_alignment": matched_goals,
        "recommended_investigation": investigation,
        "suggested_actions": actions,
        "priority": bundle["priority"],
        "metric_to_monitor": metric,
        "citations": citations,
        "negative_count": neg_cnt,
        "negative_rate": neg_rate,
    }


def _parse_qwen_recommendations(
    raw_text: str,
    bundles: list[dict[str, Any]],
    *,
    knowledge: dict[str, Any] | None = None,
) -> list[dict[str, Any]] | None:
    match = _JSON_ARRAY_RE.search(raw_text)
    if not match:
        return None
    try:
        parsed = json.loads(match.group(0))
    except Exception:
        return None
    if not isinstance(parsed, list) or not parsed:
        return None

    bundle_by_lower = {b["category"].lower(): b for b in bundles}
    normalized: list[dict[str, Any]] = []

    for idx, entry in enumerate(parsed[:4]):
        if not isinstance(entry, dict):
            continue
        problem_name = str(entry.get("problem") or "").strip()
        matched_bundle = bundle_by_lower.get(problem_name.lower())
        if matched_bundle is None and idx < len(bundles):
            matched_bundle = bundles[idx]
        if matched_bundle is None:
            continue

        actions_raw = entry.get("suggested_actions") or []
        if isinstance(actions_raw, str):
            actions = [a.strip() for a in actions_raw.split(";") if a.strip()]
        else:
            actions = [str(a).strip() for a in actions_raw if str(a).strip()]

        fallback = _fallback_recommendation_for_bundle(matched_bundle, idx, knowledge=knowledge)
        if not actions:
            actions = fallback["suggested_actions"]

        priority = str(entry.get("priority") or matched_bundle["priority"]).capitalize()
        if priority not in {"Critical", "High", "Medium", "Low"}:
            priority = matched_bundle["priority"]

        raw_hyp = str(entry.get("ai_hypothesis_impact") or fallback["ai_hypothesis_impact"]).strip()
        if "hypothesis" not in raw_hyp.lower():
            raw_hyp = f"AI Hypothesis (Requires Verification): {raw_hyp}"

        normalized.append(
            {
                "id": fallback["id"],
                "problem": matched_bundle["category"],
                "evidence": str(entry.get("evidence") or fallback["evidence"]).strip(),
                "observed_complaints": str(
                    entry.get("observed_complaints") or fallback["observed_complaints"]
                ).strip(),
                "why_it_matters": str(entry.get("why_it_matters") or fallback["why_it_matters"]).strip(),
                "ai_hypothesis_impact": raw_hyp,
                "constraint_notes": entry.get("constraint_notes") or fallback["constraint_notes"],
                "goal_alignment": fallback["goal_alignment"],
                "recommended_investigation": str(
                    entry.get("recommended_investigation")
                    or fallback["recommended_investigation"]
                ).strip(),
                "suggested_actions": actions[:4],
                "priority": priority,
                "metric_to_monitor": str(
                    entry.get("metric_to_monitor") or fallback["metric_to_monitor"]
                ).strip(),
                "citations": matched_bundle["citations"],
                "negative_count": matched_bundle["negative_count"],
                "negative_rate": matched_bundle["negative_rate"],
            }
        )

    return normalized if normalized else None


def generate_business_recommendations(
    records: list[dict[str, Any]],
    *,
    date_range: str = "all",
    dataset_name: str | None = None,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> dict[str, Any]:
    """Generate evidence-grounded, playbook-aligned recommendations separating facts vs hypotheses."""
    cfg = get_llm_runtime_config(workspace_id=workspace_id)
    if not records:
        return {
            "has_data": False,
            "model": cfg["model"],
            "generation_mode": "empty",
            "notice": None,
            "generated_at": _now_iso(),
            "recommendations": [],
        }

    knowledge = get_playbook(workspace_id)
    summary_context, bundles = _build_structured_evidence(
        records,
        date_range=date_range,
        dataset_name=dataset_name,
        workspace_id=workspace_id,
    )
    if not bundles:
        return {
            "has_data": True,
            "model": cfg["model"],
            "generation_mode": "no_problems",
            "notice": "No negative customer problem categories found in the selected window.",
            "generated_at": _now_iso(),
            "recommendations": [],
        }

    fallback_recs = [
        _fallback_recommendation_for_bundle(b, idx, knowledge=knowledge)
        for idx, b in enumerate(bundles)
    ]

    api_key = cfg["api_key"]
    if not api_key:
        return {
            "has_data": True,
            "model": cfg["model"],
            "generation_mode": "structured_evidence_fallback",
            "notice": "HF API token not configured. Displaying evidence-grounded recommendations computed directly from dataset analytics & workspace playbook.",
            "generated_at": _now_iso(),
            "recommendations": fallback_recs,
        }

    system_prompt = (
        "You are a senior product intelligence analyst. Given compact structured customer problem statistics, "
        "representative complaint excerpts, and the seller's Business Knowledge Playbook (goals, policies, constraints), "
        "produce a JSON array (max 4 items) of actionable recommendations. "
        "Each JSON object MUST have keys: problem, evidence, observed_complaints, why_it_matters, ai_hypothesis_impact, "
        "recommended_investigation, suggested_actions (array of strings), priority (Critical|High|Medium|Low), metric_to_monitor. "
        "STRICT RULES: "
        "1) Cite only numbers and FB-xxxx IDs actually present in the provided JSON. "
        "2) Strictly separate observed facts (evidence, observed_complaints) from AI hypotheses (prefix ai_hypothesis_impact with 'AI Hypothesis (Requires Verification):'; NEVER invent dollar savings, ROI, or churn %). "
        "3) Every suggested action MUST respect operational constraints listed in business_knowledge_playbook. "
        "4) Output valid JSON ONLY without markdown preamble."
    )

    raw_reply, llm_error = _call_huggingface_qwen(
        prompt=(
            "Generate evidence-grounded, constraint-respecting JSON recommendations for these prioritized customer problems:\n"
            + json.dumps(summary_context, ensure_ascii=False)
        ),
        history=[],
        rag_context="",
        api_key=api_key,
        model=cfg["model"],
        router_url=cfg["router_url"],
        system_prompt=system_prompt,
        max_tokens=1200,
    )

    if raw_reply:
        parsed = _parse_qwen_recommendations(raw_reply, bundles, knowledge=knowledge)
        if parsed:
            return {
                "has_data": True,
                "model": cfg["model"],
                "generation_mode": "qwen_llm",
                "notice": None,
                "generated_at": _now_iso(),
                "recommendations": parsed,
            }
        notice = "Qwen response could not be parsed cleanly as structured JSON; showing deterministic evidence-grounded recommendations."
    else:
        notice = llm_error or "Showing evidence-grounded recommendations computed from local dataset analytics."

    return {
        "has_data": True,
        "model": cfg["model"],
        "generation_mode": "structured_evidence_fallback",
        "notice": notice,
        "generated_at": _now_iso(),
        "recommendations": fallback_recs,
    }
