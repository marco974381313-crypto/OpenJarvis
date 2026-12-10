---
name: roblox-characters
description: "Script Roblox player characters and NPCs. Covers the character lifecycle (CharacterAdded, CharacterAppearanceLoaded, Died, respawn and LoadCharacter), Humanoid properties and states, health and damage, R6 vs R15, animations with Animator (priorities, ownership, replacing default animations), HumanoidDescription and morphs, StarterCharacter, custom movement and ControllerManager, NPC pathfinding with PathfindingService, cameras, and server-side movement sanity checks. Use this skill whenever the user changes walk speed or jump power, makes sprinting, double jump, dashes, stun or ragdoll, plays or replaces animations, builds NPCs, enemies, pets that follow, or shopkeepers, morphs players or changes avatars, handles death and respawn, or reports \"Failed to load animation\", NPCs stuttering, or scripts breaking after the player dies."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.1.0"
    tags: [roblox, luau, characters, humanoid, animation, npc, pathfinding, gamedev]
---

# Roblox Characters and NPCs

Goal: character code that survives death and respawn, plays animations that actually load, and keeps movement authority straight between client and server.

## 1. The lifecycle

A player's `Character` is a Model rebuilt on every spawn. Code that grabs `player.Character` once at startup breaks after the first death.

```lua
-- ServerScriptService/CharacterSetup (Script)
local Players = game:GetService("Players")

local function onCharacterAdded(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.WalkSpeed = 20
	humanoid.Died:Connect(function()
		-- reward the killer, drop loot, etc.
	end)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then -- spawned before this connection existed
		task.spawn(onCharacterAdded, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
```

- `CharacterAdded` fires before accessories and clothing finish loading. Use `CharacterAppearanceLoaded` when you need them, and `WaitForChild` for any child part.
- On the client: `local character = player.Character or player.CharacterAdded:Wait()`, re-fetched on every `CharacterAdded`. LocalScripts in `StarterCharacterScripts` are re-created on each spawn, so they can just use `script.Parent`.
- Respawning: `Players.RespawnTime` (default 5 s). To control spawning yourself, set `Players.CharacterAutoLoads = false` and call `player:LoadCharacter()` on the server (it yields).
- Characters aren't always destroyed when the player leaves, which can leak memory. Newer places can enable `Workspace.PlayerCharacterDestroyBehavior`. Otherwise, destroy the character in `PlayerRemoving` if your code holds references to it.
- `Humanoid.RootPart` (normally `HumanoidRootPart`) is the reference point for position. Teleport with `character:PivotTo(CFrame.new(position))` on the server.

## 2. Humanoid essentials

| Property or API | Notes |
|---|---|
| `WalkSpeed` | Default 16 studs/s |
| `UseJumpPower`, `JumpPower` / `JumpHeight` | Use one model: `JumpHeight` 7.2 studs or `JumpPower` 50 are the defaults. Mixing them up is why "jump changes do nothing" |
| `Health`, `MaxHealth` | Change only on the server |
| `TakeDamage(n)` | Respects `ForceField`. Setting `Health` directly ignores it |
| `HipHeight` | Must suit the rig, or the character floats or sinks |
| `Died`, `HealthChanged`, `StateChanged`, `Running` | Lifecycle and state events |
| `MoveTo(pos)` + `MoveToFinished` | Walks toward a point. Times out after about 8 s (fires `false`), so call it again for long walks |
| `ChangeState`, `SetStateEnabled` | Must run on the machine that **owns** the character: the player's client for player characters, the server for server-owned NPCs |
| `BreakJointsOnDeath`, `RequiresNeck` | Set them for ragdolls, or to allow headless rigs |

- Natural health regeneration comes from the default `Health` script. Put your own script named `Health` in `StarterCharacterScripts` to replace or disable it.
- `WalkSpeed` set by the server replicates, but an exploiter can change their own locally. Enforce speed on the server (section 7).

## 3. Rig types

- **R15**: 15 parts (`UpperTorso`, `LowerTorso`, `LeftUpperArm` and so on), smoother animations, and body scaling. **R6**: 6 parts (`Torso`, `Left Arm` and so on).
- Code that looks for `Torso` breaks on R15, and code that looks for `UpperTorso` breaks on R6. Prefer `HumanoidRootPart` and `Humanoid` APIs, or branch on `humanoid.RigType`.
- Set the rig type, body scales, collision behavior and allowed clothing in Studio's Avatar Settings (in Game Settings in older Studio versions).

## 4. Animations

```lua
-- LocalScript in StarterCharacterScripts: plays a wave on key press, and it replicates to everyone
local ContextActionService = game:GetService("ContextActionService")

local character = script.Parent
local humanoid = character:WaitForChild("Humanoid") :: Humanoid
local animator = humanoid:WaitForChild("Animator") :: Animator

local waveAnimation = Instance.new("Animation")
waveAnimation.AnimationId = "rbxassetid://0000000000" -- your uploaded animation ID
local waveTrack = animator:LoadAnimation(waveAnimation) -- load ONCE and reuse the track
waveTrack.Priority = Enum.AnimationPriority.Action

ContextActionService:BindAction("Wave", function(_, state)
	if state == Enum.UserInputState.Begin then
		waveTrack:Play()
	end
	return Enum.ContextActionResult.Pass
end, true, Enum.KeyCode.G, Enum.KeyCode.ButtonY)
```

- **Ownership is the #1 failure**: an animation only plays if the asset is owned by the experience's owner (the same user, or the same group for group games). Otherwise you get "Failed to load animation" or nothing at all. Re-upload the animation under the right owner.
- Animations played on **your own character from a LocalScript** replicate to other players automatically. Play NPC animations on the server, or on each client for performance-heavy crowds.
- Priority order, highest wins: `Action4` > `Action3` > `Action2` > `Action` > `Movement` > `Idle` > `Core`. A low-priority custom animation gets overridden by walking.
- Load each track once and reuse it. Loading on every play leaks tracks, and the Animator warns after too many.
- `track:GetMarkerReachedSignal("Hit")` syncs gameplay (damage frames, footstep sounds) to keyframe markers.
- **Replacing default walk, run, idle or jump animations**: copy the `Animate` LocalScript from a playtest character into `StarterCharacterScripts` and change its `StringValue > Animation` IDs, or set the animation fields of a `HumanoidDescription` (section 5) on the server.

## 5. Appearance and morphs

- `HumanoidDescription` holds body parts, scales, accessories, clothing and animations. On the server: `local desc = humanoid:GetAppliedDescription()`, change fields (`desc.HeadScale = 1.2`, `desc.Shirt = id`), then `humanoid:ApplyDescription(desc)` (it yields, so wrap it in `pcall`).
- `Players:GetHumanoidDescriptionFromUserId(userId)` copies another user's look. `player:LoadCharacterWithHumanoidDescription(desc)` spawns with a given look.
- A custom rig for everyone: put a Model named **`StarterCharacter`** in `StarterPlayer`, containing a `Humanoid`, a `HumanoidRootPart` and an `Animator` inside the Humanoid, with the parts properly jointed.
- Morph mid-game: build the new model on the server, `PivotTo` it where the old one stood, set `player.Character = newModel`, then destroy the old model. Re-apply the camera subject and animation scripts as needed.

## 6. NPCs and pathfinding

```lua
-- Server Script that walks an NPC to a goal and recomputes when blocked
local PathfindingService = game:GetService("PathfindingService")

local npc = workspace.NPCs.Guard
local humanoid = npc:WaitForChild("Humanoid") :: Humanoid
local root = npc:WaitForChild("HumanoidRootPart") :: BasePart
root:SetNetworkOwner(nil) -- server simulates: no stutter when players come near

local path = PathfindingService:CreatePath({
	AgentRadius = 2,
	AgentHeight = 5,
	AgentCanJump = true,
	Costs = { Water = 20 }, -- material names or PathfindingModifier labels
})

local function walkTo(goal: Vector3): boolean
	local ok, err = pcall(function()
		path:ComputeAsync(root.Position, goal)
	end)
	if not ok or path.Status ~= Enum.PathStatus.Success then
		warn("Path failed:", err or path.Status)
		return false
	end

	local blocked = false
	local blockedConn = path.Blocked:Connect(function()
		blocked = true
	end)

	for _, waypoint in path:GetWaypoints() do
		if blocked then
			break
		end
		if waypoint.Action == Enum.PathWaypointAction.Jump then
			humanoid.Jump = true
		end
		humanoid:MoveTo(waypoint.Position)
		if not humanoid.MoveToFinished:Wait() then
			blocked = true -- stuck or timed out
			break
		end
	end
	blockedConn:Disconnect()

	if blocked then
		return walkTo(goal) -- recompute; add a retry cap in production
	end
	return true
end
```

- Chasing a moving target: recompute the path every 0.5 to 1 s, or walk straight at the target with `MoveTo` when a raycast shows a clear line of sight.
- `PathfindingModifier` (on parts, with a label used in `Costs`) and `PathfindingLink` (ladders, teleporters, jumps between gaps) shape routes.
- Many NPCs: stagger their updates, reduce work when no player is near, and consider an `AnimationController` without a full Humanoid for purely decorative crowds.
- Pets that follow a player usually aren't Humanoids. They're anchored or `AlignPosition`-driven models offset from the owner's root part, updated on the client for smoothness, with the server only tracking which pets are equipped.

## 7. Movement authority and sanity checks

Each player's client owns its character's physics, so speed hacks, fly hacks and teleports are possible. The server should:

- set gameplay values (`WalkSpeed`, `JumpHeight`) itself, and keep its own record of the expected values;
- sample each character's root position about once a second, and flag movement faster than `expectedSpeed × elapsed × 1.5` (plus slack for falling, knockback, vehicles, and teleports the server performed). Correct the player by moving them back to the last good position, and only escalate after repeated violations;
- never trust client reports of hits, positions or distances for rewards (`roblox-networking`).

Client-side movement features (sprint, dash, double jump) are fine to implement in a LocalScript for responsiveness. Tell the server about the mode change ("sprinting") so its speed check uses the right limit.

## 8. Custom movement

- Small tweaks: change `WalkSpeed` and `JumpHeight`, `SetStateEnabled`, and use `humanoid:Move(direction)` or `LinearVelocity` for dashes, on the owning client.
- Full custom controllers: `ControllerManager` with `GroundController`, `AirController`, `ClimbController` and `SwimController` replaces Humanoid's built-in physics with tunable, physics-based controllers. Suggest it when the user needs movement the Humanoid can't express (wall running, custom gravity), and point them to the current Creator Docs, since it's newer and evolving.

## 9. Camera basics (client)

- `workspace.CurrentCamera`. For cutscenes, set `CameraType = Scriptable` and tween `CFrame`. Restore `CameraType = Custom` and `CameraSubject = humanoid` afterwards.
- Lock first person with `player.CameraMode = Enum.CameraMode.LockFirstPerson`. Limit zoom with `player.CameraMaxZoomDistance` and `CameraMinZoomDistance`.
- After a morph or respawn, re-point `CameraSubject` at the new Humanoid if the camera seems stuck.

## 10. How to answer

- Hook `CharacterAdded` (never only the current character), and say whether each script is server, client, or in `StarterCharacterScripts`.
- For animations, always mention asset ownership and priority. For NPCs, always set server network ownership.
- For anything that grants damage, rewards or speed, keep the decision on the server.
