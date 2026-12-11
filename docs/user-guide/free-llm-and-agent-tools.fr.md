# API LLM gratuites et outils pour agents

*[English version](free-llm-and-agent-tools.md)*

Cette page couvre deux sujets :

1. Faire tourner OpenJarvis sur des **API LLM hébergées gratuites** quand on n'a pas de GPU (ou qu'on déploie sur un hébergeur gratuit comme [Render](../deployment/render.md)).
2. Utiliser OpenJarvis avec trois outils externes et Claude Code : **Strix**, **Claude-Mem** et **Agent Reach**.

!!! warning "Cloud veut dire que vos prompts quittent la machine"
    Tous les moteurs de cette page sont des moteurs cloud. OpenJarvis privilégie le local : utilisez-les en connaissance de cause, et lancez `jarvis scan --data-boundaries` ([analyse des frontières de données](data-boundary-scan.md)) pour voir quels chemins vers le cloud sont actifs.

## Moteurs LLM hébergés gratuits

OpenJarvis fournit quatre moteurs pour des fournisseurs qui donnent des clés d'API gratuites, avec limites de débit. Tous parlent l'API OpenAI `/chat/completions`.

| Clé du moteur | Fournisseur | Variable de la clé | Adresse par défaut | Exemples de modèles |
|---|---|---|---|---|
| `groq` | Groq | `GROQ_API_KEY` | `https://api.groq.com/openai/v1` | `llama-3.3-70b-versatile`, `llama-3.1-8b-instant` |
| `cerebras` | Cerebras | `CEREBRAS_API_KEY` | `https://api.cerebras.ai/v1` | `llama-3.3-70b`, `llama3.1-8b` |
| `mistral` | Mistral (La Plateforme, offre gratuite « Experiment ») | `MISTRAL_API_KEY` | `https://api.mistral.ai/v1` | `mistral-small-latest`, `open-mistral-nemo` |
| `github_models` | GitHub Models | `GITHUB_MODELS_API_KEY` ou `GITHUB_TOKEN` | `https://models.github.ai/inference` | `openai/gpt-4.1-mini`, `meta/Llama-3.3-70B-Instruct` |

Les offres gratuites, les modèles et les limites changent souvent : vérifiez la console de chaque fournisseur avant de compter dessus.

L'offre gratuite de Gemini et les modèles `:free` d'OpenRouter passent déjà par le moteur `cloud` existant (`GEMINI_API_KEY`, `OPENROUTER_API_KEY`). Le catalogue hébergé de NVIDIA passe par le moteur `nim` (`NIM_API_KEY`).

### Utilisation

```bash
export GROQ_API_KEY=...            # depuis la console Groq
jarvis ask --engine groq --model llama-3.3-70b-versatile "Bonjour"
jarvis serve --engine groq --model llama-3.3-70b-versatile
```

Ou dans `~/.openjarvis/config.toml` :

```toml
[engine]
default = "groq"

[intelligence]
default_model = "llama-3.3-70b-versatile"
```

Chaque moteur lit aussi `<MOTEUR>_HOST` (par exemple `GROQ_HOST`) pour passer par un proxy ou une autre région.

### Comportement

- **Pas de clé, pas de trafic.** Sans sa clé, un moteur se déclare indisponible sans faire aucune requête réseau : la découverte des moteurs ne contacte jamais un fournisseur que vous n'avez pas configuré.
- **Classés cloud.** Les moteurs déclarent `is_cloud` : le repli automatique garde le local et le cloud séparés, et l'analyse des frontières de données les signale comme cibles cloud. La correspondance se fait sur la clé exacte du moteur : un modèle Ollama local nommé `mistral:7b` reste considéré comme local.
- **Liste des modèles.** Groq, Cerebras et Mistral listent leurs modèles en direct. GitHub Models n'a pas de liste à l'adresse d'inférence : OpenJarvis propose une courte liste intégrée, et n'importe quel identifiant du catalogue GitHub Models fonctionne.

## Configuration de Claude Code

Le dépôt contient un `CLAUDE.md` à la racine. Il explique à Claude Code comment installer, tester et vérifier le projet, et où se trouvent ses parties principales. Lancez Claude Code à la racine du dépôt :

```bash
uv sync --extra dev
claude
```

## Claude-Mem : une mémoire entre les sessions Claude Code

[Claude-Mem](https://github.com/thedotmack/claude-mem) (Apache-2.0) est un plugin Claude Code. Il enregistre ce qui se passe dans une session, le résume en local, et charge un index compact dans la session suivante. Les données sont dans `~/.claude-mem/` (SQLite et un index vectoriel). C'est distinct de la [mémoire](memory.md) d'OpenJarvis, qui sert aux agents OpenJarvis et pas à Claude Code.

Installez-le dans Claude Code, puis redémarrez Claude Code :

```text
/plugin marketplace add thedotmack/claude-mem
/plugin install claude-mem
```

À savoir :

- Il faut Node 20.19+ ou 22.12+ ; l'installateur ajoute Bun et uv s'ils manquent.
- Il fait tourner un service local : `npx claude-mem status` affiche son port, `npx claude-mem doctor` vérifie l'installation.
- Des statistiques anonymes sont envoyées par défaut : `npx claude-mem telemetry disable` les coupe. `CLAUDE_MEM_ONLINE_OPTIN=false` évite la connexion en ligne facultative.

## Agent Reach : le web et les réseaux sociaux pour les agents

[Agent Reach](https://github.com/Panniantong/Agent-Reach) (MIT) est un outil en ligne de commande qui permet à un agent de lire et chercher sur YouTube, GitHub, Reddit, Bilibili, V2EX, X/Twitter et d'autres sites. Il s'installe comme une commande et une compétence (skill) d'agent.

```bash
uv tool install https://github.com/Panniantong/Agent-Reach/releases/latest/download/agent-reach.zip
agent-reach setup
agent-reach channels                 # ce qui est activé
agent-reach read <url>
```

N'utilisez pas `pip install agent-reach` : le paquet PyPI de ce nom est un autre projet.

Les sites qui demandent une connexion réutilisent votre session Chrome pour ce site, via un profil de navigateur dédié. La transcription de vidéos demande une clé Groq ou OpenAI, réglée avec `agent-reach configure groq-key` (la même clé Groq gratuite que plus haut convient). La configuration est dans `~/.agent-reach/config.yaml`.

Claude Code peut appeler `agent-reach` directement par son outil shell. Pour les agents OpenJarvis, exposez-le comme [skill](skills.md) ou comme [outil](tools.md) shell.

## Strix : tests de sécurité par IA de votre propre déploiement

[Strix](https://github.com/usestrix/strix) (Apache-2.0) lance des agents IA qui cherchent des failles dans une application et tentent de les prouver. Utilisez-le pour tester **votre propre** code ou déploiement OpenJarvis, jamais un système que vous n'avez pas l'autorisation écrite de tester.

Strix a besoin de Docker en marche (le premier lancement télécharge son image de bac à sable).

```bash
curl -sSL https://strix.ai/install | bash     # ou : uv tool install strix-agent
```

Strix choisit son modèle via LiteLLM : il peut donc utiliser la même clé Groq gratuite :

```bash
export STRIX_LLM="groq/llama-3.3-70b-versatile"
export LLM_API_KEY="$GROQ_API_KEY"

strix --target ./                              # analyser ce dépôt
strix -n --target https://<votre-app>.onrender.com   # sans interface, sur votre propre déploiement
```

Pour un modèle local, réglez plutôt `LLM_API_BASE` sur votre adresse Ollama ou LM Studio. Les résultats vont dans `strix_runs/<nom-du-run>` (ignoré par git) ; `strix view` les ouvre dans une visionneuse locale.

Les petits modèles gratuits trouvent moins de failles que les grands, et les limites de débit gratuites peuvent arrêter une longue analyse avant la fin.
