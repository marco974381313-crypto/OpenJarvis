---
name: roblox-networking
description: "Design secure client-server communication in Roblox. Covers the replication model and which containers replicate, RemoteEvent, UnreliableRemoteEvent, RemoteFunction, BindableEvent, attributes as replicated state, server-side validation and rate limiting against exploiters, what can and cannot be sent through remotes, StreamingEnabled, latency and client prediction, MessagingService for cross-server messages, TeleportService data, and keeping secrets off the client. Use this skill whenever the user connects a LocalScript to a server Script, creates or fires remotes (FireServer, OnServerEvent, InvokeServer), asks why a change made on the client doesn't show for other players, worries about exploiters or anti-cheat, or hits \"nil on the client\" or \"infinite yield\" problems caused by replication or streaming."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.1.0"
    tags: [roblox, luau, networking, security, multiplayer, gamedev]
---

# Roblox Networking

Goal: clients feel responsive, while the server stays the only authority. Treat every RemoteEvent as a public API endpoint that exploiters will call with any arguments, as often as they like, from any state.

## 1. The model

- The **server** owns the game. Each **client** holds a replicated copy. Changes the server makes replicate to clients. Changes a client makes stay on that client, with a few exceptions:
  - physics of parts the client is network owner of, which includes **its own character's position**;
  - animations played on its own character through its Animator;
  - a few other client-owned behaviors (some sound and input-driven properties).
- An exploiter can run arbitrary client code: teleport their character, read every replicated object, and fire every remote with any arguments. Nothing on the client is secret, and nothing it reports is trustworthy.

| Container | Replicates to clients? | Use for |
|---|---|---|
| `ReplicatedStorage` | Yes | Remotes, shared modules, assets clients need |
| `ReplicatedFirst` | Yes, first | Loading screen |
| `Workspace` | Yes (subject to streaming) | The world |
| `ServerScriptService`, `ServerStorage` | **No** | Server logic, secret config, templates cloned by the server |
| `StarterPlayerScripts`, `StarterCharacterScripts`, `StarterGui`, `StarterPack` | Copied to each client | Client code and UI |

## 2. Choosing the primitive

| Need | Use |
|---|---|
| Client asks the server to do something | `RemoteEvent`: `FireServer(...)`, handled by `OnServerEvent(player, ...)` |
| Server tells one, some or all clients something | `RemoteEvent`: `FireClient(player, ...)` or `FireAllClients(...)`, handled by `OnClientEvent` |
| Frequent, droppable, order-insensitive updates (effects, aim direction, cursor) | `UnreliableRemoteEvent`: keep payloads small (well under 1 KB); packets may drop or arrive out of order |
| Client needs an answer from the server | `RemoteFunction`: `InvokeServer(...)`, handled by `OnServerInvoke` |
| Server needs an answer from a client | **Avoid `InvokeClient`**. A client can stall forever, error, or leave, hanging the server thread. Use a RemoteEvent each way with a timeout |
| Ongoing state everyone should see (coins, round timer, team) | Attributes or Value objects set by the server; clients listen with `GetAttributeChangedSignal` |
| Scripts talking on the same side | `BindableEvent` / `BindableFunction`, or plain module function calls |
| Other servers of the same experience | `MessagingService` (section 8) |
| Moving players between places | `TeleportService` (section 8) |

Organize remotes in one folder, `ReplicatedStorage.Remotes`, created in Studio or by the server at startup (clients then use `WaitForChild`). One remote per action is easier to validate than one catch-all remote with an action-name string. If you use a catch-all, validate the action name against a whitelist.

## 3. Server-side validation checklist

Apply all six checks in every `OnServerEvent` and `OnServerInvoke` handler:

1. **Identity**: the first parameter is the calling `Player`, filled in by the engine and impossible to spoof. Never accept a player or UserId as an argument to decide who is acting.
2. **Types**: check every argument with `typeof`. Reject NaN (`x ~= x`) and infinity (`math.abs(x) == math.huge`), cap string lengths, and verify table shapes. Instances can be any replicated object or `nil`, so check `IsA` and `IsDescendantOf` the expected container.
3. **Authority**: does this player own this item, plot or pet? Are they alive? Is the target within reach (distance from their `HumanoidRootPart`, with some tolerance for latency)? Is the action allowed in the current game state?
4. **Rate**: per-player cooldown or token bucket on every remote.
5. **The server computes outcomes**: the client sends intent ("buy SpeedUpgrade", "swing at target X"), never amounts or results ("give me 500 coins", "I dealt 100 damage"). The server reads prices, damage and rewards from its own config.
6. **Fail quietly**: drop invalid requests. Optionally log or flag repeat offenders, but don't kick on the first oddity: lag produces false positives.

### Example: validated purchase handler

```lua
-- ServerScriptService/ShopServer (Script)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local requestPurchase = ReplicatedStorage.Remotes.RequestPurchase :: RemoteEvent

local ITEMS = table.freeze({
	SpeedUpgrade = { price = 100 },
	JumpUpgrade = { price = 250 },
})
local COOLDOWN = 0.25
local lastRequest: { [Player]: number } = {}

requestPurchase.OnServerEvent:Connect(function(player: Player, itemId: unknown)
	local now = os.clock()
	if now - (lastRequest[player] or 0) < COOLDOWN then
		return
	end
	lastRequest[player] = now

	if typeof(itemId) ~= "string" then
		return
	end
	local item = ITEMS[itemId]
	if not item then
		return
	end

	local coins = player:GetAttribute("Coins") or 0
	if coins < item.price then
		return
	end
	player:SetAttribute("Coins", coins - item.price)
	-- Record the upgrade in the player's server-side data (see roblox-datastores).
end)

Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
end)
```

In a real game the balance lives in the server's data table and is mirrored to the attribute. See `roblox-simulator-economy` for a central grant and spend module.

## 4. What survives the trip through a remote

- Allowed: `nil`, booleans, numbers, strings, tables, Roblox data types (`Vector3`, `CFrame`, `Color3`, `EnumItem` and others), and Instances.
- Lost or changed:
  - functions are dropped, and metatables are stripped;
  - mixed tables lose their non-array part;
  - sparse arrays get cut at the first `nil`;
  - non-string dictionary keys get converted.
- An Instance arrives as `nil` if the receiver can't see it: anything in `ServerStorage` or `ServerScriptService`, or a part streamed out on that client.
- Send IDs and small values, not whole objects. Batch updates instead of firing every frame. For dense data (many positions), pack it with the `buffer` library.

## 5. StreamingEnabled

New places stream by default: a client only has the parts of Workspace near its character.

- Don't hard-code client paths to distant parts with `WaitForChild` (it can wait forever). Tag objects with CollectionService and react with `GetInstanceAddedSignal` and `GetInstanceRemovedSignal` on the client.
- `Model.ModelStreamingMode`: `Atomic` streams the whole model at once; `Persistent` keeps it on the client at all times (use it sparingly, for essential models).
- Before moving a player far away on the server, call `player:RequestStreamAroundAsync(position)` so the destination exists on their client.
- Server code is unaffected: the server always has everything.

## 6. Responsiveness: latency and prediction

- Play feedback (sound, animation, UI change, visual projectile) on the client immediately, send the intent, and let the server confirm or correct. If the server rejects it, roll back the visual.
- Hit detection: the client can raycast to choose a target for responsiveness, and the server re-validates (line of sight, distance, fire rate, ammo) before applying damage.
- `player:GetNetworkPing()` gives latency in seconds, which helps tune tolerances.
- Never wait on a remote round trip inside per-frame code.

## 7. Secrets and external services

- Only the server can use `HttpService` (enable **Allow HTTP Requests** in Game Settings → Security).
- Never put API keys or webhook URLs in ReplicatedStorage, LocalScripts or attributes: exploiters can read them. Keep them in server-only modules, or better, in the experience's Secrets store, read with `HttpService:GetSecret`.
- Text one player sends for others to see must be filtered on the server with `TextService:FilterStringAsync` (see `roblox-ui`).

## 8. Cross-server and cross-place

- **MessagingService**: `SubscribeAsync(topic, callback)` and `PublishAsync(topic, message)`. Messages are small (around 1 KB), delivery isn't guaranteed, and there are per-server rate limits. Wrap calls in `pcall`. Use it for signals, not for state that must persist (persistent state belongs in DataStores or MemoryStores).
- **TeleportService**: `TeleportAsync(placeId, players, teleportOptions)` on the server. Teleport data set on `TeleportOptions` passes through the client, so treat it as untrusted. Re-derive anything important from DataStores on arrival. Always handle teleport failures (`TeleportInitFailed`) with a retry.

## 9. Exploit-aware design patterns

- **Movement**: characters are client-owned, so speed, fly and teleport exploits are possible. Sample positions on the server every second or so and compare the distance moved with `WalkSpeed × elapsed × tolerance`. Account for falling, vehicles and teleports your own code made. Correct the player (move them back) rather than banning on one sample.
- **Physics objects**: keep important ones server-owned with `SetNetworkOwner(nil)` (see `roblox-physics`).
- **Economy**: the server decides every currency change (`roblox-simulator-economy`).
- **Anti-cheat in LocalScripts** is a speed bump at best, because exploiters can disable it. The real defenses are the server-side checks above.

## 10. Debugging

- Test with **Test → Clients and Servers → Local Server with 2+ players** (exact menu names vary by Studio version). Play Solo hides many replication bugs.
- In Play Solo, switch the Current Client/Server view to see what each side actually has.
- The Developer Console (F9) shows network stats, and the MicroProfiler shows network spikes.
- "Works for me but not for other players" almost always means a client changed something that doesn't replicate. Move the change to the server.

## 11. How to answer

- Every feature that crosses the boundary gets two scripts: the client (with its location) and the server handler (with the section 3 validation). Name the remote and where it lives.
- Call out the trust boundary explicitly: say what the client sends, what the server checks, and what the server decides.
- If the user's existing code trusts client values, explain the exploit in one sentence and show the fixed version.
