---
name: roblox-simulator-economy
description: "Design, balance and implement the economy of Roblox simulator, clicker, idle and tycoon games. Covers the core loop, currencies and multipliers, upgrade cost curves, rebirths, pets and eggs with weighted odds, number formatting and huge numbers, a server-authoritative grant and spend module, click rate limiting, game passes, developer products and a safe ProcessReceipt, paid random item policy (PolicyService), offline earnings, daily rewards, boosts, trading safety, leaderboards, AnalyticsService economy events, and a pacing simulator script for balancing. Use this skill whenever the user makes a simulator or tycoon, asks about upgrade prices, rebirth formulas, egg odds, pet multipliers, currency inflation, \"my game is too grindy\" or \"too fast\", monetizing with game passes or developer products, or implementing purchases, even if they never say \"economy\"."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.1.0"
    tags: [roblox, luau, game-design, economy, monetization, simulator, gamedev]
---

# Roblox Simulator Economy

Goal: a progression loop that feels rewarding minute to minute and lasts for weeks, implemented so that no exploit, crash or double purchase can mint or delete currency.

Builds on `roblox-datastores` (the `PlayerData` module, whose `save` returns `true` on success) and `roblox-networking` (validated remotes).

## 1. The loop

1. **Action**: click, swing a tool, collect orbs, hatch.
2. **Currency** from that action.
3. **Spend** on multipliers: tools, backpack capacity, pets, zones (new areas with richer resources).
4. **Rebirth**: reset currency and upgrades for a permanent multiplier, which makes the next loop faster.
5. Repeat, with new zones and pet tiers keeping it fresh.

Each layer multiplies the one below it. That's why numbers grow exponentially, and why costs must grow exponentially too.

Put every balance number in one shared config ModuleScript (`ReplicatedStorage/Shared/EconomyConfig`), so the UI shows exactly what the server charges. The server still decides everything: clients only read the config for display.

## 2. Formulas

| Thing | Formula | Typical values |
|---|---|---|
| Upgrade cost at level n | `base × growth^n` | growth 1.07 to 1.25. Higher means hitting walls sooner |
| Cost of buying k levels from n | `base × growth^n × (growth^k − 1) / (growth − 1)` | Powers "Buy ×10" and "Buy max" |
| Max affordable levels | `floor(log(money × (growth − 1) / (base × growth^n) + 1) / log(growth))` | |
| Income per action | `base × Π over categories (1 + Σ bonuses in that category) × rebirth mult × pass mult` | Add within a category, multiply across categories, or the numbers explode |
| Rebirth requirement | `baseReq × reqGrowth^rebirths` | reqGrowth 2 to 5 |
| Rebirth reward | `1 + bonus × rebirths` (linear), or a slow power | Exponential requirement against a sub-exponential reward is what stretches pacing |

### Pacing targets (starting points to tune)

- First purchase within about 10 s of joining. First minute: several purchases.
- Median gap between purchases of 10 to 60 s in the first session, rising slowly afterwards.
- First rebirth roughly 10 to 30 min into the first session.
- A new zone or pet tier every session or two.

Don't guess whether a curve hits these targets. Simulate it with the bundled script, which runs a greedy player second by second and prints milestones and the median wait between purchases per time window:

```bash
python scripts/simulate_pacing.py --example > economy.json   # edit the numbers
python scripts/simulate_pacing.py economy.json
```

Long stretches with a large median gap mean grind walls (lower `growth`, or add a sink-free bonus). Many purchases with a gap of 0 s for long periods means it's too fast (raise `growth` or `base_cost`). Offer to run it whenever the user asks for balancing help.

## 3. Big numbers and display

- Luau numbers are doubles: about 1.8e308 maximum, and integers are exact only up to 2^53 (about 9e15). Beyond that, small additions vanish (`1e17 + 1 == 1e17`). That's fine for display-scale currencies. For economies past 1e308, use a mantissa and exponent representation (a "BigNum" module) everywhere, including in saves.
- Abbreviate for display:

```lua
local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

local function abbreviate(n: number): string
	if n < 1000 then
		return tostring(math.floor(n))
	end
	local tier = math.min(math.floor(math.log10(n) / 3), #SUFFIXES - 1)
	local scaled = math.floor(n / 10 ^ (tier * 3) * 100) / 100 -- truncate, so 999.999K never shows "1000K"
	local text = string.format("%.2f", scaled):gsub("%.?0+$", "")
	return text .. SUFFIXES[tier + 1]
end
```

- `OrderedDataStore` only takes integers. For a "richest players" leaderboard with huge values, store an order-preserving encoding: `math.floor(math.log10(math.max(value, 1)) * 1e13)`, and decode with `10 ^ (encoded / 1e13)`.

## 4. Server-authoritative currency

Every coin enters or leaves through two server functions. Centralizing this makes dupes hard, and gives analytics and debugging one place to look.

```lua
-- ServerScriptService/Services/Economy (ModuleScript)
local AnalyticsService = game:GetService("AnalyticsService")
local PlayerData = require(script.Parent.PlayerData) -- the roblox-datastores module

local Economy = {}

local function valid(amount: number): boolean
	return typeof(amount) == "number" and amount == amount and amount >= 0 and amount < math.huge
end

local function sync(player: Player, data)
	player:SetAttribute("Coins", data.coins) -- clients render from this attribute
end

local function log(player: Player, flow: Enum.AnalyticsEconomyFlowType, amount: number, balance: number, transactionType: string?, sku: string?)
	if transactionType then
		pcall(AnalyticsService.LogEconomyEvent, AnalyticsService, player, flow, "Coins", amount, balance, transactionType, sku)
	end
end

-- transactionType: e.g. Enum.AnalyticsEconomyTransactionType.Gameplay.Name. Pass nil for
-- very frequent grants (every click) and log a periodic summary instead.
function Economy.grant(player: Player, amount: number, transactionType: string?): boolean
	local data = PlayerData.get(player)
	if not data or not valid(amount) then
		return false
	end
	data.coins += amount
	sync(player, data)
	log(player, Enum.AnalyticsEconomyFlowType.Source, amount, data.coins, transactionType)
	return true
end

function Economy.trySpend(player: Player, amount: number, transactionType: string, sku: string?): boolean
	local data = PlayerData.get(player)
	if not data or not valid(amount) or data.coins < amount then
		return false
	end
	data.coins -= amount
	sync(player, data)
	log(player, Enum.AnalyticsEconomyFlowType.Sink, amount, data.coins, transactionType, sku)
	return true
end

return Economy
```

- The built-in player list shows a `Folder` named `leaderstats` under the Player (`IntValue`, `NumberValue` or `StringValue` children). For huge numbers, use a `StringValue` holding `abbreviate(coins)`.
- Purchases from the in-game shop: the client fires `RequestPurchase("ToolUpgrade")`. The server looks up the price from config and the player's current level, calls `trySpend`, then increments the level. The client never sends a price.

### Clicks

```lua
-- ServerScriptService/ClickServer (Script)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Economy = require(game.ServerScriptService.Services.Economy)

local clickRemote = ReplicatedStorage.Remotes.Click :: RemoteEvent
local MAX_COUNTED_CLICKS_PER_SECOND = 12 -- above human speed, so auto-clickers gain little
local windows: { [Player]: { start: number, count: number } } = {}

clickRemote.OnServerEvent:Connect(function(player)
	local now = os.clock()
	local w = windows[player]
	if not w or now - w.start >= 1 then
		w = { start = now, count = 0 }
		windows[player] = w
	end
	if w.count >= MAX_COUNTED_CLICKS_PER_SECOND then
		return
	end
	w.count += 1
	Economy.grant(player, Economy.clickValue(player)) -- clickValue computes the formula in section 2 from server data
end)
Players.PlayerRemoving:Connect(function(player)
	windows[player] = nil
end)
```

If the game sells an auto-clicker pass, run it on the server (a loop granting for pass owners) instead of trusting client-fired clicks.

World pickups (orbs, coins): the server spawns them, and when a client claims one, the server checks that it still exists and that the character is within a few studs of it before granting.

## 5. Pets and eggs

```lua
local rng = Random.new()

-- odds = { { id = "Dog", weight = 60 }, { id = "Cat", weight = 35 }, { id = "Dragon", weight = 5 } }
local function rollEgg(odds): string
	local total = 0
	for _, entry in odds do
		total += entry.weight
	end
	local roll = rng:NextNumber() * total
	for _, entry in odds do
		roll -= entry.weight
		if roll <= 0 then
			return entry.id
		end
	end
	return odds[#odds].id
end
```

- Roll on the server only. Show every egg's odds in the UI, computed as `weight / total`.
- Store each pet as a record with a unique ID (`HttpService:GenerateGUID(false)`), for example `{ id = guid, kind = "Dragon", level = 1 }`, so pets can be equipped, traded and deleted unambiguously.
- Equipped pet bonuses are one multiplier category: sum them, then multiply into income. Cap equip slots, and sell more as a pass.
- Optional pity: guarantee a rare after N hatches without one, tracked in player data.
- **Paid random items** (eggs bought with Robux, directly or through a currency only purchasable with Robux) must show odds before purchase, and some players can't legally buy them. Check `PolicyService:GetPolicyInfoForPlayerAsync(player)`. If `ArePaidRandomItemsRestricted` is true, or the call fails, hide or disable those purchases for that player. `IsPaidItemTradingAllowed` gates trading items bought with Robux. Tell the user to re-check the current Roblox policies, since these rules change.

## 6. Robux monetization

### Game passes (one-time, permanent: 2x coins, auto-click, extra pet slots)

- On join, check `MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)` inside `pcall`, and cache the result per player. Don't cache failures; retry later.
- Prompt with `PromptGamePassPurchase(player, passId)`. On `PromptGamePassPurchaseFinished(player, passId, purchased)`, set the cache to `true` so the perk applies immediately.

### Developer products (consumable: currency packs, boosts, eggs)

Only one `ProcessReceipt` callback can exist per server: set it in exactly one script. Roblox keeps re-sending a receipt until you return `PurchaseGranted`, so the handler must be **idempotent** (never grant twice) and must only confirm **after the grant is saved**.

```lua
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PlayerData = require(game.ServerScriptService.Services.PlayerData)

local PRODUCTS: { [number]: (Player, any) -> () } = {
	[123456789] = function(_player, data) data.coins += 10_000 end, -- replace with your real product IDs
	[987654321] = function(_player, data) data.boostExpiresAt = math.max(data.boostExpiresAt or 0, os.time()) + 15 * 60 end,
}

MarketplaceService.ProcessReceipt = function(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local data = player and PlayerData.get(player)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- retried when they're back and loaded
	end

	if not data.purchaseIds[receipt.PurchaseId] then
		local grant = PRODUCTS[receipt.ProductId]
		if not grant then
			warn("Unknown product", receipt.ProductId)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		grant(player, data)
		data.purchaseIds[receipt.PurchaseId] = os.time()
		player:SetAttribute("Coins", data.coins)
	end

	-- Persist before confirming. If this save fails, Roblox retries the receipt, and the
	-- purchaseIds check above stops a second grant.
	if PlayerData.save(player) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end
```

- Trim `purchaseIds` to the most recent ~100 entries during saves, so player data doesn't grow forever.
- Studio test purchases are free and still exercise this code, so test every product before release.
- Other income: Premium Payouts (engagement time from Premium subscribers, with no code needed; optional Premium-only perks via `player.MembershipType`), private servers, and subscriptions where the experience is eligible.
- Keep it fair: show what a purchase gives before the prompt, avoid fake scarcity, and avoid pay-to-win in head-to-head PvP. It's better for retention and keeps the game within Roblox's rules.

## 7. Time-based rewards (always on server time)

- **Offline earnings** on join: `elapsed = math.clamp(os.time() - data.lastSeen, 0, OFFLINE_CAP_SECONDS)`, then grant `elapsed × passiveIncome × OFFLINE_RATE` (for example a 50% rate, capped at 8 h). Update `data.lastSeen` on every save.
- **Daily reward or streak**: `local today = os.time() // 86400` (the UTC day). Claimable if `data.lastClaimDay < today`. The streak continues if `data.lastClaimDay == today - 1`, otherwise it resets to 1.
- **Boosts**: store an expiry timestamp (`boostExpiresAt`). It's active while `os.time() < boostExpiresAt`. A timestamp keeps counting down while the player is offline. If boosts should only tick while playing, store `boostSecondsLeft` and decrement it on the server instead, and say which behavior the game has.
- Never accept times or durations from the client.

## 8. Sinks and inflation

Currency inflates as fast as multipliers grow, so sinks have to scale with it: exponentially priced upgrades, eggs priced per zone tier, rebirth resets (the biggest sink), consumable boosts, and taxes on trades. If late-game players sit on currency with nothing to buy, add a new sink tier, not a bigger number on the same one.

## 9. Trading safely

- Use a server-mediated trade session: both players add items, and **any** change clears both confirmations. Run a short countdown after both confirm.
- At execution, re-validate on the server that both players still own every item, then swap both sides in one uninterrupted step (no yields between removing and adding), then save both players.
- Use session-locked data (ProfileStore or the lock in `roblox-datastores`), or an item can be duplicated by rejoining during a save.
- Log every trade (player IDs, item IDs, time) so dupes can be investigated. Don't allow cross-server trading unless you're ready for a much harder consistency problem.
- Check `IsPaidItemTradingAllowed` for items bought with Robux (section 5).

## 10. Analytics

- `AnalyticsService:LogEconomyEvent`: log sources and sinks with a transaction type (for example `Enum.AnalyticsEconomyTransactionType.Shop.Name`) and an item SKU. It feeds the Economy dashboard in Creator Hub. Log aggregated summaries instead of one event per click.
- Use `LogOnboardingFunnelStepEvent` for the first-session funnel (joined, first click, first upgrade, first egg, first rebirth) and `LogFunnelStepEvent` for shop funnels. Exact signatures are in the Creator Docs.
- Compare the funnel with the simulator's predicted milestone times. A big gap usually means a UX problem, not a balance problem.

## 11. How to answer

- Design questions: give formulas with concrete starting numbers, and offer to run `scripts/simulate_pacing.py` on them.
- Implementation questions: route every currency change through `Economy.grant` and `Economy.trySpend` on the server, and every Robux grant through an idempotent `ProcessReceipt` that saves before confirming.
- Mention the policy points (odds disclosure, PolicyService checks, text filtering for pet names) whenever the feature touches paid random items, trading or player-entered text.
