"""Pydantic schemas for FastAPI endpoints."""

from __future__ import annotations

from typing import Any
from pydantic import BaseModel, Field


class WorkspaceCreateRequest(BaseModel):
    name: str = Field(..., min_length=1, max_length=120)
    default_domain: str = "General"
    default_subdomain: str = "Customer Feedback"


class WorkspaceUpdateRequest(BaseModel):
    name: str | None = None
    default_domain: str | None = None
    default_subdomain: str | None = None


class RawUploadRequest(BaseModel):
    filename: str = "uploaded_feedback.csv"
    content: str
    mode: str = "replace"  # 'replace' (creates active dataset) or 'append'
    mapping_overrides: dict[str, Any] | None = None
    confirmed_domain: str | None = None
    confirmed_subdomain: str | None = None


class DatasetConfirmRequest(BaseModel):
    draft_id: str
    mode: str = "replace"
    mapping_overrides: dict[str, Any] | None = None
    confirmed_domain: str | None = None
    confirmed_subdomain: str | None = None
    domain_confirmed: bool = True


class FeedbackUpdateRequest(BaseModel):
    sentiment: str | None = None
    category: str | None = None
    priority: str | None = None
    status: str | None = None
    internal_note: str | None = None
    split_role: str | None = None  # 'train_human' | 'gold_eval'
    verify_human: bool = False


class SemanticSearchRequest(BaseModel):
    query: str
    sentiment: str | None = None
    category: str | None = None
    source: str | None = None
    cluster_id: int | None = None
    min_similarity: float = 0.15


class ChatMessageRequest(BaseModel):
    conversation_id: str | None = None
    message: str
    use_web_search: bool = True


class InsightAcknowledgeRequest(BaseModel):
    acknowledged: bool


class WorkspaceSettingsPayload(BaseModel):
    settings: dict[str, Any] = Field(default_factory=dict)


class AspectAnalyzeRequest(BaseModel):
    text: str = Field(..., min_length=1)


class LlmConfigRequest(BaseModel):
    api_key: str | None = None
    model: str | None = None
    tavily_api_key: str | None = None


class WorkspaceKnowledgePayload(BaseModel):
    goals: list[str] = Field(default_factory=list)
    policies: list[str] = Field(default_factory=list)
    constraints: list[str] = Field(default_factory=list)
    focus_topics: list[str] = Field(default_factory=list)
    excluded_topics: list[str] = Field(default_factory=list)
    guidelines: str = ""
    learned_rules: list[dict[str, Any]] | None = None


class LearnedRuleRequest(BaseModel):
    kind: str = "constraint"
    text: str = Field(..., min_length=2)


class LabelAnnotationRequest(BaseModel):
    feedback_id: str
    sentiment: str | None = None
    category: str | None = None
    priority: str | None = None
    aspect_sentiments: list[dict[str, Any]] | None = None
    split_role: str = "gold_eval"
    annotator: str = "workspace_user"
    notes: str | None = None


class BulkAnnotationsRequest(BaseModel):
    annotations: list[LabelAnnotationRequest] = Field(default_factory=list)


class MlRetrainRequest(BaseModel):
    tasks: list[str] | None = None
    force_promote: bool = False
    refresh_predictions: bool = True
