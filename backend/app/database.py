"""SQLite persistence layer with strict workspace & dataset isolation."""

from __future__ import annotations

import json
import shutil
import sqlite3
import uuid
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from typing import Any, Iterator

from .config import (
    DEFAULT_WORKSPACE_ID,
    get_workspace_dir,
    sanitize_identifier,
)
from . import config

# Keep legacy DB_PATH name importable & monkeypatch-friendly for tests.
DB_PATH = config.DB_PATH

_DEFAULT_CAPABILITIES = {
    "has_valid_dates": True,
    "has_ratings": False,
    "has_explicit_sentiment": False,
    "has_explicit_category": False,
    "has_explicit_priority": False,
}


def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _db_path() -> str:
    # Honor whichever module attribute was updated by runtime config or test monkeypatching.
    default_path = str(config.DB_PATH)
    local_path = str(DB_PATH)
    if local_path != default_path and str(config.DATA_DIR) not in local_path:
        return local_path
    return default_path


@contextmanager
def get_connection() -> Iterator[sqlite3.Connection]:
    path = _db_path()
    conn = sqlite3.connect(path, check_same_thread=False, timeout=30.0)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON;")
    try:
        yield conn
    finally:
        conn.close()


def init_db() -> None:
    with get_connection() as conn:
        conn.execute("PRAGMA journal_mode = WAL;")
        conn.execute("PRAGMA synchronous = NORMAL;")
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS users (
                id TEXT PRIMARY KEY,
                email TEXT UNIQUE NOT NULL,
                password_hash TEXT NOT NULL DEFAULT '',
                display_name TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS workspaces (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                slug TEXT NOT NULL,
                default_domain TEXT NOT NULL DEFAULT 'General',
                default_subdomain TEXT NOT NULL DEFAULT 'Customer Feedback',
                owner_user_id TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS workspace_members (
                workspace_id TEXT NOT NULL,
                user_id TEXT NOT NULL,
                role TEXT NOT NULL DEFAULT 'owner',
                added_at TEXT NOT NULL,
                PRIMARY KEY (workspace_id, user_id),
                FOREIGN KEY(workspace_id) REFERENCES workspaces(id) ON DELETE CASCADE,
                FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS datasets (
                id TEXT PRIMARY KEY,
                workspace_id TEXT NOT NULL DEFAULT 'ws-default',
                filename TEXT NOT NULL,
                file_format TEXT NOT NULL,
                row_count INTEGER NOT NULL,
                ml_feature_dims INTEGER NOT NULL,
                llm_ready_count INTEGER NOT NULL,
                detected_columns_json TEXT NOT NULL,
                absa_summary_json TEXT NOT NULL DEFAULT '{}',
                uploaded_at TEXT NOT NULL,
                is_active INTEGER NOT NULL DEFAULT 1,
                raw_file_path TEXT NOT NULL DEFAULT '',
                detected_domain TEXT NOT NULL DEFAULT 'General',
                detected_subdomain TEXT NOT NULL DEFAULT 'Customer Feedback',
                domain_confidence REAL NOT NULL DEFAULT 0.0,
                domain_confirmed INTEGER NOT NULL DEFAULT 0,
                rating_scale_json TEXT NOT NULL DEFAULT '{}',
                capabilities_json TEXT NOT NULL DEFAULT '{}',
                column_mapping_json TEXT NOT NULL DEFAULT '{}',
                clustering_summary_json TEXT NOT NULL DEFAULT '{}'
            );

            CREATE TABLE IF NOT EXISTS feedback_records (
                id TEXT PRIMARY KEY,
                workspace_id TEXT NOT NULL DEFAULT 'ws-default',
                dataset_id TEXT NOT NULL,
                raw_text TEXT NOT NULL,
                cleaned_text TEXT NOT NULL,
                ml_tokens_json TEXT NOT NULL,
                customer_name TEXT NOT NULL,
                customer_company TEXT NOT NULL,
                customer_email TEXT NOT NULL,
                source TEXT NOT NULL,
                sentiment TEXT NOT NULL,
                sentiment_score REAL NOT NULL,
                vader_compound REAL NOT NULL,
                category TEXT NOT NULL,
                priority TEXT NOT NULL,
                submitted_at TEXT NOT NULL,
                tags_json TEXT NOT NULL,
                key_phrases_json TEXT NOT NULL,
                aspect_sentiments_json TEXT NOT NULL DEFAULT '[]',
                status TEXT NOT NULL DEFAULT 'Open',
                internal_note TEXT,
                embedding_json TEXT NOT NULL,
                llm_prompt_json TEXT NOT NULL DEFAULT '{}',
                rating_raw REAL,
                rating_scale TEXT,
                rating_norm REAL,
                metadata_json TEXT NOT NULL DEFAULT '{}',
                original_record_json TEXT NOT NULL DEFAULT '{}',
                cluster_id INTEGER,
                cluster_label TEXT,
                prediction_meta_json TEXT NOT NULL DEFAULT '{}',
                FOREIGN KEY(dataset_id) REFERENCES datasets(id) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS acknowledged_insights (
                insight_id TEXT PRIMARY KEY,
                acknowledged INTEGER NOT NULL DEFAULT 1
            );

            CREATE TABLE IF NOT EXISTS workspace_acknowledged_insights (
                workspace_id TEXT NOT NULL DEFAULT 'ws-default',
                insight_id TEXT NOT NULL,
                acknowledged INTEGER NOT NULL DEFAULT 1,
                PRIMARY KEY (workspace_id, insight_id)
            );

            CREATE TABLE IF NOT EXISTS workspace_settings (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                settings_json TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS workspace_settings_store (
                workspace_id TEXT PRIMARY KEY,
                settings_json TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS workspace_knowledge (
                workspace_id TEXT PRIMARY KEY,
                goals_json TEXT NOT NULL DEFAULT '[]',
                policies_json TEXT NOT NULL DEFAULT '[]',
                constraints_json TEXT NOT NULL DEFAULT '[]',
                focus_topics_json TEXT NOT NULL DEFAULT '[]',
                excluded_topics_json TEXT NOT NULL DEFAULT '[]',
                guidelines_text TEXT NOT NULL DEFAULT '',
                learned_rules_json TEXT NOT NULL DEFAULT '[]',
                updated_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS label_annotations (
                id TEXT PRIMARY KEY,
                workspace_id TEXT NOT NULL DEFAULT 'ws-default',
                dataset_id TEXT NOT NULL,
                feedback_id TEXT NOT NULL UNIQUE,
                sentiment TEXT,
                category TEXT,
                priority TEXT,
                aspect_sentiments_json TEXT,
                split_role TEXT NOT NULL DEFAULT 'train_human',
                label_source TEXT NOT NULL DEFAULT 'human_verified',
                annotator TEXT NOT NULL DEFAULT 'workspace_user',
                notes TEXT,
                updated_at TEXT NOT NULL,
                FOREIGN KEY(feedback_id) REFERENCES feedback_records(id) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS ml_model_versions (
                version_id TEXT PRIMARY KEY,
                workspace_id TEXT NOT NULL DEFAULT 'ws-default',
                dataset_id TEXT,
                task_name TEXT NOT NULL,
                algorithm TEXT NOT NULL,
                encoder_type TEXT NOT NULL,
                training_source TEXT NOT NULL,
                eval_source TEXT NOT NULL,
                train_count INTEGER NOT NULL DEFAULT 0,
                eval_count INTEGER NOT NULL DEFAULT 0,
                metrics_json TEXT NOT NULL DEFAULT '{}',
                is_active INTEGER NOT NULL DEFAULT 0,
                artifact_path TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS chat_conversations (
                id TEXT PRIMARY KEY,
                workspace_id TEXT NOT NULL DEFAULT 'ws-default',
                dataset_id TEXT,
                title TEXT NOT NULL,
                updated_at TEXT NOT NULL,
                messages_json TEXT NOT NULL,
                summary_text TEXT NOT NULL DEFAULT ''
            );
            """
        )

        # Safe additive migrations for existing SQLite databases.
        _ensure_columns(
            conn,
            "datasets",
            {
                "absa_summary_json": "TEXT NOT NULL DEFAULT '{}'",
                "workspace_id": "TEXT NOT NULL DEFAULT 'ws-default'",
                "is_active": "INTEGER NOT NULL DEFAULT 1",
                "raw_file_path": "TEXT NOT NULL DEFAULT ''",
                "detected_domain": "TEXT NOT NULL DEFAULT 'General'",
                "detected_subdomain": "TEXT NOT NULL DEFAULT 'Customer Feedback'",
                "domain_confidence": "REAL NOT NULL DEFAULT 0.0",
                "domain_confirmed": "INTEGER NOT NULL DEFAULT 0",
                "rating_scale_json": "TEXT NOT NULL DEFAULT '{}'",
                "capabilities_json": "TEXT NOT NULL DEFAULT '{}'",
                "column_mapping_json": "TEXT NOT NULL DEFAULT '{}'",
                "clustering_summary_json": "TEXT NOT NULL DEFAULT '{}'",
            },
        )
        _ensure_columns(
            conn,
            "feedback_records",
            {
                "aspect_sentiments_json": "TEXT NOT NULL DEFAULT '[]'",
                "workspace_id": "TEXT NOT NULL DEFAULT 'ws-default'",
                "rating_raw": "REAL",
                "rating_scale": "TEXT",
                "rating_norm": "REAL",
                "metadata_json": "TEXT NOT NULL DEFAULT '{}'",
                "original_record_json": "TEXT NOT NULL DEFAULT '{}'",
                "cluster_id": "INTEGER",
                "cluster_label": "TEXT",
                "prediction_meta_json": "TEXT NOT NULL DEFAULT '{}'",
            },
        )
        _ensure_columns(
            conn,
            "chat_conversations",
            {
                "workspace_id": "TEXT NOT NULL DEFAULT 'ws-default'",
                "dataset_id": "TEXT",
                "summary_text": "TEXT NOT NULL DEFAULT ''",
            },
        )

        conn.executescript(
            """
            CREATE INDEX IF NOT EXISTS idx_feedback_submitted_at
                ON feedback_records(submitted_at DESC);
            CREATE INDEX IF NOT EXISTS idx_feedback_sentiment
                ON feedback_records(sentiment);
            CREATE INDEX IF NOT EXISTS idx_feedback_category
                ON feedback_records(category);
            CREATE INDEX IF NOT EXISTS idx_feedback_source
                ON feedback_records(source);
            CREATE INDEX IF NOT EXISTS idx_datasets_ws_active
                ON datasets(workspace_id, is_active DESC, uploaded_at DESC);
            CREATE INDEX IF NOT EXISTS idx_feedback_ws_ds
                ON feedback_records(workspace_id, dataset_id, submitted_at DESC);
            CREATE INDEX IF NOT EXISTS idx_feedback_ws_cluster
                ON feedback_records(workspace_id, dataset_id, cluster_id);
            CREATE INDEX IF NOT EXISTS idx_annotations_ws_ds
                ON label_annotations(workspace_id, dataset_id, split_role);
            CREATE INDEX IF NOT EXISTS idx_models_ws_task
                ON ml_model_versions(workspace_id, task_name, is_active DESC, created_at DESC);
            CREATE INDEX IF NOT EXISTS idx_chat_ws
                ON chat_conversations(workspace_id, updated_at DESC);
            """
        )

        now = _now_iso()
        conn.execute(
            """
            INSERT OR IGNORE INTO workspaces (
                id, name, slug, default_domain, default_subdomain, owner_user_id, created_at, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                DEFAULT_WORKSPACE_ID,
                "Default Workspace",
                "default-workspace",
                "General",
                "Customer Feedback",
                None,
                now,
                now,
            ),
        )

        # Backfill legacy settings row into workspace_settings_store once.
        legacy_settings = conn.execute(
            "SELECT settings_json FROM workspace_settings WHERE id = 1"
        ).fetchone()
        if legacy_settings:
            conn.execute(
                """
                INSERT OR IGNORE INTO workspace_settings_store (workspace_id, settings_json)
                VALUES (?, ?)
                """,
                (DEFAULT_WORKSPACE_ID, legacy_settings["settings_json"]),
            )

        # Backfill legacy acknowledged insights into workspace_acknowledged_insights once.
        legacy_acks = conn.execute(
            "SELECT insight_id, acknowledged FROM acknowledged_insights"
        ).fetchall()
        if legacy_acks:
            conn.executemany(
                """
                INSERT OR IGNORE INTO workspace_acknowledged_insights (workspace_id, insight_id, acknowledged)
                VALUES (?, ?, ?)
                """,
                [(DEFAULT_WORKSPACE_ID, r["insight_id"], r["acknowledged"]) for r in legacy_acks],
            )

        # Ensure migrated workspace has a valid active dataset marker.
        ws_rows = conn.execute(
            "SELECT DISTINCT workspace_id FROM datasets"
        ).fetchall()
        for ws in ws_rows:
            ws_id = ws["workspace_id"]
            has_active = conn.execute(
                "SELECT 1 FROM datasets WHERE workspace_id = ? AND is_active = 1 LIMIT 1",
                (ws_id,),
            ).fetchone()
            if not has_active:
                conn.execute(
                    """
                    UPDATE datasets SET is_active = 1
                    WHERE id = (
                        SELECT id FROM datasets
                        WHERE workspace_id = ?
                        ORDER BY uploaded_at DESC LIMIT 1
                    )
                    """,
                    (ws_id,),
                )

        conn.commit()


def _ensure_columns(
    conn: sqlite3.Connection,
    table: str,
    columns: dict[str, str],
) -> None:
    existing = {r[1] for r in conn.execute(f"PRAGMA table_info({table})").fetchall()}
    for col_name, col_def in columns.items():
        if col_name not in existing:
            conn.execute(f"ALTER TABLE {table} ADD COLUMN {col_name} {col_def};")


def _safe_json_loads(raw: str | None, default: Any) -> Any:
    if not raw:
        return default
    try:
        parsed = json.loads(raw)
        return parsed if parsed is not None else default
    except Exception:
        return default


# ---------------------------------------------------------------------------
# Workspace Management
# ---------------------------------------------------------------------------


def ensure_workspace_exists(workspace_id: str | None) -> str:
    ws_id = sanitize_identifier(workspace_id or DEFAULT_WORKSPACE_ID, fallback=DEFAULT_WORKSPACE_ID)
    with get_connection() as conn:
        row = conn.execute("SELECT id FROM workspaces WHERE id = ?", (ws_id,)).fetchone()
        if row:
            return str(row["id"])
        if ws_id == DEFAULT_WORKSPACE_ID:
            now = _now_iso()
            conn.execute(
                """
                INSERT OR IGNORE INTO workspaces (
                    id, name, slug, default_domain, default_subdomain, owner_user_id, created_at, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    DEFAULT_WORKSPACE_ID,
                    "Default Workspace",
                    "default-workspace",
                    "General",
                    "Customer Feedback",
                    None,
                    now,
                    now,
                ),
            )
            conn.commit()
            return DEFAULT_WORKSPACE_ID
    raise ValueError(f"Workspace '{ws_id}' not found.")


def list_workspaces() -> list[dict[str, Any]]:
    with get_connection() as conn:
        rows = conn.execute(
            """
            SELECT w.*,
                   (SELECT COUNT(*) FROM datasets d WHERE d.workspace_id = w.id) AS dataset_count,
                   (SELECT COUNT(*) FROM feedback_records f WHERE f.workspace_id = w.id) AS total_records,
                   (SELECT d2.id FROM datasets d2 WHERE d2.workspace_id = w.id ORDER BY d2.is_active DESC, d2.uploaded_at DESC LIMIT 1) AS active_dataset_id,
                   (SELECT d2.filename FROM datasets d2 WHERE d2.workspace_id = w.id ORDER BY d2.is_active DESC, d2.uploaded_at DESC LIMIT 1) AS active_dataset_name,
                   EXISTS(SELECT 1 FROM workspace_knowledge k WHERE k.workspace_id = w.id) AS has_knowledge
            FROM workspaces w
            ORDER BY CASE WHEN w.id = ? THEN 0 ELSE 1 END, w.created_at ASC
            """,
            (DEFAULT_WORKSPACE_ID,),
        ).fetchall()
    return [
        {
            "id": r["id"],
            "name": r["name"],
            "slug": r["slug"],
            "default_domain": r["default_domain"],
            "default_subdomain": r["default_subdomain"],
            "owner_user_id": r["owner_user_id"],
            "dataset_count": int(r["dataset_count"] or 0),
            "total_records": int(r["total_records"] or 0),
            "active_dataset_id": r["active_dataset_id"],
            "active_dataset_name": r["active_dataset_name"],
            "has_knowledge": bool(r["has_knowledge"]),
            "created_at": r["created_at"],
            "updated_at": r["updated_at"],
        }
        for r in rows
    ]


def get_workspace(workspace_id: str) -> dict[str, Any] | None:
    return next((w for w in list_workspaces() if w["id"] == workspace_id), None)


def create_workspace(
    name: str,
    *,
    default_domain: str = "General",
    default_subdomain: str = "Customer Feedback",
    owner_user_id: str | None = None,
) -> dict[str, Any]:
    clean_name = " ".join((name or "").split()).strip()
    if not clean_name:
        raise ValueError("Workspace name is required.")
    ws_id = f"ws-{uuid.uuid4().hex[:8]}"
    slug = sanitize_identifier(clean_name.lower().replace(" ", "-"), fallback=ws_id)
    now = _now_iso()
    with get_connection() as conn:
        conn.execute(
            """
            INSERT INTO workspaces (
                id, name, slug, default_domain, default_subdomain, owner_user_id, created_at, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                ws_id,
                clean_name,
                slug,
                default_domain.strip() or "General",
                default_subdomain.strip() or "Customer Feedback",
                owner_user_id,
                now,
                now,
            ),
        )
        conn.commit()
    return get_workspace(ws_id) or {}


def rename_workspace(
    workspace_id: str,
    *,
    name: str | None = None,
    default_domain: str | None = None,
    default_subdomain: str | None = None,
) -> dict[str, Any] | None:
    existing = get_workspace(workspace_id)
    if existing is None:
        return None
    new_name = " ".join((name or existing["name"]).split()).strip() or existing["name"]
    new_domain = (
        default_domain.strip()
        if default_domain is not None and default_domain.strip()
        else existing["default_domain"]
    )
    new_subdomain = (
        default_subdomain.strip()
        if default_subdomain is not None and default_subdomain.strip()
        else existing["default_subdomain"]
    )
    new_slug = sanitize_identifier(new_name.lower().replace(" ", "-"), fallback=workspace_id)
    now = _now_iso()
    with get_connection() as conn:
        conn.execute(
            """
            UPDATE workspaces
            SET name = ?, slug = ?, default_domain = ?, default_subdomain = ?, updated_at = ?
            WHERE id = ?
            """,
            (new_name, new_slug, new_domain, new_subdomain, now, workspace_id),
        )
        conn.commit()
    return get_workspace(workspace_id)


def delete_workspace(workspace_id: str) -> bool:
    all_ws = list_workspaces()
    if len(all_ws) <= 1:
        raise ValueError("Cannot delete the sole remaining workspace.")
    if workspace_id == DEFAULT_WORKSPACE_ID:
        raise ValueError("Default workspace cannot be deleted; rename it instead or delete custom workspaces.")
    if not any(w["id"] == workspace_id for w in all_ws):
        return False

    with get_connection() as conn:
        conn.execute("DELETE FROM feedback_records WHERE workspace_id = ?", (workspace_id,))
        conn.execute("DELETE FROM datasets WHERE workspace_id = ?", (workspace_id,))
        conn.execute("DELETE FROM label_annotations WHERE workspace_id = ?", (workspace_id,))
        conn.execute("DELETE FROM ml_model_versions WHERE workspace_id = ?", (workspace_id,))
        conn.execute("DELETE FROM chat_conversations WHERE workspace_id = ?", (workspace_id,))
        conn.execute("DELETE FROM workspace_knowledge WHERE workspace_id = ?", (workspace_id,))
        conn.execute("DELETE FROM workspace_settings_store WHERE workspace_id = ?", (workspace_id,))
        conn.execute("DELETE FROM workspace_acknowledged_insights WHERE workspace_id = ?", (workspace_id,))
        conn.execute("DELETE FROM workspaces WHERE id = ?", (workspace_id,))
        conn.commit()

    ws_dir = get_workspace_dir(workspace_id)
    if ws_dir.exists():
        shutil.rmtree(ws_dir, ignore_errors=True)
    return True


# ---------------------------------------------------------------------------
# Datasets & Records (Workspace + Dataset Scoped)
# ---------------------------------------------------------------------------


def clear_all_dataset_data(workspace_id: str | None = None) -> None:
    """Clear dataset data globally (tests) or inside a single workspace."""
    with get_connection() as conn:
        if workspace_id is None:
            conn.execute("DELETE FROM label_annotations;")
            conn.execute("DELETE FROM feedback_records;")
            conn.execute("DELETE FROM datasets;")
            conn.execute("DELETE FROM ml_model_versions WHERE workspace_id != 'global';")
            conn.execute("DELETE FROM acknowledged_insights;")
            conn.execute("DELETE FROM workspace_acknowledged_insights;")
            conn.execute("DELETE FROM chat_conversations;")
        else:
            conn.execute("DELETE FROM label_annotations WHERE workspace_id = ?", (workspace_id,))
            conn.execute("DELETE FROM feedback_records WHERE workspace_id = ?", (workspace_id,))
            conn.execute("DELETE FROM datasets WHERE workspace_id = ?", (workspace_id,))
            conn.execute("DELETE FROM ml_model_versions WHERE workspace_id = ?", (workspace_id,))
            conn.execute("DELETE FROM workspace_acknowledged_insights WHERE workspace_id = ?", (workspace_id,))
            conn.execute("DELETE FROM chat_conversations WHERE workspace_id = ?", (workspace_id,))
        conn.commit()


def _dataset_row_to_dict(row: sqlite3.Row) -> dict[str, Any]:
    keys = set(row.keys())
    caps = dict(_DEFAULT_CAPABILITIES)
    caps.update(_safe_json_loads(row["capabilities_json"] if "capabilities_json" in keys else "{}", {}))
    return {
        "id": row["id"],
        "workspace_id": row["workspace_id"] if "workspace_id" in keys else DEFAULT_WORKSPACE_ID,
        "filename": row["filename"],
        "file_format": row["file_format"],
        "row_count": int(row["row_count"] or 0),
        "ml_feature_dims": int(row["ml_feature_dims"] or 0),
        "llm_ready_count": int(row["llm_ready_count"] or 0),
        "detected_columns": _safe_json_loads(row["detected_columns_json"], {}),
        "absa_summary": _safe_json_loads(row["absa_summary_json"] if "absa_summary_json" in keys else "{}", {}),
        "uploaded_at": row["uploaded_at"],
        "is_active": bool(row["is_active"]) if "is_active" in keys else True,
        "raw_file_path": row["raw_file_path"] if "raw_file_path" in keys else "",
        "detected_domain": row["detected_domain"] if "detected_domain" in keys else "General",
        "detected_subdomain": row["detected_subdomain"] if "detected_subdomain" in keys else "Customer Feedback",
        "domain_confidence": float(row["domain_confidence"] or 0.0) if "domain_confidence" in keys else 0.0,
        "domain_confirmed": bool(row["domain_confirmed"]) if "domain_confirmed" in keys else False,
        "rating_scale": _safe_json_loads(row["rating_scale_json"] if "rating_scale_json" in keys else "{}", {}),
        "capabilities": caps,
        "column_mapping": _safe_json_loads(row["column_mapping_json"] if "column_mapping_json" in keys else "{}", {}),
        "clustering_summary": _safe_json_loads(row["clustering_summary_json"] if "clustering_summary_json" in keys else "{}", {}),
    }


def list_workspace_datasets(workspace_id: str = DEFAULT_WORKSPACE_ID) -> list[dict[str, Any]]:
    with get_connection() as conn:
        rows = conn.execute(
            """
            SELECT * FROM datasets
            WHERE workspace_id = ?
            ORDER BY is_active DESC, uploaded_at DESC
            """,
            (workspace_id,),
        ).fetchall()
    return [_dataset_row_to_dict(r) for r in rows]


def get_dataset_by_id(
    dataset_id: str,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
) -> dict[str, Any] | None:
    with get_connection() as conn:
        row = conn.execute(
            "SELECT * FROM datasets WHERE id = ? AND workspace_id = ?",
            (dataset_id, workspace_id),
        ).fetchone()
    return _dataset_row_to_dict(row) if row else None


def activate_dataset(
    dataset_id: str,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
) -> dict[str, Any] | None:
    with get_connection() as conn:
        target = conn.execute(
            "SELECT id FROM datasets WHERE id = ? AND workspace_id = ?",
            (dataset_id, workspace_id),
        ).fetchone()
        if not target:
            return None
        conn.execute(
            "UPDATE datasets SET is_active = 0 WHERE workspace_id = ?",
            (workspace_id,),
        )
        conn.execute(
            "UPDATE datasets SET is_active = 1 WHERE id = ? AND workspace_id = ?",
            (dataset_id, workspace_id),
        )
        conn.commit()
    return get_dataset_by_id(dataset_id, workspace_id=workspace_id)


def delete_dataset(
    dataset_id: str,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
) -> bool:
    with get_connection() as conn:
        target = conn.execute(
            "SELECT id, is_active, raw_file_path FROM datasets WHERE id = ? AND workspace_id = ?",
            (dataset_id, workspace_id),
        ).fetchone()
        if not target:
            return False
        was_active = bool(target["is_active"])
        raw_path = str(target["raw_file_path"] or "")
        conn.execute(
            "DELETE FROM label_annotations WHERE dataset_id = ? AND workspace_id = ?",
            (dataset_id, workspace_id),
        )
        conn.execute(
            "DELETE FROM feedback_records WHERE dataset_id = ? AND workspace_id = ?",
            (dataset_id, workspace_id),
        )
        conn.execute(
            "DELETE FROM datasets WHERE id = ? AND workspace_id = ?",
            (dataset_id, workspace_id),
        )
        if was_active:
            next_row = conn.execute(
                "SELECT id FROM datasets WHERE workspace_id = ? ORDER BY uploaded_at DESC LIMIT 1",
                (workspace_id,),
            ).fetchone()
            if next_row:
                conn.execute("UPDATE datasets SET is_active = 1 WHERE id = ?", (next_row["id"],))
        conn.commit()

    if raw_path:
        try:
            from pathlib import Path

            p = Path(raw_path)
            if p.exists():
                p.unlink()
        except Exception:
            pass
    return True


def fetch_latest_dataset(
    workspace_id: str = DEFAULT_WORKSPACE_ID,
    dataset_id: str | None = None,
) -> dict[str, Any] | None:
    with get_connection() as conn:
        if dataset_id:
            row = conn.execute(
                "SELECT * FROM datasets WHERE workspace_id = ? AND id = ? LIMIT 1",
                (workspace_id, dataset_id),
            ).fetchone()
        else:
            row = conn.execute(
                """
                SELECT * FROM datasets
                WHERE workspace_id = ?
                ORDER BY is_active DESC, uploaded_at DESC
                LIMIT 1
                """,
                (workspace_id,),
            ).fetchone()
    return _dataset_row_to_dict(row) if row else None


def update_dataset_metadata(
    dataset_id: str,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
    *,
    detected_domain: str | None = None,
    detected_subdomain: str | None = None,
    domain_confirmed: bool | None = None,
    clustering_summary: dict[str, Any] | None = None,
    absa_summary: dict[str, Any] | None = None,
) -> dict[str, Any] | None:
    existing = get_dataset_by_id(dataset_id, workspace_id=workspace_id)
    if existing is None:
        return None
    updates: list[str] = []
    params: list[Any] = []
    if detected_domain is not None:
        updates.append("detected_domain = ?")
        params.append(detected_domain.strip() or existing["detected_domain"])
    if detected_subdomain is not None:
        updates.append("detected_subdomain = ?")
        params.append(detected_subdomain.strip() or existing["detected_subdomain"])
    if domain_confirmed is not None:
        updates.append("domain_confirmed = ?")
        params.append(1 if domain_confirmed else 0)
    if clustering_summary is not None:
        updates.append("clustering_summary_json = ?")
        params.append(json.dumps(clustering_summary))
    if absa_summary is not None:
        updates.append("absa_summary_json = ?")
        params.append(json.dumps(absa_summary))
    if not updates:
        return existing
    params.extend([dataset_id, workspace_id])
    with get_connection() as conn:
        conn.execute(
            f"UPDATE datasets SET {', '.join(updates)} WHERE id = ? AND workspace_id = ?",
            params,
        )
        conn.commit()
    return get_dataset_by_id(dataset_id, workspace_id=workspace_id)


def _resolve_scope_dataset_id(
    conn: sqlite3.Connection,
    workspace_id: str,
    dataset_id: str | None,
    all_workspace_datasets: bool = False,
) -> str | None:
    if all_workspace_datasets:
        return None
    if dataset_id:
        return dataset_id
    row = conn.execute(
        """
        SELECT id FROM datasets
        WHERE workspace_id = ?
        ORDER BY is_active DESC, uploaded_at DESC
        LIMIT 1
        """,
        (workspace_id,),
    ).fetchone()
    return str(row["id"]) if row else None


def count_feedback_rows(
    workspace_id: str = DEFAULT_WORKSPACE_ID,
    dataset_id: str | None = None,
    *,
    all_workspace_datasets: bool = False,
) -> int:
    with get_connection() as conn:
        resolved_ds = _resolve_scope_dataset_id(
            conn, workspace_id, dataset_id, all_workspace_datasets=all_workspace_datasets
        )
        if resolved_ds:
            return int(
                conn.execute(
                    "SELECT COUNT(*) FROM feedback_records WHERE workspace_id = ? AND dataset_id = ?",
                    (workspace_id, resolved_ds),
                ).fetchone()[0]
            )
        return int(
            conn.execute(
                "SELECT COUNT(*) FROM feedback_records WHERE workspace_id = ?",
                (workspace_id,),
            ).fetchone()[0]
        )


def _feedback_select_columns(*, include_embeddings: bool, include_original: bool = False) -> str:
    cols = (
        "id, workspace_id, dataset_id, raw_text, cleaned_text, ml_tokens_json, "
        "customer_name, customer_company, customer_email, source, "
        "sentiment, sentiment_score, vader_compound, category, priority, "
        "submitted_at, tags_json, key_phrases_json, aspect_sentiments_json, "
        "status, internal_note, rating_raw, rating_scale, rating_norm, "
        "metadata_json, cluster_id, cluster_label, prediction_meta_json"
    )
    if include_embeddings:
        cols += ", embedding_json"
    if include_original:
        cols += ", original_record_json"
    return cols


def fetch_all_feedback_rows(
    *,
    include_embeddings: bool = False,
    include_original: bool = False,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
    dataset_id: str | None = None,
    all_workspace_datasets: bool = False,
) -> list[dict[str, Any]]:
    """Fetch processed feedback records scoped cleanly by workspace and active dataset."""
    cols = _feedback_select_columns(
        include_embeddings=include_embeddings,
        include_original=include_original,
    )
    with get_connection() as conn:
        resolved_ds = _resolve_scope_dataset_id(
            conn, workspace_id, dataset_id, all_workspace_datasets=all_workspace_datasets
        )
        if resolved_ds:
            rows = conn.execute(
                f"""
                SELECT {cols} FROM feedback_records
                WHERE workspace_id = ? AND dataset_id = ?
                ORDER BY CASE WHEN submitted_at IS NULL OR submitted_at = '' THEN 1 ELSE 0 END ASC,
                         submitted_at DESC, rowid DESC
                """,
                (workspace_id, resolved_ds),
            ).fetchall()
        else:
            rows = conn.execute(
                f"""
                SELECT {cols} FROM feedback_records
                WHERE workspace_id = ?
                ORDER BY CASE WHEN submitted_at IS NULL OR submitted_at = '' THEN 1 ELSE 0 END ASC,
                         submitted_at DESC, rowid DESC
                """,
                (workspace_id,),
            ).fetchall()
    return [
        _row_to_dict(r, include_embeddings=include_embeddings, include_original=include_original)
        for r in rows
    ]


def _resolve_date_cutoff(
    conn: sqlite3.Connection,
    date_range: str | None,
    *,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
    dataset_id: str | None = None,
) -> str | None:
    if not date_range:
        return None
    normalized = date_range.strip().lower()
    days_map = {
        "7d": 7,
        "30d": 30,
        "90d": 90,
        "ytd": 365,
    }
    days = days_map.get(normalized)
    if days is None:
        return None

    if dataset_id:
        row = conn.execute(
            "SELECT MAX(NULLIF(submitted_at, '')) FROM feedback_records WHERE workspace_id = ? AND dataset_id = ?",
            (workspace_id, dataset_id),
        ).fetchone()
    else:
        row = conn.execute(
            "SELECT MAX(NULLIF(submitted_at, '')) FROM feedback_records WHERE workspace_id = ?",
            (workspace_id,),
        ).fetchone()
    if not row or not row[0]:
        return None
    try:
        latest = datetime.fromisoformat(str(row[0]).replace("Z", "+00:00"))
        if latest.tzinfo is None:
            latest = latest.replace(tzinfo=timezone.utc)
        cutoff = latest - timedelta(days=days)
        return cutoff.isoformat()
    except Exception:
        return None


def fetch_feedback_by_id(
    feedback_id: str,
    *,
    workspace_id: str | None = DEFAULT_WORKSPACE_ID,
    include_embeddings: bool = False,
) -> dict[str, Any] | None:
    """Fetch a single feedback record by ID scoped to workspace."""
    cols = _feedback_select_columns(include_embeddings=include_embeddings, include_original=True)
    with get_connection() as conn:
        if workspace_id:
            row = conn.execute(
                f"SELECT {cols} FROM feedback_records WHERE id = ? AND workspace_id = ?",
                (feedback_id, workspace_id),
            ).fetchone()
        else:
            row = conn.execute(
                f"SELECT {cols} FROM feedback_records WHERE id = ?",
                (feedback_id,),
            ).fetchone()
    if row is None:
        return None
    return _row_to_dict(row, include_embeddings=include_embeddings, include_original=True)


def fetch_feedback_page(
    *,
    page: int = 1,
    page_size: int = 20,
    search: str | None = None,
    sentiment: str | None = None,
    category: str | None = None,
    priority: str | None = None,
    aspect: str | None = None,
    source: str | None = None,
    cluster_id: int | None = None,
    cutoff_iso: str | None = None,
    date_range: str | None = None,
    sort_by: str = "date",
    sort_order: str = "desc",
    workspace_id: str = DEFAULT_WORKSPACE_ID,
    dataset_id: str | None = None,
    all_workspace_datasets: bool = False,
) -> dict[str, Any]:
    """Server-side filtered, sorted & paginated feedback query with accurate stats."""
    with get_connection() as conn:
        resolved_ds = _resolve_scope_dataset_id(
            conn, workspace_id, dataset_id, all_workspace_datasets=all_workspace_datasets
        )
        scope_clauses = ["workspace_id = ?"]
        scope_params: list[Any] = [workspace_id]
        if resolved_ds:
            scope_clauses.append("dataset_id = ?")
            scope_params.append(resolved_ds)
        scope_sql = " AND ".join(scope_clauses)

        dataset_total = int(
            conn.execute(
                f"SELECT COUNT(*) FROM feedback_records WHERE {scope_sql}",
                scope_params,
            ).fetchone()[0]
        )
        effective_cutoff = cutoff_iso or _resolve_date_cutoff(
            conn,
            date_range,
            workspace_id=workspace_id,
            dataset_id=resolved_ds,
        )

        base_clauses: list[str] = list(scope_clauses)
        base_params: list[Any] = list(scope_params)

        if category and category != "All":
            base_clauses.append("category = ?")
            base_params.append(category)
        if priority and priority != "All":
            base_clauses.append("LOWER(priority) = LOWER(?)")
            base_params.append(priority)
        if cluster_id is not None:
            base_clauses.append("cluster_id = ?")
            base_params.append(cluster_id)
        if aspect and aspect != "All":
            base_clauses.append(
                "EXISTS (SELECT 1 FROM json_each(COALESCE(feedback_records.aspect_sentiments_json, '[]')) AS j "
                "WHERE LOWER(json_extract(j.value, '$.aspect')) = LOWER(?))"
            )
            base_params.append(aspect)
        if source and source != "All":
            base_clauses.append("source = ?")
            base_params.append(source)
        if effective_cutoff:
            base_clauses.append("(submitted_at != '' AND submitted_at >= ?)")
            base_params.append(effective_cutoff)
        if search and search.strip():
            q = f"%{search.strip()}%"
            base_clauses.append(
                "(raw_text LIKE ? OR cleaned_text LIKE ? OR customer_name LIKE ? "
                "OR customer_company LIKE ? OR customer_email LIKE ? OR category LIKE ? "
                "OR id LIKE ? OR COALESCE(cluster_label, '') LIKE ? "
                "OR LOWER(COALESCE(metadata_json, '')) LIKE LOWER(?) "
                "OR LOWER(COALESCE(key_phrases_json, '')) LIKE LOWER(?) "
                "OR LOWER(COALESCE(aspect_sentiments_json, '')) LIKE LOWER(?))"
            )
            base_params.extend([q, q, q, q, q, q, q, q, q, q, q])

        base_where_sql = f"WHERE {' AND '.join(base_clauses)}"
        stats_row = conn.execute(
            f"""
            SELECT
                COUNT(*) AS total_cnt,
                COALESCE(SUM(CASE WHEN sentiment = 'Positive' THEN 1 ELSE 0 END), 0) AS pos_cnt,
                COALESCE(SUM(CASE WHEN sentiment = 'Negative' THEN 1 ELSE 0 END), 0) AS neg_cnt,
                COALESCE(SUM(CASE WHEN sentiment = 'Neutral' THEN 1 ELSE 0 END), 0) AS neu_cnt
            FROM feedback_records
            {base_where_sql}
            """,
            base_params,
        ).fetchone()

        stats_total = int(stats_row["total_cnt"] or 0)
        stats_pos = int(stats_row["pos_cnt"] or 0)
        stats_neg = int(stats_row["neg_cnt"] or 0)
        stats_neu = int(stats_row["neu_cnt"] or 0)

        full_clauses = list(base_clauses)
        full_params = list(base_params)
        if sentiment and sentiment != "All":
            full_clauses.append("LOWER(sentiment) = LOWER(?)")
            full_params.append(sentiment)

        where_sql = f"WHERE {' AND '.join(full_clauses)}"
        offset = max(0, (page - 1) * page_size)
        order_dir = "ASC" if str(sort_order).lower() == "asc" else "DESC"

        sort_expr_map = {
            "date": (
                f"CASE WHEN submitted_at IS NULL OR submitted_at = '' THEN 1 ELSE 0 END ASC, "
                f"submitted_at {order_dir}, rowid {order_dir}"
            ),
            "sentiment": f"sentiment {order_dir}, submitted_at DESC, rowid DESC",
            "priority": (
                f"CASE priority WHEN 'Critical' THEN 4 WHEN 'High' THEN 3 "
                f"WHEN 'Medium' THEN 2 ELSE 1 END {order_dir}, submitted_at DESC, rowid DESC"
            ),
            "category": f"category {order_dir}, submitted_at DESC, rowid DESC",
            "source": f"source {order_dir}, submitted_at DESC, rowid DESC",
            "rating": f"COALESCE(rating_norm, -99.0) {order_dir}, submitted_at DESC, rowid DESC",
            "id": f"id {order_dir}",
        }
        order_sql = sort_expr_map.get(str(sort_by).lower(), sort_expr_map["date"])

        total = int(
            conn.execute(
                f"SELECT COUNT(*) FROM feedback_records {where_sql}", full_params
            ).fetchone()[0]
        )
        cols = _feedback_select_columns(include_embeddings=False)
        rows = conn.execute(
            f"""
            SELECT {cols}
            FROM feedback_records
            {where_sql}
            ORDER BY {order_sql}
            LIMIT ? OFFSET ?
            """,
            [*full_params, page_size, offset],
        ).fetchall()

        categories = [
            r[0]
            for r in conn.execute(
                f"SELECT DISTINCT category FROM feedback_records WHERE {scope_sql} ORDER BY category",
                scope_params,
            ).fetchall()
        ]
        sources = [
            r[0]
            for r in conn.execute(
                f"SELECT DISTINCT source FROM feedback_records WHERE {scope_sql} ORDER BY source",
                scope_params,
            ).fetchall()
        ]
        priorities = [
            r[0]
            for r in conn.execute(
                f"""
                SELECT DISTINCT priority FROM feedback_records
                WHERE {scope_sql}
                ORDER BY CASE priority
                    WHEN 'Critical' THEN 4
                    WHEN 'High' THEN 3
                    WHEN 'Medium' THEN 2
                    ELSE 1
                END DESC
                """,
                scope_params,
            ).fetchall()
        ]
        top_cats = [
            r[0]
            for r in conn.execute(
                f"""
                SELECT category FROM feedback_records
                WHERE {scope_sql}
                GROUP BY category
                ORDER BY COUNT(*) DESC
                LIMIT 6
                """,
                scope_params,
            ).fetchall()
        ]

    return {
        "has_data": dataset_total > 0,
        "dataset_total": dataset_total,
        "total": total,
        "page": page,
        "page_size": page_size,
        "sentiment_counts": {
            "total": stats_total,
            "Positive": stats_pos,
            "Negative": stats_neg,
            "Neutral": stats_neu,
        },
        "categories": categories,
        "priorities": priorities,
        "sources": sources,
        "search_suggestions": top_cats,
        "items": [_row_to_dict(r, include_embeddings=False) for r in rows],
    }


def _row_to_dict(
    row: sqlite3.Row,
    *,
    include_embeddings: bool,
    include_original: bool = False,
) -> dict[str, Any]:
    keys = set(row.keys())
    data: dict[str, Any] = {
        "id": row["id"],
        "workspace_id": row["workspace_id"] if "workspace_id" in keys else DEFAULT_WORKSPACE_ID,
        "dataset_id": row["dataset_id"],
        "text": row["raw_text"],
        "cleaned_text": row["cleaned_text"],
        "ml_tokens": _safe_json_loads(row["ml_tokens_json"], []),
        "customer_name": row["customer_name"],
        "customer_company": row["customer_company"],
        "customer_email": row["customer_email"],
        "source": row["source"],
        "sentiment": row["sentiment"],
        "sentiment_score": row["sentiment_score"],
        "vader_compound": row["vader_compound"],
        "category": row["category"],
        "priority": row["priority"],
        "submitted_at": row["submitted_at"],
        "tags": _safe_json_loads(row["tags_json"], []),
        "key_phrases": _safe_json_loads(row["key_phrases_json"], []),
        "aspect_sentiments": _safe_json_loads(
            row["aspect_sentiments_json"] if "aspect_sentiments_json" in keys else "[]",
            [],
        ),
        "status": row["status"],
        "internal_note": row["internal_note"],
        "rating_raw": row["rating_raw"] if "rating_raw" in keys else None,
        "rating_scale": row["rating_scale"] if "rating_scale" in keys else None,
        "rating_norm": row["rating_norm"] if "rating_norm" in keys else None,
        "metadata": _safe_json_loads(
            row["metadata_json"] if "metadata_json" in keys else "{}", {}
        ),
        "cluster_id": row["cluster_id"] if "cluster_id" in keys else None,
        "cluster_label": row["cluster_label"] if "cluster_label" in keys else None,
        "prediction_meta": _safe_json_loads(
            row["prediction_meta_json"] if "prediction_meta_json" in keys else "{}", {}
        ),
    }
    if include_embeddings and "embedding_json" in keys:
        data["embedding"] = _safe_json_loads(row["embedding_json"], [])
    if include_original and "original_record_json" in keys:
        data["original_record"] = _safe_json_loads(row["original_record_json"], {})
    return data


def save_aspect_sentiments_backfill(
    record_updates: list[tuple[str, str]],
    *,
    dataset_id: str | None = None,
    absa_summary: dict[str, Any] | None = None,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
) -> None:
    """Persist computed ML aspect sentiments for existing records and dataset summary."""
    with get_connection() as conn:
        if record_updates:
            conn.executemany(
                "UPDATE feedback_records SET aspect_sentiments_json = ? WHERE id = ? AND workspace_id = ?",
                [(payload, rec_id, workspace_id) for payload, rec_id in record_updates],
            )
        if dataset_id and absa_summary is not None:
            conn.execute(
                "UPDATE datasets SET absa_summary_json = ? WHERE id = ? AND workspace_id = ?",
                (json.dumps(absa_summary), dataset_id, workspace_id),
            )
        conn.commit()


# ---------------------------------------------------------------------------
# Workspace Settings, Insights & Business Knowledge
# ---------------------------------------------------------------------------


def fetch_workspace_settings(workspace_id: str = DEFAULT_WORKSPACE_ID) -> dict[str, Any]:
    with get_connection() as conn:
        row = conn.execute(
            "SELECT settings_json FROM workspace_settings_store WHERE workspace_id = ?",
            (workspace_id,),
        ).fetchone()
        if not row and workspace_id == DEFAULT_WORKSPACE_ID:
            row = conn.execute(
                "SELECT settings_json FROM workspace_settings WHERE id = 1"
            ).fetchone()
    if not row:
        return {}
    parsed = _safe_json_loads(row["settings_json"], {})
    return parsed if isinstance(parsed, dict) else {}


def save_workspace_settings(
    settings: dict[str, Any],
    workspace_id: str = DEFAULT_WORKSPACE_ID,
) -> None:
    payload = json.dumps(settings)
    with get_connection() as conn:
        conn.execute(
            """
            INSERT INTO workspace_settings_store (workspace_id, settings_json)
            VALUES (?, ?)
            ON CONFLICT(workspace_id) DO UPDATE SET settings_json = excluded.settings_json
            """,
            (workspace_id, payload),
        )
        if workspace_id == DEFAULT_WORKSPACE_ID:
            conn.execute(
                """
                INSERT INTO workspace_settings (id, settings_json)
                VALUES (1, ?)
                ON CONFLICT(id) DO UPDATE SET settings_json = excluded.settings_json
                """,
                (payload,),
            )
        conn.commit()


def fetch_acknowledged_insights(workspace_id: str = DEFAULT_WORKSPACE_ID) -> set[str]:
    with get_connection() as conn:
        rows = conn.execute(
            "SELECT insight_id FROM workspace_acknowledged_insights WHERE workspace_id = ? AND acknowledged = 1",
            (workspace_id,),
        ).fetchall()
    return {str(r["insight_id"]) for r in rows}


def set_insight_acknowledged(
    insight_id: str,
    acknowledged: bool,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
) -> None:
    with get_connection() as conn:
        conn.execute(
            """
            INSERT INTO workspace_acknowledged_insights (workspace_id, insight_id, acknowledged)
            VALUES (?, ?, ?)
            ON CONFLICT(workspace_id, insight_id) DO UPDATE SET acknowledged = excluded.acknowledged
            """,
            (workspace_id, insight_id, 1 if acknowledged else 0),
        )
        if workspace_id == DEFAULT_WORKSPACE_ID:
            conn.execute(
                """
                INSERT INTO acknowledged_insights (insight_id, acknowledged)
                VALUES (?, ?)
                ON CONFLICT(insight_id) DO UPDATE SET acknowledged = excluded.acknowledged
                """,
                (insight_id, 1 if acknowledged else 0),
            )
        conn.commit()


def fetch_workspace_knowledge(workspace_id: str = DEFAULT_WORKSPACE_ID) -> dict[str, Any]:
    with get_connection() as conn:
        row = conn.execute(
            "SELECT * FROM workspace_knowledge WHERE workspace_id = ?",
            (workspace_id,),
        ).fetchone()
    if not row:
        return {
            "workspace_id": workspace_id,
            "goals": [],
            "policies": [],
            "constraints": [],
            "focus_topics": [],
            "excluded_topics": [],
            "guidelines": "",
            "learned_rules": [],
            "updated_at": None,
        }
    return {
        "workspace_id": row["workspace_id"],
        "goals": _safe_json_loads(row["goals_json"], []),
        "policies": _safe_json_loads(row["policies_json"], []),
        "constraints": _safe_json_loads(row["constraints_json"], []),
        "focus_topics": _safe_json_loads(row["focus_topics_json"], []),
        "excluded_topics": _safe_json_loads(row["excluded_topics_json"], []),
        "guidelines": row["guidelines_text"] or "",
        "learned_rules": _safe_json_loads(row["learned_rules_json"], []),
        "updated_at": row["updated_at"],
    }


def save_workspace_knowledge(
    knowledge: dict[str, Any],
    workspace_id: str = DEFAULT_WORKSPACE_ID,
) -> dict[str, Any]:
    now = _now_iso()
    with get_connection() as conn:
        conn.execute(
            """
            INSERT INTO workspace_knowledge (
                workspace_id, goals_json, policies_json, constraints_json,
                focus_topics_json, excluded_topics_json, guidelines_text,
                learned_rules_json, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(workspace_id) DO UPDATE SET
                goals_json = excluded.goals_json,
                policies_json = excluded.policies_json,
                constraints_json = excluded.constraints_json,
                focus_topics_json = excluded.focus_topics_json,
                excluded_topics_json = excluded.excluded_topics_json,
                guidelines_text = excluded.guidelines_text,
                learned_rules_json = excluded.learned_rules_json,
                updated_at = excluded.updated_at
            """,
            (
                workspace_id,
                json.dumps([str(x).strip() for x in knowledge.get("goals", []) if str(x).strip()]),
                json.dumps([str(x).strip() for x in knowledge.get("policies", []) if str(x).strip()]),
                json.dumps([str(x).strip() for x in knowledge.get("constraints", []) if str(x).strip()]),
                json.dumps([str(x).strip() for x in knowledge.get("focus_topics", []) if str(x).strip()]),
                json.dumps([str(x).strip() for x in knowledge.get("excluded_topics", []) if str(x).strip()]),
                str(knowledge.get("guidelines", "") or "").strip(),
                json.dumps(knowledge.get("learned_rules", [])),
                now,
            ),
        )
        conn.commit()
    return fetch_workspace_knowledge(workspace_id)


# ---------------------------------------------------------------------------
# Human Annotations & Gold Evaluation Set
# ---------------------------------------------------------------------------


def upsert_label_annotation(
    *,
    workspace_id: str,
    dataset_id: str,
    feedback_id: str,
    sentiment: str | None = None,
    category: str | None = None,
    priority: str | None = None,
    aspect_sentiments: list[dict[str, Any]] | None = None,
    split_role: str = "train_human",
    label_source: str = "human_verified",
    annotator: str = "workspace_user",
    notes: str | None = None,
) -> dict[str, Any]:
    ann_id = f"ann-{uuid.uuid4().hex[:10]}"
    now = _now_iso()
    aspect_json = json.dumps(aspect_sentiments) if aspect_sentiments is not None else None
    with get_connection() as conn:
        conn.execute(
            """
            INSERT INTO label_annotations (
                id, workspace_id, dataset_id, feedback_id, sentiment, category,
                priority, aspect_sentiments_json, split_role, label_source,
                annotator, notes, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(feedback_id) DO UPDATE SET
                sentiment = COALESCE(excluded.sentiment, label_annotations.sentiment),
                category = COALESCE(excluded.category, label_annotations.category),
                priority = COALESCE(excluded.priority, label_annotations.priority),
                aspect_sentiments_json = COALESCE(excluded.aspect_sentiments_json, label_annotations.aspect_sentiments_json),
                split_role = excluded.split_role,
                label_source = excluded.label_source,
                annotator = excluded.annotator,
                notes = COALESCE(excluded.notes, label_annotations.notes),
                updated_at = excluded.updated_at
            """,
            (
                ann_id,
                workspace_id,
                dataset_id,
                feedback_id,
                sentiment,
                category,
                priority,
                aspect_json,
                split_role if split_role in {"train_human", "gold_eval"} else "train_human",
                label_source,
                annotator,
                notes,
                now,
            ),
        )
        conn.commit()
        row = conn.execute(
            "SELECT * FROM label_annotations WHERE feedback_id = ?",
            (feedback_id,),
        ).fetchone()
    return _annotation_row_to_dict(row) if row else {}


def list_label_annotations(
    *,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
    dataset_id: str | None = None,
    split_role: str | None = None,
) -> list[dict[str, Any]]:
    clauses = ["a.workspace_id = ?"]
    params: list[Any] = [workspace_id]
    if dataset_id:
        clauses.append("a.dataset_id = ?")
        params.append(dataset_id)
    if split_role:
        clauses.append("a.split_role = ?")
        params.append(split_role)
    where_sql = f"WHERE {' AND '.join(clauses)}"
    with get_connection() as conn:
        rows = conn.execute(
            f"""
            SELECT a.*, f.raw_text, f.cleaned_text, f.rating_raw, f.rating_scale,
                   f.sentiment AS predicted_sentiment, f.category AS predicted_category,
                   f.priority AS predicted_priority
            FROM label_annotations a
            JOIN feedback_records f ON f.id = a.feedback_id
            {where_sql}
            ORDER BY a.updated_at DESC
            """,
            params,
        ).fetchall()
    return [_annotation_row_to_dict(r, with_text=True) for r in rows]


def _annotation_row_to_dict(row: sqlite3.Row, *, with_text: bool = False) -> dict[str, Any]:
    data = {
        "id": row["id"],
        "workspace_id": row["workspace_id"],
        "dataset_id": row["dataset_id"],
        "feedback_id": row["feedback_id"],
        "sentiment": row["sentiment"],
        "category": row["category"],
        "priority": row["priority"],
        "aspect_sentiments": _safe_json_loads(row["aspect_sentiments_json"], None),
        "split_role": row["split_role"],
        "label_source": row["label_source"],
        "annotator": row["annotator"],
        "notes": row["notes"],
        "updated_at": row["updated_at"],
    }
    if with_text and "raw_text" in row.keys():
        data["raw_text"] = row["raw_text"]
        data["cleaned_text"] = row["cleaned_text"]
        data["rating_raw"] = row["rating_raw"]
        data["rating_scale"] = row["rating_scale"]
        data["predicted_sentiment"] = row["predicted_sentiment"]
        data["predicted_category"] = row["predicted_category"]
        data["predicted_priority"] = row["predicted_priority"]
    return data


# ---------------------------------------------------------------------------
# ML Model Versions Registry
# ---------------------------------------------------------------------------


def register_model_version(
    *,
    version_id: str | None = None,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
    dataset_id: str | None = None,
    task_name: str,
    algorithm: str,
    encoder_type: str,
    training_source: str,
    eval_source: str,
    train_count: int,
    eval_count: int,
    metrics: dict[str, Any],
    is_active: bool = False,
    artifact_path: str = "",
) -> dict[str, Any]:
    vid = version_id or f"mdl-{task_name}-{uuid.uuid4().hex[:8]}"
    now = _now_iso()
    with get_connection() as conn:
        if is_active:
            conn.execute(
                "UPDATE ml_model_versions SET is_active = 0 WHERE workspace_id = ? AND task_name = ?",
                (workspace_id, task_name),
            )
        conn.execute(
            """
            INSERT OR REPLACE INTO ml_model_versions (
                version_id, workspace_id, dataset_id, task_name, algorithm,
                encoder_type, training_source, eval_source, train_count, eval_count,
                metrics_json, is_active, artifact_path, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                vid,
                workspace_id,
                dataset_id,
                task_name,
                algorithm,
                encoder_type,
                training_source,
                eval_source,
                int(train_count),
                int(eval_count),
                json.dumps(metrics),
                1 if is_active else 0,
                artifact_path,
                now,
            ),
        )
        conn.commit()
        row = conn.execute(
            "SELECT * FROM ml_model_versions WHERE version_id = ?", (vid,)
        ).fetchone()
    return _model_version_row_to_dict(row) if row else {}


def activate_model_version(
    version_id: str,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
) -> dict[str, Any] | None:
    with get_connection() as conn:
        target = conn.execute(
            "SELECT * FROM ml_model_versions WHERE version_id = ? AND workspace_id = ?",
            (version_id, workspace_id),
        ).fetchone()
        if not target:
            return None
        conn.execute(
            "UPDATE ml_model_versions SET is_active = 0 WHERE workspace_id = ? AND task_name = ?",
            (workspace_id, target["task_name"]),
        )
        conn.execute(
            "UPDATE ml_model_versions SET is_active = 1 WHERE version_id = ?",
            (version_id,),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM ml_model_versions WHERE version_id = ?", (version_id,)
        ).fetchone()
    return _model_version_row_to_dict(updated) if updated else None


def list_model_versions(
    *,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
    task_name: str | None = None,
    include_global: bool = False,
) -> list[dict[str, Any]]:
    ws_list = [workspace_id, "global"] if include_global and workspace_id != "global" else [workspace_id]
    placeholders = ",".join("?" for _ in ws_list)
    clauses = [f"workspace_id IN ({placeholders})"]
    params: list[Any] = list(ws_list)
    if task_name:
        clauses.append("task_name = ?")
        params.append(task_name)
    where_sql = f"WHERE {' AND '.join(clauses)}"
    with get_connection() as conn:
        rows = conn.execute(
            f"""
            SELECT * FROM ml_model_versions
            {where_sql}
            ORDER BY is_active DESC, created_at DESC
            """,
            params,
        ).fetchall()
    return [_model_version_row_to_dict(r) for r in rows]


def get_active_model_version(
    task_name: str,
    workspace_id: str = DEFAULT_WORKSPACE_ID,
) -> dict[str, Any] | None:
    with get_connection() as conn:
        row = conn.execute(
            """
            SELECT * FROM ml_model_versions
            WHERE workspace_id = ? AND task_name = ? AND is_active = 1
            ORDER BY created_at DESC LIMIT 1
            """,
            (workspace_id, task_name),
        ).fetchone()
    return _model_version_row_to_dict(row) if row else None


def _model_version_row_to_dict(row: sqlite3.Row) -> dict[str, Any]:
    return {
        "version_id": row["version_id"],
        "workspace_id": row["workspace_id"],
        "dataset_id": row["dataset_id"],
        "task_name": row["task_name"],
        "algorithm": row["algorithm"],
        "encoder_type": row["encoder_type"],
        "training_source": row["training_source"],
        "eval_source": row["eval_source"],
        "train_count": int(row["train_count"] or 0),
        "eval_count": int(row["eval_count"] or 0),
        "metrics": _safe_json_loads(row["metrics_json"], {}),
        "is_active": bool(row["is_active"]),
        "artifact_path": row["artifact_path"],
        "created_at": row["created_at"],
    }
