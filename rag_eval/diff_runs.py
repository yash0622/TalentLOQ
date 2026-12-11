"""Run snapshot archiver and diff utility for `/rag_eval/runs/<timestamp>.json`."""
from __future__ import annotations

import asyncio
import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict

import rag_eval  # noqa: F401
from rag_eval.eval_generation import run_generation_and_e2e_evaluation
from rag_eval.eval_retrieval import run_retrieval_evaluation
from rag_eval.security_giskard import run_security_and_bias_checks

RUNS_DIR = Path(__file__).resolve().parent / "runs"


async def capture_and_save_run() -> Path:
    retrieval = await run_retrieval_evaluation()
    generation = await run_generation_and_e2e_evaluation()
    security = await run_security_and_bias_checks()

    payload: Dict[str, Any] = {
        "timestamp_utc": datetime.now(timezone.utc).isoformat(),
        "retrieval": retrieval["production"]["summary"],
        "retrieval_ablations": retrieval["ablations"],
        "index_health": retrieval["index_health"],
        "generation": {
            "oracle_pass_rate": generation["oracle_pass_rate"],
            "real_pass_rate": generation["real_pass_rate"],
            "retrieval_loss_delta": generation["retrieval_loss_delta"],
            "student_bot_pass_rate": generation["student_bot_pass_rate"],
            "error_attribution": generation["error_attribution"],
        },
        "security": security,
    }
    RUNS_DIR.mkdir(parents=True, exist_ok=True)
    ts = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    out_path = RUNS_DIR / f"{ts}.json"
    out_path.write_text(json.dumps(payload, indent=2), encoding="utf-8")
    return out_path


def diff_runs(old_path: Path, new_path: Path) -> Dict[str, Any]:
    old = json.loads(old_path.read_text(encoding="utf-8"))
    new = json.loads(new_path.read_text(encoding="utf-8"))
    deltas: Dict[str, Any] = {"retrieval": {}, "generation": {}}
    for k, new_val in new.get("retrieval", {}).items():
        if isinstance(new_val, (int, float)) and isinstance(old.get("retrieval", {}).get(k), (int, float)):
            deltas["retrieval"][k] = round(new_val - old["retrieval"][k], 4)
    for k, new_val in new.get("generation", {}).items():
        if isinstance(new_val, (int, float)) and isinstance(old.get("generation", {}).get(k), (int, float)):
            deltas["generation"][k] = round(new_val - old["generation"][k], 4)
    return deltas


if __name__ == "__main__":
    if len(sys.argv) == 3:
        print(json.dumps(diff_runs(Path(sys.argv[1]), Path(sys.argv[2])), indent=2))
    else:
        saved = asyncio.run(capture_and_save_run())
        print(f"Saved RAG eval snapshot: {saved}")
        print(saved.read_text(encoding="utf-8"))
