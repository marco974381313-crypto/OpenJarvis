# Workspace skills

Skills in this folder are discovered by `jarvis skill ...` commands run from the repository root (`./skills`). Each one is a directory with a `SKILL.md` that follows the [agentskills.io](https://agentskills.io/specification) format, so the same folders also work as Claude Code skills.

## Roblox game development pack

| Skill | Covers |
|---|---|
| `roblox-luau` | Modern Luau, script types and where they live, modules, cleanup, errors, performance |
| `roblox-datastores` | Safe save/load template, UpdateAsync, session locking, limits, leaderboards, MemoryStores |
| `roblox-ui` | Responsive ScreenGuis, layouts, cross-platform input, tweens, world UI, text filtering |
| `roblox-networking` | Replication, remotes, server-side validation, StreamingEnabled, cross-server messaging |
| `roblox-physics` | Constraints, assemblies, network ownership, raycasts and spatial queries, collision groups |
| `roblox-characters` | Character lifecycle, Humanoid, animations, appearance, NPC pathfinding, movement checks |
| `roblox-studio-workflow` | Project layout, testing and profiling, publishing, Rojo, Git, CI, AI-assisted workflows |
| `roblox-simulator-economy` | Simulator loops and formulas, grant/spend module, eggs, ProcessReceipt, trading, pacing simulator |

The skills reference each other by name. Installing all of them together works best.

## Using them

```bash
# OpenJarvis, from the repository root
jarvis skill list
jarvis skill info roblox-datastores

# OpenJarvis, from anywhere: copy into the user skills folder
cp -r skills/roblox-* ~/.openjarvis/skills/

# Claude Code: project-level or personal skills
cp -r skills/roblox-* .claude/skills/      # this project only
cp -r skills/roblox-* ~/.claude/skills/    # all projects
```

`roblox-simulator-economy/scripts/simulate_pacing.py` is a standard-library Python script for balancing an economy:

```bash
python skills/roblox-simulator-economy/scripts/simulate_pacing.py --example > economy.json
python skills/roblox-simulator-economy/scripts/simulate_pacing.py economy.json
```
