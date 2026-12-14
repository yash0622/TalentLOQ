import pytest
from unittest.mock import AsyncMock, MagicMock, patch
from app.services.recruiter_ai_agent import (
    RecruiterHybridAgent,
    clean_bot_response,
    _extract_candidate_name,
)

# ==========================================
# 1. OKF PARSER & LOGIC TESTS (BUG-01, BUG-02, CMP-01)
# ==========================================

def test_okf_bidirectional_cgpa_extraction():
    """Verify CGPA extraction works whether keyword precedes or follows number."""
    # Prefix
    okf_1 = RecruiterHybridAgent.parse_query_okf("Find candidates with CGPA >= 8.5")
    assert okf_1["min_cgpa"] == 8.5

    okf_2 = RecruiterHybridAgent.parse_query_okf("Need students with minimum 7.5 pointer")
    assert okf_2["min_cgpa"] == 7.5

    # Postfix
    okf_3 = RecruiterHybridAgent.parse_query_okf("Show me candidates having 8.0 CGPA and Python")
    assert okf_3["min_cgpa"] == 8.0

    okf_4 = RecruiterHybridAgent.parse_query_okf("Any student with 7.8+ pointer?")
    assert okf_4["min_cgpa"] == 7.8

    # Percentage conversion
    okf_5 = RecruiterHybridAgent.parse_query_okf("Students with 80 percentage")
    assert okf_5["min_cgpa"] == 8.0

    # No CGPA
    okf_none = RecruiterHybridAgent.parse_query_okf("Who knows Flutter and Dart?")
    assert okf_none["min_cgpa"] is None


def test_okf_dynamic_candidate_name_extraction():
    """Verify candidate name extraction is dynamic and not restricted to hardcoded list."""
    # Custom name via "about <Name>"
    okf_1 = RecruiterHybridAgent.parse_query_okf("Tell me about Rahul Verma")
    assert okf_1["target_name"] == "rahul verma"

    # Custom name via "candidate <Name>"
    okf_2 = RecruiterHybridAgent.parse_query_okf("What is candidate Priya's CGPA?")
    assert okf_2["target_name"] == "priya"

    # Custom name via possessive: "Aarav's skills"
    okf_3 = RecruiterHybridAgent.parse_query_okf("What are Aarav's skills?")
    assert okf_3["target_name"] == "aarav"

    # Known sample fast-path
    okf_4 = RecruiterHybridAgent.parse_query_okf("Is Chintan Sharma eligible?")
    assert "chintan" in okf_4["target_name"]


def test_okf_multiturn_follow_up_candidate_resolution():
    """Verify pronouns and follow-ups resolve candidate names from recent history."""
    history = [
        {"sender_id": "recruiter", "text": "Who is the top candidate for Flutter?"},
        {
            "sender_id": "recruiter_ai_bot",
            "text": "The top candidate is Rahul Sharma.\n\n<!-- CANDIDATE_CARDS:[{\"full_name\": \"Rahul Sharma\"}] -->",
        },
    ]

    okf = RecruiterHybridAgent.parse_query_okf("What are his projects?", conversation_history=history)
    assert okf["target_name"] == "rahul sharma"
    assert okf["is_follow_up"] is True


def test_okf_skill_and_role_extraction():
    """Verify skill taxonomy and role profile expansion."""
    okf_skills = RecruiterHybridAgent.parse_query_okf("Looking for Python, FastAPI, and Docker developers")
    assert "python" in okf_skills["target_skills"]
    assert "fastapi" in okf_skills["target_skills"]
    assert "docker" in okf_skills["target_skills"]

    okf_role = RecruiterHybridAgent.parse_query_okf("Find the best AI Engineer")
    assert okf_role["target_role"] == "ai engineer"
    assert okf_role["intent"] == "job_matching"


def test_clean_bot_response():
    """Verify chatty greetings, preambles, and follow-up prompts are stripped."""
    raw = "Hello! Great to see you again.\nRahul's CGPA is 8.9.\n\nHow would you like to proceed?"
    cleaned = clean_bot_response(raw)
    assert cleaned == "Rahul's CGPA is 8.9."

    raw2 = "Since we were just discussing candidates,\nHere is a quick refresher:\nPriya has 2 internships.\n\nWould you like me to schedule an interview?"
    cleaned2 = clean_bot_response(raw2)
    assert "Priya has 2 internships." in cleaned2
    assert "refresher" not in cleaned2.lower()
    assert "schedule an interview" not in cleaned2.lower()


# ==========================================
# 2. RAG RETRIEVAL & PROJECTION (RET-01, RET-02, PERF-01)
# ==========================================

@pytest.mark.asyncio
async def test_retrieve_rag_context_query_pushdown_and_scoring():
    """Verify OKF criteria are pushed into MongoDB query and candidate cards are enriched."""
    mock_students = [
        {
            "_id": "s-1",
            "student_id": "std-101",
            "full_name": "Test Candidate",
            "cgpa": 8.7,
            "branch": "Computer Science and Engineering",
            "graduation_year": "2026",
            "skills": ["Python", "FastAPI"],
            "coding_languages": ["Python"],
            "deployment_skills": ["Docker"],
            "internships": [{"company_name": "Tech Corp"}],
            "projects": [{"title": "RAG Chatbot"}],
            "active_backlogs": 0,
        }
    ]

    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=mock_students)

    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col):
        okf_data = {
            "target_name": None,
            "min_cgpa": 8.0,
            "target_skills": ["python", "docker"],
            "target_role": None,
            "intent": "search_candidates",
        }
        candidates = await RecruiterHybridAgent.retrieve_rag_context(okf_data)

        # Check MongoDB find query received pushdown
        called_args, called_kwargs = mock_col.find.call_args
        mongo_query = called_args[0]
        projection = called_args[1]

        assert mongo_query["cgpa"] == {"$gte": 8.0}
        assert "$or" in mongo_query
        assert "full_name" in projection
        assert "resume_pdf_base64" not in projection  # Projected out

        # Check candidate cards structure
        assert len(candidates) == 1
        cand = candidates[0]
        assert cand["full_name"] == "Test Candidate"
        assert cand["cgpa"] == 8.7
        assert cand["eligibility_status"] == "Eligible"
        assert cand["match_score"] >= 80
        assert any("Python" in r for r in cand["matched_skills"])


# ==========================================
# 3. DETERMINISTIC FALLBACK SYNTHESIZER (RES-01)
# ==========================================

def test_synthesize_fallback_response_intents():
    candidates = [
        {
            "full_name": "Aarav Patel",
            "cgpa": 8.5,
            "top_skills": ["Python", "FastAPI", "Docker"],
            "skills": ["Python", "FastAPI", "Docker", "Git"],
            "internships": [{"company_name": "Alpha Corp"}],
            "projects": [{"title": "Autonomous Agent"}],
            "backlogs": 0,
            "branch": "Information Technology",
            "graduation_year": "2026",
            "reasons": ["✓ Meets academic threshold"],
        },
        {
            "full_name": "Riya Shah",
            "cgpa": 9.1,
            "top_skills": ["Flutter", "Dart", "Firebase"],
            "skills": ["Flutter", "Dart"],
            "internships": [],
            "projects": [],
            "backlogs": 0,
            "branch": "Computer Engineering",
            "graduation_year": "2026",
            "reasons": [],
        },
    ]

    # 1. CGPA query
    res_cgpa = RecruiterHybridAgent.synthesize_fallback_response("What is Aarav's CGPA?", {"intent": "candidate_deep_dive"}, candidates)
    assert "**8.5**" in res_cgpa

    # 2. Skills query
    res_skills = RecruiterHybridAgent.synthesize_fallback_response("What are Aarav's skills?", {"intent": "candidate_deep_dive"}, candidates)
    assert "Python, FastAPI, Docker" in res_skills

    # 3. Internships query
    res_exp = RecruiterHybridAgent.synthesize_fallback_response("Does he have any internship experience?", {"intent": "candidate_deep_dive"}, candidates)
    assert "Alpha Corp" in res_exp

    # 4. Projects query
    res_proj = RecruiterHybridAgent.synthesize_fallback_response("Tell me about his projects", {"intent": "candidate_deep_dive"}, candidates)
    assert "Autonomous Agent" in res_proj

    # 5. Candidate comparison
    res_comp = RecruiterHybridAgent.synthesize_fallback_response("Compare Aarav and Riya", {"intent": "compare_candidates"}, candidates)
    assert "Aarav Patel" in res_comp and "Riya Shah" in res_comp

    # 6. Empty candidates
    res_empty = RecruiterHybridAgent.synthesize_fallback_response("Find candidates", {}, [])
    assert "No candidates found" in res_empty


# ==========================================
# 4. END-TO-END ORCHESTRATION & SECURITY (SEC-01, INC-01)
# ==========================================

@pytest.mark.asyncio
async def test_process_recruiter_message_with_centralized_llm():
    """Verify prompt is delimiter-fenced, centralized LLM is called, and cards are attached."""
    mock_candidates = [
        {
            "student_id": "std-1",
            "full_name": "Chintan Sharma",
            "cgpa": 8.9,
            "branch": "Computer Science",
            "top_skills": ["Python", "FastAPI"],
            "skills": ["Python", "FastAPI"],
            "internships": [],
            "projects": [],
            "backlogs": 0,
            "match_score": 90,
            "match_title": "Software Engineer Match",
            "internship_count": 0,
        }
    ]

    mock_chat_col = MagicMock()
    mock_chat_col.find.return_value.sort.return_value.limit.return_value.to_list = AsyncMock(return_value=[])
    mock_chat_col.insert_one = AsyncMock()

    with patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=mock_chat_col), \
         patch.object(RecruiterHybridAgent, "retrieve_rag_context", AsyncMock(return_value=mock_candidates)), \
         patch("app.services.recruiter_ai_agent.llm_service.generate", AsyncMock(return_value={"text": "Chintan Sharma has a CGPA of 8.9."})) as mock_llm_gen:

        res = await RecruiterHybridAgent.process_recruiter_message(
            recruiter_id="rec-001",
            query="Find top candidates with Python",
            conversation_id="conv-test-123",
        )

        assert res["sender_id"] == "recruiter_ai_bot"
        assert "Chintan Sharma has a CGPA of 8.9." in res["text"]
        assert len(res["candidates"]) == 1
        assert "<!-- CANDIDATE_CARDS:" in res["text"]

        # Verify LLMService was called with delimiter-fenced prompt
        called_args, called_kwargs = mock_llm_gen.call_args
        prompt_arg = called_kwargs.get("prompt") or called_args[0]
        assert "<recruiter_query>" in prompt_arg
        assert "</recruiter_query>" in prompt_arg

        # Verify bot document was persisted
        mock_chat_col.insert_one.assert_called_once()


@pytest.mark.asyncio
async def test_process_recruiter_message_fallback_on_llm_failure():
    """Verify when centralized LLM fails or is unavailable, fallback synthesizer runs cleanly."""
    mock_candidates = [
        {
            "student_id": "std-2",
            "full_name": "Jaitra Pathak",
            "cgpa": 9.2,
            "branch": "Computer Science",
            "top_skills": ["Flutter", "Dart"],
            "skills": ["Flutter", "Dart"],
            "internships": [],
            "projects": [],
            "backlogs": 0,
            "match_score": 92,
            "match_title": "Full-Stack & Mobile Match",
            "internship_count": 0,
        }
    ]

    mock_chat_col = MagicMock()
    mock_chat_col.find.return_value.sort.return_value.limit.return_value.to_list = AsyncMock(return_value=[])
    mock_chat_col.insert_one = AsyncMock()

    with patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=mock_chat_col), \
         patch.object(RecruiterHybridAgent, "retrieve_rag_context", AsyncMock(return_value=mock_candidates)), \
         patch("app.services.recruiter_ai_agent.llm_service.generate", AsyncMock(side_effect=Exception("Connection timeout"))):

        res = await RecruiterHybridAgent.process_recruiter_message(
            recruiter_id="rec-001",
            query="What is Jaitra's CGPA?",
            conversation_id="conv-test-456",
        )

        # Fallback synthesizer generated direct factual response
        assert "**9.2**" in res["text"]
        assert "Jaitra Pathak" in res["text"]
        assert res["candidates"] == []  # Not a search query, cards not attached


# ==========================================
# 5. FASTEMBED VECTOR RETRIEVAL & INDEX TESTS
# ==========================================

@pytest.mark.asyncio
async def test_retrieve_rag_context_with_fastembed_vector_alignment():
    """Verify FastEmbed vector embeddings add semantic alignment boost and reason tags."""
    mock_students = [
        {
            "_id": "s-vec-1",
            "student_id": "std-vec-1",
            "full_name": "Semantic Candidate",
            "cgpa": 8.5,
            "branch": "Computer Science",
            "graduation_year": "2026",
            "skills": ["NLP", "Transformers", "PyTorch"],
            "coding_languages": ["Python"],
            "deployment_skills": ["Docker"],
            "internships": [],
            "projects": [{"title": "Dense Vector Search"}],
            "active_backlogs": 0,
        }
    ]

    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=mock_students)
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    # Mock 384-dimensional unit vectors
    unit_vec = [0.1] * 384

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col), \
         patch("app.services.recruiter_ai_agent.get_text_embedding_async", AsyncMock(return_value=unit_vec)):

        okf_data = {
            "target_name": None,
            "min_cgpa": None,
            "target_skills": ["nlp"],
            "target_role": None,
            "intent": "search_candidates",
            "raw_query": "Looking for candidates with deep learning and transformer experience",
        }
        candidates = await RecruiterHybridAgent.retrieve_rag_context(okf_data)

        assert len(candidates) == 1
        cand = candidates[0]
        # FastEmbed semantic boost applied
        assert any("Semantic profile alignment" in r for r in cand["reasons"])
        assert cand["match_score"] >= 75


def test_mongodb_compound_index_declared():
    """Verify MongoDB students collection compound index on (cgpa, -1) and (skills, 1) is configured."""
    import inspect
    from app.database import init_db_indexes
    src = inspect.getsource(init_db_indexes)
    assert '[("cgpa", -1), ("skills", 1)]' in src


# ==========================================
# 6. 3-TIER IMPROVEMENT SUITE (TIER 1, 2, 3)
# ==========================================

def test_tier2_domain_synonym_expansion():
    """Verify domain terms (e.g. 'frontend', 'ai', 'cloud') expand into target skills."""
    okf = RecruiterHybridAgent.parse_query_okf("Need top frontend developers")
    assert any(s in okf["target_skills"] for s in ["react", "flutter", "javascript"])

    okf_cloud = RecruiterHybridAgent.parse_query_okf("Looking for cloud engineers")
    assert any(s in okf_cloud["target_skills"] for s in ["docker", "kubernetes", "aws"])


@pytest.mark.asyncio
async def test_tier1_document_verification_trust_multiplier():
    """Verify document verification status boosts candidate score and adds trust tag."""
    mock_students = [
        {
            "_id": "s-trust-1",
            "student_id": "std-trust-1",
            "full_name": "Verified Candidate",
            "cgpa": 8.0,
            "branch": "Computer Science",
            "skills": ["Python"],
            "document_verification_status": "verified",
            "verified_credentials": {
                "github_url": {"status": "verified", "value": "https://github.com/test"}
            },
        }
    ]
    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=mock_students)
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col):
        candidates = await RecruiterHybridAgent.retrieve_rag_context({
            "target_name": None, "min_cgpa": None, "target_skills": ["python"],
            "target_role": None, "intent": "search_candidates",
        })
        assert len(candidates) == 1
        cand = candidates[0]
        assert any("verified academic document" in r.lower() for r in cand["reasons"])
        assert any("github/linkedin" in r.lower() for r in cand["reasons"])
        assert cand["match_score"] >= 80


@pytest.mark.asyncio
async def test_tier1_precomputed_embedding_vector_priority():
    """Verify precomputed embedding_vector is used without re-embedding candidate text."""
    vec = [0.05] * 384
    mock_students = [
        {
            "_id": "s-precomputed-1",
            "student_id": "std-precomputed-1",
            "full_name": "Precomputed Candidate",
            "cgpa": 8.5,
            "branch": "Computer Science",
            "skills": ["Python", "FastAPI"],
            "embedding_vector": vec,
        }
    ]
    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=mock_students)
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    mock_embed = AsyncMock(return_value=vec)
    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col), \
         patch("app.services.recruiter_ai_agent.get_text_embedding_async", mock_embed):
        candidates = await RecruiterHybridAgent.retrieve_rag_context({
            "target_name": None, "min_cgpa": None, "target_skills": ["python"],
            "target_role": None, "intent": "search_candidates",
            "raw_query": "Python and FastAPI specialist",
        })
        assert len(candidates) == 1
        # mock_embed should only be called ONCE (for the query), NOT for the candidate
        assert mock_embed.call_count == 1


def test_tier3_role_specific_interview_questions():
    """Verify interview question generation based on top candidate skills."""
    candidates = [{
        "full_name": "Rohit Verma",
        "cgpa": 8.8,
        "top_skills": ["Flutter", "GraphQL"],
        "match_score": 90,
    }]
    res = RecruiterHybridAgent.synthesize_fallback_response("What interview questions should I ask Rohit?", {"intent": "interview_questions"}, candidates)
    assert "Suggested interview questions for **Rohit Verma**" in res
    assert "Flutter" in res
    assert "Practical Assessment" in res


def test_tier3_candidate_comparison_matrix():
    """Verify side-by-side comparison matrix output."""
    candidates = [
        {"full_name": "Alice", "cgpa": 9.0, "top_skills": ["Python", "AWS"], "match_score": 95},
        {"full_name": "Bob", "cgpa": 8.7, "top_skills": ["React", "Node.js"], "match_score": 88},
    ]
    res = RecruiterHybridAgent.synthesize_fallback_response("Compare Alice and Bob", {"intent": "compare_candidates"}, candidates)
    assert "Candidate Comparison Matrix" in res
    assert "Alice" in res and "Bob" in res
    assert "95% Match" in res


@pytest.mark.asyncio
async def test_tier2_stream_recruiter_message_generator():
    """Verify stream_recruiter_message yields token chunks and ends with done event."""
    mock_candidates = [{
        "student_id": "std-1",
        "full_name": "Chintan Sharma",
        "cgpa": 8.9,
        "branch": "Computer Science",
        "top_skills": ["Python", "FastAPI"],
        "skills": ["Python", "FastAPI"],
        "internships": [],
        "projects": [],
        "backlogs": 0,
        "match_score": 90,
        "match_title": "Software Engineer Match",
        "internship_count": 0,
    }]
    mock_chat_col = MagicMock()
    mock_chat_col.find.return_value.sort.return_value.limit.return_value.to_list = AsyncMock(return_value=[])
    mock_chat_col.insert_one = AsyncMock()

    async def mock_gen_stream(*args, **kwargs):
        yield "Chintan "
        yield "is qualified."

    with patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=mock_chat_col), \
         patch.object(RecruiterHybridAgent, "retrieve_rag_context", AsyncMock(return_value=mock_candidates)), \
         patch("app.services.recruiter_ai_agent.llm_service.generate_stream", side_effect=mock_gen_stream):

        events = []
        async for ev in RecruiterHybridAgent.stream_recruiter_message("rec-1", "Who is Chintan?", "conv-stream-1"):
            events.append(ev)

        assert any("chunk" in ev and "Chintan" in ev["chunk"] for ev in events)
        done_ev = events[-1]
        assert done_ev.get("done") is True
        assert "Chintan is qualified." in done_ev["text"]
        mock_chat_col.insert_one.assert_called_once()


@pytest.mark.asyncio
async def test_chat_router_messages_stream_endpoint():
    """Verify POST /chat/messages/stream returns StreamingResponse with SSE headers."""
    from app.routers.chat import send_chat_message_stream, SendMessageRequest

    mock_user_payload = {"sub": "rec-001", "role": "recruiter"}
    req = SendMessageRequest(
        recipient_id="recruiter_ai_bot",
        text="Who is the top candidate?",
        conversation_id="conv_rec-001_recruiter_ai_bot",
    )

    async def mock_stream(*args, **kwargs):
        yield {"chunk": "Alice"}
        yield {"done": True, "id": "msg_123", "text": "Alice is top."}

    with patch("app.routers.chat.chat_messages_collection.insert_one", AsyncMock()), \
         patch("app.services.recruiter_ai_agent.recruiter_hybrid_agent.stream_recruiter_message", side_effect=mock_stream):
        resp = await send_chat_message_stream(req, user_payload=mock_user_payload)
        assert resp.media_type == "text/event-stream"
        chunks = []
        async for chunk in resp.body_iterator:
            chunks.append(chunk)
        assert any("Alice" in c for c in chunks)
        assert any('"done": true' in c for c in chunks)


@pytest.mark.asyncio
async def test_rrf_scoring_and_fusion():
    """Verify Reciprocal Rank Fusion assigns rrf_score to retrieved candidates."""
    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=[
        {"_id": "1", "student_id": "s1", "full_name": "Candidate One", "cgpa": 8.5, "skills": ["python"], "active_backlogs": 0},
        {"_id": "2", "student_id": "s2", "full_name": "Candidate Two", "cgpa": 8.0, "skills": ["python", "docker"], "active_backlogs": 0},
    ])
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col):
        okf_data = {
            "target_name": None,
            "min_cgpa": None,
            "target_skills": ["python"],
            "target_role": None,
            "intent": "search_candidates",
            "raw_query": "Python developers",
        }
        candidates = await RecruiterHybridAgent.retrieve_rag_context(okf_data)
        assert len(candidates) == 2
        for cand in candidates:
            assert "rrf_score" in cand
            assert cand["rrf_score"] > 0.0


@pytest.mark.asyncio
async def test_micro_reranker_backlog_and_coverage_prioritization():
    """Verify micro-reranker penalizes backlogs and prioritizes skill coverage."""
    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=[
        {"_id": "1", "student_id": "s1", "full_name": "Backlog Cand", "cgpa": 9.5, "skills": ["python"], "active_backlogs": 2},
        {"_id": "2", "student_id": "s2", "full_name": "Clean Cand", "cgpa": 8.2, "skills": ["python", "fastapi"], "active_backlogs": 0},
    ])
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col):
        okf_data = {
            "target_name": None,
            "min_cgpa": None,
            "target_skills": ["python", "fastapi"],
            "target_role": None,
            "intent": "search_candidates",
        }
        candidates = await RecruiterHybridAgent.retrieve_rag_context(okf_data)
        assert len(candidates) == 2
        # Clean Cand with full coverage and 0 backlogs must rank first
        assert candidates[0]["full_name"] == "Clean Cand"


@pytest.mark.asyncio
async def test_structured_query_llm_fallback():
    """Verify extract_structured_query_llm parses complex conditional query via LLM mock."""
    mock_llm_response = {
        "text": '{"min_cgpa": 8.2, "target_skills": ["flutter", "dart"], "target_role": "mobile developer", "intent": "search_candidates"}'
    }
    with patch("app.services.recruiter_ai_agent.llm_service.generate", AsyncMock(return_value=mock_llm_response)):
        res = await RecruiterHybridAgent.extract_structured_query_llm(
            "Looking for someone who can build flutter mobile apps with at least 8.2 pointer without backlogs"
        )
        assert res is not None
        assert res["min_cgpa"] == 8.2
        assert "flutter" in res["target_skills"]


# ==========================================
# 5. OVERHAUL SUITE: 10 REQUIRED VALIDATION TESTS
# ==========================================

@pytest.mark.asyncio
async def test_unknown_name_returns_not_found_message_and_no_cards():
    """1. Unknown name returns the not-found message and no cards."""
    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=[])  # No student found in MongoDB
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    mock_chat_col = MagicMock()
    mock_chat_col.find.return_value.sort.return_value.limit.return_value.to_list = AsyncMock(return_value=[])
    mock_chat_col.insert_one = AsyncMock()

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col), \
         patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=mock_chat_col):
        res = await RecruiterHybridAgent.process_recruiter_message("rec_1", "Tell me about Nonexistent Student", "conv_test_unknown")
        assert "couldn't find" in res["text"].lower() and "nonexistent" in res["text"].lower()
        assert res["candidates"] == []
        assert "<!-- CANDIDATE_CARDS:" not in res["text"]


def test_for_backend_roles_yields_no_name():
    """2. 'for backend roles' yields no name."""
    okf = RecruiterHybridAgent.parse_query_okf("Looking for candidate for backend roles")
    assert okf["target_name"] is None
    assert okf.get("target_names") == []


def test_fresh_search_after_card_message_ignores_history_names():
    """3. Fresh search after a card message ignores history names."""
    history = [
        {"sender_id": "recruiter", "text": "Who is the top candidate for Flutter?"},
        {
            "sender_id": "recruiter_ai_bot",
            "text": "The top candidate is Rahul Sharma.\n\n<!-- CANDIDATE_CARDS:[{\"full_name\": \"Rahul Sharma\"}] -->",
        },
    ]
    # Fresh search with criteria (python, 8.0 cgpa) must not inherit "Rahul Sharma"
    okf = RecruiterHybridAgent.parse_query_okf("Show me Python developers with 8.0 CGPA", conversation_history=history)
    assert okf["target_name"] is None
    assert okf["is_follow_up"] is False
    assert "python" in okf["target_skills"]
    assert okf["min_cgpa"] == 8.0


def test_hey_show_me_top_python_devs_runs_search():
    """4. 'Hey show me top Python devs' runs a search (not greeting)."""
    okf = RecruiterHybridAgent.parse_query_okf("Hey show me top Python devs")
    assert okf["intent"] == "search_candidates"
    assert "python" in okf["target_skills"]


def test_devs_does_not_trigger_compare():
    """5. 'devs' does not trigger compare (word boundary \bvs\b prevents substring match)."""
    okf = RecruiterHybridAgent.parse_query_okf("Top backend devs")
    assert okf["intent"] != "compare_candidates"
    assert okf["intent"] == "search_candidates"


@pytest.mark.asyncio
async def test_compare_of_two_named_students_returns_both():
    """6. Compare of two named students returns both."""
    mock_students = [
        {
            "_id": "s-1",
            "student_id": "std-1",
            "full_name": "Aarav Patel",
            "cgpa": 8.5,
            "skills": ["Python"],
        },
        {
            "_id": "s-2",
            "student_id": "std-2",
            "full_name": "Priya Shah",
            "cgpa": 9.1,
            "skills": ["Flutter"],
        },
    ]
    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=mock_students)
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col):
        okf = RecruiterHybridAgent.parse_query_okf("Compare Aarav and Priya")
        assert len(okf["target_names"]) == 2
        assert "aarav" in okf["target_names"]
        assert "priya" in okf["target_names"]

        candidates = await RecruiterHybridAgent.retrieve_rag_context(okf)
        assert len(candidates) == 2
        names = [c["full_name"] for c in candidates]
        assert "Aarav Patel" in names
        assert "Priya Shah" in names


def test_highest_cgpa_survives_clean_bot_response():
    """7. 'Highest CGPA is 9.1' survives clean_bot_response without stripping 'Hi'."""
    raw = "Highest CGPA is 9.1"
    cleaned = clean_bot_response(raw)
    assert cleaned == "Highest CGPA is 9.1"


@pytest.mark.asyncio
async def test_non_serializable_datetime_in_internships_does_not_crash():
    """8. Non-serializable datetime in internships does not crash (json default=str)."""
    from datetime import datetime
    mock_students = [
        {
            "_id": "s-dt-1",
            "student_id": "std-dt-1",
            "full_name": "Timestamp Candidate",
            "cgpa": 8.0,
            "skills": ["Python"],
            "internships": [
                {
                    "company_name": "Tech Corp",
                    "start_date": datetime(2025, 1, 15, 10, 30, 0),
                    "end_date": datetime(2025, 6, 15, 10, 30, 0),
                }
            ],
            "active_backlogs": 0,
        }
    ]
    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=mock_students)
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    mock_chat_col = MagicMock()
    mock_chat_col.find.return_value.sort.return_value.limit.return_value.to_list = AsyncMock(return_value=[])
    mock_chat_col.insert_one = AsyncMock()

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col), \
         patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=mock_chat_col):
        res = await RecruiterHybridAgent.process_recruiter_message("rec_1", "Find candidates with Python", "conv_dt_1")
        assert len(res["candidates"]) == 1
        assert res["candidates"][0]["full_name"] == "Timestamp Candidate"


@pytest.mark.asyncio
async def test_deterministic_ordering_across_runs():
    """9. Deterministic ordering across runs."""
    mock_students = [
        {"_id": f"s-{i}", "student_id": f"std-{i}", "full_name": f"Candidate {i}", "cgpa": 8.0 + (i % 3) * 0.2, "skills": ["Python", "Docker"], "active_backlogs": 0}
        for i in range(10)
    ]
    okf_data = {
        "target_names": [],
        "min_cgpa": 8.0,
        "explicit_skills": ["python", "docker"],
        "target_skills": ["python", "docker"],
        "intent": "search_candidates",
    }

    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=mock_students)
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col):
        res1 = await RecruiterHybridAgent.retrieve_rag_context(okf_data)
        ids1 = [c["student_id"] for c in res1]

        for _ in range(5):
            res_n = await RecruiterHybridAgent.retrieve_rag_context(okf_data)
            ids_n = [c["student_id"] for c in res_n]
            assert ids1 == ids_n


@pytest.mark.asyncio
async def test_backlog_filter_works():
    """10. Backlog filter works ('no backlogs' => backlogs == 0 pushed to Mongo query)."""
    okf = RecruiterHybridAgent.parse_query_okf("Find Python devs with no backlogs")
    assert okf["max_backlogs"] == 0
    assert "python" in okf["target_skills"]

    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=[])
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col):
        await RecruiterHybridAgent.retrieve_rag_context(okf)
        called_args, _ = mock_col.find.call_args
        mongo_query = called_args[0]
        assert "active_backlogs" in mongo_query
        assert mongo_query["active_backlogs"] == {"$lte": 0}


# ==============================================================================
# 11. RECRUITER IDENTITY & OKF + RAG CONTEXT-AWARE PIPELINE TESTS
# ==============================================================================

@pytest.mark.asyncio
async def test_recruiter_identity_flow_returns_user_info_and_no_student_cards():
    """Recruiter identity queries ('Who am I?') return recruiter info and never student cards."""
    okf = RecruiterHybridAgent.parse_query_okf("Who am I?")
    assert okf["intent"] == "recruiter_identity"
    assert okf["target_names"] == []
    assert okf["target_skills"] == []

    mock_user = {
        "_id": "user-123",
        "user_id": "rec-999",
        "full_name": "Sarah Connor",
        "email": "sarah@cyberdyne.com",
        "company_name": "Cyberdyne Systems",
        "role": "recruiter",
    }
    mock_chat_col = MagicMock()
    mock_chat_col.insert_one = AsyncMock()

    with patch("app.database.users_collection.find_one", AsyncMock(return_value=mock_user)), \
         patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=mock_chat_col), \
         patch.object(RecruiterHybridAgent, "retrieve_rag_context") as mock_rag:

        res = await RecruiterHybridAgent.process_recruiter_message(
            recruiter_id="rec-999",
            query="Who am I?",
            conversation_id="conv-identity-1",
        )

        # 1. RAG student retrieval was NEVER called
        mock_rag.assert_not_called()

        # 2. Response contains verified recruiter identity
        assert "Sarah Connor" in res["text"]
        assert "Cyberdyne Systems" in res["text"]
        assert "Recruiter" in res["text"]

        # 3. No candidate dossiers or cards returned
        assert res["candidates"] == []
        assert "<!-- CANDIDATE_CARDS:" not in res["text"]


@pytest.mark.asyncio
async def test_recruiter_identity_missing_info_graceful_response():
    """If recruiter profile has minimal info, clearly states verified role without student confusion."""
    okf = RecruiterHybridAgent.parse_query_okf("What is my account?")
    assert okf["intent"] == "recruiter_identity"

    mock_chat_col = MagicMock()
    mock_chat_col.insert_one = AsyncMock()

    with patch("app.database.users_collection.find_one", AsyncMock(return_value=None)), \
         patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=mock_chat_col):

        res = await RecruiterHybridAgent.process_recruiter_message(
            recruiter_id="rec-anon",
            query="What is my account?",
            conversation_id="conv-identity-2",
        )

        assert "active campus recruiter permissions" in res["text"]
        assert res["candidates"] == []
        assert "<!-- CANDIDATE_CARDS:" not in res["text"]


@pytest.mark.asyncio
async def test_eligible_cs_students_query_applies_branch_and_academic_filters():
    """'Show me eligible Computer Science students' sets branch, cutoff CGPA, and zero backlogs."""
    okf = RecruiterHybridAgent.parse_query_okf("Show me eligible Computer Science students")
    assert okf["intent"] == "search_candidates"
    assert okf["target_branch"] == "Computer Science"
    assert okf["min_cgpa"] == 6.0
    assert okf["max_backlogs"] == 0

    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=[])
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col):
        await RecruiterHybridAgent.retrieve_rag_context(okf)
        called_args, _ = mock_col.find.call_args
        mongo_query = called_args[0]

        # Branch regex filter pushed down
        assert "branch" in mongo_query
        assert mongo_query["branch"]["$options"] == "i"
        assert "computer" in mongo_query["branch"]["$regex"].lower()

        # CGPA cutoff >= 6.0
        assert mongo_query["cgpa"] == {"$gte": 6.0}

        # Backlogs <= 0
        assert mongo_query["active_backlogs"] == {"$lte": 0}


@pytest.mark.asyncio
async def test_compare_candidates_extracts_names_and_limits_to_requested():
    """'Compare Chintan Sharma and Jaitra Pathak' extracts both candidates and sets compare intent."""
    okf = RecruiterHybridAgent.parse_query_okf("Compare Chintan Sharma and Jaitra Pathak")
    assert okf["intent"] == "compare_candidates"
    assert len(okf["target_names"]) == 2
    assert "chintan sharma" in okf["target_names"]
    assert "jaitra pathak" in okf["target_names"]


@pytest.mark.asyncio
async def test_specific_skill_query_filters_only_requested_skill():
    """'Find students with Flutter' extracts skill and runs search."""
    okf = RecruiterHybridAgent.parse_query_okf("Find students with Flutter")
    assert okf["intent"] == "search_candidates"
    assert "flutter" in okf["target_skills"]
    assert okf["target_names"] == []


@pytest.mark.asyncio
async def test_general_question_answers_without_student_cards_or_fallback_error():
    """General recruitment/ATS questions are answered via LLM and do not output student cards."""
    okf = RecruiterHybridAgent.parse_query_okf("How does the ATS ranking score work?")
    assert okf["intent"] == "general_query"

    mock_chat_col = MagicMock()
    mock_chat_col.insert_one = AsyncMock()

    with patch.object(RecruiterHybridAgent, "call_llm", AsyncMock(return_value="The ATS ranking calculates score based on skill match and CGPA.")), \
         patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=mock_chat_col):

        res = await RecruiterHybridAgent.process_recruiter_message(
            recruiter_id="rec-001",
            query="How does the ATS ranking score work?",
            conversation_id="conv-general-1",
        )

        assert "ATS ranking calculates score" in res["text"]
        assert "couldn't find" not in res["text"].lower()
        assert res["candidates"] == []
        assert "<!-- CANDIDATE_CARDS:" not in res["text"]


@pytest.mark.asyncio
async def test_drive_analysis_intent_recognition():
    """Verify drive analysis questions and follow-ups are correctly classified."""
    queries = [
        "Show me best drive",
        "Which is the best drive?",
        "Highest placement rate",
        "Highest package recruitment drive",
        "Most applicants",
        "How many active drives?",
        "Tell me about recruitment drives",
    ]
    for q in queries:
        okf = RecruiterHybridAgent.parse_query_okf(q)
        assert okf["intent"] in ["drive_analysis", "placement_statistics"], f"Query '{q}' classified as {okf['intent']}"


@pytest.mark.asyncio
async def test_drive_analysis_execution_returns_verified_data():
    """Verify drive analysis queries return real drive data and zero candidate cards."""
    mock_drives = [
        {
            "drive_id": "drv-1",
            "company_name": "Google",
            "drive_title": "AI Intern",
            "ctc_max": 5000000.0,
            "applicant_count": 1,
            "offers_made": 1,
            "status": "published",
        },
        {
            "drive_id": "drv-2",
            "company_name": "Microsoft",
            "drive_title": "Python developer",
            "ctc_max": 5000000.0,
            "applicant_count": 1,
            "offers_made": 0,
            "status": "published",
        },
    ]

    mock_chat_col = MagicMock()
    mock_chat_col.insert_one = AsyncMock()

    mock_drives_col = MagicMock()
    mock_drives_col.find.return_value.to_list = AsyncMock(return_value=mock_drives)
    mock_drives_col.count_documents = AsyncMock(return_value=2)

    mock_apps_col = MagicMock()
    mock_apps_col.count_documents = AsyncMock(return_value=2)
    mock_apps_col.find.return_value.to_list = AsyncMock(return_value=[])

    with patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=mock_chat_col), \
         patch("app.services.recruiter_ai_agent.get_scoped_drives_col", return_value=mock_drives_col), \
         patch("app.services.recruiter_ai_agent.get_scoped_applications_col", return_value=mock_apps_col), \
         patch.object(RecruiterHybridAgent, "call_llm", AsyncMock(return_value="Google (AI Intern) has the highest placement rate at 100% with a ₹50 LPA package.")):

        res = await RecruiterHybridAgent.process_recruiter_message(
            recruiter_id="rec-001",
            query="Highest placement rate",
            conversation_id="conv-drive-1",
        )

        assert "Google" in res["text"]
        assert "100%" in res["text"]
        assert res["candidates"] == []
        assert "<!-- CANDIDATE_CARDS:" not in res["text"]


def test_chat_router_iso_utc_formatting():
    """Verify _format_iso_utc helper properly attaches UTC tzinfo to naive datetimes."""
    from datetime import datetime, timezone
    from app.routers.chat import _format_iso_utc

    # Naive datetime from MongoDB
    naive_dt = datetime(2026, 10, 22, 4, 49, 27, 836000)
    formatted = _format_iso_utc(naive_dt)
    assert "+00:00" in formatted or formatted.endswith("Z")
    assert formatted.startswith("2026-10-22T04:49:27.836000")

    # Already aware datetime
    aware_dt = datetime(2026, 10, 22, 4, 49, 27, 836000, tzinfo=timezone.utc)
    formatted_aware = _format_iso_utc(aware_dt)
    assert "+00:00" in formatted_aware or formatted_aware.endswith("Z")

    # String fallback
    assert _format_iso_utc("Already formatted") == "Already formatted"
    assert _format_iso_utc(None) == ""


# ==========================================
# 10. AUDIT REGRESSION TESTS
# ==========================================

def test_audit_cplusplus_skill_extraction_and_matching():
    """Verify C++ is properly parsed and matched despite ending with non-word symbol +."""
    from app.services.recruiter_ai_agent import _skill_matches

    okf = RecruiterHybridAgent.parse_query_okf("Looking for C++ developers")
    assert "c++" in okf["explicit_skills"]
    assert "c++" in okf["target_skills"]

    assert _skill_matches("c++", "c++") is True
    assert _skill_matches("c++", "Proficient in C++, Python") is True
    assert _skill_matches("c++", "C") is False
    assert _skill_matches("c", "C++") is False


def test_audit_branch_pronoun_bug():
    """Verify English pronoun 'it' in 'How does it work?' never triggers IT branch."""
    okf_work = RecruiterHybridAgent.parse_query_okf("How does it work?")
    assert okf_work["target_branch"] is None
    assert okf_work["intent"] in ["help", "general_query"]

    okf_it = RecruiterHybridAgent.parse_query_okf("Find students from IT")
    assert okf_it["target_branch"] == "Information Technology"

    okf_it_dept = RecruiterHybridAgent.parse_query_okf("Candidates in it branch")
    assert okf_it_dept["target_branch"] == "Information Technology"

    okf_ece = RecruiterHybridAgent.parse_query_okf("Show ECE students")
    assert okf_ece["target_branch"] == "Electronics and Communication"


def test_audit_percentage_cgpa_extraction():
    """Verify percentage with % symbol (non-word char) parses to float CGPA correctly."""
    okf_pct1 = RecruiterHybridAgent.parse_query_okf("Students with 75%")
    assert okf_pct1["min_cgpa"] == 7.5

    okf_pct2 = RecruiterHybridAgent.parse_query_okf("Candidates having 85% pointer")
    assert okf_pct2["min_cgpa"] == 8.5


def test_audit_technical_topics_not_extracted_as_names():
    """Verify technical phrases after 'about' (e.g. 'about machine learning') do not become candidate names."""
    okf_ml = RecruiterHybridAgent.parse_query_okf("Tell me about machine learning")
    assert okf_ml["target_name"] is None
    assert okf_ml["target_names"] == []

    okf_py = RecruiterHybridAgent.parse_query_okf("Tell me about Python")
    assert okf_py["target_name"] is None
    assert okf_py["target_names"] == []

    okf_person = RecruiterHybridAgent.parse_query_okf("Tell me about Rahul Verma")
    assert okf_person["target_name"] == "rahul verma"


def test_audit_compare_a_vs_b():
    """Verify 'A vs B' without preceding 'compare' extracts both candidate names."""
    okf_vs = RecruiterHybridAgent.parse_query_okf("Chintan vs Jaitra")
    assert okf_vs["target_names"] == ["chintan", "jaitra"]
    assert okf_vs["intent"] == "compare_candidates"


def test_audit_fallback_comparison_matrix_precedence():
    """Verify comparison query with CGPA mentioned generates matrix comparison rather than single-candidate CGPA."""
    candidates = [
        {
            "full_name": "Aarav Patel",
            "cgpa": 8.5,
            "top_skills": ["Python", "Docker"],
            "skills": ["Python", "Docker"],
            "internships": [{"company_name": "Alpha Corp"}],
            "match_score": 90,
        },
        {
            "full_name": "Riya Shah",
            "cgpa": 9.1,
            "top_skills": ["Flutter", "Dart"],
            "skills": ["Flutter", "Dart"],
            "internships": [],
            "match_score": 92,
        },
    ]

    res = RecruiterHybridAgent.synthesize_fallback_response(
        "Compare Aarav and Riya CGPA",
        {"intent": "compare_candidates"},
        candidates,
    )
    assert "**Candidate Comparison Matrix**" in res
    assert "Aarav Patel" in res
    assert "Riya Shah" in res


def test_general_queries_with_about_do_not_extract_names():
    """Verify general questions like 'Tell me about ATS ranking' never extract fake candidate names."""
    for q in [
        "Tell me about the placement drives",
        "Tell me about ATS ranking",
        "Tell me about high performers",
        "Tell me about the recruitment process",
    ]:
        okf = RecruiterHybridAgent.parse_query_okf(q)
        assert okf["target_names"] == [], f"Expected no candidate names for '{q}', got {okf['target_names']}"


def test_compare_candidate_with_other_matching_candidates():
    """Verify 'Compare Jaitra Pathak with the other matching candidates.' extracts candidate and compare intent."""
    okf = RecruiterHybridAgent.parse_query_okf("Compare Jaitra Pathak with the other matching candidates.")
    assert okf["intent"] == "compare_candidates"
    assert okf["target_names"] == ["jaitra pathak"]
    assert okf["target_name"] == "jaitra pathak"


@pytest.mark.asyncio
async def test_canonical_resume_vector_lookup_without_reembedding():
    """Verify retrieve_rag_context reads canonical resume_vector when embedding_vector is absent."""
    vec = [0.05] * 384
    mock_students = [
        {
            "_id": "s-rv-1",
            "student_id": "std-rv-1",
            "full_name": "Canonical Vector Candidate",
            "cgpa": 8.6,
            "branch": "Computer Science",
            "skills": ["Python", "FastAPI"],
            "resume_vector": vec,
        }
    ]
    mock_cursor = MagicMock()
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=mock_students)
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    mock_embed = AsyncMock(return_value=vec)
    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col), \
         patch("app.services.recruiter_ai_agent.get_text_embedding_async", mock_embed):
        candidates = await RecruiterHybridAgent.retrieve_rag_context({
            "target_name": None,
            "min_cgpa": None,
            "target_skills": ["python"],
            "target_role": None,
            "intent": "search_candidates",
            "raw_query": "Python FastAPI engineer",
        })
        assert len(candidates) == 1
        assert candidates[0]["cos_sim"] > 0.99
        assert mock_embed.call_count == 1  # Only query embedded, candidate reused resume_vector
        called_proj = mock_col.find.call_args[0][1]
        assert called_proj.get("resume_vector") == 1


@pytest.mark.asyncio
async def test_pre_rrf_fetch_widened_past_30_distractors():
    """Verify widening initial pool avoids dropping lower-CGPA exact-match candidates behind >30 distractors."""
    distractors = [
        {
            "_id": f"d-{i}",
            "student_id": f"std-d-{i}",
            "full_name": f"Distractor {i}",
            "cgpa": round(9.5 - i * 0.01, 2),
            "skills": ["Python"],
            "active_backlogs": 0,
        }
        for i in range(35)
    ]
    exact_match = {
        "_id": "target-1",
        "student_id": "std-target",
        "full_name": "Rohan Exact",
        "cgpa": 7.4,
        "skills": ["Python", "PyTorch", "Machine Learning", "RAG"],
        "active_backlogs": 0,
    }
    all_docs = distractors + [exact_match]
    mock_cursor = MagicMock()
    mock_cursor.sort.return_value = mock_cursor
    mock_cursor.limit = lambda n: mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=all_docs[:100])
    mock_col = MagicMock()
    mock_col.find.return_value = mock_cursor

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_col):
        candidates = await RecruiterHybridAgent.retrieve_rag_context({
            "target_name": None,
            "min_cgpa": None,
            "target_skills": ["python", "pytorch", "machine learning", "rag"],
            "explicit_skills": ["python", "pytorch", "machine learning", "rag"],
            "target_role": None,
            "intent": "search_candidates",
            "raw_query": "Python PyTorch Machine Learning RAG",
        })
        assert candidates[0]["student_id"] == "std-target"


def test_chunk_for_embedding_covers_long_resumes():
    """Verify long resume text past char 2000 produces multiple overlapping chunks."""
    from app.services.hybrid_matcher import _chunk_for_embedding

    long_txt = ("A" * 1600) + ("B" * 1600)
    chunks = _chunk_for_embedding(long_txt)
    assert len(chunks) >= 2
    assert any("B" in c for c in chunks)


@pytest.mark.asyncio
async def test_drive_fallback_has_no_hardcoded_companies():
    """Verify drive overview never fabricates Google or Microsoft when DB holds different drives."""
    mock_drives_cursor = MagicMock()
    mock_drives_cursor.to_list = AsyncMock(return_value=[
        {"drive_id": "d1", "company_name": "Acme Cloud", "drive_title": "Backend", "applicant_count": 4, "offers_made": 2, "ctc_max": 1200000}
    ])
    mock_drives_col = MagicMock()
    mock_drives_col.find.return_value = mock_drives_cursor
    mock_drives_col.count_documents = AsyncMock(return_value=1)

    mock_apps_col = MagicMock()
    mock_apps_col.count_documents = AsyncMock(return_value=4)

    with patch("app.services.recruiter_ai_agent.get_scoped_drives_col", return_value=mock_drives_col), \
         patch("app.services.recruiter_ai_agent.get_scoped_applications_col", return_value=mock_apps_col), \
         patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=MagicMock(find=MagicMock(return_value=MagicMock(sort=MagicMock(return_value=MagicMock(limit=MagicMock(return_value=MagicMock(to_list=AsyncMock(return_value=[]))))))), insert_one=AsyncMock())), \
         patch.object(RecruiterHybridAgent, "call_llm", AsyncMock(return_value=None)):
        res = await RecruiterHybridAgent.process_recruiter_message("rec-1", "Give me a drive summary", "conv_rec-1_recruiter_ai_bot")
        txt = res["text"]
        assert "Acme Cloud" in txt
        assert "Google" not in txt
        assert "Microsoft" not in txt


def test_okf_natural_name_extraction_and_filler_stripping():
    """Verify 'who is X', 'find X', uppercase names, and database filler phrases extract cleanly."""
    okf_who = RecruiterHybridAgent.parse_query_okf("who is jaitra find me from database")
    assert okf_who["target_names"] == ["jaitra"]
    assert okf_who["intent"] == "candidate_deep_dive"

    okf_upper = RecruiterHybridAgent.parse_query_okf("Who is JAITRA?")
    assert okf_upper["target_names"] == ["jaitra"]
    assert okf_upper["intent"] == "candidate_deep_dive"

    okf_find = RecruiterHybridAgent.parse_query_okf("find chintan")
    assert okf_find["target_names"] == ["chintan"]
    assert okf_find["intent"] == "candidate_deep_dive"

    okf_cmp = RecruiterHybridAgent.parse_query_okf("compare chintan and jaitra")
    assert okf_cmp["target_names"] == ["chintan", "jaitra"]
    assert okf_cmp["intent"] == "compare_candidates"

    # Ensure general/criteria queries are never mistaken for student names
    okf_gen = RecruiterHybridAgent.parse_query_okf("Find students with Flutter and Python")
    assert okf_gen["target_names"] == []
    assert okf_gen["intent"] == "search_candidates"


def test_okf_assistant_identity_vs_help_intent():
    """Verify 'who are you' maps to assistant_identity while 'what can you do' maps to help."""
    okf_id = RecruiterHybridAgent.parse_query_okf("who are you?")
    assert okf_id["intent"] == "assistant_identity"

    okf_help = RecruiterHybridAgent.parse_query_okf("what can you do?")
    assert okf_help["intent"] == "help"


@pytest.mark.asyncio
async def test_name_lookup_fuzzy_matching_and_honest_not_found():
    """Verify fuzzy fallback recovers minor typos and empty DB returns honest not-found without LLM hallucination."""
    fuzzy_doc = {
        "_id": "oid-1",
        "student_id": "std-chintan",
        "full_name": "Chintan Sharma",
        "cgpa": 7.13,
        "skills": ["Flutter", "Python"],
    }

    def _make_cursor(docs):
        c = MagicMock()
        c.sort.return_value = c
        c.limit.return_value = c
        c.to_list = AsyncMock(return_value=docs)
        return c

    # 1. Misspelled typo ("chintn") hits empty regex, then recovers via fuzzy fallback
    mock_students_col = MagicMock()
    mock_students_col.find.side_effect = [
        _make_cursor([]),           # primary regex miss
        _make_cursor([fuzzy_doc]),  # identity scan for fuzzy match
        _make_cursor([fuzzy_doc]),  # hydrate matched _id
    ]
    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=mock_students_col):
        okf_typo = RecruiterHybridAgent.parse_query_okf("who is chintn")
        res = await RecruiterHybridAgent.retrieve_rag_context(okf_typo)
        assert len(res) == 1
        assert res[0]["full_name"] == "Chintan Sharma"

    # 2. Truly nonexistent name ("who is jaitra find me from database") returns deterministic not-found (LLM not called)
    empty_col = MagicMock()
    empty_col.find.side_effect = [_make_cursor([]), _make_cursor([])]
    chat_col = MagicMock(
        find=MagicMock(return_value=_make_cursor([])),
        insert_one=AsyncMock(),
    )
    llm_spy = AsyncMock(return_value="Should never be called")
    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=empty_col), \
         patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=chat_col), \
         patch.object(RecruiterHybridAgent, "call_llm", llm_spy):
        out = await RecruiterHybridAgent.process_recruiter_message(
            "rec-1",
            "who is jaitra find me from database",
            "conv_rec-1_recruiter_ai_bot",
        )
        assert "couldn't find a student named 'jaitra'" in out["text"].lower()
        llm_spy.assert_not_awaited()


@pytest.mark.asyncio
async def test_duplicate_first_name_triggers_disambiguation():
    """Verify two matching candidates with the same first name trigger disambiguation."""
    matches = [
        {"student_id": "s1", "full_name": "Rahul Sharma", "cgpa": 8.4, "skills": ["Python"]},
        {"student_id": "s2", "full_name": "Rahul Verma", "cgpa": 8.1, "skills": ["Flutter"]},
    ]
    chat_col = MagicMock(
        find=MagicMock(return_value=MagicMock(sort=MagicMock(return_value=MagicMock(limit=MagicMock(return_value=MagicMock(to_list=AsyncMock(return_value=[]))))))),
        insert_one=AsyncMock(),
    )
    with patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=chat_col), \
         patch.object(RecruiterHybridAgent, "retrieve_rag_context", AsyncMock(return_value=matches)):
        out = await RecruiterHybridAgent.process_recruiter_message(
            "rec-1",
            "who is rahul",
            "conv_rec-1_recruiter_ai_bot",
        )
        assert "Rahul Sharma" in out["text"]
        assert "Rahul Verma" in out["text"]
        assert "specify the full name" in out["text"].lower()


@pytest.mark.asyncio
async def test_identity_help_markdown_and_streaming_parity():
    """Verify identity, Markdown help bullets, and identical output between streaming and non-streaming."""
    sample_student = {"full_name": "Chintan Sharma", "skills": ["Flutter"]}
    sample_cursor = MagicMock()
    sample_cursor.limit.return_value = sample_cursor
    sample_cursor.to_list = AsyncMock(return_value=[sample_student])
    students_col = MagicMock(find=MagicMock(return_value=sample_cursor))

    chat_col = MagicMock(
        find=MagicMock(return_value=MagicMock(sort=MagicMock(return_value=MagicMock(limit=MagicMock(return_value=MagicMock(to_list=AsyncMock(return_value=[]))))))),
        insert_one=AsyncMock(),
    )

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=students_col), \
         patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=chat_col):
        # 1. Identity intent + streaming parity
        sync_id = await RecruiterHybridAgent.process_recruiter_message("rec-1", "who are you?", "conv-1")
        stream_events = [e async for e in RecruiterHybridAgent.stream_recruiter_message("rec-1", "who are you?", "conv-1")]
        done_id = next(e for e in stream_events if e.get("done"))
        assert "recruiter assistant" in sync_id["text"].lower()
        assert "•" not in sync_id["text"]
        assert done_id["text"] == sync_id["text"]

        # 2. Help intent uses CommonMark '-' bullets and real DB example instead of missing 'Jaitra'
        sync_help = await RecruiterHybridAgent.process_recruiter_message("rec-1", "what can you do?", "conv-1")
        assert "\n- " in sync_help["text"]
        assert "•" not in sync_help["text"]
        assert "Chintan Sharma" in sync_help["text"]
        assert "Jaitra" not in sync_help["text"]


# ==========================================
# 11. RAG UPGRADES 1-4 REGRESSION TESTS
# ==========================================

@pytest.mark.asyncio
async def test_upgrade1_project_resume_semantic_fallback():
    """Upgrade 1: fallback retrieves project/resume evidence while refusing truly missing explicit skills."""
    def _make_cursor(docs):
        c = MagicMock()
        c.sort.return_value = c
        c.limit.return_value = c
        c.to_list = AsyncMock(return_value=docs)
        return c

    pool = [
        {
            "_id": "s-pay-1",
            "student_id": "std-pay-1",
            "full_name": "Kavya Nair",
            "cgpa": 8.4,
            "branch": "Computer Science",
            "skills": ["Python", "FastAPI"],
            "projects": [{"title": "PayFlow", "description": "Built idempotent Stripe payment gateway webhooks."}],
            "resume_text": "Engineered Stripe payment gateway reconciliation microservice in FastAPI.",
        },
        {
            "_id": "s-unrel-2",
            "student_id": "std-unrel-2",
            "full_name": "Mehul Joshi",
            "cgpa": 8.9,
            "branch": "Computer Science",
            "skills": ["React", "CSS"],
            "projects": [{"title": "Portfolio", "description": "Static personal website."}],
            "resume_text": "Frontend UI templates and typography.",
        },
    ]

    # 1. Conceptual query unindexed in skills[] ("payment gateway"): broad scan filters to matching student
    okf_concept = RecruiterHybridAgent.parse_query_okf("Find students with payment gateway experience")
    col_fallback = MagicMock()
    col_fallback.find.side_effect = [_make_cursor(pool)]

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=col_fallback), \
         patch("app.services.recruiter_ai_agent.get_text_embedding_async", None):
        res_concept = await RecruiterHybridAgent.retrieve_rag_context(okf_concept)
        assert [c["student_id"] for c in res_concept] == ["std-pay-1"]
        assert res_concept[0]["resume_snippet"] is not None
        assert "payment gateway" in res_concept[0]["resume_snippet"].lower()

    # 2. Explicit captured term missing in skills[]: primary empty, fallback finds match via project/resume
    okf_webhooks = RecruiterHybridAgent.parse_query_okf("Find students knowing webhooks")
    col_webhooks = MagicMock()
    col_webhooks.find.side_effect = [_make_cursor([]), _make_cursor(pool)]

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=col_webhooks), \
         patch("app.services.recruiter_ai_agent.get_text_embedding_async", None):
        res = await RecruiterHybridAgent.retrieve_rag_context(okf_webhooks)
        assert [c["student_id"] for c in res] == ["std-pay-1"]
        assert res[0]["resume_snippet"] is not None
        assert "webhook" in res[0]["resume_snippet"].lower()

    # Refusal guard: explicit skill missing from both skills[] and project/resume returns []
    okf_missing = RecruiterHybridAgent.parse_query_okf("Find candidates knowing Haskell")
    col_missing = MagicMock()
    col_missing.find.side_effect = [_make_cursor([]), _make_cursor(pool)]
    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=col_missing), \
         patch("app.services.recruiter_ai_agent.get_text_embedding_async", None):
        res_empty = await RecruiterHybridAgent.retrieve_rag_context(okf_missing)
        assert res_empty == []


@pytest.mark.asyncio
async def test_upgrade2_drive_candidate_search_and_round_feedback():
    """Upgrade 2: drive-scoped candidate lookup joins drives + applications + students with round feedback."""
    # Ensure aggregate analytics remain intact
    assert RecruiterHybridAgent.parse_query_okf("Most applicants")["intent"] == "drive_analysis"

    okf_drive = RecruiterHybridAgent.parse_query_okf("Show Round 1 feedback for Google")
    assert okf_drive["intent"] == "drive_candidate_search"
    assert okf_drive["drive_query"] == "google"

    def _make_cursor(docs):
        c = MagicMock()
        c.sort.return_value = c
        c.limit.return_value = c
        c.to_list = AsyncMock(return_value=docs)
        return c

    drives_col = MagicMock(find=MagicMock(return_value=_make_cursor([
        {"_id": "d-oid", "drive_id": "drv-goog", "company_name": "Google", "role": "SWE Intern"}
    ])))
    apps_col = MagicMock(find=MagicMock(return_value=_make_cursor([
        {
            "drive_id": "drv-goog",
            "student_id": "std-chintan",
            "current_round": "Technical Round 1",
            "status": "Shortlisted",
            "feedback": "Strong graph problem solving and clean Python code.",
        }
    ])))
    students_col = MagicMock(find=MagicMock(return_value=_make_cursor([
        {
            "_id": "s-oid",
            "student_id": "std-chintan",
            "full_name": "Chintan Sharma",
            "cgpa": 8.2,
            "branch": "Computer Science",
            "skills": ["Python", "Flutter"],
        }
    ])))

    with patch("app.services.recruiter_ai_agent.get_scoped_drives_col", return_value=drives_col), \
         patch("app.services.recruiter_ai_agent.get_scoped_applications_col", return_value=apps_col), \
         patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=students_col), \
         patch("app.services.recruiter_ai_agent.get_text_embedding_async", None):
        candidates = await RecruiterHybridAgent.retrieve_rag_context(okf_drive)
        assert len(candidates) == 1
        c0 = candidates[0]
        assert c0["application_round"] == "Technical Round 1"
        assert c0["round_status"] == "Shortlisted"
        assert "graph problem solving" in (c0["round_feedback"] or "").lower()

        fb_reply = RecruiterHybridAgent.synthesize_fallback_response("Show Round 1 feedback for Google", okf_drive, candidates)
        assert "Technical Round 1" in fb_reply
        assert "Shortlisted" in fb_reply


@pytest.mark.asyncio
async def test_upgrade3_boolean_filters_and_exact_cohort_counts():
    """Upgrade 3: boolean AND / exclude_skills / batch / verified_only filters & exact cohort counts."""
    okf = RecruiterHybridAgent.parse_query_okf(
        "How many verified 2026 CSE candidates know both Python and Docker without Java?"
    )
    assert okf["is_count_query"] is True
    assert okf["verified_only"] is True
    assert okf["graduation_year"] == "2026"
    assert okf["match_mode"] == "all"
    assert "python" in okf["explicit_skills"]
    assert "docker" in okf["explicit_skills"]
    assert "java" in okf["exclude_skills"]

    docs = [
        {
            "_id": "1", "student_id": "s1", "full_name": "Aarav Pass",
            "cgpa": 8.5, "branch": "Computer Science", "graduation_year": 2026,
            "skills": ["Python", "Docker"], "document_verification_status": "verified",
        },
        {
            "_id": "2", "student_id": "s2", "full_name": "Excluded Java",
            "cgpa": 9.0, "branch": "Computer Science", "graduation_year": 2026,
            "skills": ["Python", "Docker", "Java"], "document_verification_status": "verified",
        },
        {
            "_id": "3", "student_id": "s3", "full_name": "Missing Docker",
            "cgpa": 8.7, "branch": "Computer Science", "graduation_year": 2026,
            "skills": ["Python"], "document_verification_status": "verified",
        },
        {
            "_id": "4", "student_id": "s4", "full_name": "Wrong Batch",
            "cgpa": 8.8, "branch": "Computer Science", "graduation_year": 2025,
            "skills": ["Python", "Docker"], "document_verification_status": "verified",
        },
        {
            "_id": "5", "student_id": "s5", "full_name": "Unverified Student",
            "cgpa": 8.9, "branch": "Computer Science", "graduation_year": 2026,
            "skills": ["Python", "Docker"], "document_verification_status": "pending",
        },
    ]

    mock_cursor = MagicMock()
    mock_cursor.sort.return_value = mock_cursor
    mock_cursor.limit.return_value = mock_cursor
    mock_cursor.to_list = AsyncMock(return_value=docs)
    students_col = MagicMock(find=MagicMock(return_value=mock_cursor))

    with patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=students_col), \
         patch("app.services.recruiter_ai_agent.get_text_embedding_async", None):
        candidates = await RecruiterHybridAgent.retrieve_rag_context(okf)
        assert [c["student_id"] for c in candidates] == ["s1"]

        okf_cnt = dict(okf, exact_count=len(candidates))
        ans = RecruiterHybridAgent.synthesize_fallback_response(okf["raw_query"], okf_cnt, candidates)
        assert "**1**" in ans
        assert "Aarav Pass" in ans


@pytest.mark.asyncio
async def test_upgrade4_multi_turn_filter_refinement_and_persistence():
    """Upgrade 4: follow-up refinement merges prior bot_doc okf_state and persists updated okf_state."""
    saved_docs = []

    async def _capture_insert(doc):
        saved_docs.append(doc)

    prior_turn_doc = {
        "sender_id": "recruiter_ai_bot",
        "text": "Found 2 Python developers.",
        "okf_state": {
            "intent": "search_candidates",
            "explicit_skills": ["python"],
            "target_skills": ["python"],
            "exclude_skills": [],
            "match_mode": "any",
            "min_cgpa": None,
            "max_backlogs": None,
            "target_branch": None,
            "target_role": None,
            "graduation_year": None,
            "verified_only": False,
            "min_internships": None,
            "drive_query": None,
        },
    }

    hist_cursor = MagicMock()
    hist_cursor.sort.return_value = hist_cursor
    hist_cursor.limit.return_value = hist_cursor
    hist_cursor.to_list = AsyncMock(return_value=[prior_turn_doc])

    chat_col = MagicMock(find=MagicMock(return_value=hist_cursor), insert_one=AsyncMock(side_effect=_capture_insert))
    std_cursor = MagicMock()
    std_cursor.sort.return_value = std_cursor
    std_cursor.limit.return_value = std_cursor
    std_cursor.to_list = AsyncMock(return_value=[
        {"_id": "s1", "student_id": "std-1", "full_name": "Neha Python", "cgpa": 8.9, "skills": ["Python", "SQL"]},
        {"_id": "s2", "student_id": "std-2", "full_name": "Dev PythonJava", "cgpa": 9.1, "skills": ["Python", "Java"]},
    ])
    students_col = MagicMock(find=MagicMock(return_value=std_cursor))

    with patch("app.services.recruiter_ai_agent.get_scoped_chat_col", return_value=chat_col), \
         patch("app.services.recruiter_ai_agent.get_scoped_students_col", return_value=students_col), \
         patch("app.services.recruiter_ai_agent.get_text_embedding_async", None), \
         patch.object(RecruiterHybridAgent, "call_llm", AsyncMock(return_value=None)):
        res = await RecruiterHybridAgent.process_recruiter_message(
            "rec-1",
            "Only those with CGPA >= 8.5 without Java",
            "conv_rec-1_recruiter_ai_bot",
        )
        assert len(res["candidates"]) == 1
        assert res["candidates"][0]["full_name"] == "Neha Python"
        assert saved_docs and "okf_state" in saved_docs[0]
        persisted = saved_docs[0]["okf_state"]
        assert "python" in persisted["explicit_skills"]
        assert "java" in persisted["exclude_skills"]
        assert persisted["min_cgpa"] == 8.5
