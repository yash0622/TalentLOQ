import os
import time
import asyncio
import logging
from typing import Optional, Dict, Any, List, cast
from dotenv import load_dotenv
from app.services.llm_logger import log_llm_usage

load_dotenv()

logger = logging.getLogger("talentloq.llm")

FREE_GROQ_MODELS = ["openai/gpt-oss-120b", "openai/gpt-oss-20b", "qwen/qwen3.8-27b"]
FREE_GEMINI_MODELS = ["gemini-2.5-flash", "gemini-2.0-flash", "gemini-2.5-flash-lite"]
FREE_MISTRAL_MODELS = ["open-mistral-7b", "mistral-small-latest"]
FREE_OPENROUTER_MODELS = [
    "liquid/lfm-2.5-2.6b:free",
    "nvidia/nemotron-3.5-lightning:free",
]
FREE_HUGGINGFACE_MODELS = [
    "meta-llama/Llama-3.2-3B-Instruct",
    "meta-llama/Llama-3.1-8B-Instruct",
    "Qwen/Qwen2.5-7B-Instruct",
    "mistralai/Mistral-7B-Instruct-v0.3",
    "google/gemma-2-2b-it",
]

class LLMService:
    _instance = None

    def __new__(cls):
        if cls._instance is None:
            cls._instance = super(LLMService, cls).__new__(cls)
            cls._instance._init_clients()
        return cls._instance

    def _init_clients(self):
        self.groq_key = os.environ.get("GROQ_API_KEY", "").strip()
        self.openrouter_key = os.environ.get("OPENROUTER_API_KEY", "").strip()
        self.gemini_key = os.environ.get("GEMINI_API_KEY", os.environ.get("GOOGLE_API_KEY", "")).strip()
        self.mistral_key = os.environ.get("MISTRAL_API_KEY", "").strip()
        self.hf_key = os.environ.get("HUGGINGFACE_API_KEY", "").strip()

        # 1. Groq (Free Tier)
        self.groq_client = None
        if self.groq_key and not self.groq_key.startswith("your_"):
            try:
                from openai import OpenAI
                self.groq_client = OpenAI(base_url="https://api.groq.com/openai/v1", api_key=self.groq_key)
                logger.info("Groq free-tier client initialized.")
            except Exception as e:
                logger.warning(f"Could not initialize Groq client: {e}")

        # 2. OpenRouter (Free Tier :free models)
        self.openrouter_client = None
        if self.openrouter_key and not self.openrouter_key.startswith("your_"):
            try:
                from openai import OpenAI
                self.openrouter_client = OpenAI(base_url="https://openrouter.ai/api/v1", api_key=self.openrouter_key)
                logger.info("OpenRouter free-tier client initialized.")
            except Exception as e:
                logger.warning(f"Could not initialize OpenRouter client: {e}")

        # 3. Mistral (Free Tier)
        self.mistral_client = None
        if self.mistral_key and not self.mistral_key.startswith("your_"):
            try:
                from mistralai import Mistral
                self.mistral_client = Mistral(api_key=self.mistral_key)
                logger.info("Mistral free client initialized.")
            except Exception as e:
                logger.warning(f"Could not initialize Mistral client: {e}")

        # 4. Gemini (Google AI Studio Free Tier)
        self.gemini_client = None
        if self.gemini_key and not self.gemini_key.startswith("your_"):
            try:
                from google import genai
                self.gemini_client = genai.Client(api_key=self.gemini_key)
                logger.info("Gemini free client initialized.")
            except Exception as e:
                logger.warning(f"Could not initialize Gemini client: {e}")

        # 5. Hugging Face (Serverless Free Inference)
        self.hf_client = None
        if self.hf_key and not self.hf_key.startswith("your_"):
            try:
                from huggingface_hub import InferenceClient
                self.hf_client = InferenceClient(api_key=self.hf_key)
                logger.info("Hugging Face free serverless client initialized.")
            except Exception as e:
                logger.warning(f"Could not initialize Hugging Face client: {e}")

    @staticmethod
    def _print_token_usage(
        provider: str,
        model: str,
        prompt_tokens: int,
        completion_tokens: int,
        total_tokens: int,
        latency_ms: Optional[float] = None,
    ) -> Dict[str, int]:
        log_llm_usage(
            provider=provider,
            model=model,
            input_tokens=prompt_tokens,
            output_tokens=completion_tokens,
            total_tokens=total_tokens,
            latency_ms=latency_ms,
        )
        return {
            "prompt_tokens": prompt_tokens,
            "completion_tokens": completion_tokens,
            "total_tokens": total_tokens,
        }

    @staticmethod
    def _build_messages(
        prompt: str,
        system_prompt: Optional[str] = None,
        messages: Optional[List[Dict[str, str]]] = None,
    ) -> List[Dict[str, str]]:
        """Builds normalized OpenAI-style chat messages preserving system role ordering."""
        if messages:
            msgs = [dict(m) for m in messages]
            if system_prompt and not any(m.get("role") == "system" for m in msgs):
                msgs.insert(0, {"role": "system", "content": system_prompt})
            if prompt and (not msgs or msgs[-1].get("content") != prompt):
                msgs.append({"role": "user", "content": prompt})
            return msgs
        msgs = []
        if system_prompt:
            msgs.append({"role": "system", "content": system_prompt})
        if prompt:
            msgs.append({"role": "user", "content": prompt})
        return msgs

    async def _try_openai_compat(
        self,
        client: Any,
        provider: str,
        models: List[str],
        chat_msgs: List[Dict[str, str]],
        max_tokens: int,
        temperature: float,
        start_time: float,
        fallback_used: bool,
        errors: List[str],
        response_format: Optional[Dict[str, str]] = None,
    ) -> Optional[Dict[str, Any]]:
        """Shared runner for OpenAI-compatible free providers (Groq, OpenRouter, Hugging Face)."""
        for model_name in models:
            try:
                req_kwargs: Dict[str, Any] = {
                    "model": model_name,
                    "messages": chat_msgs,
                    "max_tokens": max_tokens,
                    "temperature": temperature,
                }
                if response_format and provider != "huggingface":
                    req_kwargs["response_format"] = response_format
                res = await asyncio.to_thread(
                    client.chat.completions.create,
                    **req_kwargs,
                )
                text = (res.choices[0].message.content or "").strip()
                usage = getattr(res, "usage", None)
                p_tok = int(getattr(usage, "prompt_tokens", 0) or 0)
                c_tok = int(getattr(usage, "completion_tokens", 0) or 0)
                t_tok = int(getattr(usage, "total_tokens", 0) or (p_tok + c_tok))
                latency_ms = (time.perf_counter() - start_time) * 1000
                tokens_dict = self._print_token_usage(provider, model_name, p_tok, c_tok, t_tok, latency_ms=latency_ms)
                return {
                    "text": text,
                    "provider": provider,
                    "model": model_name,
                    "is_free": True,
                    "fallback_used": fallback_used,
                    "tokens_used": tokens_dict,
                    "latency_ms": latency_ms,
                }
            except Exception as e:
                logger.warning(f"{provider.title()} {model_name} failed: {e}")
                errors.append(f"{provider.title()} ({model_name}): {e}")
        return None

    async def generate(
        self,
        prompt: str,
        system_prompt: Optional[str] = None,
        max_tokens: int = 500,
        messages: Optional[List[Dict[str, str]]] = None,
        temperature: float = 0.2,
        response_format: Optional[Dict[str, str]] = None,
    ) -> Dict[str, Any]:
        """
        Executes generation strictly through free models across available providers.
        Priority: Groq (Free) -> Gemini (Free) -> Mistral (Free) -> OpenRouter (:free) -> Hugging Face.
        Supports multi-turn chat messages and optional structured JSON output when provided.
        """
        errors: List[str] = []
        start_time = time.perf_counter()
        chat_msgs = self._build_messages(prompt, system_prompt, messages)

        # 1. Try Groq Free Tier
        if self.groq_client:
            out = await self._try_openai_compat(
                self.groq_client,
                "groq",
                FREE_GROQ_MODELS,
                chat_msgs,
                max_tokens,
                temperature,
                start_time,
                False,
                errors,
                response_format=response_format,
            )
            if out is not None:
                return out

        # 2. Try Gemini Free Tier (with explicit system_instruction, temperature, and max_output_tokens)
        if self.gemini_client:
            sys_parts = [m["content"] for m in chat_msgs if m.get("role") == "system" and m.get("content")]
            sys_inst = "\n\n".join(sys_parts) if sys_parts else None
            convo = [m for m in chat_msgs if m.get("role") != "system"]
            json_mode = isinstance(response_format, dict) and response_format.get("type") == "json_object"
            try:
                from google.genai import types as genai_types
                gem_contents = [
                    genai_types.Content(
                        role="model" if m.get("role") == "assistant" else "user",
                        parts=[genai_types.Part.from_text(text=m.get("content", ""))],
                    )
                    for m in convo
                ] or prompt
                cfg_kwargs: Dict[str, Any] = {
                    "system_instruction": sys_inst,
                    "temperature": temperature,
                    "max_output_tokens": max_tokens,
                }
                if json_mode:
                    cfg_kwargs["response_mime_type"] = "application/json"
                gem_cfg = genai_types.GenerateContentConfig(**cfg_kwargs)
            except Exception:
                gem_contents = "\n\n".join(f"{m.get('role', 'user').capitalize()}: {m.get('content', '')}" for m in convo) or prompt
                gem_cfg = None

            for model_name in FREE_GEMINI_MODELS:
                try:
                    kwargs: Dict[str, Any] = {"model": model_name, "contents": gem_contents}
                    if gem_cfg is not None:
                        kwargs["config"] = gem_cfg
                    res = await asyncio.to_thread(self.gemini_client.models.generate_content, **kwargs)
                    text = (res.text or "").strip()
                    usage = getattr(res, "usage_metadata", None)
                    p_tok = int(getattr(usage, "prompt_token_count", 0) or 0)
                    c_tok = int(getattr(usage, "candidates_token_count", 0) or 0)
                    t_tok = int(getattr(usage, "total_token_count", 0) or (p_tok + c_tok))
                    latency_ms = (time.perf_counter() - start_time) * 1000
                    tokens_dict = self._print_token_usage("gemini", model_name, p_tok, c_tok, t_tok, latency_ms=latency_ms)

                    return {
                        "text": text,
                        "provider": "gemini",
                        "model": model_name,
                        "is_free": True,
                        "fallback_used": True,
                        "tokens_used": tokens_dict,
                        "latency_ms": latency_ms,
                    }
                except Exception as e:
                    logger.warning(f"Gemini {model_name} failed: {e}")
                    errors.append(f"Gemini ({model_name}): {e}")

        # 3. Try Mistral Free
        if self.mistral_client:
            for model_name in FREE_MISTRAL_MODELS:
                try:
                    mistral_kwargs: Dict[str, Any] = {
                        "model": model_name,
                        "messages": chat_msgs,
                        "max_tokens": max_tokens,
                        "temperature": temperature,
                    }
                    if response_format:
                        mistral_kwargs["response_format"] = response_format
                    res = await asyncio.to_thread(
                        self.mistral_client.chat.complete,
                        **mistral_kwargs,
                    )
                    text = (res.choices[0].message.content or "").strip()
                    usage = getattr(res, "usage", None)
                    p_tok = int(getattr(usage, "prompt_tokens", 0) or 0)
                    c_tok = int(getattr(usage, "completion_tokens", 0) or 0)
                    t_tok = int(getattr(usage, "total_tokens", 0) or (p_tok + c_tok))
                    latency_ms = (time.perf_counter() - start_time) * 1000
                    tokens_dict = self._print_token_usage("mistral", model_name, p_tok, c_tok, t_tok, latency_ms=latency_ms)

                    return {
                        "text": text,
                        "provider": "mistral",
                        "model": model_name,
                        "is_free": True,
                        "fallback_used": True,
                        "tokens_used": tokens_dict,
                        "latency_ms": latency_ms,
                    }
                except Exception as e:
                    logger.warning(f"Mistral {model_name} failed: {e}")
                    errors.append(f"Mistral ({model_name}): {e}")

        # 4. Try OpenRouter :free Models & 5. Hugging Face Free Serverless Models
        for client_obj, prov_name, model_list in [
            (self.openrouter_client, "openrouter", FREE_OPENROUTER_MODELS),
            (self.hf_client, "huggingface", FREE_HUGGINGFACE_MODELS),
        ]:
            if client_obj:
                out = await self._try_openai_compat(
                    client_obj,
                    prov_name,
                    model_list,
                    chat_msgs,
                    max_tokens,
                    temperature,
                    start_time,
                    True,
                    errors,
                    response_format=response_format,
                )
                if out is not None:
                    return out

        return {
            "text": "All free AI models are currently unavailable.",
            "provider": "none",
            "model": "none",
            "is_free": True,
            "fallback_used": True,
            "errors": errors,
        }

    async def generate_stream(
        self,
        prompt: str,
        system_prompt: Optional[str] = None,
        max_tokens: int = 500,
        messages: Optional[List[Dict[str, str]]] = None,
        temperature: float = 0.2,
    ):
        """
        Streams response tokens chunk-by-chunk using Groq, falling back to full generation.
        """
        chat_msgs = self._build_messages(prompt, system_prompt, messages)

        if self.groq_client:
            groq_client = self.groq_client
            loop = asyncio.get_running_loop()
            for model_name in FREE_GROQ_MODELS:
                queue: asyncio.Queue[Any] = asyncio.Queue()

                def _consume_sync_stream(target_model: str = model_name, target_queue: asyncio.Queue[Any] = queue) -> None:
                    try:
                        stream = groq_client.chat.completions.create(
                            model=target_model,
                            messages=cast(Any, chat_msgs),
                            max_tokens=max_tokens,
                            temperature=temperature,
                            stream=True,
                        )
                        for chunk in stream:
                            delta = chunk.choices[0].delta.content if (chunk.choices and chunk.choices[0].delta) else ""
                            if delta:
                                loop.call_soon_threadsafe(target_queue.put_nowait, delta)
                    except Exception as exc:
                        loop.call_soon_threadsafe(target_queue.put_nowait, exc)
                    finally:
                        loop.call_soon_threadsafe(target_queue.put_nowait, None)

                worker = asyncio.create_task(asyncio.to_thread(_consume_sync_stream))
                emitted = False
                try:
                    while True:
                        item = await queue.get()
                        if item is None:
                            break
                        if isinstance(item, Exception):
                            raise item
                        emitted = True
                        yield item
                    await worker
                    if emitted:
                        return
                except Exception as e:
                    if not worker.done():
                        await asyncio.gather(worker, return_exceptions=True)
                    logger.warning(f"Groq stream {model_name} failed: {e}")
                    if emitted:
                        return

        res = await self.generate(
            prompt=prompt, system_prompt=system_prompt, max_tokens=max_tokens, messages=messages, temperature=temperature
        )
        full_text = res.get("text", "")
        if full_text:
            yield full_text


llm_service = LLMService()