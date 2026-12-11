# Free LLM APIs and Agent Tools

*[Version française](free-llm-and-agent-tools.fr.md)*

This page covers two things:

1. Running OpenJarvis on **free hosted LLM APIs** when you have no GPU (or are deploying to a free host such as [Render](../deployment/render.md)).
2. Using OpenJarvis with three external agent tools and Claude Code: **Strix**, **Claude-Mem** and **Agent Reach**.

!!! warning "Cloud means your prompts leave the machine"
    Every engine on this page is a cloud engine. OpenJarvis is local-first: use these when you accept that trade-off, and run `jarvis scan --data-boundaries` ([data boundary scan](data-boundary-scan.md)) to see which cloud paths are active.

## Free hosted LLM engines

OpenJarvis ships four engines for providers that hand out free, rate-limited API keys. They all speak the OpenAI `/chat/completions` API.

| Engine key | Provider | Key variable | Default endpoint | Example models |
|---|---|---|---|---|
| `groq` | Groq | `GROQ_API_KEY` | `https://api.groq.com/openai/v1` | `llama-3.3-70b-versatile`, `llama-3.1-8b-instant` |
| `cerebras` | Cerebras | `CEREBRAS_API_KEY` | `https://api.cerebras.ai/v1` | `llama-3.3-70b`, `llama3.1-8b` |
| `mistral` | Mistral (La Plateforme, free "Experiment" plan) | `MISTRAL_API_KEY` | `https://api.mistral.ai/v1` | `mistral-small-latest`, `open-mistral-nemo` |
| `github_models` | GitHub Models | `GITHUB_MODELS_API_KEY` or `GITHUB_TOKEN` | `https://models.github.ai/inference` | `openai/gpt-4.1-mini`, `meta/Llama-3.3-70B-Instruct` |

Free tiers, model lists and rate limits change often: check each provider's console before relying on one.

Gemini's free tier and OpenRouter's `:free` models are already reachable through the existing `cloud` engine (`GEMINI_API_KEY`, `OPENROUTER_API_KEY`). NVIDIA's hosted catalogue is reachable through the `nim` engine (`NIM_API_KEY`).

### Usage

```bash
export GROQ_API_KEY=...            # from the Groq console
jarvis ask --engine groq --model llama-3.3-70b-versatile "Hello"
jarvis serve --engine groq --model llama-3.3-70b-versatile
```

Or in `~/.openjarvis/config.toml`:

```toml
[engine]
default = "groq"

[intelligence]
default_model = "llama-3.3-70b-versatile"
```

Each engine also reads `<ENGINE>_HOST` (for example `GROQ_HOST`) if you need to point it at a proxy or another region.

### How they behave

- **No key, no traffic.** Without its key an engine reports itself unavailable and makes no network request, so engine discovery never contacts a provider you have not configured.
- **Cloud classification.** The engines set `is_cloud`, so engine fallback keeps local and cloud apart, and the data boundary scan reports them as cloud targets. The match is on the exact engine key, so a local Ollama model called `mistral:7b` is still treated as local.
- **Model listing.** Groq, Cerebras and Mistral list their models live. GitHub Models has no listing endpoint at the inference URL, so OpenJarvis suggests a short built-in list; any model ID from the GitHub Models catalogue works.

## Claude Code setup

The repository has a `CLAUDE.md` at its root that tells Claude Code how to install, test and lint the project, and where the main parts live. Start Claude Code at the repository root:

```bash
uv sync --extra dev
claude
```

## Claude-Mem: memory across Claude Code sessions

[Claude-Mem](https://github.com/thedotmack/claude-mem) (Apache-2.0) is a Claude Code plugin. It records what happens in a session, summarizes it locally, and loads a compact index into the next session. Data is stored in `~/.claude-mem/` (SQLite plus a vector index). It is separate from OpenJarvis's own [memory](memory.md), which serves OpenJarvis agents rather than Claude Code.

Install it inside Claude Code, then restart Claude Code:

```text
/plugin marketplace add thedotmack/claude-mem
/plugin install claude-mem
```

Notes:

- It needs Node 20.19+ or 22.12+; its installer adds Bun and uv if missing.
- It runs a local worker service: `npx claude-mem status` shows its port, `npx claude-mem doctor` checks the install.
- Anonymous analytics are on by default: `npx claude-mem telemetry disable` turns them off. Set `CLAUDE_MEM_ONLINE_OPTIN=false` to skip the optional online sign-in.

## Agent Reach: web and social platforms for agents

[Agent Reach](https://github.com/Panniantong/Agent-Reach) (MIT) is a CLI that lets an agent read and search YouTube, GitHub, Reddit, Bilibili, V2EX, X/Twitter and other sites. It installs as a command plus an agent skill.

```bash
uv tool install https://github.com/Panniantong/Agent-Reach/releases/latest/download/agent-reach.zip
agent-reach setup
agent-reach channels                 # list what is enabled
agent-reach read <url>
```

Do not `pip install agent-reach`: the PyPI package of that name is a different project.

Sites that need a login reuse your Chrome login for that site through a dedicated browser profile. Video transcription needs a Groq or OpenAI key, set with `agent-reach configure groq-key` (the same free Groq key as above works). Config lives in `~/.agent-reach/config.yaml`.

Claude Code can call `agent-reach` through its shell tool directly. For OpenJarvis agents, expose it as a [skill](skills.md) or a shell [tool](tools.md).

## Strix: AI security testing of your own deployment

[Strix](https://github.com/usestrix/strix) (Apache-2.0) runs AI agents that look for and try to prove vulnerabilities in an app. Use it to test **your own** OpenJarvis code or deployment, never a system you do not have written permission to test.

Strix needs Docker running (the first run pulls its sandbox image).

```bash
curl -sSL https://strix.ai/install | bash     # or: uv tool install strix-agent
```

Strix picks its model through LiteLLM, so it can use the same free Groq key:

```bash
export STRIX_LLM="groq/llama-3.3-70b-versatile"
export LLM_API_KEY="$GROQ_API_KEY"

strix --target ./                              # review this repository
strix -n --target https://<your-app>.onrender.com   # headless, against your own deployment
```

For a local model, set `LLM_API_BASE` to your Ollama or LM Studio endpoint instead. Results are written to `strix_runs/<run-name>` (ignored by git); `strix view` opens them in a local viewer.

Small free-tier models find fewer issues than large ones, and free rate limits can stop a long scan early.
