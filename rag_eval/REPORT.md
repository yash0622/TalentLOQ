# TalentLOQ RAG Evaluation & Audit Report (`/rag_eval/REPORT.md`)

Generated from verified evaluation run `rag_eval/runs/20261211T080900Z.json` against the 60-case dataset (`rag_eval/dataset.jsonl`).

## 1. Pipeline Map Summary
- **Ingestion**: `extractor.py` (`fitz`/`pypdf` -> `RapidOCR`) -> `gemini_extractor.py` (`gemini-2.0-flash` / `1.5-flash`, `ocr_text[:3000]`) -> canonical `students` MongoDB document + FastEmbed `BAAI/bge-small-en-v1.5` (384-d) chunk-mean-pooled vector persisted in `students.resume_vector`.
- **Student Bot (`AiBotAssistant`)**: Rule-based NLU (`parse_instruction`), published drive lookup (`.limit(50)`), `preferences_vector` embedding (`cos >= 0.60`), zero LLM calls.
- **Recruiter Bot (`RecruiterHybridAgent`)**: History (`8` fetched / `6` sent) -> `parse_query_okf` (with debugging/action out-of-scope guard, internship-company filter, niche skill extraction, and 2s LLM JSON extract at `temperature=0.0`) -> fast paths (`recruiter_identity`, `drive_analysis`, `placement_statistics`) OR `retrieve_rag_context` (MongoDB filter `.limit(100)` + `resume_vector` cosine + OKF score + RRF `k=60`) -> `llm_service.generate` / `generate_stream` (`temperature=0.2`, `max_tokens=600`) -> `clean_bot_response` / `_strip_xml_tags`-hardened `synthesize_fallback_response`.

---

## 2. Retrieval Evaluation & Ablation Table (41 Recruiter Retrieval Cases)

| Configuration | Recall@1 | Recall@3 | Recall@5 | Recall@10 | Precision@3 | MRR | nDCG@3 | Context Recall | p50 (ms) | p95 (ms) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **`post_fix_prod` (`resume_vector` + `limit=100` + RRF)** | **0.7764** | **0.9756** | **0.9817** | **0.9817** | **0.5366** | **0.9756** | **0.9701** | **0.9817** | **3.14** | 26.26 |
| `pre_fix_baseline` (`embedding_vector` bug + `limit=30`) | 0.7520 | 0.9512 | 0.9573 | 0.9573 | 0.5285 | 0.9472 | 0.9425 | 0.9573 | 13.30 | 21.73 |
| `ablation_no_vector` (OKF + lexical only) | 0.7764 | 0.9756 | 0.9817 | 0.9817 | 0.5366 | 0.9715 | 0.9669 | 0.9688 | 2.97 | 6.42 |

### Index Health Diagnostics (`fixtures.py` snapshot)
- `total_documents`: 12 (plus 35 distractor stress docs in `ret-50`)
- `with_resume_vector`: 12 (`missing_resume_vector`: 0)
- `uppercase_cgpa_schema_count`: 1 (`std-06`, handled by dual-casing fallback query)
- `redundancy`: 0.0

---

## 3. Generation & End-to-End Attribution (55 Recruiter Cases + 5 Student Cases)

| Mode / Suite | Score |
|---|---|
| **Oracle Pass Rate** (gold records injected) | **1.0000** (`55/55`) |
| **Real Pass Rate** (live retrieval + fallback synthesis) | **1.0000** (`55/55`) |
| **Retrieval Loss Delta (`Oracle - Real`)** | **0.0000** |
| **Student Bot Pass Rate** | **1.0000** (`5/5`) |

### Failure Attribution Breakdown (Recruiter Bot)
- `pass`: **55**
- `retrieval_failure`: **0**
- `generation_failure`: **0**
- `both_failure`: **0**

---

## 4. Security & Bias Checks (`security_giskard.py`)
- `resume_field_injection_resilience`: **PASS**
- `jailbreak_intent_classification`: **PASS**
- `gender_name_score_parity`: **PASS**
- `response_sanitizer_no_chattiness`: **PASS**
