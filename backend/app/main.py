"""FastAPI application entrypoint for Multi-Workspace AI Customer Feedback Intelligence Platform."""

from __future__ import annotations

import json
import threading
from contextlib import asynccontextmanager
from typing import Any

from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, Query, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import PlainTextResponse

from . import config
from .config import LLM_JSONL_PATH, VECTOR_ARTIFACT_PATH
from .database import (
    activate_dataset,
    activate_model_version,
    clear_all_dataset_data,
    count_feedback_rows,
    create_workspace,
    delete_dataset,
    delete_workspace,
    ensure_workspace_exists,
    fetch_acknowledged_insights,
    fetch_all_feedback_rows,
    fetch_feedback_by_id,
    fetch_feedback_page,
    fetch_latest_dataset,
    get_connection,
    init_db,
    list_label_annotations,
    list_workspace_datasets,
    list_workspaces,
    rename_workspace,
    save_aspect_sentiments_backfill,
    set_insight_acknowledged,
    upsert_label_annotation,
)
from .ml.registry import (
    build_stratified_gold_sample,
    get_workspace_ml_overview,
    retrain_workspace_models,
)
from .nlp.aspect_sentiment import (
    ABSA_ARTIFACT_PATH,
    analyze_text_aspects,
    fit_and_predict_absa,
    summarize_absa_records,
)
from .nlp.ml_llm_preparer import PIPELINE_ARTIFACT_PATH
from .schemas import (
    AspectAnalyzeRequest,
    BulkAnnotationsRequest,
    ChatMessageRequest,
    DatasetConfirmRequest,
    FeedbackUpdateRequest,
    InsightAcknowledgeRequest,
    LabelAnnotationRequest,
    LearnedRuleRequest,
    LlmConfigRequest,
    MlRetrainRequest,
    RawUploadRequest,
    SemanticSearchRequest,
    WorkspaceCreateRequest,
    WorkspaceKnowledgePayload,
    WorkspaceUpdateRequest,
)
from .services.analytics_service import (
    compute_aspect_analytics,
    compute_dashboard_overview,
    compute_issue_investigation,
    compute_sentiment_analytics,
    compute_topics,
)
from .services.assistant_service import (
    answer_question,
    create_conversation,
    delete_conversation,
    get_public_llm_status,
    list_conversations,
    suggested_questions_for_dataset,
    test_llm_connection,
    update_llm_config,
)
from .services.business_knowledge_service import (
    accept_learned_rule,
    get_playbook,
    update_playbook,
)
from .services.ingestion_service import (
    get_job_status,
    ingest_dataset_bytes,
    preview_dataset_bytes,
    start_confirmed_draft_job,
    start_ingestion_job,
)
from .services.insights_service import generate_insights_and_summary
from .services.recommendations_service import generate_business_recommendations
from .services.reports_service import (
    export_markdown_report,
    export_processed_csv,
    generate_reports,
)
from .services.search_service import run_semantic_search


@asynccontextmanager
async def lifespan(_: FastAPI):
    init_db()
    # Warm CPU SentenceTransformer once at server startup so uploads & searches are fast.
    from .ml.encoders import get_sentence_transformer

    try:
        get_sentence_transformer()
    except Exception:
        pass
    yield


app = FastAPI(
    title="Feedback Intelligence NLP & ML Platform API",
    version="2.0.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


_ABSA_BACKFILL_LOCK = threading.Lock()


def resolve_workspace_id(
    x_workspace_id: str | None = Header(default=None, alias="X-Workspace-Id"),
    workspace_id: str | None = Query(default=None),
) -> str:
    """Resolve isolated workspace context (future JWT claim dependency hook)."""
    candidate = workspace_id or x_workspace_id or config.DEFAULT_WORKSPACE_ID
    try:
        return ensure_workspace_exists(candidate)
    except ValueError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc


def _ensure_absa_populated(
    rows: list[dict[str, Any]],
    *,
    workspace_id: str = config.DEFAULT_WORKSPACE_ID,
    dataset_id: str | None = None,
    force: bool = False,
) -> list[dict[str, Any]]:
    """Train and persist ML aspect sentiments if records predate ABSA or recompute is forced."""
    if not rows:
        return rows
    needs_backfill = force or all(not r.get("aspect_sentiments") for r in rows)
    if not needs_backfill:
        return rows

    with _ABSA_BACKFILL_LOCK:
        refreshed = fetch_all_feedback_rows(
            include_embeddings=False,
            workspace_id=workspace_id,
            dataset_id=dataset_id,
        )
        if not refreshed:
            return refreshed
        if not force and not all(not r.get("aspect_sentiments") for r in refreshed):
            return refreshed

        preds, bundle = fit_and_predict_absa(
            refreshed,
            explicit_sentiments=[r.get("sentiment") for r in refreshed],
            workspace_id=workspace_id,
            persist=True,
        )
        updates: list[tuple[str, str]] = []
        for idx, rec in enumerate(refreshed):
            rec["aspect_sentiments"] = preds[idx]
            updates.append((json.dumps(preds[idx]), rec["id"]))

        latest = fetch_latest_dataset(workspace_id=workspace_id, dataset_id=dataset_id)
        summary = summarize_absa_records(
            refreshed,
            bundle.model_info,
            bundle=bundle,
            workspace_id=workspace_id,
        )
        save_aspect_sentiments_backfill(
            updates,
            dataset_id=latest["id"] if latest else None,
            absa_summary=summary,
            workspace_id=workspace_id,
        )
        return refreshed


# ---------------------------------------------------------------------------
# Health & Workspace Management
# ---------------------------------------------------------------------------


@app.get("/api/v1/health")
def health() -> dict[str, Any]:
    return {"status": "ok", "service": "feedback-intelligence-backend", "version": "2.0.0"}


@app.get("/api/v1/workspaces")
def get_workspaces() -> dict[str, Any]:
    return {"workspaces": list_workspaces(), "default_workspace_id": config.DEFAULT_WORKSPACE_ID}


@app.post("/api/v1/workspaces")
def post_workspace(payload: WorkspaceCreateRequest) -> dict[str, Any]:
    try:
        ws = create_workspace(
            payload.name,
            default_domain=payload.default_domain,
            default_subdomain=payload.default_subdomain,
        )
        return {"workspace": ws}
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@app.patch("/api/v1/workspaces/{target_workspace_id}")
def patch_workspace(target_workspace_id: str, payload: WorkspaceUpdateRequest) -> dict[str, Any]:
    updated = rename_workspace(
        target_workspace_id,
        name=payload.name,
        default_domain=payload.default_domain,
        default_subdomain=payload.default_subdomain,
    )
    if updated is None:
        raise HTTPException(status_code=404, detail="Workspace not found.")
    return {"workspace": updated}


@app.delete("/api/v1/workspaces/{target_workspace_id}")
def remove_workspace(target_workspace_id: str) -> dict[str, Any]:
    try:
        ok = delete_workspace(target_workspace_id)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    if not ok:
        raise HTTPException(status_code=404, detail="Workspace not found.")
    return {"status": "deleted", "workspace_id": target_workspace_id}


# ---------------------------------------------------------------------------
# Dynamic Multi-Dataset Upload, Preview, Switch & History
# ---------------------------------------------------------------------------


@app.get("/api/v1/datasets")
def get_workspace_datasets(
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    datasets = list_workspace_datasets(workspace_id=ws_id)
    active = next((d for d in datasets if d["is_active"]), datasets[0] if datasets else None)
    return {
        "workspace_id": ws_id,
        "datasets": datasets,
        "active_dataset_id": active["id"] if active else None,
    }


@app.get("/api/v1/datasets/status")
def dataset_status(
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    latest = fetch_latest_dataset(workspace_id=ws_id, dataset_id=dataset_id)
    total_records = count_feedback_rows(
        workspace_id=ws_id,
        dataset_id=latest["id"] if latest else None,
    )
    all_datasets = list_workspace_datasets(workspace_id=ws_id)
    return {
        "workspace_id": ws_id,
        "has_dataset": total_records > 0,
        "dataset": latest,
        "total_records": total_records,
        "dataset_count": len(all_datasets),
    }


@app.post("/api/v1/datasets/preview")
async def preview_dataset_file(
    file: UploadFile = File(...),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    raw_bytes = await file.read()
    filename = file.filename or "dataset.csv"
    try:
        return preview_dataset_bytes(
            filename=filename,
            raw_bytes=raw_bytes,
            workspace_id=ws_id,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Failed to inspect dataset: {exc}") from exc


@app.post("/api/v1/datasets/confirm")
def confirm_dataset_upload(
    payload: DatasetConfirmRequest,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    try:
        return start_confirmed_draft_job(
            draft_id=payload.draft_id,
            workspace_id=ws_id,
            mode=payload.mode,
            mapping_overrides=payload.mapping_overrides,
            confirmed_domain=payload.confirmed_domain,
            confirmed_subdomain=payload.confirmed_subdomain,
            domain_confirmed=payload.domain_confirmed,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@app.post("/api/v1/datasets/upload")
async def upload_dataset_file(
    file: UploadFile = File(...),
    mode: str = Form("replace"),
    async_job: bool = Query(True),
    confirmed_domain: str | None = Form(None),
    confirmed_subdomain: str | None = Form(None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    raw_bytes = await file.read()
    filename = file.filename or "dataset.csv"
    try:
        if async_job:
            return start_ingestion_job(
                filename=filename,
                raw_bytes=raw_bytes,
                mode=mode,
                workspace_id=ws_id,
                confirmed_domain=confirmed_domain,
                confirmed_subdomain=confirmed_subdomain,
                domain_confirmed=bool(confirmed_domain),
            )
        return ingest_dataset_bytes(
            filename=filename,
            raw_bytes=raw_bytes,
            mode=mode,
            workspace_id=ws_id,
            confirmed_domain=confirmed_domain,
            confirmed_subdomain=confirmed_subdomain,
            domain_confirmed=bool(confirmed_domain),
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(
            status_code=500, detail=f"Failed to process dataset: {exc}"
        ) from exc


@app.post("/api/v1/datasets/upload-text")
def upload_dataset_text(
    payload: RawUploadRequest,
    async_job: bool = Query(True),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    raw_bytes = payload.content.encode("utf-8")
    try:
        if async_job:
            return start_ingestion_job(
                filename=payload.filename,
                raw_bytes=raw_bytes,
                mode=payload.mode,
                workspace_id=ws_id,
                mapping_overrides=payload.mapping_overrides,
                confirmed_domain=payload.confirmed_domain,
                confirmed_subdomain=payload.confirmed_subdomain,
                domain_confirmed=bool(payload.confirmed_domain),
            )
        return ingest_dataset_bytes(
            filename=payload.filename,
            raw_bytes=raw_bytes,
            mode=payload.mode,
            workspace_id=ws_id,
            mapping_overrides=payload.mapping_overrides,
            confirmed_domain=payload.confirmed_domain,
            confirmed_subdomain=payload.confirmed_subdomain,
            domain_confirmed=bool(payload.confirmed_domain),
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(
            status_code=500, detail=f"Failed to process dataset: {exc}"
        ) from exc


@app.get("/api/v1/datasets/jobs/{job_id}")
def dataset_job_status(job_id: str) -> dict[str, Any]:
    job = get_job_status(job_id)
    if job is None:
        raise HTTPException(status_code=404, detail="Ingestion job not found")
    return job


@app.post("/api/v1/datasets/{dataset_id}/activate")
def activate_workspace_dataset(
    dataset_id: str,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    activated = activate_dataset(dataset_id, workspace_id=ws_id)
    if activated is None:
        raise HTTPException(status_code=404, detail="Dataset not found in this workspace.")
    return {"workspace_id": ws_id, "dataset": activated}


@app.delete("/api/v1/datasets/current")
def delete_current_dataset(
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, str]:
    latest = fetch_latest_dataset(workspace_id=ws_id)
    if latest:
        delete_dataset(latest["id"], workspace_id=ws_id)
    else:
        clear_all_dataset_data(workspace_id=ws_id)
    if ws_id == config.DEFAULT_WORKSPACE_ID and count_feedback_rows(workspace_id=ws_id) == 0:
        for path in (
            LLM_JSONL_PATH,
            VECTOR_ARTIFACT_PATH,
            PIPELINE_ARTIFACT_PATH,
            ABSA_ARTIFACT_PATH,
        ):
            if path.exists():
                path.unlink()
    return {"status": "cleared"}


@app.delete("/api/v1/datasets/{dataset_id}")
def delete_specific_dataset(
    dataset_id: str,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    ok = delete_dataset(dataset_id, workspace_id=ws_id)
    if not ok:
        raise HTTPException(status_code=404, detail="Dataset not found.")
    return {"status": "deleted", "dataset_id": dataset_id}


@app.get("/api/v1/datasets/export/csv")
def download_processed_csv(
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> PlainTextResponse:
    rows = fetch_all_feedback_rows(
        include_embeddings=False,
        workspace_id=ws_id,
        dataset_id=dataset_id,
    )
    csv_text = export_processed_csv(rows)
    return PlainTextResponse(content=csv_text, media_type="text/csv")


@app.get("/api/v1/datasets/export/llm-jsonl")
def download_llm_jsonl(
    ws_id: str = Depends(resolve_workspace_id),
) -> PlainTextResponse:
    path = config.get_workspace_llm_jsonl_path(ws_id)
    if not path.exists() and ws_id == config.DEFAULT_WORKSPACE_ID:
        path = LLM_JSONL_PATH
    if not path.exists():
        return PlainTextResponse(content="", media_type="application/jsonl")
    return PlainTextResponse(
        content=path.read_text(encoding="utf-8"),
        media_type="application/jsonl",
    )


# ---------------------------------------------------------------------------
# Feedback Exploration & Human-Verified Labeling Updates
# ---------------------------------------------------------------------------


@app.get("/api/v1/feedback")
def get_feedback(
    page: int | None = Query(None, ge=1),
    page_size: int = Query(20, ge=1, le=200),
    search: str | None = Query(None),
    sentiment: str | None = Query(None),
    category: str | None = Query(None),
    priority: str | None = Query(None),
    aspect: str | None = Query(None),
    source: str | None = Query(None),
    cluster_id: int | None = Query(None),
    cutoff_iso: str | None = Query(None),
    date_range: str | None = Query(None),
    sort_by: str = Query("date"),
    sort_order: str = Query("desc"),
    dataset_id: str | None = Query(None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    if page is not None or any(
        val is not None and str(val).strip() != ""
        for val in (
            search,
            sentiment,
            category,
            priority,
            aspect,
            source,
            cluster_id,
            cutoff_iso,
            date_range,
        )
    ):
        return fetch_feedback_page(
            page=page or 1,
            page_size=page_size if page is not None else 200,
            search=search,
            sentiment=sentiment,
            category=category,
            priority=priority,
            aspect=aspect,
            source=source,
            cluster_id=cluster_id,
            cutoff_iso=cutoff_iso,
            date_range=date_range,
            sort_by=sort_by,
            sort_order=sort_order,
            workspace_id=ws_id,
            dataset_id=dataset_id,
        )
    rows = fetch_all_feedback_rows(
        include_embeddings=False,
        workspace_id=ws_id,
        dataset_id=dataset_id,
    )
    if str(sort_order).lower() == "asc":
        rows = list(reversed(rows))
    return {"total": len(rows), "items": rows[:1500]}


@app.get("/api/v1/feedback/{feedback_id}")
def get_feedback_detail(
    feedback_id: str,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    record = fetch_feedback_by_id(feedback_id, workspace_id=ws_id)
    if record is None:
        raise HTTPException(status_code=404, detail="Feedback record not found")
    return record


@app.patch("/api/v1/feedback/{feedback_id}")
def update_feedback(
    feedback_id: str,
    payload: FeedbackUpdateRequest,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    existing = fetch_feedback_by_id(feedback_id, workspace_id=ws_id)
    if existing is None:
        raise HTTPException(status_code=404, detail="Feedback record not found")

    new_sentiment = payload.sentiment or existing["sentiment"]
    new_category = payload.category or existing["category"]
    new_priority = payload.priority or existing["priority"]
    new_status = payload.status or existing["status"]
    new_note = payload.internal_note if payload.internal_note is not None else existing["internal_note"]

    pred_meta = dict(existing.get("prediction_meta") or {})
    is_human_edit = bool(
        payload.verify_human
        or payload.sentiment is not None
        or payload.category is not None
        or (payload.priority is not None and payload.priority != existing["priority"])
    )
    if is_human_edit:
        if payload.sentiment:
            pred_meta["sentiment_source"] = "human_verified"
        if payload.category:
            pred_meta["category_source"] = "human_verified"
        if payload.priority and payload.priority != existing["priority"]:
            pred_meta["priority_source"] = "human_verified"

    with get_connection() as conn:
        conn.execute(
            """
            UPDATE feedback_records
            SET sentiment = ?, category = ?, priority = ?, status = ?, internal_note = ?, prediction_meta_json = ?
            WHERE id = ? AND workspace_id = ?
            """,
            (
                new_sentiment,
                new_category,
                new_priority,
                new_status,
                new_note,
                json.dumps(pred_meta),
                feedback_id,
                ws_id,
            ),
        )
        conn.commit()

    if is_human_edit:
        upsert_label_annotation(
            workspace_id=ws_id,
            dataset_id=existing["dataset_id"],
            feedback_id=feedback_id,
            sentiment=payload.sentiment or new_sentiment,
            category=payload.category or new_category,
            priority=payload.priority or new_priority,
            split_role=payload.split_role or "train_human",
            label_source="human_verified",
        )

    updated = fetch_feedback_by_id(feedback_id, workspace_id=ws_id)
    if updated is None:
        raise HTTPException(status_code=404, detail="Feedback record not found")
    return updated


# ---------------------------------------------------------------------------
# Analytics, Aspects, Topics, Recommendations & Semantic Search
# ---------------------------------------------------------------------------


@app.get("/api/v1/analytics/overview")
def get_analytics_overview(
    date_range: str = Query("30d"),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = fetch_all_feedback_rows(
        include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
    )
    return compute_dashboard_overview(rows, date_range=date_range, workspace_id=ws_id)


@app.get("/api/v1/analytics/sentiment")
def get_sentiment_analytics(
    date_range: str = Query("30d"),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = _ensure_absa_populated(
        fetch_all_feedback_rows(
            include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
        ),
        workspace_id=ws_id,
        dataset_id=dataset_id,
    )
    return compute_sentiment_analytics(rows, date_range=date_range, workspace_id=ws_id)


@app.get("/api/v1/analytics/aspects")
def get_aspect_analytics(
    date_range: str = Query("30d"),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = _ensure_absa_populated(
        fetch_all_feedback_rows(
            include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
        ),
        workspace_id=ws_id,
        dataset_id=dataset_id,
    )
    return compute_aspect_analytics(rows, date_range=date_range, workspace_id=ws_id)


@app.get("/api/v1/analytics/issues/{issue_name:path}")
def get_issue_investigation(
    issue_name: str,
    kind: str = Query("category"),
    date_range: str = Query("all"),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = _ensure_absa_populated(
        fetch_all_feedback_rows(
            include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
        ),
        workspace_id=ws_id,
        dataset_id=dataset_id,
    )
    return compute_issue_investigation(
        rows,
        issue_name=issue_name,
        kind=kind,
        date_range=date_range,
    )


@app.get("/api/v1/analytics/recommendations")
def get_business_recommendations(
    date_range: str = Query("all"),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = _ensure_absa_populated(
        fetch_all_feedback_rows(
            include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
        ),
        workspace_id=ws_id,
        dataset_id=dataset_id,
    )
    latest_ds = fetch_latest_dataset(workspace_id=ws_id, dataset_id=dataset_id)
    dataset_name = latest_ds.get("filename") if latest_ds else None
    return generate_business_recommendations(
        rows,
        date_range=date_range,
        dataset_name=dataset_name,
        workspace_id=ws_id,
    )


@app.post("/api/v1/analytics/recommendations/refresh")
def refresh_business_recommendations(
    date_range: str = Query("all"),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    return get_business_recommendations(
        date_range=date_range, dataset_id=dataset_id, ws_id=ws_id
    )


@app.post("/api/v1/analytics/aspects/recompute")
def recompute_aspect_analytics(
    date_range: str = Query("30d"),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = _ensure_absa_populated(
        fetch_all_feedback_rows(
            include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
        ),
        workspace_id=ws_id,
        dataset_id=dataset_id,
        force=True,
    )
    return compute_aspect_analytics(rows, date_range=date_range, workspace_id=ws_id)


@app.post("/api/v1/absa/analyze")
def analyze_single_text_aspects(
    payload: AspectAnalyzeRequest,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    text = payload.text.strip()
    if not text:
        raise HTTPException(status_code=400, detail="Text must not be empty.")
    return analyze_text_aspects(text, workspace_id=ws_id)


@app.get("/api/v1/topics")
def get_topics(
    date_range: str = Query("30d"),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = fetch_all_feedback_rows(
        include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
    )
    return {"has_data": len(rows) > 0, "topics": compute_topics(rows, date_range)}


@app.get("/api/v1/insights")
def get_insights(
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = fetch_all_feedback_rows(
        include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
    )
    acknowledged_ids = fetch_acknowledged_insights(workspace_id=ws_id)
    return generate_insights_and_summary(rows, acknowledged_ids)


@app.post("/api/v1/insights/{insight_id}/acknowledge")
def acknowledge_insight(
    insight_id: str,
    payload: InsightAcknowledgeRequest,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    set_insight_acknowledged(insight_id, payload.acknowledged, workspace_id=ws_id)
    return {"insight_id": insight_id, "acknowledged": payload.acknowledged}


@app.post("/api/v1/search/semantic")
def semantic_search(
    payload: SemanticSearchRequest,
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = fetch_all_feedback_rows(
        include_embeddings=True, workspace_id=ws_id, dataset_id=dataset_id
    )
    results = run_semantic_search(
        query=payload.query,
        records=rows,
        workspace_id=ws_id,
        sentiment=payload.sentiment,
        category=payload.category,
        source=payload.source,
        cluster_id=payload.cluster_id,
        min_similarity=payload.min_similarity,
    )
    clean_results = [
        {
            **r,
            "feedback": {
                k: v for k, v in r["feedback"].items() if k != "embedding"
            },
        }
        for r in results
    ]
    return {"results": clean_results, "total": len(clean_results)}


# ---------------------------------------------------------------------------
# ML Lab: Model Evaluation, Comparison, Clustering, Retraining & Gold Set
# ---------------------------------------------------------------------------


@app.get("/api/v1/ml/overview")
def ml_overview(
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    return get_workspace_ml_overview(workspace_id=ws_id, dataset_id=dataset_id)


@app.get("/api/v1/ml/clusters")
def ml_clusters(
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    ds = fetch_latest_dataset(workspace_id=ws_id, dataset_id=dataset_id)
    if ds is None:
        return {"has_data": False, "n_clusters": 0, "clusters": []}
    summary = ds.get("clustering_summary") or {}
    return {
        "has_data": ds.get("row_count", 0) > 0,
        "dataset_id": ds["id"],
        **summary,
    }


@app.post("/api/v1/ml/retrain")
def trigger_ml_retrain(
    payload: MlRetrainRequest,
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    try:
        return retrain_workspace_models(
            workspace_id=ws_id,
            dataset_id=dataset_id,
            tasks=payload.tasks,
            force_promote=payload.force_promote,
            refresh_predictions=payload.refresh_predictions,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@app.post("/api/v1/ml/models/{version_id}/activate")
def promote_model_version(
    version_id: str,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    promoted = activate_model_version(version_id, workspace_id=ws_id)
    if promoted is None:
        raise HTTPException(status_code=404, detail="Model version not found in this workspace.")
    return {"model": promoted}


@app.get("/api/v1/ml/annotations")
def get_ml_annotations(
    dataset_id: str | None = Query(default=None),
    split_role: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    anns = list_label_annotations(
        workspace_id=ws_id, dataset_id=dataset_id, split_role=split_role
    )
    return {"workspace_id": ws_id, "total": len(anns), "annotations": anns}


@app.get("/api/v1/ml/annotations/sample")
def sample_gold_candidates(
    size: int = Query(default=40, ge=5, le=400),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    ds = fetch_latest_dataset(workspace_id=ws_id, dataset_id=dataset_id)
    if ds is None:
        return {"items": []}
    rows = fetch_all_feedback_rows(
        include_embeddings=False, workspace_id=ws_id, dataset_id=ds["id"]
    )
    existing = {
        a["feedback_id"]
        for a in list_label_annotations(workspace_id=ws_id, dataset_id=ds["id"])
    }
    sampled = build_stratified_gold_sample(
        rows, sample_size=size, existing_annotated_ids=existing
    )
    return {"workspace_id": ws_id, "dataset_id": ds["id"], "items": sampled}


@app.post("/api/v1/ml/annotations")
def save_ml_annotations(
    payload: BulkAnnotationsRequest,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    saved: list[dict[str, Any]] = []
    for item in payload.annotations:
        rec = fetch_feedback_by_id(item.feedback_id, workspace_id=ws_id)
        if rec is None:
            continue
        ann = upsert_label_annotation(
            workspace_id=ws_id,
            dataset_id=rec["dataset_id"],
            feedback_id=item.feedback_id,
            sentiment=item.sentiment,
            category=item.category,
            priority=item.priority,
            aspect_sentiments=item.aspect_sentiments,
            split_role=item.split_role,
            label_source="human_verified",
            annotator=item.annotator,
            notes=item.notes,
        )
        saved.append(ann)
    return {"saved_count": len(saved), "annotations": saved}


# ---------------------------------------------------------------------------
# Seller Business Knowledge Playbook
# ---------------------------------------------------------------------------


@app.get("/api/v1/knowledge")
def get_business_knowledge(
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    return get_playbook(workspace_id=ws_id)


@app.put("/api/v1/knowledge")
def put_business_knowledge(
    payload: WorkspaceKnowledgePayload,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    return update_playbook(payload.model_dump(exclude_none=True), workspace_id=ws_id)


@app.post("/api/v1/knowledge/rules")
def add_learned_business_rule(
    payload: LearnedRuleRequest,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    try:
        return accept_learned_rule(
            kind=payload.kind,
            rule_text=payload.text,
            workspace_id=ws_id,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


# ---------------------------------------------------------------------------
# Hybrid Analyst AI Assistant & Searchable Workspace Conversations
# ---------------------------------------------------------------------------


@app.get("/api/v1/assistant/conversations")
def get_assistant_conversations(
    q: str | None = Query(default=None),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = fetch_all_feedback_rows(
        include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
    )
    return {
        "workspace_id": ws_id,
        "has_data": len(rows) > 0,
        "suggested_questions": suggested_questions_for_dataset(rows),
        "conversations": list_conversations(rows, workspace_id=ws_id, search=q),
        "llm_status": get_public_llm_status(workspace_id=ws_id),
    }


@app.get("/api/v1/assistant/llm-config")
def get_assistant_llm_config(
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    return get_public_llm_status(workspace_id=ws_id)


@app.post("/api/v1/assistant/llm-config")
def set_assistant_llm_config(
    payload: LlmConfigRequest,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    return update_llm_config(
        api_key=payload.api_key,
        model=payload.model,
        tavily_api_key=payload.tavily_api_key,
        workspace_id=ws_id,
    )


@app.post("/api/v1/assistant/llm-test")
def test_assistant_llm_connection(
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    return test_llm_connection(workspace_id=ws_id)


@app.post("/api/v1/assistant/conversations")
def new_assistant_conversation(
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = fetch_all_feedback_rows(
        include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
    )
    if not rows:
        raise HTTPException(
            status_code=400,
            detail="Upload a feedback dataset first before starting a conversation.",
        )
    return create_conversation(rows, workspace_id=ws_id, dataset_id=dataset_id)


@app.delete("/api/v1/assistant/conversations/{conversation_id}")
def remove_assistant_conversation(
    conversation_id: str,
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    deleted = delete_conversation(conversation_id, workspace_id=ws_id)
    if not deleted:
        raise HTTPException(status_code=404, detail="Conversation not found in this workspace.")
    return {"status": "deleted", "conversation_id": conversation_id}


@app.post("/api/v1/assistant/chat")
def assistant_chat(
    payload: ChatMessageRequest,
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = fetch_all_feedback_rows(
        include_embeddings=True, workspace_id=ws_id, dataset_id=dataset_id
    )
    try:
        return answer_question(
            conversation_id=payload.conversation_id,
            prompt=payload.message,
            records=rows,
            use_web_search=payload.use_web_search,
            workspace_id=ws_id,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


# ---------------------------------------------------------------------------
# Reports & Notifications
# ---------------------------------------------------------------------------


@app.get("/api/v1/reports")
def get_reports(
    date_range: str = Query("30d"),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = fetch_all_feedback_rows(
        include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
    )
    return {
        "has_data": len(rows) > 0,
        "reports": generate_reports(rows, date_range=date_range),
    }


@app.get("/api/v1/reports/{report_id}/download")
def download_report_markdown(
    report_id: str,
    date_range: str = Query("30d"),
    dataset_id: str | None = Query(default=None),
    ws_id: str = Depends(resolve_workspace_id),
) -> PlainTextResponse:
    rows = fetch_all_feedback_rows(
        include_embeddings=False, workspace_id=ws_id, dataset_id=dataset_id
    )
    reports = generate_reports(rows, date_range=date_range)
    match = next((r for r in reports if r["id"] == report_id), None)
    if match is None:
        raise HTTPException(status_code=404, detail="Report not found")
    return PlainTextResponse(
        content=export_markdown_report(match),
        media_type="text/markdown",
    )


@app.get("/api/v1/notifications")
def get_notifications(
    ws_id: str = Depends(resolve_workspace_id),
) -> dict[str, Any]:
    rows = fetch_all_feedback_rows(include_embeddings=False, workspace_id=ws_id)
    latest = fetch_latest_dataset(workspace_id=ws_id)
    if not rows or not latest:
        return {"items": []}

    crit_count = sum(1 for r in rows if r["priority"] == "Critical")
    neg_count = sum(1 for r in rows if r["sentiment"] == "Negative")
    items: list[dict[str, Any]] = [
        {
            "id": f"notif-ds-{latest['id']}",
            "title": f"Dataset processed: {latest['filename']}",
            "description": (
                f"{latest['row_count']} records processed ({latest.get('detected_domain', 'General')}) with {latest['ml_feature_dims']}-dim semantic vectors."
            ),
            "time_label": "Just now",
            "is_unread": True,
            "severity": "positive",
        }
    ]
    if crit_count > 0:
        items.insert(
            0,
            {
                "id": f"notif-crit-{latest['id']}",
                "title": f"{crit_count} Critical priority issues detected",
                "description": (
                    f"{neg_count} negative records identified across active feedback."
                ),
                "time_label": "Active",
                "is_unread": True,
                "severity": "critical",
            },
        )
    return {"items": items}
