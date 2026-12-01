"""Backend configuration keeping all data, NLTK corpora, and ML artifacts inside this folder."""

from __future__ import annotations

import os
import re
from pathlib import Path
import nltk

BACKEND_ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = BACKEND_ROOT / "data"
NLTK_DATA_DIR = BACKEND_ROOT / "nltk_data"
ENV_PATH = BACKEND_ROOT / ".env"
DB_PATH = DATA_DIR / "feedback_intelligence.db"
VECTOR_ARTIFACT_PATH = DATA_DIR / "ml_features.npz"
LLM_JSONL_PATH = DATA_DIR / "llm_prepared_corpus.jsonl"

DEFAULT_WORKSPACE_ID = "ws-default"
GLOBAL_WORKSPACE_SCOPE = "global"
DEFAULT_EMBEDDING_MODEL = "sentence-transformers/all-MiniLM-L6-v2"

DEFAULT_HF_LLM_MODEL = "Qwen/Qwen3.5-9B"
DEFAULT_HF_ROUTER_URL = "https://router.huggingface.co/v1/chat/completions"
DEFAULT_TAVILY_API_URL = "https://api.tavily.com/search"

DATA_DIR.mkdir(parents=True, exist_ok=True)
NLTK_DATA_DIR.mkdir(parents=True, exist_ok=True)

os.environ.setdefault("HF_HOME", str(DATA_DIR / "hf_cache"))
os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")

if str(NLTK_DATA_DIR) not in nltk.data.path:
    nltk.data.path.insert(0, str(NLTK_DATA_DIR))

_SAFE_ID_RE = re.compile(r"[^a-zA-Z0-9._-]+")


def sanitize_identifier(raw_id: str, *, fallback: str = DEFAULT_WORKSPACE_ID) -> str:
    """Normalize workspace/dataset identifiers so disk paths stay safely confined."""
    cleaned = _SAFE_ID_RE.sub("-", (raw_id or "").strip()).strip(".-")
    return cleaned[:80] if cleaned else fallback


def get_data_dir() -> Path:
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    return DATA_DIR


def get_global_models_dir() -> Path:
    path = get_data_dir() / "global_models"
    path.mkdir(parents=True, exist_ok=True)
    return path


def get_workspace_dir(workspace_id: str) -> Path:
    safe_ws = sanitize_identifier(workspace_id, fallback=DEFAULT_WORKSPACE_ID)
    path = get_data_dir() / "workspaces" / safe_ws
    path.mkdir(parents=True, exist_ok=True)
    return path


def get_workspace_raw_dir(workspace_id: str) -> Path:
    path = get_workspace_dir(workspace_id) / "raw"
    path.mkdir(parents=True, exist_ok=True)
    return path


def get_workspace_models_dir(workspace_id: str, task_name: str | None = None) -> Path:
    base = (
        get_global_models_dir()
        if workspace_id == GLOBAL_WORKSPACE_SCOPE
        else get_workspace_dir(workspace_id) / "models"
    )
    if task_name:
        base = base / sanitize_identifier(task_name, fallback="general")
    base.mkdir(parents=True, exist_ok=True)
    return base


def get_workspace_llm_jsonl_path(workspace_id: str) -> Path:
    if workspace_id == DEFAULT_WORKSPACE_ID and LLM_JSONL_PATH.parent != get_data_dir():
        return LLM_JSONL_PATH
    return get_workspace_dir(workspace_id) / "llm_prepared_corpus.jsonl"


def get_workspace_vectorizer_path(workspace_id: str) -> Path:
    return get_workspace_dir(workspace_id) / "vectorizer_pipeline.pkl"


def get_workspace_absa_path(workspace_id: str) -> Path:
    return get_workspace_dir(workspace_id) / "absa_pipeline.pkl"


def load_local_env() -> None:
    """Populate os.environ from backend/.env without overwriting existing variables."""
    if not ENV_PATH.exists():
        return
    for raw_line in ENV_PATH.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip('"').strip("'")
        if key and key not in os.environ:
            os.environ[key] = value


load_local_env()


def mask_secret(token: str) -> str:
    clean = (token or "").strip()
    if not clean:
        return ""
    if len(clean) <= 10:
        return "*" * len(clean)
    return f"{clean[:6]}...{clean[-4:]}"
