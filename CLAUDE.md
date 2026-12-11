# CLAUDE.md

Guidance for Claude Code in this repository.

## What this is

OpenJarvis: a local-first personal AI framework (Python package `openjarvis`, CLI `jarvis`), with an optional Rust extension (`rust/`), a web frontend (`frontend/`) and a desktop app (`desktop/`). Docs are MkDocs (`docs/`, `mkdocs.yml`).

## Commands

```bash
uv sync --extra dev                      # minimum dev install
make setup                               # what CI installs (dev + server + framework-comparison)
uv run pytest tests/engine -q            # one area; full suite: make test (builds the Rust extension first)
uv run pytest tests/ -q -m "not live and not cloud and not hub"   # CI's marker filter
make lint                                # ruff check + ruff format --check on src/ and tests/
make format
```

Tests that need optional extras (gemma, starlette/server, Rust) fail on a bare `--extra dev` install; that is expected, not a regression.

## Layout

- `src/openjarvis/engine/` — inference engines, registered via `EngineRegistry`. OpenAI-compatible engines subclass `_openai_compat._OpenAICompatibleEngine` (`openai_compat_engines.py` for local servers, `free_cloud_engines.py` for hosted free tiers). `cloud.py` holds the SDK-based cloud providers. `_discovery.py` probes and selects engines.
- `src/openjarvis/cli/` — `jarvis` subcommands (click).
- `src/openjarvis/server/` — FastAPI server (`jarvis serve`), OpenAI-compatible routes.
- `src/openjarvis/security/` — includes the data boundary audit (`jarvis scan --data-boundaries`); new cloud engines must be classified there.
- `src/openjarvis/{agents,tools,skills,memory,channels,connectors,mcp}/` — agent primitives.
- `tests/` mirrors `src/openjarvis/`. HTTP is mocked with `respx`.
- `render.yaml`, `deploy/` — deployment (Render free tier on Gemini).

## Conventions

- Local-first: an engine that talks to a cloud API sets `is_cloud = True` and must make no network request when it is not configured (no key).
- Keys come from environment variables (`<ENGINE>_API_KEY`), never from committed files.
- Add or update tests with every behaviour change; keep `make lint` clean.
- Docs for user-facing features go in `docs/user-guide/` and the `nav` of `mkdocs.yml`.

## External tools used with this repo

See `docs/user-guide/free-llm-and-agent-tools.md` (French: `.fr.md`): free LLM API engines, Claude-Mem (memory across Claude Code sessions), Agent Reach (web and social access for agents) and Strix (AI security testing; only against your own code and deployments).
