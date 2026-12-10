---
name: roblox-studio-workflow
description: "Organize, test, debug and ship Roblox projects. Covers Explorer structure and where each kind of script and asset belongs, playtest modes (Play, Run, multi-client Local Server, Device Emulator), the Output, Script Analysis, debugger, Developer Console, MicroProfiler and Script Profiler, Game Settings for API services and HTTP, publishing, version history, Team Create and drafts, packages, and pro tooling (Rojo, Rokit, Wally, StyLua, Selene, luau-lsp, Git, CI, unit tests) plus AI-assisted workflows such as Roblox's Studio MCP server. Use this skill whenever the user asks how to set up or structure a Roblox project, test multiplayer, find the cause of lag or an error in Studio, publish or update a game, collaborate with others, use VS Code or GitHub with Roblox, or connect an AI agent to Studio."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.1.0"
    tags: [roblox, studio, rojo, tooling, debugging, gamedev]
---

# Roblox Studio Workflow

Goal: a project that's easy to navigate, tested the way real players will hit it, and shipped without breaking live data.

Studio's interface is redesigned from time to time, so menu and tab names below can differ in the user's version. Describe what to look for, and say so if a path might have moved.

## 1. Explorer layout

| Service | Put here |
|---|---|
| `Workspace` | The 3D world: maps, spawn locations, tagged interactables. Keep scripts out of it where possible |
| `ServerScriptService` | Server `Script`s and server-only ModuleScripts |
| `ServerStorage` | Server-only assets: maps to load, NPC templates, tools to hand out. Never replicated |
| `ReplicatedStorage` | `Remotes` folder, shared ModuleScripts (config, types, utilities), assets clients clone |
| `ReplicatedFirst` | Loading-screen LocalScript and its UI |
| `StarterPlayer > StarterPlayerScripts` | Client LocalScripts that run once per session (input, camera, UI controllers) |
| `StarterPlayer > StarterCharacterScripts` | Client scripts re-created on every spawn |
| `StarterGui` | ScreenGuis (copied to PlayerGui) |
| `StarterPack` | Tools every player gets |
| `Lighting`, `SoundService`, `Teams`, `TextChatService` | Their respective settings |

Suggested code layout once a game grows past a handful of scripts:

```
ReplicatedStorage/
  Remotes/            RemoteEvents and RemoteFunctions
  Shared/             Config, Types, Util modules used by both sides
ServerScriptService/
  Main (Script)       requires and starts every service
  Services/           PlayerData, Economy, Combat... (ModuleScripts)
StarterPlayer/StarterPlayerScripts/
  Main (LocalScript)  requires and starts every controller
  Controllers/        Hud, Shop, Input... (ModuleScripts)
```

Use CollectionService **tags** (Studio's Tag Editor, in the Properties panel) for repeated world objects (coins, doors, kill bricks), with one script handling all tagged instances, instead of copying a script into each object.

## 2. Testing

- **Play (F5)**: server and one client in one session. Use the Client/Server toggle to inspect each side's view of the game.
- **Play Here**: spawns at the camera position.
- **Run (F8)**: server only, with no player. Good for physics and NPC tests.
- **Local Server with N players** (in the Test tab's Clients and Servers area): separate windows for the server and each client. Required for testing remotes, trading, leaderboards and anything multiplayer. Play Solo hides many replication bugs.
- **Device Emulator**: phone, tablet and console screen sizes and touch input. Check every UI here.
- **Team Test**: multiplayer testing with collaborators in Team Create.
- DataStores in Studio hit the live store unless you separate them (see `roblox-datastores`).

## 3. Debugging tools

| Tool | Use it for |
|---|---|
| **Output** | Errors with clickable stack traces. Errors show whether they came from the server or the client; read the first error, not the last |
| **Script Analysis** | Type errors, unknown globals and deprecated APIs before running. Add `--!strict` to get more out of it |
| **Breakpoints, Watch, Call Stack** | Click in the gutter of the Script Editor, then step through code while playtesting |
| **Command Bar** | Run one-off Luau in edit mode or during play. Changes it makes may not be undoable, so save first |
| **Developer Console (F9)** | In live servers too: server and client logs, memory, network and script stats. Use it to debug the published game |
| **MicroProfiler** (Ctrl+F6, or Ctrl+Alt+F6 on some setups) | Frame-time spikes, labelled by engine task; your code appears under script labels. Pause it to inspect a bad frame |
| **Script Profiler** | Which functions use the most CPU over time |
| **Luau Heap / Memory** (Developer Console) | Memory leaks: take snapshots before and after, then compare |
| **Physics settings** (Are Owners Shown, Show Decomposition Geometry, contact points) | Physics ownership and collision problems (see `roblox-physics`) |

Debugging routine: reproduce in Studio, find out which side failed (server or client), read the first error and its stack, add `print` or `warn` calls with context (values and types), and use a breakpoint if it's still unclear. For "works in Studio, not live": check the Developer Console on the live server, Game Settings (API access, HTTP), and asset ownership (animations, sounds, meshes owned by another account).

## 4. Settings that block features

In Game Settings, usually under Security (publish the place first):

- **Enable Studio Access to API Services**: DataStores, MemoryStores and MessagingService in Studio.
- **Allow HTTP Requests**: `HttpService` calls to external URLs.
- **Allow Third Party Sales and Teleports**: selling or teleporting to assets and places you don't own.

In Creator Hub, per experience: the maturity and compliance questionnaire (needed before the game can be public), monetization products (passes and developer products), Secrets, Analytics, and the Data Stores Manager.

## 5. Saving, publishing and collaboration

- **Publish to Roblox** updates the live place. Running servers keep the old version until they restart. Use Creator Hub's "Restart servers for updates" after important releases (it triggers `BindToClose`, so saves must be reliable).
- **Save to File** (`.rbxl` binary or `.rbxlx` XML) gives local backups. Version history for published places is in Creator Hub and Studio.
- **Team Create**: real-time collaborative editing. Scripts may use **Drafts** (local edits committed separately) or collaborative script editing, depending on settings. Commit drafts or your changes won't be published.
- **Packages**: reusable models or scripts shared across places, with auto-update. Good for shared UI kits, NPC rigs and libraries across a multi-place experience.
- **Multiple places in one experience** (lobby plus game places) share DataStores. Players move between them with `TeleportService`.

## 6. Professional tooling (code in files, Git, CI)

For larger projects or teams, keep code on disk and sync it into Studio:

- **Rojo**: syncs a folder tree into Studio through its plugin (`rojo serve`), or builds place files (`rojo build -o game.rbxl`). File naming: `*.server.luau` becomes a Script, `*.client.luau` a LocalScript, `*.luau` a ModuleScript, and a folder with `init.luau` a ModuleScript with children.
- **Rokit** (the successor to Aftman and Foreman): pins tool versions per project (`rokit add rojo-rbx/rojo`).
- **Wally**: package manager (`wally.toml`, `wally install` into `Packages/`).
- **StyLua** (formatting), **Selene** (linting, with `std = "roblox"`), and **luau-lsp** (VS Code type checking with Roblox definitions; generate `sourcemap.json` with `rojo sourcemap`).
- **Tests**: Jest-Lua or TestEZ, run in Studio or headless through community runners and Open Cloud.

Minimal `default.project.json`:

```json
{
  "name": "my-game",
  "tree": {
    "$className": "DataModel",
    "ReplicatedStorage": {
      "Shared": { "$path": "src/shared" },
      "Packages": { "$path": "Packages" }
    },
    "ServerScriptService": {
      "Server": { "$path": "src/server" }
    },
    "StarterPlayer": {
      "StarterPlayerScripts": {
        "Client": { "$path": "src/client" }
      }
    }
  }
}
```

- `.gitignore`: `*.rbxl`, `*.rbxlx`, `*.rbxl.lock`, `*.rbxlx.lock`, `Packages/`, `sourcemap.json`. Commit `wally.lock` and `rokit.toml`. Keep maps and models in the place file (Studio) and code in Git. Rojo can also own models as `.rbxm` files if the team wants everything in Git.
- CI (for example GitHub Actions): `stylua --check src`, `selene src`, and luau-lsp analysis on pull requests.
- Tool versions and commands change, so point users to each tool's README for install steps rather than pinning versions from memory.

## 7. AI-assisted workflows

- Roblox Studio has a built-in AI Assistant for scripting and building help.
- Roblox has published an open-source **Studio MCP server** (on GitHub under the Roblox organization) that lets external MCP-capable agents (Claude, Cursor, and others) inspect and edit an open Studio place through a companion plugin. Check its README for current setup and capabilities before giving steps.
- With Rojo, any coding agent can work on the `src/` files directly while Studio live-syncs the changes. This is often the simplest route for code-heavy work.
- Whatever route the user takes, have them playtest in a Local Server after AI-made changes. Generated code that compiles can still break replication or saving.

## 8. Release checklist

1. No errors or warnings in Output during a multi-client Local Server playtest.
2. Data saves and loads across rejoin, and survives "Restart servers" (`BindToClose`).
3. UI checked in the Device Emulator for phone and console.
4. Remotes validated on the server (`roblox-networking`). Nothing secret in ReplicatedStorage.
5. Products and passes created in Creator Hub, with the IDs in config, and `ProcessReceipt` tested with a test purchase (`roblox-simulator-economy`).
6. Questionnaire done, thumbnails and icon uploaded, and the place published. Watch the Developer Console and Analytics after launch.

## 9. How to answer

- Give exact Explorer locations and, where useful, a tree diagram like the one in section 1.
- For "how do I find this bug or lag spike", name the specific tool from section 3 and what to look for in it.
- Recommend Rojo and Git when the user mentions VS Code, GitHub, teams or AI coding agents. Otherwise, plain Studio is fine.
