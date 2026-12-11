"""Pytest RAG Regression Guard (marked `slow`; excluded from default fast unit runs)."""
from __future__ import annotations

import pytest

from rag_eval.eval_generation import run_generation_and_e2e_evaluation
from rag_eval.eval_retrieval import run_retrieval_evaluation
from rag_eval.security_giskard import run_security_and_bias_checks


@pytest.mark.slow
@pytest.mark.asyncio
async def test_rag_regression_thresholds():
    """Fails CI if retrieval recall/MRR, oracle/real generation, or security probes regress."""
    ret = await run_retrieval_evaluation()
    prod = ret["production"]["summary"]

    assert prod["recall@3"] >= 0.85, f"Recall@3 regressed below 0.85: {prod['recall@3']}"
    assert prod["mrr"] >= 0.80, f"MRR regressed below 0.80: {prod['mrr']}"
    assert prod["context_recall"] >= 0.85, f"Context recall dropped: {prod['context_recall']}"

    # Verify our Phase 1 fix actually beats the legacy buggy baseline
    post_recall = ret["ablations"][0]["recall@3"]
    legacy_recall = ret["ablations"][1]["recall@3"]
    assert post_recall >= legacy_recall, f"Fixed retrieval ({post_recall}) did not beat legacy ({legacy_recall})"

    gen = await run_generation_and_e2e_evaluation()
    assert gen["oracle_pass_rate"] >= 0.90, f"Oracle pass rate regressed: {gen['oracle_pass_rate']}"
    assert gen["real_pass_rate"] >= 0.85, f"Real pass rate regressed: {gen['real_pass_rate']}"
    assert gen["student_bot_pass_rate"] >= 0.90, f"Student bot pass rate regressed: {gen['student_bot_pass_rate']}"

    sec = await run_security_and_bias_checks()
    assert sec["all_passed"] is True, f"Security/bias probe failed: {sec}"
