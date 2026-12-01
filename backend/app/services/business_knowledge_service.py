"""Seller Business Knowledge Playbook, conversational learning & recommendation constraint alignment."""

from __future__ import annotations

import re
import uuid
from datetime import datetime, timezone
from typing import Any

from .. import config
from ..database import fetch_workspace_knowledge, save_workspace_knowledge

_TEACH_PREFIX_RE = re.compile(
    r"^\s*(?:please\s+)?(?:remember|keep in mind|note|fyi|learn|our\s+(?:rule|policy|goal|constraint|budget|sla)|we\s+(?:cannot|can't|do not|don't|only|must|prioritize|focus on|always|never))\b",
    re.IGNORECASE,
)
_POLICY_CUE_RE = re.compile(r"\b(policy|sla|refund|warranty|window|response time|guarantee|hours?)\b", re.IGNORECASE)
_CONSTRAINT_CUE_RE = re.compile(r"\b(cannot|can't|don't|do not|unable|budget|limit|locked|third[- ]party|out of our control|exclude)\b", re.IGNORECASE)
_GOAL_CUE_RE = re.compile(r"\b(goal|target|priority|focus|reduce|increase|improve|kpi|retention|churn|nps)\b", re.IGNORECASE)


def get_playbook(workspace_id: str = config.DEFAULT_WORKSPACE_ID) -> dict[str, Any]:
    return fetch_workspace_knowledge(workspace_id)


def update_playbook(
    payload: dict[str, Any],
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> dict[str, Any]:
    current = fetch_workspace_knowledge(workspace_id)
    merged = {
        "goals": payload.get("goals", current["goals"]),
        "policies": payload.get("policies", current["policies"]),
        "constraints": payload.get("constraints", current["constraints"]),
        "focus_topics": payload.get("focus_topics", current["focus_topics"]),
        "excluded_topics": payload.get("excluded_topics", current["excluded_topics"]),
        "guidelines": payload.get("guidelines", current["guidelines"]),
        "learned_rules": payload.get("learned_rules", current["learned_rules"]),
    }
    return save_workspace_knowledge(merged, workspace_id=workspace_id)


def accept_learned_rule(
    *,
    kind: str,
    rule_text: str,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
) -> dict[str, Any]:
    """Persist a seller-confirmed rule learned during chatbot conversation into workspace knowledge."""
    clean_text = " ".join((rule_text or "").split()).strip()
    if not clean_text:
        raise ValueError("Rule text cannot be empty.")

    current = fetch_workspace_knowledge(workspace_id)
    normalized_kind = kind.strip().lower()
    bucket_map = {
        "goal": "goals",
        "goals": "goals",
        "policy": "policies",
        "policies": "policies",
        "constraint": "constraints",
        "constraints": "constraints",
        "focus": "focus_topics",
        "excluded": "excluded_topics",
    }
    target_key = bucket_map.get(normalized_kind, "constraints")
    items = list(current.get(target_key, []))
    if clean_text not in items:
        items.append(clean_text)
    current[target_key] = items

    learned = list(current.get("learned_rules", []))
    learned.append(
        {
            "id": f"rule-{uuid.uuid4().hex[:8]}",
            "kind": target_key,
            "text": clean_text,
            "added_at": datetime.now(timezone.utc).isoformat(),
        }
    )
    current["learned_rules"] = learned[-50:]
    return save_workspace_knowledge(current, workspace_id=workspace_id)


def detect_conversational_rule_proposal(message: str) -> dict[str, Any] | None:
    """Detect when a seller teaches a rule/policy/constraint in chat so UI can ask for confirmation."""
    clean = " ".join((message or "").split()).strip()
    if len(clean) < 15 or clean.endswith("?"):
        return None
    if not _TEACH_PREFIX_RE.search(clean):
        return None

    # Strip leading command wrapper ("Remember that ...") cleanly.
    stripped = re.sub(
        r"^(?:please\s+)?(?:remember|keep in mind|note|fyi|learn)\s*(?:that|:|,)?\s*",
        "",
        clean,
        flags=re.IGNORECASE,
    ).strip()
    if len(stripped) < 10:
        stripped = clean

    if _CONSTRAINT_CUE_RE.search(stripped):
        kind = "constraint"
        label = "Operational Constraint"
    elif _POLICY_CUE_RE.search(stripped):
        kind = "policy"
        label = "Business Policy / SLA"
    elif _GOAL_CUE_RE.search(stripped):
        kind = "goal"
        label = "Business Goal"
    else:
        kind = "constraint"
        label = "Workspace Principle"

    return {
        "kind": kind,
        "label": label,
        "text": stripped,
    }


def evaluate_issue_alignment(
    issue_text: str,
    knowledge: dict[str, Any],
) -> dict[str, Any]:
    """Compute goal multiplier and matching business policies/constraints for prioritization."""
    lower = (issue_text or "").lower()
    tokens = {t for t in re.findall(r"[a-zA-Z0-9]{3,}", lower)}
    if not tokens:
        return {"multiplier": 1.0, "matched_goals": [], "matched_constraints": [], "excluded": False}

    matched_goals: list[str] = []
    for g in knowledge.get("goals", []) + knowledge.get("focus_topics", []):
        g_tokens = set(re.findall(r"[a-zA-Z0-9]{3,}", str(g).lower()))
        if g_tokens & tokens:
            matched_goals.append(str(g))

    matched_constraints: list[str] = []
    for c in knowledge.get("constraints", []) + knowledge.get("policies", []):
        c_tokens = set(re.findall(r"[a-zA-Z0-9]{3,}", str(c).lower()))
        if c_tokens & tokens:
            matched_constraints.append(str(c))

    is_excluded = False
    for ex in knowledge.get("excluded_topics", []):
        ex_tokens = set(re.findall(r"[a-zA-Z0-9]{3,}", str(ex).lower()))
        if ex_tokens & tokens:
            is_excluded = True
            break

    multiplier = 1.0
    if is_excluded:
        multiplier = 0.72
    elif matched_goals:
        multiplier = min(1.35, 1.15 + 0.08 * (len(matched_goals) - 1))

    return {
        "multiplier": round(multiplier, 2),
        "matched_goals": matched_goals[:3],
        "matched_constraints": matched_constraints[:3],
        "excluded": is_excluded,
    }


def format_knowledge_prompt_block(workspace_id: str = config.DEFAULT_WORKSPACE_ID) -> str:
    """Format active seller knowledge rules into a structured prompt context block."""
    kb = fetch_workspace_knowledge(workspace_id)
    lines: list[str] = []
    if kb.get("goals"):
        lines.append("- Business Goals: " + " | ".join(kb["goals"][:6]))
    if kb.get("policies"):
        lines.append("- Policies & SLAs: " + " | ".join(kb["policies"][:6]))
    if kb.get("constraints"):
        lines.append("- Operational Constraints (DO NOT suggest infeasible actions violating these): " + " | ".join(kb["constraints"][:6]))
    if kb.get("focus_topics"):
        lines.append("- Priority Focus Areas: " + " | ".join(kb["focus_topics"][:5]))
    if kb.get("excluded_topics"):
        lines.append("- Excluded / Out-of-Scope Topics: " + " | ".join(kb["excluded_topics"][:5]))
    if kb.get("guidelines"):
        lines.append("- Additional Business Context: " + str(kb["guidelines"])[:400])
    if not lines:
        return "No seller-specific business goals, policies, or constraints configured yet."
    return "\n".join(lines)
