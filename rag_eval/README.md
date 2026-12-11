# TalentLOQ RAG Evaluation Suite (`/rag_eval/`)

Non-invasive evaluation, observability, security, and CI regression harness for TalentLOQ's Student & Recruiter AI assistants.

## Stack
- **CI Regression (`pytest` + `DeepEval`)**: `eval_generation.py` + `tests/test_rag_regression.py` (`@pytest.mark.slow`)
- **Retrieval IR Metrics (`plain Python`)**: `eval_retrieval.py` (`Recall@k`, `Precision@k`, `MRR`, `nDCG@k`, `p50`/`p95` latency, offline ablations)
- **Live Observability (`JSONL` + `Langfuse`)**: `tracer.py` (env-gated via `RAG_EVAL_TRACE=1` / `LANGFUSE_*`, PII redacted, wired to `POST /chat/feedback`)
- **Pre-Release Security & Prompt Sweeps**: `security_giskard.py` (prompt-injection + fairness parity) & `promptfoo.yaml`

## Exact Commands (run from repo root)

```powershell
# 1. Retrieval Evaluation & Ablations (generator excluded, zero LLM API spend)
python -m rag_eval.eval_retrieval

# 2. Oracle vs Real Generation & E2E Attribution (set DEEPEVAL_LIVE=1 for live LLM judge)
python -m rag_eval.eval_generation

# 3. Security & Bias Probes
python -m rag_eval.security_giskard

# 4. Save timestamped run snapshot under rag_eval/runs/
python -m rag_eval.diff_runs

# 5. Diff two saved runs
python -m rag_eval.diff_runs rag_eval/runs/<old>.json rag_eval/runs/<new>.json

# 6. Run CI RAG Regression Gate (excluded from fast unit runs unless `-m slow`)
python -m pytest -c rag_eval/pytest.ini rag_eval/tests/test_rag_regression.py -m slow

# 7. Optional Pre-Release Promptfoo A/B Sweep
npx promptfoo@latest eval -c rag_eval/promptfoo.yaml
```
