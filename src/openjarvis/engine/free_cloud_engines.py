"""Hosted OpenAI-compatible providers that offer a free API tier.

These engines let OpenJarvis run without a GPU and without paying for a
model: Groq, Cerebras, Mistral (La Plateforme) and GitHub Models all serve
the OpenAI ``/chat/completions`` API and hand out rate-limited free keys.

Each engine reads its key from ``<ENGINE_ID>_API_KEY`` (for example
``GROQ_API_KEY``) and its endpoint from ``<ENGINE_ID>_HOST``. Without a key an
engine reports itself unhealthy *without any network request*, so engine
discovery never contacts a cloud provider the user has not opted into.

All of them are cloud engines: prompts leave the machine. ``is_cloud`` is set
so engine fallback and ``jarvis doctor`` keep local and cloud apart.
"""

from __future__ import annotations

import os
from typing import Dict, List, Tuple

from openjarvis.core.registry import EngineRegistry
from openjarvis.engine._openai_compat import _OpenAICompatibleEngine


class _FreeTierCloudEngine(_OpenAICompatibleEngine):
    """Base for hosted free-tier providers that need an API key."""

    is_cloud = True
    # Extra environment variables accepted as the key, after the standard
    # ``<ENGINE_ID>_API_KEY`` (e.g. ``GITHUB_TOKEN`` for GitHub Models).
    _key_env_aliases: Tuple[str, ...] = ()
    # Models suggested when the provider cannot list its own (or listing fails).
    _suggested_models: Tuple[str, ...] = ()
    # Whether ``GET {prefix}/models`` exists on the provider.
    _lists_models: bool = True

    def __init__(
        self,
        host: str | None = None,
        *,
        api_key: str | None = None,
        timeout: float = 600.0,
    ) -> None:
        if api_key is None:
            for name in self._key_env_aliases:
                value = os.environ.get(name)
                if value:
                    api_key = value
                    break
        super().__init__(host, api_key=api_key, timeout=timeout)

    def health(self) -> bool:
        # No key, no request: discovery must not reach a cloud provider the
        # user never configured.
        if not self._api_key:
            return False
        if not self._lists_models:
            return True
        return super().health()

    def list_models(self) -> List[str]:
        if not self._api_key:
            return []
        models = super().list_models() if self._lists_models else []
        return models or list(self._suggested_models)


# engine_id -> (class name, default host, API prefix, key aliases,
#               suggested models, lists models)
_FREE_ENGINES: Dict[str, tuple] = {
    "groq": (
        "GroqEngine",
        "https://api.groq.com",
        "/openai/v1",
        (),
        ("llama-3.3-70b-versatile", "llama-3.1-8b-instant"),
        True,
    ),
    "cerebras": (
        "CerebrasEngine",
        "https://api.cerebras.ai",
        "/v1",
        (),
        ("llama-3.3-70b", "llama3.1-8b"),
        True,
    ),
    "mistral": (
        "MistralEngine",
        "https://api.mistral.ai",
        "/v1",
        (),
        ("mistral-small-latest", "open-mistral-nemo"),
        True,
    ),
    "github_models": (
        "GitHubModelsEngine",
        "https://models.github.ai",
        "/inference",
        ("GITHUB_TOKEN",),
        ("openai/gpt-4.1-mini", "meta/Llama-3.3-70B-Instruct"),
        False,
    ),
}

FREE_CLOUD_ENGINE_IDS = tuple(_FREE_ENGINES)

for _key, (
    _cls_name,
    _default_host,
    _api_prefix,
    _aliases,
    _models,
    _lists,
) in _FREE_ENGINES.items():
    _cls = type(
        _cls_name,
        (_FreeTierCloudEngine,),
        {
            "engine_id": _key,
            "_default_host": _default_host,
            "_api_prefix": _api_prefix,
            "_key_env_aliases": _aliases,
            "_suggested_models": _models,
            "_lists_models": _lists,
        },
    )
    EngineRegistry.register(_key)(_cls)
    globals()[_cls_name] = _cls


__all__ = [spec[0] for spec in _FREE_ENGINES.values()] + ["FREE_CLOUD_ENGINE_IDS"]
