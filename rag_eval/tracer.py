"""Non-invasive RAG trace logger (JSONL + optional Langfuse export).

Zero behavior or latency impact when RAG_EVAL_TRACE != "1" and Langfuse keys are unset.
All secrets and student PII (emails, phone numbers, API keys) are redacted before writing.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
from contextlib import nullcontext
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional

TRACES_DIR = Path(__file__).resolve().parent / "traces"

_RE_EMAIL = re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b")
_RE_PHONE = re.compile(r"(?<!\d)(?:\+?\d[\d\s\-()]{8,14}\d)(?!\d)")
_RE_SECRET = re.compile(r"\b(?:gsk_|AIza|sk-|hf_|pk-lf-|sk-lf-)[A-Za-z0-9_\-]{8,}\b")


def is_tracing_enabled() -> bool:
    return os.environ.get("RAG_EVAL_TRACE", "0").strip().lower() in {"1", "true", "yes"}


def _hash_id(value: Optional[str]) -> Optional[str]:
    if not value:
        return None
    return "anon_" + hashlib.sha256(value.encode("utf-8")).hexdigest()[:10]


def redact_text(text: str) -> str:
    """Strips secrets, emails, and phone numbers from trace strings."""
    if not text:
        return ""
    cleaned = _RE_SECRET.sub("[REDACTED_SECRET]", text)
    cleaned = _RE_EMAIL.sub("[REDACTED_EMAIL]", cleaned)
    cleaned = _RE_PHONE.sub("[REDACTED_PHONE]", cleaned)
    return cleaned


def redact_candidates(candidates: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    """Masks student PII while keeping non-identifying retrieval signals & rank metrics."""
    safe: List[Dict[str, Any]] = []
    for idx, c in enumerate(candidates):
        safe.append(
            {
                "rank": idx + 1,
                "student_hash": _hash_id(str(c.get("student_id") or "")),
                "branch": c.get("branch"),
                "cgpa": c.get("cgpa"),
                "backlogs": c.get("backlogs", 0),
                "matched_skills": c.get("matched_skills") or [],
                "match_score": c.get("match_score"),
                "cos_sim": c.get("cos_sim"),
                "rrf_score": c.get("rrf_score"),
            }
        )
    return safe


def _get_langfuse_client() -> Any:
    pub = os.environ.get("LANGFUSE_PUBLIC_KEY", "").strip()
    sec = os.environ.get("LANGFUSE_SECRET_KEY", "").strip()
    if not pub or not sec:
        return None
    try:
        from langfuse import Langfuse  # type: ignore

        return Langfuse(
            public_key=pub,
            secret_key=sec,
            host=os.environ.get("LANGFUSE_HOST", "https://cloud.langfuse.com"),
        )
    except Exception:
        return None


def log_rag_trace(
    *,
    trace_id: str,
    bot_type: str,
    raw_query: str,
    okf_data: Optional[Dict[str, Any]] = None,
    retrieved_candidates: Optional[List[Dict[str, Any]]] = None,
    final_prompt: str = "",
    answer: str = "",
    latencies_ms: Optional[Dict[str, float]] = None,
    llm_meta: Optional[Dict[str, Any]] = None,
) -> Optional[str]:
    """Logs a single redacted RAG query trace to local JSONL and (optionally) Langfuse."""
    trace_on = is_tracing_enabled()
    lf = _get_langfuse_client()
    if not trace_on and lf is None:
        return None

    record = {
        "trace_id": trace_id,
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "bot_type": bot_type,
        "raw_query": redact_text(raw_query),
        "okf_intent": (okf_data or {}).get("intent"),
        "okf_filters": {
            "min_cgpa": (okf_data or {}).get("min_cgpa"),
            "max_backlogs": (okf_data or {}).get("max_backlogs"),
            "target_skills": (okf_data or {}).get("target_skills") or [],
            "target_role": (okf_data or {}).get("target_role"),
            "target_branch": (okf_data or {}).get("target_branch"),
        },
        "retrieved": redact_candidates(retrieved_candidates or []),
        "final_prompt": redact_text(final_prompt)[:4000],
        "answer": redact_text(answer),
        "latencies_ms": latencies_ms or {},
        "llm_meta": llm_meta or {},
    }

    if trace_on:
        TRACES_DIR.mkdir(parents=True, exist_ok=True)
        day_file = TRACES_DIR / f"trace_{datetime.now(timezone.utc):%Y-%m-%d}.jsonl"
        with day_file.open("a", encoding="utf-8") as f:
            f.write(json.dumps(record, default=str) + "\n")

    if lf is not None:
        try:
            with (
                lf.start_as_current_span(name="talentloq_rag_turn", input=record["raw_query"], metadata=record["latencies_ms"])
                if hasattr(lf, "start_as_current_span")
                else nullcontext()
            ):
                if hasattr(lf, "trace"):
                    t = lf.trace(
                        id=trace_id,
                        name=f"{bot_type}_query",
                        input={"query": record["raw_query"], "okf": record["okf_filters"]},
                        output=record["answer"],
                        metadata={"latencies_ms": record["latencies_ms"], "llm": record["llm_meta"]},
                    )
                    t.span(
                        name="hybrid_retrieval",
                        input=record["okf_filters"],
                        output={"candidates": record["retrieved"]},
                    )
            if hasattr(lf, "flush"):
                lf.flush()
        except Exception:
            pass

    return trace_id


def log_user_feedback(
    *,
    message_id: str,
    conversation_id: str,
    rating: str,
    user_id: Optional[str] = None,
) -> None:
    """Records Thumbs Up / Down feedback to traces JSONL and Langfuse score API when configured."""
    score_val = 1.0 if rating == "up" else (0.0 if rating == "down" else None)
    if is_tracing_enabled():
        TRACES_DIR.mkdir(parents=True, exist_ok=True)
        fb_file = TRACES_DIR / "feedback.jsonl"
        payload = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "message_id": message_id,
            "conversation_hash": _hash_id(conversation_id),
            "user_hash": _hash_id(user_id),
            "rating": rating,
            "score": score_val,
        }
        with fb_file.open("a", encoding="utf-8") as f:
            f.write(json.dumps(payload) + "\n")

    lf = _get_langfuse_client()
    if lf is not None and score_val is not None:
        try:
            if hasattr(lf, "create_score"):
                lf.create_score(trace_id=message_id, name="user_feedback", value=score_val, comment=rating)
            elif hasattr(lf, "score"):
                lf.score(trace_id=message_id, name="user_feedback", value=score_val, comment=rating)
            if hasattr(lf, "flush"):
                lf.flush()
        except Exception:
            pass
