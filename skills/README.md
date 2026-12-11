# Skills de l'espace de travail

Les commandes `jarvis skill ...` lancées depuis la racine du dépôt découvrent les skills de ce dossier (`./skills`). Chacune est un dossier contenant un `SKILL.md` au format [agentskills.io](https://agentskills.io/specification) : les mêmes dossiers fonctionnent donc aussi comme skills Claude Code.

## Pack développement de jeux Roblox

Les skills sont rédigées en français. Les noms des skills, les API Roblox, les identifiants dans le code et les noms de menus de Studio restent en anglais.

| Skill | Contenu |
|---|---|
| `roblox-luau` | Luau moderne, types de scripts et leur emplacement, modules, nettoyage, erreurs, performances |
| `roblox-datastores` | Module de sauvegarde sûr avec verrou de session et reprise forcée, ProfileStore, UpdateAsync, limites, classements, MemoryStores |
| `roblox-ui` | ScreenGuis adaptatifs, layouts, saisie multiplateforme, tweens, interface dans le monde, filtrage du texte |
| `roblox-networking` | Réplication, remotes, validation côté serveur, limite de fréquence pour chaque remote, coups au corps à corps validés, StreamingEnabled, messages entre serveurs |
| `roblox-physics` | Contraintes, assemblages, propriété réseau, raycasts et requêtes spatiales, groupes de collision |
| `roblox-characters` | Cycle de vie du personnage, Humanoid, animations, apparence, garde PNJ complet (patrouille, poursuite, réapparition), contrôles de déplacement |
| `roblox-studio-workflow` | Organisation du projet, tests et profilage, publication, Rojo, Git, CI, workflows assistés par IA |
| `roblox-simulator-economy` | Boucles et formules de simulateur, rebirths durables, « Acheter max », module de gain et de dépense, œufs, ProcessReceipt, échanges, simulateur de rythme |

Les skills se citent entre elles par leur nom : elles fonctionnent mieux installées ensemble.

## Utilisation

```bash
# OpenJarvis, depuis la racine du dépôt
jarvis skill list
jarvis skill info roblox-datastores

# OpenJarvis, depuis n'importe où : copie dans le dossier de skills de l'utilisateur
cp -r skills/roblox-* ~/.openjarvis/skills/

# Claude Code : skills du projet ou personnelles
cp -r skills/roblox-* .claude/skills/      # ce projet uniquement
cp -r skills/roblox-* ~/.claude/skills/    # tous les projets
```

`roblox-simulator-economy/scripts/simulate_pacing.py` est un script Python (bibliothèque standard uniquement) qui aide à équilibrer une économie. Il fait jouer un joueur glouton seconde par seconde, puis affiche les jalons, le rythme des achats par période et, pour chaque rebirth, la durée du run et le temps pour retrouver le revenu d'avant :

```bash
python skills/roblox-simulator-economy/scripts/simulate_pacing.py --example > economy.json
python skills/roblox-simulator-economy/scripts/simulate_pacing.py economy.json
```

## Cas de test

Certaines skills ont un dossier `evals/` : chaque cas contient une demande réaliste (`prompt.md`), le résultat attendu (`case.yaml`) et des critères de notation (`graders/*.md`). Ils servent à comparer les réponses avec et sans la skill.

| Cas | Skill |
|---|---|
| `minage-sauvegarde-achat-robux` | `roblox-simulator-economy` (avec `roblox-datastores`) |
| `equilibrage-trop-lent` | `roblox-simulator-economy` |
| `exploit-degats-fireserver` | `roblox-networking` |
| `pnj-garde-patrouille-saccade` | `roblox-characters` |

## Jeu d'exemple

`games/simulateur-minage/` est un simulateur de minage complet, construit avec ces skills à partir du cas `minage-sauvegarde-achat-robux`. Il contient un projet Rojo et un fichier `SimulateurMinage.rbxlx` à ouvrir directement dans Studio. Son README explique comment le publier, le régler et le tester.
