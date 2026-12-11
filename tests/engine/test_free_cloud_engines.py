"""Hosted free-tier OpenAI-compatible engines (Groq, Cerebras, Mistral, GitHub)."""

from __future__ import annotations

import httpx
import pytest
import respx

from openjarvis.core.types import Message, Role
from openjarvis.engine.free_cloud_engines import (
    CerebrasEngine,
    GitHubModelsEngine,
    GroqEngine,
    MistralEngine,
)

_CHAT_RESPONSE = {
    "choices": [{"message": {"content": "ok"}, "finish_reason": "stop"}],
    "usage": {"prompt_tokens": 1, "completion_tokens": 1, "total_tokens": 2},
    "model": "m",
}

_KEY_VARS = (
    "GROQ_API_KEY",
    "CEREBRAS_API_KEY",
    "MISTRAL_API_KEY",
    "GITHUB_MODELS_API_KEY",
    "GITHUB_TOKEN",
    "GROQ_HOST",
    "CEREBRAS_HOST",
    "MISTRAL_HOST",
    "GITHUB_MODELS_HOST",
)


@pytest.fixture(autouse=True)
def _clean_env(monkeypatch: pytest.MonkeyPatch) -> None:
    for name in _KEY_VARS:
        monkeypatch.delenv(name, raising=False)


@pytest.mark.parametrize(
    ("cls", "url"),
    [
        (GroqEngine, "https://api.groq.com/openai/v1/chat/completions"),
        (CerebrasEngine, "https://api.cerebras.ai/v1/chat/completions"),
        (MistralEngine, "https://api.mistral.ai/v1/chat/completions"),
        (GitHubModelsEngine, "https://models.github.ai/inference/chat/completions"),
    ],
)
def test_generate_hits_provider_endpoint_with_key(cls, url) -> None:
    engine = cls(api_key="sk-free")
    with respx.mock:
        route = respx.post(url).mock(
            return_value=httpx.Response(200, json=_CHAT_RESPONSE)
        )
        result = engine.generate([Message(role=Role.USER, content="hi")], model="m")
    assert result["content"] == "ok"
    assert route.calls.last.request.headers["Authorization"] == "Bearer sk-free"


@pytest.mark.parametrize(
    "cls", [GroqEngine, CerebrasEngine, MistralEngine, GitHubModelsEngine]
)
def test_unhealthy_without_key_and_no_network(cls) -> None:
    engine = cls()
    # respx with no routes fails any request: health must not make one.
    with respx.mock(assert_all_called=False):
        assert engine.health() is False
        assert engine.list_models() == []


def test_key_read_from_env(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GROQ_API_KEY", "sk-env")
    engine = GroqEngine()
    with respx.mock:
        route = respx.get("https://api.groq.com/openai/v1/models").mock(
            return_value=httpx.Response(200, json={"data": [{"id": "llama"}]})
        )
        assert engine.health() is True
        assert engine.list_models() == ["llama"]
    assert route.calls.last.request.headers["Authorization"] == "Bearer sk-env"


def test_github_models_accepts_github_token(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("GITHUB_TOKEN", "ghp-test")
    engine = GitHubModelsEngine()
    with respx.mock(assert_all_called=False):
        # GitHub Models has no /models listing: healthy on key, suggested list.
        assert engine.health() is True
        assert "openai/gpt-4.1-mini" in engine.list_models()


def test_engines_are_cloud_and_registered() -> None:
    from openjarvis.core.registry import EngineRegistry

    for key in ("groq", "cerebras", "mistral", "github_models"):
        if not EngineRegistry.contains(key):
            import importlib

            import openjarvis.engine.free_cloud_engines as mod

            importlib.reload(mod)
        assert EngineRegistry.contains(key)
        assert EngineRegistry.get(key).is_cloud is True


def test_boundary_audit_classifies_engines_by_exact_id() -> None:
    from openjarvis.security.data_boundary_audit import (
        _is_cloud_value,
        _looks_like_cloud_model,
    )

    for key in ("groq", "cerebras", "mistral", "github_models", "github-models"):
        assert _is_cloud_value(key) is True
    # A local Ollama model named after Mistral is not a cloud signal.
    assert _looks_like_cloud_model("mistral:7b") is False
