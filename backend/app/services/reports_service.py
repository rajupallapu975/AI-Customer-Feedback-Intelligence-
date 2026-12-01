"""Real reports generator computed from processed dataset records."""

from __future__ import annotations

import csv
import io
from collections import Counter
from datetime import datetime, timezone
from typing import Any

from .analytics_service import (
    compute_dashboard_overview,
    compute_sentiment_analytics,
    compute_topics,
    filter_records_by_range,
)


def generate_reports(
    records: list[dict[str, Any]],
    date_range: str = "30d",
) -> list[dict[str, Any]]:
    current, _ = filter_records_by_range(records, date_range)
    if not current:
        return []

    overview = compute_dashboard_overview(records, date_range)
    sentiment = compute_sentiment_analytics(records, date_range)
    topics = compute_topics(records, date_range)

    crit_count = sum(1 for r in current if r["priority"] == "Critical")
    top_source = (
        Counter(r["source"] for r in current).most_common(1)[0][0]
        if current
        else "N/A"
    )
    top_topic = topics[0]["name"] if topics else "N/A"
    top_topic_pct = topics[0]["percentage_of_total"] if topics else 0.0

    return [
        {
            "id": "rep-summary",
            "title": "Executive Feedback Summary Report",
            "category": "Feedback Summary",
            "description": (
                f"Actual volume and priority summary across {len(current)} processed records in the selected window."
            ),
            "generated_at_label": f"Window: {date_range.upper()} · Live Dataset",
            "record_count": len(current),
            "metrics": [
                {"label": "Total Volume", "value": f"{overview['total_feedback']}"},
                {"label": "Positive Share", "value": f"{sentiment['positive_percent']}%"},
                {"label": "Critical Priority", "value": f"{crit_count}"},
                {"label": "Top Channel", "value": top_source},
            ],
            "highlights": [
                f"{overview['positive_feedback']} positive, {overview['negative_feedback']} negative, and {overview['neutral_feedback']} neutral records processed.",
                f"Primary feedback source by volume: {top_source}.",
                f"{crit_count} records flagged as Critical priority by NLP severity extraction.",
            ],
        },
        {
            "id": "rep-sentiment",
            "title": "Sentiment Intelligence Report",
            "category": "Sentiment Analysis",
            "description": "VADER polarity scoring and source-level sentiment distribution from uploaded feedback.",
            "generated_at_label": f"Window: {date_range.upper()} · Live Dataset",
            "record_count": len(current),
            "metrics": [
                {"label": "Positive", "value": f"{sentiment['positive_percent']}%"},
                {"label": "Negative", "value": f"{sentiment['negative_percent']}%"},
                {"label": "Neutral", "value": f"{sentiment['neutral_percent']}%"},
                {
                    "label": "Net Sentiment",
                    "value": f"{round(sentiment['positive_percent'] - sentiment['negative_percent'], 1):+}",
                },
            ],
            "highlights": [
                f"Channels analyzed: {len(sentiment['by_source'])}.",
                f"Most recent negative records available for triage: {len(sentiment['recent_negative_feedback'])}.",
            ],
        },
        {
            "id": "rep-topics",
            "title": "Topic & ML Preparation Report",
            "category": "Topic Analysis",
            "description": "Extracted feedback topics, TF-IDF keyphrases, and LLM-ready record summary.",
            "generated_at_label": f"Window: {date_range.upper()} · Live Dataset",
            "record_count": len(current),
            "metrics": [
                {"label": "Topics Discovered", "value": f"{len(topics)}"},
                {"label": "Top Topic", "value": f"{top_topic} ({top_topic_pct}%)"},
                {"label": "ML Records", "value": f"{len(current)}"},
                {"label": "LLM Ready", "value": f"{len(current)}"},
            ],
            "highlights": [
                f"Top category is {top_topic} representing {top_topic_pct}% of processed feedback.",
                "Every record includes cleaned text, lemmatized ML tokens, SVD embeddings, and structured LLM JSONL output.",
            ],
        },
    ]


def export_processed_csv(records: list[dict[str, Any]]) -> str:
    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow(
        [
            "id",
            "customer_name",
            "customer_company",
            "source",
            "sentiment",
            "sentiment_score",
            "vader_compound",
            "category",
            "priority",
            "status",
            "submitted_at",
            "cleaned_text",
            "ml_tokens",
            "key_phrases",
            "aspect_sentiments",
            "raw_text",
        ]
    )
    for r in records:
        aspects_str = "; ".join(
            f"{a['aspect']}: {a['sentiment']} ({a['confidence']})"
            for a in r.get("aspect_sentiments", [])
        )
        writer.writerow(
            [
                r["id"],
                r["customer_name"],
                r["customer_company"],
                r["source"],
                r["sentiment"],
                r["sentiment_score"],
                r["vader_compound"],
                r["category"],
                r["priority"],
                r["status"],
                r["submitted_at"],
                r["cleaned_text"],
                " ".join(r.get("ml_tokens", [])),
                "; ".join(r.get("key_phrases", [])),
                aspects_str,
                r["text"],
            ]
        )
    return output.getvalue()


def export_markdown_report(
    report: dict[str, Any],
) -> str:
    lines = [
        f"# {report['title']}",
        f"Generated: {datetime.now(timezone.utc).strftime('%Y-%m-%d %H:%M UTC')}",
        f"{report['generated_at_label']}",
        f"Records Analyzed: {report['record_count']}",
        "",
        "## Overview",
        report["description"],
        "",
        "## Key Metrics",
    ]
    for m in report["metrics"]:
        lines.append(f"- **{m['label']}:** {m['value']}")
    lines.extend(["", "## Key Findings"])
    for h in report["highlights"]:
        lines.append(f"- {h}")
    return "\n".join(lines)
