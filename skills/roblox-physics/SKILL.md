---
name: roblox-physics
description: "Work with the Roblox physics engine. Covers part properties (Anchored, CanCollide, CanTouch, CanQuery, Massless, CustomPhysicalProperties), assemblies and velocities, ApplyImpulse, mover constraints (LinearVelocity, AlignPosition, AlignOrientation, VectorForce) instead of deprecated BodyMovers, mechanical constraints (hinges, motors, springs, ropes, welds), collision groups, network ownership, raycasts, shapecasts and spatial queries, Touched pitfalls, CFrame math, moving platforms, vehicles, projectiles, units and gravity, and physics performance. Use this skill whenever the user builds anything that moves, collides, falls, launches, spins or gets detected in a Roblox game: launch pads, conveyors, doors, elevators, cars, boats, guns, grenades, ragdolls or hitboxes, or reports parts flinging, jittering, falling through the floor, stuttering NPCs or unreliable Touched events."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.1.0"
    tags: [roblox, luau, physics, constraints, raycast, gamedev]
---

# Roblox Physics

Goal: physical behavior that is stable, cheap, looks smooth to every player, and can't be abused by the client that simulates it.

## 1. Part properties that matter

| Property | Effect |
|---|---|
| `Anchored` | Not simulated: fixed in place, can only be moved by setting `CFrame`/`Position`. Anchor everything static (maps, decorations) because it's much cheaper |
| `CanCollide` | Solid or not. Raycasts and `Touched` still see it unless their own properties say otherwise |
| `CanTouch` | Whether it fires `Touched` and `TouchEnded`. Turn it off on decorations |
| `CanQuery` | Whether raycasts and spatial queries see it (only settable to false when `CanCollide` is false) |
| `Massless` | Adds no mass when welded to a heavier assembly: use for accessories and tools |
| `CustomPhysicalProperties` | `PhysicalProperties.new(density, friction, elasticity, frictionWeight, elasticityWeight)` |
| `CollisionGroup` | String name of the part's collision group (section 5) |

Units: lengths are studs. Mass is density × volume. The default `Workspace.Gravity` of 196.2 studs/s² is deliberately "arcade" floaty-fast. With Roblox's conversion of 1 stud = 0.28 m, real-world gravity is about 35 studs/s². To cancel gravity on an assembly, apply an upward force of `assembly mass × workspace.Gravity`.

## 2. Assemblies and moving things

- Parts joined by welds or rigid joints form an **assembly**, which is simulated as one rigid body. Read and set `AssemblyLinearVelocity` and `AssemblyAngularVelocity` on any part of it. `AssemblyMass` and `AssemblyRootPart` describe it.
- One-off pushes: `part:ApplyImpulse(direction * strength)` and `part:ApplyAngularImpulse(v)`. These must run on the machine that **owns** the assembly (section 6). Calling them on the server for a player's character does nothing useful, because the client simulates the character.
- Moving a whole model: `model:PivotTo(cframe)`. Use `WeldConstraint`s (or `RigidConstraint`) so one root moves everything.

### Mover constraints

The legacy `BodyVelocity`, `BodyPosition`, `BodyGyro` and `BodyForce` are deprecated. Use the constraint versions, which take an `Attachment`:

| Want | Constraint | Key properties |
|---|---|---|
| Hold a velocity | `LinearVelocity` | `VectorVelocity`, `MaxForce`, `RelativeTo`, `VelocityConstraintMode` (Vector, Line or Plane) |
| Hold a spin rate | `AngularVelocity` | `AngularVelocity`, `MaxTorque` |
| Move toward a point | `AlignPosition` | `Mode = OneAttachment` with `Position`, `Responsiveness`, `MaxForce`, `RigidityEnabled` |
| Face a direction | `AlignOrientation` | `Mode = OneAttachment` with `CFrame`, `Responsiveness`, `MaxTorque` |
| Constant push | `VectorForce` | `Force`, `RelativeTo`, `ApplyAtCenterOfMass` |
| Constant twist | `Torque` | `Torque` |

### Mechanical constraints

`HingeConstraint` (doors, wheels; `ActuatorType = Motor` for driven wheels, `Servo` for target angles), `PrismaticConstraint` (sliding elevators and doors, with a Servo actuator), `CylindricalConstraint` (suspension axles), `SpringConstraint`, `RopeConstraint`, `RodConstraint`, `BallSocketConstraint` (ragdolls), `PlaneConstraint`, `NoCollisionConstraint` (stop two specific parts from colliding).

Enable **Constraint Details** and **Show Welds** in Studio's constraint tools to debug alignment. Most "constraint does nothing" bugs are misplaced or misrotated attachments, or a `MaxForce`/`MaxTorque` too small for the mass.

## 3. Moving platforms, doors and conveyors

- An **anchored** part moved by setting `CFrame` (or tweening it) does **not** carry players standing on it: there's no physical velocity, so friction does nothing. For platforms players ride, use an **unanchored** platform driven by `PrismaticConstraint` (Servo) or `AlignPosition` plus `AlignOrientation`, with an anchored base for its attachment to reference.
- Tweening an anchored part is fine for doors and decorations that players don't stand on.
- Conveyor: an anchored part with `AssemblyLinearVelocity` set moves things touching it while the part itself stays still.

## 4. Raycasts, shapecasts and spatial queries

```lua
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = { character } -- ignore the shooter

-- The direction's LENGTH is the max distance. A unit vector only checks 1 stud.
local result = workspace:Raycast(origin, direction.Unit * 300, params)
if result then
	print(result.Instance, result.Position, result.Normal, result.Material, result.Distance)
end
```

- Swept volumes (thick bullets, ground checks, melee arcs): `workspace:Spherecast(position, radius, direction, params)`, `workspace:Blockcast(cframe, size, direction, params)`, `workspace:Shapecast(part, direction, params)`.
- Overlaps (hitboxes, zones, explosions): `workspace:GetPartBoundsInBox(cframe, size, overlapParams)`, `GetPartBoundsInRadius(position, radius, overlapParams)`, `GetPartsInPart(part, overlapParams)`. These return parts, so map them to characters with `part:FindFirstAncestorOfClass("Model")` and a `Humanoid` check, and de-duplicate per character.
- `FilterType = Include` with a list of folders is the cheapest way to hit only a specific set of objects.
- Parts with `CanQuery = false` are invisible to all of these.

## 5. Collision groups

```lua
-- Server Script, run once at startup
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")

PhysicsService:RegisterCollisionGroup("Players")
PhysicsService:CollisionGroupSetCollidable("Players", "Players", false) -- players pass through each other

local function setGroup(part: Instance)
	if part:IsA("BasePart") then
		part.CollisionGroup = "Players"
	end
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(character)
		for _, d in character:GetDescendants() do
			setGroup(d)
		end
		character.DescendantAdded:Connect(setGroup) -- accessories load later
	end)
end)
```

`SetPartCollisionGroup` and `CreateCollisionGroup` are deprecated in favor of the `CollisionGroup` property and `RegisterCollisionGroup`. Groups can also be edited in Studio's Collision Groups editor.

## 6. Network ownership

Each unanchored assembly is simulated by exactly one machine: the server or one client. By default, the engine gives ownership to the nearest player, which is why physics objects near a player feel responsive.

- `part:SetNetworkOwner(nil)`: the server simulates. The object looks the same to everyone and can't be moved by exploiters, but it reacts with a delay for the interacting player. Use it for NPCs (this fixes NPC stutter when players walk near them), important game objects, and anything exploiters would love to fling.
- `part:SetNetworkOwner(player)`: that client simulates. Responsive for them, but they can move it anywhere. Use it for vehicles they drive and objects they carry, and validate results on the server.
- `part:SetNetworkOwnershipAuto()` restores the default. `part:CanSetNetworkOwnership()` explains failures: anchored parts, parts welded to anchored parts, and parts outside Workspace can't be assigned.
- Each player's own character is always owned by that player's client.
- Studio's **Are Owners Shown** physics setting colors parts by owner while testing.

## 7. Touched events

- `Touched` fires once per touching part, so one character produces many events (each limb, each accessory). Debounce per character, not per part.
- It only fires for physics contact on parts with `CanTouch = true`. Anchored parts moved by CFrame into each other don't fire it. Fast objects can pass through without firing (tunneling).
- `TouchEnded` is unreliable for "left the zone" logic. For zones, query with `GetPartsInPart` or `GetPartBoundsInBox` on a short timer, or compare the root part's position against the zone bounds.

```lua
local touchedRecently: { [Model]: boolean } = {}
pad.Touched:Connect(function(hit)
	local character = hit:FindFirstAncestorOfClass("Model")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or touchedRecently[character] then
		return
	end
	touchedRecently[character] = true
	-- ... effect ...
	task.delay(1, function()
		touchedRecently[character] = nil
	end)
end)
```

## 8. Projectiles

- Fast bullets: don't simulate bullet parts, because they tunnel and cost bandwidth. Raycast (or spherecast) in steps each frame along the trajectory, and draw a purely visual tracer on clients.
- Slow, visible projectiles (rockets, grenades): server-owned parts with `ApplyImpulse` or `LinearVelocity`, or a client-side visual plus server-side ray stepping for the real hit.
- Always decide damage on the server (`roblox-networking`).

## 9. CFrame essentials

- `CFrame.new(pos)`, `CFrame.lookAt(from, to)`, `CFrame.Angles(rx, ry, rz)` (radians: use `math.rad`), `cf * CFrame.new(0, 0, -5)` (5 studs forward in the object's own space).
- `a:ToObjectSpace(b)` gives b relative to a. `a:ToWorldSpace(rel)` reverses it. `cf.LookVector`, `cf.RightVector`, `cf.UpVector`.
- `cf:Lerp(goal, alpha)` for smooth interpolation, for example in a `RunService` loop.

## 10. Frame timing

- `RunService.PreSimulation` (formerly `Stepped`): set forces and velocities before the physics step.
- `RunService.PostSimulation` (formerly `Heartbeat`): read results after physics. This is the usual per-frame hook on the server.
- `RunService.PreRender` (formerly `RenderStepped`, client only): camera and visual-only updates. Keep it light.
- Scale per-frame movement by the `deltaTime` argument, never assume 60 FPS.

## 11. Performance and stability

- Anchor static geometry. Turn off `CanTouch` and `CanQuery` on decorations, and `CanCollide` on things nobody should bump into.
- Set `CollisionFidelity` on meshes: `Box` or `Hull` unless precise collision matters. `PreciseConvexDecomposition` is expensive. Studio's **Show Decomposition Geometry** setting visualizes it.
- Fewer, larger assemblies beat many small ones: weld decorative parts together.
- Flinging and jitter usually come from overlapping parts spawned inside each other, huge `MaxForce` values with high `Responsiveness`, tiny parts with enormous density ratios, or two systems (a script setting CFrame plus a constraint) fighting over the same part.
- Falling through the floor: thin floors with fast objects (make floors thicker, or raycast-step), or `CanCollide` turned off by a script.

## 12. How to answer

- State what is anchored, who owns the physics, and which side runs the script.
- Prefer constraints and physical velocity over per-frame CFrame writes for anything that interacts with players.
- Give tunable values (forces, responsiveness, densities) as named constants with a note on how to tune them.
