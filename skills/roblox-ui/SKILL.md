---
name: roblox-ui
description: "Build Roblox user interfaces that scale across phone, tablet, PC and console. Covers ScreenGui setup and ResetOnSpawn, Scale vs Offset sizing, AnchorPoint, UI constraints and layouts (UIListLayout, UIGridLayout, UIPadding, UIFlexItem, AutomaticSize, ScrollingFrame), styling (UICorner, UIStroke, UIGradient), TweenService animation, cross-platform input with Activated and ContextActionService, gamepad selection, BillboardGui, SurfaceGui, ProximityPrompt, text filtering and localization, and wiring UI to the server through remotes. Use this skill whenever the user builds or fixes a Roblox menu, HUD, shop, inventory screen, button, health bar, notification or overhead name tag, says their UI looks wrong on mobile, disappears on respawn, or doesn't respond to clicks, or asks about React-lua, Fusion or Vide."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.1.0"
    tags: [roblox, luau, ui, gui, gamedev]
---

# Roblox UI

Goal: interfaces that look right on a 5-inch phone and a 4K monitor, work with touch, mouse and gamepad, and never let the client decide anything that matters.

## 1. Where UI lives

- Design `ScreenGui`s in `StarterGui`. When a character spawns, Roblox copies them into `Players.LocalPlayer.PlayerGui`. Scripts must change the copy in **PlayerGui**: editing `game.StarterGui` at runtime changes nothing on screen, which is a classic bug.
- `ScreenGui.ResetOnSpawn` defaults to `true`, so the UI is destroyed and recreated on every death. Set it to `false` for HUDs, shops and anything with state that must survive respawn.
- UI logic belongs in `LocalScript`s, either inside the ScreenGui (refer to `script.Parent`) or in `StarterPlayerScripts` with `player.PlayerGui:WaitForChild("Hud")`.
- The server should not build or drive UI. It sends data (attributes, leaderstats, RemoteEvents), and the client renders it. UI actions go back to the server as **requests** that the server validates (see `roblox-networking`).
- `ZIndexBehavior = Sibling` (the default for new ScreenGuis): `ZIndex` only orders siblings, and children draw above their parents.

## 2. Sizing that works on every screen

- Use **Scale** for size and position, and **Offset** only for small fixed details (borders, padding, icon gaps): `UDim2.fromScale(0.3, 0.1)`. Offset-only layouts look fine in Studio but are huge on phones or tiny on 4K screens.
- `AnchorPoint = Vector2.new(0.5, 0.5)` plus `Position = UDim2.fromScale(0.5, 0.5)` centers an element exactly.
- Add a `UIAspectRatioConstraint` to anything that must keep its shape (square buttons, icons, panels), so Scale sizing doesn't stretch it.
- `UISizeConstraint` caps the minimum and maximum pixel size. Text: either `TextScaled = true` with a `UITextSizeConstraint` (`MaxTextSize`) so it doesn't balloon, or fixed `TextSize` values inside containers that scale.
- `UIScale` on a root frame scales a whole menu, which is handy for a single "UI size" setting.
- Safe area: `ScreenGui.ScreenInsets` (`CoreUISafeInsets` by default) keeps UI clear of the Roblox top bar and phone notches. Use `None` only for full-screen backgrounds.
- Test in Studio's **Device Emulator** (phone, tablet, console, and several aspect ratios) before calling UI done.

## 3. Layouts

- `UIListLayout`: stacks children. Use `FillDirection`, `Padding`, `HorizontalAlignment` and `VerticalAlignment`, set `SortOrder = LayoutOrder`, and give each child a `LayoutOrder`. `Wraps = true` plus `UIFlexItem` children give flexbox-style grow and shrink.
- `UIGridLayout`: inventories and shops. Use `CellSize` (Scale) with `CellPadding`, and add a `UIAspectRatioConstraint` inside the layout for square cells.
- `UIPadding` for inner margins. `AutomaticSize` (X, Y or XY) lets a frame grow with its content.
- Scrolling lists: a `ScrollingFrame` with `AutomaticCanvasSize = Y` and `CanvasSize = UDim2.new()`. Set `ScrollingDirection` so the frame doesn't also scroll sideways.
- Lists with hundreds of entries: reuse a fixed pool of row frames (virtualize) instead of creating one GuiObject per item.

## 4. Styling

- `UICorner` (rounded corners), `UIStroke` (outlines; `ApplyStrokeMode = Border` for frame borders, `Contextual` for text outlines), `UIGradient` (colors, transparency, rotation).
- `ImageLabel.ScaleType = Slice` with `SliceCenter` makes 9-slice panels that stretch cleanly.
- Fade a whole panel with `CanvasGroup.GroupTransparency`. It renders the panel to a texture, so it costs memory: use it for a few panels, not every list row.
- `RichText = true` enables `<b>`, `<i>`, `<font color="#FFD700">` and similar tags in text.

## 5. Input that works on every device

- Use `GuiButton.Activated` for buttons. It fires for mouse, touch and gamepad. `MouseButton1Click` misses some input types.
- Actions with keyboard shortcuts (sprint, open inventory): use `ContextActionService:BindAction(name, handler, createTouchButton, Enum.KeyCode.E, Enum.KeyCode.ButtonX)`. Passing `true` for `createTouchButton` adds an on-screen button on mobile.
- Raw input with `UserInputService.InputBegan`: ignore the event when its second argument `gameProcessedEvent` is `true`, which means the player was typing in chat or clicking UI.
- Gamepad: make buttons `Selectable`, set `GuiService.SelectedObject` when a menu opens, and use `NextSelectionUp`, `NextSelectionDown`, `NextSelectionLeft` and `NextSelectionRight` when the automatic navigation guesses wrong.
- Adapt prompts to the device with `UserInputService:GetLastInputType()` and `LastInputTypeChanged`, rather than assuming `TouchEnabled` means phone (touchscreen laptops exist).
- Hide default UI when needed, from a LocalScript: `StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)`.

## 6. Example: HUD with coin counter and buy button

```lua
-- StarterGui/Hud (ScreenGui, ResetOnSpawn = false)
--   CoinsLabel (TextLabel)
--   BuyButton (TextButton) > UIScale
--   HudController (LocalScript): this script
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local gui = script.Parent
local coinsLabel = gui:WaitForChild("CoinsLabel") :: TextLabel
local buyButton = gui:WaitForChild("BuyButton") :: TextButton
local buttonScale = buyButton:WaitForChild("UIScale") :: UIScale
local requestPurchase = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RequestPurchase") :: RemoteEvent

-- The server sets the "Coins" attribute on the Player. The client only displays it.
local function render()
	coinsLabel.Text = `Coins: {player:GetAttribute("Coins") or 0}`
end
player:GetAttributeChangedSignal("Coins"):Connect(render)
render()

local pressTween = TweenService:Create(
	buttonScale,
	TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), -- plays, then reverses
	{ Scale = 0.92 }
)

buyButton.Activated:Connect(function()
	pressTween:Play()
	requestPurchase:FireServer("SpeedUpgrade") -- an intent only: the server checks price and balance
end)
```

## 7. Animation

- Use `TweenService:Create(instance, TweenInfo.new(time, style, direction), goals):Play()` for size, position, transparency and color. Tweening `Size` or `Position` on a child that a layout controls fights the layout, so tween a `UIScale` or an inner frame instead.
- Store the tween and call `:Cancel()` before starting a new one on the same property, or rapid clicks stack up.
- Open and close menus by tweening `Position` from off-screen, or by tweening transparency on a `CanvasGroup`. Also toggle `Visible` so hidden menus don't catch clicks.

## 8. UI in the 3D world

- **BillboardGui** (name tags, health bars above heads): set `Adornee` to a part (or parent it there), use a Scale size so it scales with distance, and set `MaxDistance`. Turn `AlwaysOnTop` off unless it must be seen through walls.
- **SurfaceGui** (screens, signs, leaderboard boards): place it on a part face (`Face`), and use `SizingMode = PixelsPerStud` for consistent text sharpness. For clickable SurfaceGuis, the reliable pattern is to keep the SurfaceGui in `StarterGui` (so each player gets a copy in PlayerGui) with its `Adornee` set to the part. A LocalScript beside it then handles the buttons. LocalScripts don't run in Workspace.
- **ProximityPrompt**: the built-in "press E to interact" prompt, with touch and gamepad support included. Handle `Triggered` on the **server** for gameplay effects. Use `Style = Custom` with `PromptShown` and `PromptHidden` on the client for a custom look.

## 9. Text safety and localization

- Any text one player types that other players will see (pet names, signs, chat-like features, trade notes) must be filtered on the server with `TextService:FilterStringAsync` before it's displayed or saved. This is a Roblox policy requirement, not optional.
- `AutoLocalize` (on by default) plus a `LocalizationTable` translates static strings. Build sentences from translatable templates, not from concatenated fragments.
- Measure text with `TextService:GetTextBoundsAsync` when you need exact sizes.

## 10. Architecture for bigger UIs

- Keep one source of truth (a state table or attributes), and write `render()` functions that redraw from state, rather than many handlers that edit labels independently.
- For large projects, a declarative library helps: React (`react-lua`, the jsdotlua packages), Fusion, or Vide. Pick one per project. Only recommend them when the user's UI is complex or they ask; plain Instances are fine for small games.
- One controller LocalScript or module per screen. Open and close screens through a small UI manager so only one modal is open at a time.

## 11. Common bugs

| Symptom | Fix |
|---|---|
| UI resets or vanishes after dying | `ResetOnSpawn = false` |
| Script edits don't show up | You're editing `StarterGui`, not `PlayerGui` |
| Perfect in Studio, broken on phone | Offset sizes: switch to Scale plus aspect-ratio constraints |
| Button doesn't respond | An invisible frame with `Active = true` (or a higher ZIndex) covers it, the button sits in a `Visible = false` parent, or the handler uses `MouseButton1Click` on touch |
| Text too big or too small | `TextScaled` without a `UITextSizeConstraint` |
| Top of the UI hidden behind the Roblox top bar or notch | Check `ScreenInsets` |
| Clicking UI also fires a game action | Check `gameProcessedEvent` in the input handler |

## 12. How to answer

- Give the Explorer hierarchy the code expects (as in the section 6 example), plus the script.
- Default to Scale sizing, `Activated`, `ResetOnSpawn = false` for persistent UI, and server-validated actions.
- For a shop or purchase button, describe both halves: the client UI and the server handler (`roblox-networking`, `roblox-simulator-economy`).
