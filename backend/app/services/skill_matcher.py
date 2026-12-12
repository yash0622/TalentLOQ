"""
Skill Matching & Extraction Service for TalentLOQ.
Uses Aho-Corasick trie matching (with compiled regex stdlib fallback) against a bounded skills taxonomy.
Deterministic, offline, and sub-millisecond execution.
"""
from typing import List, Set, Dict, Optional, Any
import asyncio
import logging
import re
try:
    import ahocorasick  # type: ignore
except ImportError:
    ahocorasick = None

logger = logging.getLogger("talentloq.skill_matcher")

# Curated, normalized taxonomy mapping aliases and common variations to canonical skill names.
SKILLS_TAXONOMY: Dict[str, str] = {
    # Programming Languages
    "python": "Python",
    "python3": "Python",
    "java": "Java",
    "c++": "C++",
    "cpp": "C++",
    "c#": "C#",
    "c language": "C",
    "c programming": "C",
    "javascript": "JavaScript",
    "js": "JavaScript",
    "typescript": "TypeScript",
    "ts": "TypeScript",
    "dart": "Dart",
    "golang": "Go",
    "go": "Go",
    "ruby": "Ruby",
    "php": "PHP",
    "rust": "Rust",
    "kotlin": "Kotlin",
    "r programming": "R",
    "r language": "R",
    "r script": "R",
    "scala": "Scala",

    # Web & Mobile Frameworks
    "flutter": "Flutter",
    "react": "React",
    "react.js": "React",
    "reactjs": "React",
    "react native": "React Native",
    "angular": "Angular",
    "angularjs": "Angular",
    "vue": "Vue.js",
    "vue.js": "Vue.js",
    "vuejs": "Vue.js",
    "node": "Node.js",
    "node.js": "Node.js",
    "nodejs": "Node.js",
    "express": "Express.js",
    "express.js": "Express.js",
    "fastapi": "FastAPI",
    "django": "Django",
    "flask": "Flask",
    "spring": "Spring Boot",
    "spring boot": "Spring Boot",
    "html": "HTML5",
    "html5": "HTML5",
    "css": "CSS3",
    "css3": "CSS3",
    "tailwind": "Tailwind CSS",
    "tailwindcss": "Tailwind CSS",
    "bootstrap": "Bootstrap",

    # Databases & Caching
    "sql": "SQL",
    "postgresql": "PostgreSQL",
    "postgres": "PostgreSQL",
    "mysql": "MySQL",
    "sqlite": "SQLite",
    "mongo": "MongoDB",
    "mongodb": "MongoDB",
    "redis": "Redis",
    "cassandra": "Cassandra",
    "oracle": "Oracle DB",
    "firebase": "Firebase",
    "firestore": "Cloud Firestore",

    # Cloud, DevOps & Infrastructure
    "docker": "Docker",
    "kubernetes": "Kubernetes",
    "k8s": "Kubernetes",
    "aws": "AWS",
    "amazon web services": "AWS",
    "azure": "Azure",
    "gcp": "GCP",
    "google cloud": "GCP",
    "google cloud platform": "GCP",
    "git": "Git",
    "github": "GitHub",
    "gitlab": "GitLab",
    "ci/cd": "CI/CD",
    "jenkins": "Jenkins",
    "linux": "Linux",
    "rest api": "REST APIs",
    "rest apis": "REST APIs",
    "restful": "REST APIs",
    "graphql": "GraphQL",
    "websockets": "WebSockets",
    "websocket": "WebSockets",

    # AI, Machine Learning & Data Science
    "machine learning": "Machine Learning",
    "ml": "Machine Learning",
    "deep learning": "Deep Learning",
    "artificial intelligence": "AI/ML",
    "ai": "AI/ML",
    "ai/ml": "AI/ML",
    "data science": "Data Science",
    "nlp": "NLP",
    "natural language processing": "NLP",
    "computer vision": "Computer Vision",
    "cv": "Computer Vision",
    "pandas": "Pandas",
    "numpy": "NumPy",
    "scikit-learn": "Scikit-Learn",
    "sklearn": "Scikit-Learn",
    "pytorch": "PyTorch",
    "tensorflow": "TensorFlow",
    "keras": "Keras",
    "rag": "RAG",
    "llm": "LLMs",
    "llms": "LLMs",
    "large language models": "LLMs",
    "generative ai": "Generative AI",
    "genai": "Generative AI",
    "prompt engineering": "Prompt Engineering",
    "vector search": "Vector Search",
    "transformers": "Transformers",
    "huggingface": "HuggingFace",
    "cnn": "CNNs",
    "cnns": "CNNs",
    "lstm": "LSTM",
    "autoencoder": "Autoencoders",
    "autoencoders": "Autoencoders",
    "multi-agent": "Multi-Agent Frameworks",
    "multi-agent frameworks": "Multi-Agent Frameworks",
    "pytest": "Pytest",
    "devops": "DevOps",
    "deepseek": "DeepSeek",
    "mistral": "Mistral API",
    "gemini": "Gemini Flash",
    "openrouter": "OpenRouter",
    "data analysis": "Data Analysis",
    "tableau": "Tableau",
    "power bi": "Power BI",

    # Core Engineering & Soft Skills
    "communication": "Communication Skills",
    "communication skills": "Communication Skills",
    "verbal communication": "Communication Skills",
    "written communication": "Communication Skills",
    "analytical skills": "Analytical Skills",
    "problem solving": "Problem Solving",
    "critical thinking": "Critical Thinking",
    "teamwork": "Teamwork",
    "leadership": "Leadership",
    "agile": "Agile Methodologies",
    "scrum": "Scrum",
    "dsa": "Data Structures & Algorithms",
    "data structures": "Data Structures & Algorithms",
    "algorithms": "Data Structures & Algorithms",
    "object oriented programming": "OOP",
    "oop": "OOP",
}

# Canonical classification of soft skills and spoken languages to guarantee
# that ONLY technical skills are extracted and populated into student profiles.
SOFT_SKILLS_SET: Set[str] = {
    "communication",
    "communication skills",
    "verbal communication",
    "written communication",
    "analytical skills",
    "analytical thinking",
    "problem solving",
    "problem-solving",
    "critical thinking",
    "teamwork",
    "team work",
    "team collaboration",
    "collaboration",
    "leadership",
    "team leadership",
    "decision making",
    "decision-making",
    "interpersonal skills",
    "work ethic",
    "public speaking",
    "presentation skills",
    "time management",
    "adaptability",
    "creativity",
    "conflict resolution",
    "negotiation",
    "emotional intelligence",
    "active listening",
    "stress management",
    "organizational skills",
    "multitasking",
    "flexibility",
}

CANONICAL_SOFT_SKILLS: Set[str] = {
    "Communication Skills",
    "Communication",
    "Analytical Skills",
    "Analytical Thinking",
    "Problem Solving",
    "Critical Thinking",
    "Teamwork",
    "Leadership",
    "Decision Making",
    "Interpersonal Skills",
    "Work Ethic",
    "Public Speaking",
    "Presentation Skills",
    "Time Management",
    "Adaptability",
    "Creativity",
    "Conflict Resolution",
    "Negotiation",
    "Emotional Intelligence",
}

SPOKEN_LANGUAGES_SET: Set[str] = {
    "english", "hindi", "gujarati", "spanish", "french", "german", "mandarin",
    "japanese", "russian", "arabic", "bengali", "marathi", "telugu", "tamil",
    "urdu", "punjabi", "kannada", "malayalam", "odia", "sanskrit", "chinese",
    "italian", "portuguese", "korean"
}

def is_soft_skill(skill: Optional[str]) -> bool:
    """Checks if a given skill token or canonical name is a soft/interpersonal skill."""
    if not skill:
        return False
    s_clean = skill.strip().lower()
    return (
        s_clean in SOFT_SKILLS_SET
        or skill.strip() in CANONICAL_SOFT_SKILLS
        or any(ss in s_clean for ss in [
            "communication", "teamwork", "leadership", "problem solving",
            "critical thinking", "interpersonal", "time management",
            "work ethic", "public speaking", "soft skill"
        ])
    )

def is_spoken_language(skill: Optional[str]) -> bool:
    """Checks if a skill token is a spoken human language."""
    if not skill:
        return False
    return skill.strip().lower() in SPOKEN_LANGUAGES_SET

def is_technical_skill(skill: Optional[str]) -> bool:
    """Validates that a skill is strictly technical (not soft and not a spoken language)."""
    if not skill or len(skill.strip()) < 2:
        return False
    return not is_soft_skill(skill) and not is_spoken_language(skill)

CANONICAL_SKILL_EQUIVALENCE: Dict[str, List[str]] = {
    "FastAPI": ["REST APIs", "Python", "Backend"],
    "Django": ["REST APIs", "Python", "Backend"],
    "Flask": ["REST APIs", "Python", "Backend"],
    "Express.js": ["REST APIs", "JavaScript", "Node.js", "Backend"],
    "Flutter": ["Mobile Development", "Dart", "Cross-Platform"],
    "React Native": ["Mobile Development", "JavaScript", "TypeScript", "React"],
    "Docker": ["Containers", "DevOps", "CI/CD"],
    "Kubernetes": ["Containers", "DevOps", "Cloud"],
    "AWS": ["Cloud", "DevOps", "Infrastructure"],
    "GCP": ["Cloud", "DevOps", "Infrastructure"],
    "Azure": ["Cloud", "DevOps", "Infrastructure"],
    "PostgreSQL": ["SQL", "Databases", "RDBMS"],
    "MySQL": ["SQL", "Databases", "RDBMS"],
    "MongoDB": ["NoSQL", "Databases"],
    "PyTorch": ["Machine Learning", "Deep Learning", "AI/ML"],
    "TensorFlow": ["Machine Learning", "Deep Learning", "AI/ML"],
    "Scikit-Learn": ["Machine Learning", "Data Science"],
    "Pandas": ["Data Analysis", "Python", "Data Science"],
    "NumPy": ["Data Analysis", "Python", "Data Science"],
}

class SkillMatcherEngine:
    """Aho-Corasick Trie (with stdlib regex fallback) for high-speed bounded skill extraction."""
    def __init__(self, taxonomy: Dict[str, str] = SKILLS_TAXONOMY):
        self.taxonomy = taxonomy
        self.automaton = None
        self._fallback_regex = None
        if ahocorasick is not None:
            self.automaton = ahocorasick.Automaton()
            for alias, canonical in self.taxonomy.items():
                self.automaton.add_word(alias.lower(), (len(alias), canonical))
            self.automaton.make_automaton()
        elif self.taxonomy:
            escaped = sorted((re.escape(alias.lower()) for alias in self.taxonomy.keys()), key=len, reverse=True)
            self._fallback_regex = re.compile(
                r"(?<![a-z0-9])(?:" + "|".join(escaped) + r")(?![a-z0-9])",
                re.IGNORECASE,
            )

    is_soft_skill = staticmethod(is_soft_skill)
    is_technical_skill = staticmethod(is_technical_skill)
    is_spoken_language = staticmethod(is_spoken_language)

    def extract_skills_from_text(
        self,
        text: Optional[str],
        use_ner: bool = False,
        technical_only: bool = True
    ) -> List[str]:
        """
        Extracts and normalizes skills from unstructured text (drive description or resume)
        into their canonical representations using O(N) Aho-Corasick trie matching (or stdlib regex fallback).
        When technical_only=True (default), excludes soft skills and spoken languages.
        """
        if not text or not text.strip():
            return []

        found_canonical: Set[str] = set()
        lower_text = text.lower()

        # Fast path: Aho-Corasick Trie Automaton (O(N) single-pass)
        if self.automaton is not None:
            n = len(lower_text)
            for end_idx, (word_len, canonical) in self.automaton.iter(lower_text):
                start_idx = end_idx - word_len + 1
                # Boundary check: ensure match is not an internal substring of another word
                prev_char = lower_text[start_idx - 1] if start_idx > 0 else " "
                next_char = lower_text[end_idx + 1] if end_idx + 1 < n else " "
                if not (prev_char.isalnum() or next_char.isalnum()):
                    if technical_only and (is_soft_skill(canonical) or is_spoken_language(canonical)):
                        continue
                    found_canonical.add(canonical)
        elif self._fallback_regex is not None:
            for match in self._fallback_regex.finditer(lower_text):
                canonical = self.taxonomy.get(match.group(0).lower())
                if not canonical:
                    continue
                if technical_only and (is_soft_skill(canonical) or is_spoken_language(canonical)):
                    continue
                found_canonical.add(canonical)

        if technical_only:
            return sorted([s for s in found_canonical if not is_soft_skill(s) and not is_spoken_language(s)])
        return sorted(list(found_canonical))

    async def extract_skills_from_text_async(
        self,
        text: Optional[str],
        use_ner: bool = False,
        technical_only: bool = True
    ) -> List[str]:
        """Non-blocking async wrapper for taxonomy skill extraction."""
        return await asyncio.to_thread(self.extract_skills_from_text, text, use_ner, technical_only)

    def get_equivalent_skills(self, skill: str) -> List[str]:
        canon = self.taxonomy.get(skill.lower().strip(), skill.strip())
        return CANONICAL_SKILL_EQUIVALENCE.get(canon, [])

    def compute_skill_overlap(
        self,
        candidate_skills: List[str],
        required_skills: List[str]
    ) -> Dict[str, Any]:
        """
        Computes deterministic exact & semantic skill overlap between a student's skills and a job drive.
        """
        cand_normalized = {self.taxonomy.get(s.lower(), s.strip()) for s in candidate_skills if s and s.strip()}
        req_normalized = {self.taxonomy.get(r.lower(), r.strip()) for r in required_skills if r and r.strip()}

        exact_matched = set(cand_normalized & req_normalized)
        missing = set(req_normalized - cand_normalized)

        semantic_equivalences = []
        for c in cand_normalized:
            equivs = CANONICAL_SKILL_EQUIVALENCE.get(c, [])
            for r in list(missing):
                if r in equivs or any(e.lower() == r.lower() for e in equivs):
                    semantic_equivalences.append({
                        "student_skill": c,
                        "job_requirement": r,
                        "transferability": "High",
                        "reasoning": f"{c} directly demonstrates competence in {r}."
                    })
                    exact_matched.add(r)
                    missing.discard(r)

        matched = sorted(list(exact_matched))
        unmet = sorted(list(missing))
        total_req = max(len(req_normalized), 1)
        overlap_ratio = len(matched) / total_req

        return {
            "matched_skills": matched,
            "missing_skills": unmet,
            "match_count": len(matched),
            "total_required": len(req_normalized),
            "overlap_ratio": overlap_ratio,
            "semantic_equivalences": semantic_equivalences,
            "is_exact_match": len(unmet) == 0 and len(req_normalized) > 0,
        }

# Global singleton instance for app-wide use
skill_matcher_engine = SkillMatcherEngine()