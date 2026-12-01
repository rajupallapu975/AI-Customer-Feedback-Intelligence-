"""Zero-shot business domain and subdomain detector across open-world industries."""

from __future__ import annotations

from typing import Any

import numpy as np

from .encoders import encode_texts_semantic

# Reusable semantic descriptions spanning diverse seller industries.
_DOMAIN_PROTOTYPES: list[dict[str, Any]] = [
    {
        "domain": "Consumer Electronics & Hardware",
        "subdomain": "Smartphones, Audio & Devices",
        "description": (
            "mobile phone smartphone battery life camera display charging speaker bluetooth "
            "earbuds headphones heating gaming processor build quality charger warranty gadget"
        ),
        "cues": {"battery", "camera", "display", "charging", "charger", "bluetooth", "speaker", "bass", "earbuds", "phone", "heating"},
    },
    {
        "domain": "E-commerce & Retail",
        "subdomain": "Online Storefront, Orders & Fulfillment",
        "description": (
            "online order delivery courier packaging damaged item size fit fabric quality "
            "return policy refund seller shipping price discount marketplace"
        ),
        "cues": {"delivery", "packaging", "courier", "order", "refund", "return", "seller", "shipping", "arrived", "product", "price"},
    },
    {
        "domain": "Hospitality & Food Service",
        "subdomain": "Restaurants, Cafes & Food Delivery",
        "description": (
            "restaurant food meal dish taste flavor menu waiter waitress table seating dining "
            "ambiance coffee kitchen order cold hot spicy portion bill tip delivery"
        ),
        "cues": {"food", "dish", "meal", "restaurant", "waiter", "table", "taste", "delicious", "menu", "ambiance", "kitchen", "coffee"},
    },
    {
        "domain": "Hospitality & Travel",
        "subdomain": "Hotels, Stays & Booking",
        "description": (
            "hotel room check-in clean housekeeping bed breakfast pool wifi location concierge "
            "resort flight booking reservation noise stay"
        ),
        "cues": {"hotel", "room", "housekeeping", "bed", "breakfast", "check-in", "resort", "booking", "stay"},
    },
    {
        "domain": "Software & SaaS",
        "subdomain": "SaaS Applications & Digital Platforms",
        "description": (
            "app software dashboard login signup onboarding subscription billing checkout 504 "
            "bug crash freeze ui ux dark mode export slack jira integration api latency feature request"
        ),
        "cues": {"app", "dashboard", "login", "onboarding", "subscription", "billing", "bug", "crash", "ui", "ux", "dark mode", "export", "api", "integration"},
    },
    {
        "domain": "Services & Customer Support",
        "subdomain": "Service Businesses, Repairs & Support Teams",
        "description": (
            "service technician appointment support ticket representative call center repair "
            "consultation installation clinic response wait time resolution professionalism"
        ),
        "cues": {"technician", "appointment", "ticket", "representative", "repair", "installation", "consultation", "clinic", "sla"},
    },
]

_PROTO_EMBED_CACHE: dict[str, np.ndarray] = {}


def detect_business_domain(
    sample_texts: list[str],
    *,
    columns: list[str] | None = None,
    workspace_default_domain: str | None = None,
    workspace_default_subdomain: str | None = None,
) -> dict[str, Any]:
    """Detect likely business domain and subdomain without hardcoding into one vertical."""
    non_empty = [t.strip() for t in sample_texts[:120] if t and t.strip()]
    if not non_empty:
        return {
            "detected_domain": workspace_default_domain or "General",
            "detected_subdomain": workspace_default_subdomain or "Customer Feedback",
            "confidence": 0.0,
            "confidence_level": "Low",
            "candidates": _default_candidates(),
        }

    # Combine representative snippets for semantic embedding similarity + lexical cue frequency.
    combined_sample = " ".join(non_empty[:50])[:6000]
    header_hint = " ".join(columns or [])
    probe_text = f"{header_hint} {combined_sample}".strip()
    lower_probe = probe_text.lower()

    proto_texts = [p["description"] for p in _DOMAIN_PROTOTYPES]
    vecs, encoder_type = encode_texts_semantic([probe_text, *proto_texts], prefer_transformer=True)
    probe_vec = vecs[0]
    proto_vecs = vecs[1:]

    scored: list[dict[str, Any]] = []
    for idx, proto in enumerate(_DOMAIN_PROTOTYPES):
        sem_sim = float(np.dot(probe_vec, proto_vecs[idx])) if vecs.shape[1] > 0 else 0.0
        cue_hits = sum(1 for cue in proto["cues"] if cue in lower_probe)
        cue_score = min(1.0, cue_hits / 6.0)
        combined = max(0.0, min(0.98, 0.65 * max(0.0, sem_sim) + 0.35 * cue_score))
        scored.append(
            {
                "domain": proto["domain"],
                "subdomain": proto["subdomain"],
                "score": round(combined, 3),
                "semantic_similarity": round(sem_sim, 3),
                "cue_hits": cue_hits,
            }
        )

    scored.sort(key=lambda x: x["score"], reverse=True)
    best = scored[0]
    conf = float(best["score"])
    if conf >= 0.52:
        conf_level = "High"
    elif conf >= 0.32:
        conf_level = "Medium"
    else:
        conf_level = "Low"

    return {
        "detected_domain": best["domain"],
        "detected_subdomain": best["subdomain"],
        "confidence": conf,
        "confidence_level": conf_level,
        "encoder_used": encoder_type,
        "candidates": scored[:5],
    }


def _default_candidates() -> list[dict[str, Any]]:
    return [
        {"domain": p["domain"], "subdomain": p["subdomain"], "score": 0.0}
        for p in _DOMAIN_PROTOTYPES
    ]
