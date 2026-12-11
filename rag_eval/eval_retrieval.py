"""Phase 3 Retrieval Evaluation (Generator Excluded).

Computes Recall@k, Precision@k, Context Recall, MRR, nDCG@k (k in {1,3,5,10}),
redundancy rate, p50/p95 latency, index diagnostics, failure classification,
and offline config ablations against `rag_eval/dataset.jsonl`.
"""
from __future__ import annotations

import asyncio
import json
import math
import statistics
import time
from collections import defaultdict
from pathlib import Path
from typing import Any, Dict, List, Optional
from unittest.mock import patch

import rag_eval  # noqa: F401 - ensures backend/ on sys.path
from app.services.recruiter_ai_agent import RecruiterHybridAgent
from rag_eval.fixtures import FakeCollection, build_student_corpus

DATASET_PATH = Path(__file__).resolve().parent / "dataset.jsonl"
K_VALUES = (1, 3, 5, 10)


def load_dataset(path: Path = DATASET_PATH) -> List[Dict[str, Any]]:
    rows: List[Dict[str, Any]] = []
    with path.open("r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                rows.append(json.loads(line))
    return rows


def _dcg(relevances: List[int], k: int) -> float:
    score = 0.0
    for idx, rel in enumerate(relevances[:k]):
        if rel > 0:
            score += (2**rel - 1) / math.log2(idx + 2)
    return score


def compute_ir_metrics(retrieved_ids: List[str], gold_ids: List[str]) -> Dict[str, float]:
    gold_set = set(gold_ids)
    if not gold_set:
        # Refusal / non-retrieval query: ideal is empty retrieval
        return {
            **{f"recall@{k}": (1.0 if not retrieved_ids else 0.0) for k in K_VALUES},
            **{f"precision@{k}": (1.0 if not retrieved_ids else 0.0) for k in K_VALUES},
            **{f"ndcg@{k}": (1.0 if not retrieved_ids else 0.0) for k in K_VALUES},
            "mrr": 1.0 if not retrieved_ids else 0.0,
            "context_recall": 1.0 if not retrieved_ids else 0.0,
            "redundancy": 0.0,
        }

    unique_ratio = (len(set(retrieved_ids)) / len(retrieved_ids)) if retrieved_ids else 1.0
    redundancy = max(0.0, 1.0 - unique_ratio)

    mrr = 0.0
    for idx, cid in enumerate(retrieved_ids):
        if cid in gold_set:
            mrr = 1.0 / (idx + 1)
            break

    out: Dict[str, float] = {
        "mrr": mrr,
        "context_recall": len(set(retrieved_ids) & gold_set) / len(gold_set),
        "redundancy": redundancy,
    }
    rels = [1 if cid in gold_set else 0 for cid in retrieved_ids]
    ideal_rels = sorted([1] * len(gold_set), reverse=True)
    for k in K_VALUES:
        top_k = retrieved_ids[:k]
        hits = len(set(top_k) & gold_set)
        out[f"recall@{k}"] = hits / len(gold_set)
        out[f"precision@{k}"] = hits / k
        idcg = _dcg(ideal_rels, k)
        out[f"ndcg@{k}"] = (_dcg(rels, k) / idcg) if idcg > 0 else 0.0
    return out


def inspect_index_health(students: List[Dict[str, Any]]) -> Dict[str, Any]:
    names = [str(s.get("full_name") or "").strip().lower() for s in students]
    return {
        "total_documents": len(students),
        "with_resume_vector": sum(1 for s in students if s.get("resume_vector")),
        "missing_resume_vector": sum(1 for s in students if not s.get("resume_vector")),
        "uppercase_cgpa_schema_count": sum(1 for s in students if "CGPA" in s and "cgpa" not in s),
        "missing_skills_count": sum(1 for s in students if not (s.get("skills") or [])),
        "duplicate_names_count": len(names) - len(set(names)),
    }


def _classify_failure(row: Dict[str, Any], okf: Dict[str, Any], retrieved_ids: List[str]) -> str:
    gold = row.get("reference_student_ids") or []
    if not gold:
        return "false_positive_retrieval" if retrieved_ids else "pass"
    if not retrieved_ids:
        if not okf.get("target_skills") and not okf.get("target_names") and okf.get("min_cgpa") is None:
            return "okf_extraction_miss"
        return "empty_retrieval"
    top_3 = set(retrieved_ids[:3])
    if set(gold) & top_3:
        return "pass"
    if set(gold) & set(retrieved_ids):
        return "ranking_below_top3"
    return "pre_rrf_cutoff_or_filter_miss"


async def evaluate_config(
    *,
    config_name: str,
    dataset: List[Dict[str, Any]],
    base_students: List[Dict[str, Any]],
    stress_students: List[Dict[str, Any]],
    simulate_legacy_bugs: bool = False,
    disable_vector: bool = False,
) -> Dict[str, Any]:
    rows_out: List[Dict[str, Any]] = []
    latencies: List[float] = []
    by_type: Dict[str, List[Dict[str, float]]] = defaultdict(list)

    eval_rows = [
        r for r in dataset
        if r.get("bot") == "recruiter"
        and r.get("question_type") not in {"numeric_table", "out_of_scope"}
        and (r.get("reference_student_ids") or r.get("question_type") == "no_answer_refusal")
    ]

    for row in eval_rows:
        corpus = stress_students if row.get("include_cutoff_distractors") else base_students
        if simulate_legacy_bugs:
            patched_corpus = []
            for d in corpus:
                dc = dict(d)
                # Pre-fix bug: production wrote `resume_vector`, reader looked for `embedding_vector`
                dc.pop("embedding_vector", None)
                patched_corpus.append(dc)
            # Also simulate legacy limit(30) by taking top-30 sorted by cgpa desc cleanly when distracting
            fake_col = FakeCollection(patched_corpus)
        else:
            fake_col = FakeCollection(corpus)

        async def _no_vec(_text: Optional[str]):
            return None

        t0 = time.perf_counter()
        okf = RecruiterHybridAgent.parse_query_okf(row["question"], row.get("history"))

        patches = [patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=fake_col)]
        if disable_vector:
            patches.append(patch("app.services.recruiter_ai_agent.get_text_embedding_async", side_effect=_no_vec))

        with patches[0]:
            if len(patches) > 1:
                with patches[1]:
                    retrieved = await RecruiterHybridAgent.retrieve_rag_context(okf)
            else:
                if simulate_legacy_bugs:
                    # Simulate legacy limit=30 + missing resume_vector projection
                    orig_find = fake_col.find

                    def _legacy_find(query=None, projection=None):
                        proj = dict(projection or {})
                        proj.pop("resume_vector", None)
                        cur = orig_find(query, proj)
                        orig_limit = cur.limit

                        def _cap_30(n):
                            return orig_limit(min(n, 30))

                        cur.limit = _cap_30  # type: ignore[method-assign]
                        return cur

                    with patch.object(fake_col, "find", side_effect=_legacy_find):
                        retrieved = await RecruiterHybridAgent.retrieve_rag_context(okf)
                else:
                    retrieved = await RecruiterHybridAgent.retrieve_rag_context(okf)

        dt_ms = (time.perf_counter() - t0) * 1000.0
        latencies.append(dt_ms)

        retrieved_ids = [c["student_id"] for c in retrieved]
        gold_ids = row.get("reference_student_ids") or []
        metrics = compute_ir_metrics(retrieved_ids, gold_ids)
        failure_cause = _classify_failure(row, okf, retrieved_ids)

        by_type[row["question_type"]].append(metrics)
        rows_out.append(
            {
                "id": row["id"],
                "question_type": row["question_type"],
                "question": row["question"],
                "gold_ids": gold_ids,
                "retrieved_ids": retrieved_ids[:10],
                "metrics": metrics,
                "failure_cause": failure_cause,
                "latency_ms": round(dt_ms, 2),
            }
        )

    def _avg(key: str) -> float:
        vals = [r["metrics"][key] for r in rows_out]
        return round(sum(vals) / max(1, len(vals)), 4)

    sorted_lat = sorted(latencies)
    p50 = round(statistics.median(sorted_lat), 2) if sorted_lat else 0.0
    p95_idx = min(len(sorted_lat) - 1, int(0.95 * len(sorted_lat))) if sorted_lat else 0
    p95 = round(sorted_lat[p95_idx], 2) if sorted_lat else 0.0

    summary = {
        "config": config_name,
        "count": len(rows_out),
        "recall@1": _avg("recall@1"),
        "recall@3": _avg("recall@3"),
        "recall@5": _avg("recall@5"),
        "recall@10": _avg("recall@10"),
        "precision@3": _avg("precision@3"),
        "mrr": _avg("mrr"),
        "ndcg@3": _avg("ndcg@3"),
        "ndcg@10": _avg("ndcg@10"),
        "context_recall": _avg("context_recall"),
        "redundancy": _avg("redundancy"),
        "p50_ms": p50,
        "p95_ms": p95,
    }

    by_type_summary = {
        qtype: {
            "count": len(ms),
            "recall@3": round(sum(m["recall@3"] for m in ms) / len(ms), 4),
            "mrr": round(sum(m["mrr"] for m in ms) / len(ms), 4),
            "ndcg@3": round(sum(m["ndcg@3"] for m in ms) / len(ms), 4),
        }
        for qtype, ms in sorted(by_type.items())
    }

    worst = sorted(rows_out, key=lambda r: (r["metrics"]["recall@3"], r["metrics"]["mrr"]))[:10]
    return {
        "summary": summary,
        "by_question_type": by_type_summary,
        "worst_cases": worst,
        "rows": rows_out,
    }


async def run_retrieval_evaluation() -> Dict[str, Any]:
    dataset = load_dataset()
    base_students = build_student_corpus(include_cutoff_distractors=False, compute_vectors=True)
    stress_students = build_student_corpus(include_cutoff_distractors=True, compute_vectors=True)

    index_health = inspect_index_health(base_students)
    post_fix = await evaluate_config(
        config_name="post_fix_prod (resume_vector + limit=100 + RRF)",
        dataset=dataset,
        base_students=base_students,
        stress_students=stress_students,
    )
    legacy_bug = await evaluate_config(
        config_name="pre_fix_baseline (embedding_vector bug + limit=30)",
        dataset=dataset,
        base_students=base_students,
        stress_students=stress_students,
        simulate_legacy_bugs=True,
    )
    okf_only = await evaluate_config(
        config_name="ablation_no_vector (OKF + lexical only)",
        dataset=dataset,
        base_students=base_students,
        stress_students=stress_students,
        disable_vector=True,
    )

    return {
        "index_health": index_health,
        "production": post_fix,
        "ablations": [post_fix["summary"], legacy_bug["summary"], okf_only["summary"]],
    }


if __name__ == "__main__":
    report = asyncio.run(run_retrieval_evaluation())
    print("=== Index Health ===")
    print(json.dumps(report["index_health"], indent=2))
    print("\n=== Ablation Summary ===")
    print(json.dumps(report["ablations"], indent=2))
    print("\n=== By Question Type (Production) ===")
    print(json.dumps(report["by_question_type"], indent=2))
