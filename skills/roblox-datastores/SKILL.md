---
name: roblox-datastores
description: "Save and load persistent Roblox player data safely with DataStoreService. Covers loading with retries, defaults and migrations, UpdateAsync, autosave plus PlayerRemoving plus BindToClose, session locking against duplication, request budgets and limits, serializing Vector3, Color3 and other types, OrderedDataStore leaderboards, MemoryStoreService, data versioning and recovery, and ProfileStore. Use this skill whenever the user wants to save coins, stats, inventories, pets or settings in a Roblox game, mentions DataStore, GetAsync, SetAsync, UpdateAsync, ProfileService or ProfileStore, global leaderboards, or reports data loss, data wipes, item duplication or \"DataStore request was added to queue\" warnings."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.1.0"
    tags: [roblox, luau, datastore, persistence, gamedev]
---

# Roblox DataStores

Goal: player data that never wipes, never duplicates, and survives server shutdowns and throttling. Data loss is the most damaging bug a Roblox game can ship, so favor safety over cleverness.

## 1. Pick the right storage

| Need | Use |
|---|---|
| Per-player progress (coins, inventory, settings) | `DataStoreService:GetDataStore(name)`: one key per player holding one table |
| Global "top 100" leaderboard | `GetOrderedDataStore(name)`: integer values only, read with `GetSortedAsync` |
| Short-lived cross-server state (matchmaking queues, live events, locks) | `MemoryStoreService` (`SortedMap`, `Queue`, `HashMap`): fast, with an expiration on every item |
| Cross-server signals (announcements, "player X joined server Y") | `MessagingService` (see `roblox-networking`) |
| Trading, purchases, or anything that must never duplicate | A session-locked store: the ProfileStore library, or the lock pattern in section 6 |

DataStores are **server-only**. A client can never read or write them directly. It asks the server through a remote, and the server validates the request.

## 2. Setup and testing

- Publish the place, then in Studio enable **Game Settings → Security → Enable Studio Access to API Services** (menu names can move between Studio versions).
- Studio playtests read and write the same data as the live game. Test against a separate store name (for example `PlayerData_dev` when `RunService:IsStudio()`) or a separate test place, so testing can't corrupt real players' data.
- Never rename the production store casually. A new name is an empty store, and every player starts over. Migrate the data instead (section 5).

## 3. Rules for what you can store

- Store values as JSON-compatible data only: strings, numbers, booleans, and tables that are either arrays (1..n, no holes) or dictionaries with **string** keys.
- These can't be stored: Instances, `Vector3`, `CFrame`, `Color3`, `EnumItem`, functions, metatables, NaN and infinity. Serialize them:

```lua
local function encodeVector3(v: Vector3) return { v.X, v.Y, v.Z } end
local function decodeVector3(t) return Vector3.new(t[1], t[2], t[3]) end
local function encodeColor3(c: Color3) return c:ToHex() end
local function decodeColor3(s: string) return Color3.fromHex(s) end
-- EnumItem: store item.Name, restore with Enum.Material[name]
```

- Dictionary keys that are numbers (`items[1001] = true`) get converted or rejected. Use `items["1001"]`.
- Limits to design around: about 4 MB per value, and 50 characters per key name and per store name. Per-experience storage quotas scale with lifetime users. Check the Creator Docs and the Data Stores Manager in Creator Hub for current numbers, since Roblox revises them.
- Key by `UserId`, never by username, because usernames change: `` `player_{player.UserId}` ``.

## 4. The core save system

The script below is a complete, safe baseline for a game without trading. It loads with retries, refuses to save data that failed to load (the most common cause of wipes), fills in defaults for new fields, autosaves, saves on leave and on shutdown, and never runs two saves for one player at once.

```lua
-- ServerScriptService/PlayerData (ModuleScript), required once by a server Script
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local STORE_NAME = if RunService:IsStudio() then "PlayerData_dev" else "PlayerData_v1"
local SCHEMA_VERSION = 1
local AUTOSAVE_INTERVAL = 120 -- seconds
local MAX_ATTEMPTS = 4

local store = DataStoreService:GetDataStore(STORE_NAME)

local DEFAULT_DATA = {
	schema = SCHEMA_VERSION,
	coins = 0,
	inventory = {},
	purchaseIds = {}, -- developer-product receipts already granted (see roblox-simulator-economy)
}

type Session = { data: { [string]: any }, saving: boolean }
local sessions: { [Player]: Session } = {}

local PlayerData = {}

local function deepCopy(t)
	local copy = {}
	for k, v in t do
		copy[k] = if type(v) == "table" then deepCopy(v) else v
	end
	return copy
end

-- Add fields that were introduced after this player's data was first saved.
local function reconcile(data, defaults)
	for k, v in defaults do
		if data[k] == nil then
			data[k] = if type(v) == "table" then deepCopy(v) else v
		end
	end
	return data
end

local function migrate(data)
	-- Example: if data.schema < 2 then data.gems = data.diamonds; data.diamonds = nil; data.schema = 2 end
	return data
end

local function withRetries(fn)
	local lastErr
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		warn(`DataStore attempt {attempt}/{MAX_ATTEMPTS} failed: {result}`)
		if attempt < MAX_ATTEMPTS then
			task.wait(math.min(2 ^ attempt, 8))
		end
	end
	return false, lastErr
end

local function keyFor(player: Player): string
	return `player_{player.UserId}`
end

function PlayerData.load(player: Player): boolean
	local ok, stored = withRetries(function()
		return store:GetAsync(keyFor(player))
	end)
	if not player.Parent then
		return false -- left while we were loading
	end
	if not ok then
		-- Do NOT create a session: saving defaults now would overwrite real data.
		player:Kick("We couldn't load your data. Please rejoin in a minute.")
		return false
	end
	local data = if stored then migrate(reconcile(stored, DEFAULT_DATA)) else deepCopy(DEFAULT_DATA)
	sessions[player] = { data = data, saving = false }
	return true
end

-- Returns true once the latest data is safely written.
function PlayerData.save(player: Player, release: boolean?): boolean
	local session = sessions[player]
	if not session then
		return false
	end
	while session.saving do
		task.wait()
	end
	if sessions[player] ~= session then
		return true -- another call already saved and released this session
	end
	session.saving = true
	local ok, err = withRetries(function()
		return store:UpdateAsync(keyFor(player), function(_old)
			-- Must not yield. Returning nil would cancel the write.
			return session.data, { player.UserId } -- the UserId list supports GDPR erasure requests
		end)
	end)
	session.saving = false
	if not ok then
		warn(`Failed to save {player.UserId}: {err}`)
	end
	if release then
		sessions[player] = nil
	end
	return ok
end

function PlayerData.get(player: Player)
	local session = sessions[player]
	return session and session.data -- nil until loaded: callers must handle that
end

Players.PlayerAdded:Connect(PlayerData.load)
for _, player in Players:GetPlayers() do
	task.spawn(PlayerData.load, player)
end

Players.PlayerRemoving:Connect(function(player)
	PlayerData.save(player, true)
end)

task.spawn(function()
	while true do
		task.wait(AUTOSAVE_INTERVAL)
		for player in sessions do
			task.spawn(PlayerData.save, player, false)
		end
	end
end)

-- The server gets about 30 seconds after shutdown starts. Save everyone in parallel.
game:BindToClose(function()
	for player in sessions do
		task.spawn(PlayerData.save, player, true)
	end
	local deadline = os.clock() + 25
	while next(sessions) and os.clock() < deadline do
		task.wait(0.1)
	end
end)

return PlayerData
```

How to use it:

- Require it from one server Script at startup: `require(game.ServerScriptService.PlayerData)`.
- Gameplay code changes `PlayerData.get(player).coins` and mirrors the value to the client (a leaderstats value or a Player attribute). Clients never send the values to save.
- Anything that reads data must cope with `get` returning `nil` while the player is still loading.

## 5. Read and write APIs, and when to use each

- **`UpdateAsync(key, transform)`**: use it for every write. It reads the latest value, runs your transform, and writes atomically. The transform can run more than once, must not yield, and can return `nil` to cancel.
- **`SetAsync`**: blind overwrite. Acceptable only when you truly don't care about the previous value.
- **`GetAsync`**: results are cached on that server for a few seconds. Pass a `DataStoreGetOptions` with `UseCache = false` when you need a fresh read.
- **`IncrementAsync`**: atomic counter for integer values (global stats).
- **`RemoveAsync`**: deletes the key; versions are kept for recovery.
- **Versioning**: `ListVersionsAsync` and `GetVersionAsync` let you restore a player's data from before a bad update. Mention this whenever a user reports a wipe: recovery is often possible.
- **Migrations**: store a `schema` number, and upgrade old data in `migrate` when it loads. Never assume every saved table has your newest fields.

## 6. Session locking (stopping duplication)

The problem: a player leaves server A and joins server B before A's save finishes. Server B loads stale data. Whichever save lands last wins, so items vanish or get duplicated. Trading makes this exploitable.

Fixes, best first:

1. **Use ProfileStore** (by loleris, the successor to ProfileService). It handles session locks, autosave, shutdown and receipt tracking. Check its current documentation for setup.
2. **Implement a lock yourself.** Inside the `UpdateAsync` transform on load, store `lock = { jobId = game.JobId, time = os.time() }`. If another server's lock is recent (within a few minutes) and isn't yours, wait and retry, then kick with a message after several attempts. Refresh the lock time on every autosave, and clear it in the final save on leave. Every later save must check that the lock is still yours, and cancel (return `nil`) if it isn't.

Without trading, the section 4 baseline plus short autosave intervals is usually enough. With trading or valuable purchases, use a lock.

## 7. Request budgets and throttling

- Every request type has a per-server budget that grows with the player count, roughly "60 + 10 × players" requests per minute for each type. Writes to the same key need a few seconds between them. Check the current limits in the Creator Docs.
- Check the budget before optional writes: `DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)`.
- "DataStore request was added to queue" means you're over budget. Usual causes: saving on every coin change, or one key per item instead of one table per player. Batch changes in memory, then save on autosave, on leave and on shutdown.
- Don't write ordered (leaderboard) stores on every change. Update them every few minutes and on leave.

## 8. Global leaderboard with OrderedDataStore

```lua
local leaderboard = DataStoreService:GetOrderedDataStore("Coins_v1")

-- Write occasionally (on leave or every few minutes), with an integer value only.
pcall(function()
	leaderboard:SetAsync(`player_{player.UserId}`, math.floor(coins))
end)

-- Read the top 50, cache the result, and refresh every minute or two.
local ok, pages = pcall(function()
	return leaderboard:GetSortedAsync(false, 50) -- false = descending
end)
if ok then
	for rank, entry in pages:GetCurrentPage() do
		local userId = tonumber(string.match(entry.key, "%d+"))
		print(rank, userId, entry.value)
	end
end
```

Values must be integers. For simulator-sized numbers (above about 1e15), store an encoded log value instead (see `roblox-simulator-economy`). Resolve names with `Players:GetNameFromUserIdAsync` inside a `pcall`, and cache them.

## 9. MemoryStoreService in brief

- Data expires: set an expiration on every write (the maximum is measured in days). It's for state that can be lost, not for progress.
- `SortedMap` suits live cross-server leaderboards and lock tables. `Queue` suits matchmaking. `HashMap` suits shared key-value state.
- It has its own quota, which scales with concurrent users. Use `UpdateAsync` for atomic changes here too.

## 10. Diagnosing data problems

| Symptom | Likely cause |
|---|---|
| Everyone's data reset | Store name changed, or Studio wrote to the live store |
| One player's data reset | A failed load followed by a save of the defaults (missing the section 4 guard) |
| Data saves in the live game but not in Studio | API access not enabled, or the Studio session closed before `BindToClose` finished |
| Items duplicated after trading | No session lock (section 6) |
| Random "attempt to index nil" errors | Code reads data before `load` finished |
| "Cannot store ... in data store" errors, or saved fields missing | Mixed table, number keys, or an Instance or Vector3 saved directly |

## 11. How to answer

- Default to the section 4 pattern (or ProfileStore for trading games). Explain the "don't save what didn't load" guard in one sentence, because it's the part users most often remove.
- State the script type and location for each script, and mention the API Services setting.
- Keep all reads and writes on the server. If the user's design has the client sending values to save, redesign it so the client sends intents and the server decides (see `roblox-networking`).
