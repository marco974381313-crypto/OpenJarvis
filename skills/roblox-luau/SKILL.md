---
name: roblox-luau
description: "Write, review and debug Luau code for Roblox experiences. Covers modern idiomatic Luau (type annotations, --!strict, the task library, string interpolation, generalized iteration), where each script type must live, ModuleScript and OOP patterns, connection cleanup, yielding and error handling, performance, and the meaning of common runtime errors. Use this skill whenever the user writes, pastes or asks about any Roblox Script, LocalScript or ModuleScript, mentions game:GetService, Instance.new, task.wait, WaitForChild or \"Luau\", or is fixing a Roblox script error, even if they just say \"Lua\" or \"my Roblox script\"."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.1.0"
    tags: [roblox, luau, gamedev, scripting]
---

# Roblox Luau

Goal: produce code a Roblox developer can paste into Studio and have it work the first time, in the right place, without deprecated APIs or hidden leaks.

Related skills: `roblox-networking` (remotes, client/server trust), `roblox-datastores` (saving), `roblox-ui`, `roblox-physics`, `roblox-characters`, `roblox-studio-workflow`, `roblox-simulator-economy`.

## 1. Decide where the code runs before writing it

Most "my script does nothing" bugs are correct code in the wrong container. Always tell the user the script type and its exact Explorer location.

| Script type | Runs on | Put it in |
|---|---|---|
| `Script` | Server | `ServerScriptService` (preferred), or inside a Workspace model |
| `LocalScript` | That player's client | `StarterPlayer.StarterPlayerScripts` (once per session), `StarterPlayer.StarterCharacterScripts` (re-runs each spawn), `StarterGui` (inside a ScreenGui), `ReplicatedFirst` (loading screens), or a Tool |
| `ModuleScript` | Whoever `require`s it | `ReplicatedStorage` (shared), `ServerScriptService` / `ServerStorage` (server-only) |

- A `LocalScript` in `Workspace` or `ServerScriptService` never runs. A `Script` reading `Players.LocalPlayer` gets `nil`.
- `Script.RunContext` (`Server` / `Client`) lets a `Script` run from any container, such as `ReplicatedStorage`. `Legacy` (the default) keeps the classic rules above.
- A ModuleScript runs once per Luau VM and caches its return value. The server and each client get their own copy, so module state is never shared between them. Each Actor also gets its own copy.

## 2. Modern Luau defaults

| Prefer | Instead of | Why |
|---|---|---|
| `task.wait(s)`, `task.spawn(f, ...)`, `task.defer(f)`, `task.delay(s, f)`, `task.cancel(thread)` | `wait`, `spawn`, `delay` | The old globals are deprecated, throttled and imprecise |
| `` `Coins: {coins}` `` | `"Coins: " .. coins` | String interpolation is clearer and calls `tostring` for you |
| `x += 1`, `s ..= "!"` | `x = x + 1` | Compound assignment |
| `if cond then a else b` (expression) | `cond and a or b` | The `and/or` idiom silently breaks when `a` is `false` or `nil` |
| `for k, v in tbl do` | `pairs(tbl)` / `ipairs(tbl)` | Generalized iteration; arrays still iterate in order |
| `continue` | nested `if` blocks | Supported in Luau loops |
| `a // b` | `math.floor(a / b)` | Floor division operator |
| `game:GetService("Players")` | `game.Players` | Works even if the service is renamed or not created yet |
| `local p = Instance.new("Part")` ... set properties ... `p.Parent = workspace` last | `Instance.new("Part", workspace)` | Parenting first replicates and fires change events for every later property write |
| `Animator:LoadAnimation(anim)` | `Humanoid:LoadAnimation` | Deprecated |
| `model:PivotTo(cf)` / `model:GetPivot()` | `SetPrimaryPartCFrame` | Deprecated |
| `workspace:Raycast(origin, dir, params)` | `workspace:FindPartOnRay` | Deprecated |
| `RaycastFilterType.Exclude` / `Include` | `Blacklist` / `Whitelist` | Renamed |
| `signal:Once(fn)` | connect then disconnect inside the handler | Built in |

## 3. Types

Put `--!strict` at the top of new ModuleScripts. Annotate public function signatures and exported data shapes, so Studio's Script Analysis catches mistakes before playtest.

```lua
--!strict
export type Inventory = {
	coins: number,
	items: { [string]: number },
}

local function addItem(inv: Inventory, id: string, amount: number?)
	inv.items[id] = (inv.items[id] or 0) + (amount or 1)
end
```

- `T?` means `T | nil`. `::` casts: `gui:WaitForChild("Coins") :: TextLabel`.
- `typeof(v)` knows Roblox types (`"Vector3"`, `"Instance"`, `"CFrame"`). `type(v)` says `"userdata"` for all of them.
- Use `inst:IsA("BasePart")` for class checks: it respects inheritance. Comparing `ClassName` does not.

## 4. Module and class pattern

```lua
--!strict
-- ReplicatedStorage/Shared/Cooldown (ModuleScript)
local Cooldown = {}
Cooldown.__index = Cooldown

type CooldownData = { duration: number, readyAt: number }
export type Cooldown = typeof(setmetatable({} :: CooldownData, Cooldown))

function Cooldown.new(duration: number): Cooldown
	local self: CooldownData = { duration = duration, readyAt = 0 }
	return setmetatable(self, Cooldown)
end

function Cooldown.tryUse(self: Cooldown): boolean
	local now = os.clock()
	if now < self.readyAt then
		return false
	end
	self.readyAt = now + self.duration
	return true
end

return Cooldown
```

Use `.` to define with an explicit `self` and `:` to call (`cd:tryUse()`). Calling a method with `.` instead of `:` is a frequent cause of "attempt to index nil".

For larger games, a common layout is one server bootstrap `Script` and one client bootstrap `LocalScript`, each requiring a folder of modules ("services" on the server, "controllers" on the client). Suggest it for anything beyond a few scripts, but don't force it on small projects.

## 5. Connections, cleanup and leaks

- Every `:Connect` returns an `RBXScriptConnection`. Destroying an Instance disconnects connections on that Instance's own events. Connections to long-lived signals (`RunService.Heartbeat`, `Players.PlayerAdded`, another object's events) stay alive until you disconnect them, along with everything their closures capture.
- Keep per-player state in tables keyed by `Player`, and clear the entry in `Players.PlayerRemoving`.
- Group connections so one call cleans them up. Community libraries (Trove, Janitor, Maid) do the same.

```lua
local connections: { RBXScriptConnection } = {}
table.insert(connections, RunService.Heartbeat:Connect(onHeartbeat))
table.insert(connections, humanoid.Died:Connect(onDied))

local function cleanup()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
end
```

- Replace polling loops (`while true do task.wait() ... end`) with events: `GetPropertyChangedSignal`, `GetAttributeChangedSignal`, `CollectionService:GetInstanceAddedSignal(tag)`, `ChildAdded`.
- Handle objects that already exist when you connect: loop over `Players:GetPlayers()` (or `CollectionService:GetTagged(tag)`) once, then connect to the "added" signal.

## 6. Yielding and errors

- Anything ending in `Async`, plus `WaitForChild`, `task.wait` and `InvokeServer`, yields. Don't yield inside callbacks that forbid it: the `UpdateAsync` transform function, `table.sort` comparators and metamethods.
- Wrap calls that can fail for reasons outside your code (DataStores, HTTP, MarketplaceService, Teleport, `ComputeAsync`) in `pcall`, and retry with backoff where it makes sense. Don't wrap ordinary logic in `pcall`: that hides real bugs.
- `WaitForChild(name)` with no timeout warns "Infinite yield possible" after 5 seconds and waits forever. `WaitForChild(name, 10)` returns `nil` after 10 seconds. Handle that `nil`.
- `error(msg, 2)` blames the caller. `assert(cond, msg)` is fine for programmer errors.

### `.`, `FindFirstChild` or `WaitForChild`?

- **Server**, object placed in Studio: `workspace.Map.Spawn` is fine, since it exists before scripts run.
- **Client**, anything the server replicates (ReplicatedStorage contents, the character, PlayerGui children, Workspace): `WaitForChild`. Replication order isn't guaranteed.
- **StreamingEnabled** (the default for new places): distant Workspace parts may never exist on the client. Don't `WaitForChild` them forever. Use tags with `CollectionService:GetInstanceAddedSignal`, or see `roblox-networking`.
- When absence is a valid state, use `FindFirstChild` and check for `nil`.

## 7. Tables and numbers

- Arrays are 1-based. `#t` is unreliable on arrays with holes. `table.remove` shifts elements, so iterate backwards when removing in a loop.
- Mixed tables (array part and string keys together), non-string dictionary keys, and sparse arrays lose data when sent through remotes or saved to DataStores.
- `table.freeze(config)` for constants. `table.clone(t)` makes a shallow copy.
- Numbers are doubles: integers are exact up to 2^53, about 9e15. Check NaN with `x ~= x`.

## 8. Performance

Profile first, with the MicroProfiler or the Script Profiler (see `roblox-studio-workflow`), then:

- Cache services and hot references in locals at the top of the script.
- Pool frequently created and destroyed Instances such as projectiles and effects instead of `Instance.new` and `Destroy` every frame.
- Use events instead of per-frame checks. Use spatial queries on a timer instead of thousands of `Touched` handlers.
- For math-heavy pure-Luau code, native code generation (`--!native` at the top of the script, or `@native` on a function) can help. Measure it.
- For CPU-heavy work that can run in parallel, use Parallel Luau: scripts under `Actor` instances with `task.desynchronize()` and `task.synchronize()`. Most Instance writes must happen in the synchronized phase.
- Use the `buffer` library for compact binary data, for example network payloads.

## 9. Reading common errors

| Error | Usual cause |
|---|---|
| `attempt to index nil with 'X'` | Object not loaded yet (use `WaitForChild`), character not spawned, wrong path, `FindFirstChild` returned `nil`, or `.` used instead of `:` |
| `Infinite yield possible on 'A:WaitForChild("B")'` | Typo (names are case-sensitive), object only exists on the server (`ServerStorage`), or it was streamed out |
| `X is not a valid member of Y` | Typo, wrong parent, or not replicated yet |
| `attempt to perform arithmetic (add) on nil` | Data not initialized: leaderstats not created, or a missing default value |
| `Script timeout: exhausted allowed execution time` | A loop with no yield |
| `attempt to call a nil value (method 'Foo')` | Method name typo, or the module didn't return the table |
| `Requested module experienced an error while loading` | The required module itself threw: read the error above this one |
| A LocalScript silently does nothing | Wrong container (see section 1) |

## 10. How to answer

- Give complete, runnable scripts, not fragments, unless the user asked for a snippet. Name the script type and its location, for example "Script in ServerScriptService named `ShopServer`".
- Indent with tabs (Studio's default). Name variables in `camelCase`, modules in `PascalCase`, and constants in `UPPER_SNAKE`.
- List any Studio setting the code needs: API Services for DataStores, HTTP Requests for HttpService.
- Never trust the client. If the code touches currency, damage, inventory or anything another player can see, move the decision to the server and follow `roblox-networking`.
- If you are unsure an API still exists or kept its signature (Roblox deprecates often), say so and point the user to the Creator Docs page for it rather than inventing one.
