---
name: roblox-simulator-economy
description: "Concevoir, équilibrer et implémenter l'économie des jeux Roblox de type simulateur, clicker, idle et tycoon. Couvre la boucle de jeu, monnaies et multiplicateurs, courbes de coût des améliorations, rebirths, pets et œufs avec probabilités pondérées, formatage des nombres et très grands nombres, un module serveur de gain et de dépense, la limitation des clics, game passes, produits développeur et un ProcessReceipt sûr, les règles sur les objets aléatoires payants (PolicyService), gains hors ligne, récompenses quotidiennes, boosts, échanges sécurisés, classements, événements économiques AnalyticsService, et un script de simulation du rythme. Utilise cette skill dès que l'utilisateur crée un simulateur ou un tycoon, parle de prix d'amélioration, formules de rebirth, probabilités d'œufs, multiplicateurs de pets, inflation, « mon jeu est trop lent » ou « trop rapide », de monétisation avec game passes ou produits développeur, ou implémente des achats, même sans dire « économie »."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.3.1"
    tags: [roblox, luau, game-design, economy, monetization, simulator, gamedev]
---

# Économie de simulateur Roblox

Objectif : une boucle de progression gratifiante minute après minute et qui tient des semaines, implémentée de façon qu'aucun exploit, plantage ou double achat ne puisse créer ou effacer de la monnaie.

S'appuie sur `roblox-datastores` (le module `PlayerData`, dont `save` renvoie `true` en cas de succès) et sur `roblox-networking` (remotes validés).

## 1. La boucle

1. **Action** : cliquer, frapper avec un outil, ramasser des orbes, faire éclore.
2. **Monnaie** gagnée grâce à cette action.
3. **Dépense** en multiplicateurs : outils, capacité du sac, pets, zones (de nouveaux lieux aux ressources plus riches).
4. **Rebirth** : remise à zéro de la monnaie et des améliorations contre un multiplicateur permanent, qui accélère la boucle suivante.
5. On recommence, avec de nouvelles zones et de nouveaux paliers de pets pour garder de la fraîcheur.

Chaque couche multiplie celle du dessous. C'est pourquoi les nombres croissent de façon exponentielle, et pourquoi les coûts doivent croître de façon exponentielle eux aussi.

Mets tous les chiffres d'équilibrage dans un seul ModuleScript de configuration partagé (`ReplicatedStorage/Shared/EconomyConfig`), pour que l'interface affiche exactement ce que le serveur facture. Le serveur décide toujours de tout : les clients ne lisent la config que pour l'affichage.

## 2. Formules

| Élément | Formule | Valeurs typiques |
|---|---|---|
| Coût de l'amélioration au niveau n | `base × croissance^n` | croissance de 1,07 à 1,35. Plus elle est haute, plus vite on bute sur des murs, et moins il y a d'achats par run |
| Coût de k niveaux à partir de n | `base × croissance^n × (croissance^k − 1) / (croissance − 1)` | Sert pour « Acheter ×10 » et « Acheter le max » |
| Nombre maximal de niveaux abordables | `floor(log(argent × (croissance − 1) / (base × croissance^n) + 1) / log(croissance))` | |
| Gain par action | `base × Π sur les catégories (1 + Σ des bonus de la catégorie) × mult. de rebirth × mult. de pass` | Additionne dans une catégorie, multiplie entre catégories, sinon les nombres explosent |
| Seuil de rebirth | `seuilDeBase × croissanceSeuil^rebirths` | croissanceSeuil de 2 à 5 |
| Multiplicateur de rebirth | `croissanceRécompense^rebirths` (multiplicatif) | croissanceRécompense un peu sous croissanceSeuil : seuil ×3 et récompense ×2,5 par exemple |

### Garder chaque rebirth intéressant

- **Durée des runs.** Chaque run (de la remise à zéro au rebirth suivant) dure à peu près `croissanceSeuil / croissanceRécompense` fois le précédent, souvent moins grâce aux améliorations rachetées. Vise un rapport entre 1 et 1,3 : les runs restent stables ou s'allongent lentement.
- **Évite la récompense linéaire** (`1 + bonus × rebirths`) face à un seuil exponentiel. Le gain relatif de chaque rebirth s'effondre (×2,5, puis ×1,6, puis ×1,4…) alors que le seuil continue de tripler : c'est un mur. Avec la config d'exemple du script, seuil ×3 et +1,5 par rebirth donnent des runs de 14, 13, 20 puis 33 min. Avec seuil ×3 et récompense ×2,5, ils restent entre 12 et 15 min sur 2 h.
- **Temps de récupération.** Juste après un rebirth, le joueur doit retrouver son revenu d'avant en 1 à 2 min au plus. Si les améliorations perdues valaient ×100 et que le rebirth ne rend que ×2, il refait le chemin pendant de longues minutes et le rebirth ressemble à une punition. Remèdes : une récompense plus forte, garder une partie des améliorations, ou des premiers niveaux moins chers.
- **Très grands nombres.** Une récompense ×2,5 vaut environ 1e20 après 50 rebirths et de l'ordre de 1e80 après 200. Prévois l'affichage abrégé, et un BigNum si le jeu doit tenir des centaines de rebirths (section 3).

### Objectifs de rythme (points de départ à ajuster)

- Premier achat dans les 10 premières secondes environ. Première minute : plusieurs achats.
- Écart médian entre deux achats sous 60 s dans chaque période de la première session, qui augmente lentement ensuite.
- Premier rebirth vers 10 à 20 min dans la première session, puis des runs de durée stable ou en hausse lente (au plus ×1,3 d'un run à l'autre).
- Après un rebirth, revenu d'avant retrouvé en 1 à 2 min au plus.
- Plus de 30 achats par run : ajoute un bouton « Acheter max » (section 4) plutôt que de ralentir le jeu.
- Une nouvelle zone ou un nouveau palier de pets toutes les une ou deux sessions.

Ne devine pas si une courbe atteint ces objectifs. Simule-la avec le script fourni : il fait jouer un joueur « glouton » seconde par seconde et affiche les jalons, l'écart médian entre achats pour chaque période (colonne « écart méd. »), puis un tableau des rebirths (durée de chaque run, nombre d'achats, temps de récupération) :

```bash
python scripts/simulate_pacing.py --example > economy.json   # modifie les chiffres
python scripts/simulate_pacing.py economy.json
```

- De longues périodes avec un grand écart médian signalent des murs de grind : baisse `growth`, ou ajoute un bonus qui ne coûte rien.
- Un écart de 0 s pendant longtemps : si le premier rebirth arrive avant l'objectif, la progression est trop rapide (augmente `growth` ou `base_cost`) ; s'il est dans l'objectif, les achats sont seulement nombreux et petits, et un bouton « Acheter max » suffit.
- Des runs qui s'allongent à chaque rebirth : la récompense ne suit pas le seuil (voir plus haut).
- Récompense du rebirth : `"reward": "multiplicative"` avec `"reward_growth"`, ou `"reward": "linear"` avec `"bonus_per_rebirth"`. Les clés du fichier JSON restent en anglais.
- Le joueur simulé ne met jamais de côté : la première ligne de la sortie le décrit, reprends-la telle quelle dans ta réponse.
- Le script s'arrête avec un message si les nombres approchent la limite des flottants.

Lance le script chaque fois que l'utilisateur demande de l'aide pour équilibrer, et relance-le sur la config finale avant de répondre.

## 3. Très grands nombres et affichage

- Les nombres Luau sont des flottants double précision : environ 1,8e308 au maximum, et les entiers ne sont exacts que jusqu'à 2^53 (environ 9e15). Au-delà, les petites additions disparaissent (`1e17 + 1 == 1e17`). C'est acceptable pour des monnaies d'affichage. Pour des économies qui dépassent 1e308, utilise une représentation mantisse et exposant (un module « BigNum ») partout, y compris dans les sauvegardes.
- Abrège pour l'affichage :

```lua
local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

local function abbreviate(n: number): string
	if n < 1000 then
		return tostring(math.floor(n))
	end
	local tier = math.min(math.floor(math.log10(n) / 3), #SUFFIXES - 1)
	local scaled = math.floor(n / 10 ^ (tier * 3) * 100) / 100 -- tronqué, pour que 999,999K n'affiche jamais « 1000K »
	local text = string.format("%.2f", scaled):gsub("%.?0+$", "")
	return text .. SUFFIXES[tier + 1]
end
```

- `OrderedDataStore` n'accepte que des entiers. Pour un classement des « joueurs les plus riches » avec de très grandes valeurs, stocke un encodage qui préserve l'ordre : `math.floor(math.log10(math.max(value, 1)) * 1e13)`, et décode avec `10 ^ (encoded / 1e13)`.

## 4. Une monnaie sous l'autorité du serveur

Chaque pièce entre ou sort par deux fonctions serveur. Centraliser rend les duplications difficiles, et donne un seul endroit à regarder pour les analytics et le débogage.

```lua
-- ServerScriptService/Services/Economy (ModuleScript)
local AnalyticsService = game:GetService("AnalyticsService")
local PlayerData = require(script.Parent.PlayerData) -- le module de roblox-datastores

local Economy = {}

local function valid(amount: number): boolean
	return typeof(amount) == "number" and amount == amount and amount >= 0 and amount < math.huge
end

local function sync(player: Player, data)
	player:SetAttribute("Coins", data.coins) -- les clients affichent cet attribut
end

local function log(player: Player, flow: Enum.AnalyticsEconomyFlowType, amount: number, balance: number, transactionType: string?, sku: string?)
	if transactionType then
		pcall(AnalyticsService.LogEconomyEvent, AnalyticsService, player, flow, "Coins", amount, balance, transactionType, sku)
	end
end

-- transactionType : par exemple Enum.AnalyticsEconomyTransactionType.Gameplay.Name. Passe nil
-- pour les gains très fréquents (chaque clic) et journalise plutôt un résumé périodique.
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

- La liste des joueurs intégrée affiche un `Folder` nommé `leaderstats` sous le Player (enfants `IntValue`, `NumberValue` ou `StringValue`). Pour les très grands nombres, utilise une `StringValue` contenant `abbreviate(coins)`.
- Achats dans la boutique du jeu : le client déclenche `RequestPurchase("ToolUpgrade")`. Le serveur lit le prix dans la config et le niveau actuel du joueur, appelle `trySpend`, puis augmente le niveau. Le client n'envoie jamais de prix. Limite la fréquence de ce remote comme de tous les autres (`RemoteGuard` dans `roblox-networking`).
- Après un achat important (nouvelle pioche ou outil, pet rare, rebirth), appelle `PlayerData.saveSoon(player)` (`roblox-datastores`) : un crash du serveur ne fera plus perdre jusqu'à 2 minutes de progression.

### Le bouton « Acheter max »

Dès qu'un run demande des dizaines d'achats, un seul clic doit acheter tous les niveaux abordables. Le serveur fait le calcul avec les formules de la section 2 :

```lua
-- Dans le service de boutique (serveur). EconomyConfig.Upgrades[id] = { baseCost, growth, maxLevel? }
-- data.upgrades (dans DEFAULT_DATA) contient le niveau de chaque amélioration.
local function buyMax(player: Player, upgradeId: string): number
	local data = PlayerData.get(player)
	local upgrade = EconomyConfig.Upgrades[upgradeId]
	if not data or not upgrade then
		return 0
	end
	local level = data.upgrades[upgradeId] or 0
	local r, firstCost = upgrade.growth, upgrade.baseCost * upgrade.growth ^ level
	local function costOf(k: number): number -- prix de k niveaux à partir du niveau actuel
		return firstCost * (r ^ k - 1) / (r - 1)
	end
	local k = math.floor(math.log(data.coins * (r - 1) / firstCost + 1) / math.log(r))
	if upgrade.maxLevel then
		k = math.min(k, upgrade.maxLevel - level)
	end
	while k > 0 and costOf(k) > data.coins do
		k -= 1 -- corrige les arrondis des flottants
	end
	if k <= 0 then
		return 0
	end
	if not Economy.trySpend(player, costOf(k), Enum.AnalyticsEconomyTransactionType.Shop.Name, upgradeId) then
		return 0
	end
	data.upgrades[upgradeId] = level + k
	return k
end
```

Le client affiche le nombre de niveaux et le prix total avec les mêmes formules (lues dans `EconomyConfig`), puis envoie seulement l'intention `RequestPurchase(upgradeId, "max")`.

### Les clics

```lua
-- ServerScriptService/ClickServer (Script)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Economy = require(game.ServerScriptService.Services.Economy)

local clickRemote = ReplicatedStorage.Remotes.Click :: RemoteEvent
local MAX_COUNTED_CLICKS_PER_SECOND = 12 -- au-dessus de la vitesse humaine : les auto-clickers gagnent peu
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
	Economy.grant(player, Economy.clickValue(player)) -- clickValue applique la formule de la section 2 aux données serveur
end)
Players.PlayerRemoving:Connect(function(player)
	windows[player] = nil
end)
```

Si le jeu vend un pass d'auto-clic, exécute-le côté serveur (une boucle qui accorde les gains aux possesseurs du pass) au lieu de faire confiance aux clics envoyés par le client.

Objets à ramasser dans le monde (orbes, pièces) : le serveur les fait apparaître, et quand un client en réclame un, le serveur vérifie qu'il existe encore et que le personnage est à quelques studs avant d'accorder le gain.

## 5. Pets et œufs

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

- Tire au sort uniquement côté serveur. Affiche les probabilités de chaque œuf dans l'interface, calculées comme `weight / total`.
- Stocke chaque pet comme un enregistrement avec un identifiant unique (`HttpService:GenerateGUID(false)`), par exemple `{ id = guid, kind = "Dragon", level = 1 }`, pour pouvoir équiper, échanger et supprimer les pets sans ambiguïté.
- Les bonus des pets équipés forment une catégorie de multiplicateur : additionne-les, puis multiplie-les dans le revenu. Limite les emplacements d'équipement, et vends-en davantage via un pass.
- Système de pitié facultatif : garantis un objet rare après N éclosions sans en obtenir, avec un compteur dans les données du joueur.
- **Objets aléatoires payants** (œufs achetés en Robux, directement ou via une monnaie qu'on ne peut obtenir qu'en Robux) : les probabilités doivent être affichées avant l'achat, et certains joueurs n'ont pas légalement le droit de les acheter. Vérifie `PolicyService:GetPolicyInfoForPlayerAsync(player)`. Si `ArePaidRandomItemsRestricted` vaut true, ou si l'appel échoue, masque ou désactive ces achats pour ce joueur. `IsPaidItemTradingAllowed` conditionne l'échange d'objets achetés en Robux. Dis à l'utilisateur de revérifier les règles actuelles de Roblox, car elles évoluent.

## 6. Monétisation en Robux

### Game passes (achat unique et permanent : pièces ×2, auto-clic, emplacements de pets supplémentaires)

- À l'arrivée du joueur, vérifie `MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)` dans un `pcall`, et garde le résultat en cache par joueur. Ne mets pas les échecs en cache : réessaie plus tard.
- Propose l'achat avec `PromptGamePassPurchase(player, passId)`. Sur `PromptGamePassPurchaseFinished(player, passId, purchased)`, passe le cache à `true` pour que l'avantage s'applique immédiatement.

### Produits développeur (consommables : packs de monnaie, boosts, œufs)

Il ne peut exister qu'un seul callback `ProcessReceipt` par serveur : définis-le dans un seul script. Roblox renvoie un reçu tant que tu ne réponds pas `PurchaseGranted`, donc le handler doit être **idempotent** (ne jamais accorder deux fois) et ne confirmer **qu'une fois l'achat sauvegardé**.

```lua
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PlayerData = require(game.ServerScriptService.Services.PlayerData)

local purchaseGranted = game.ReplicatedStorage.Remotes.PurchaseGranted :: RemoteEvent -- retour visuel au joueur
local PURCHASE_HISTORY_SIZE = 100

local PRODUCTS: { [number]: (Player, any) -> () } = {
	[123456789] = function(_player, data) data.coins += 10_000 end, -- remplace par tes vrais ID de produits
	[987654321] = function(_player, data) data.boostExpiresAt = math.max(data.boostExpiresAt or 0, os.time()) + 15 * 60 end,
}

-- Garde seulement les reçus les plus récents : les données ne grossissent pas sans fin. Roblox ne renvoie
-- un reçu que tant qu'il n'a pas été confirmé, et un tel reçu fait forcément partie des plus récents.
local function trimPurchaseIds(data)
	local entries = {}
	for id, time in data.purchaseIds do
		table.insert(entries, { id = id, time = time })
	end
	if #entries <= PURCHASE_HISTORY_SIZE then
		return
	end
	table.sort(entries, function(a, b)
		return a.time > b.time
	end)
	for i = PURCHASE_HISTORY_SIZE + 1, #entries do
		data.purchaseIds[entries[i].id] = nil
	end
end

-- Roblox appelle souvent ProcessReceipt dès l'arrivée du joueur, avant la fin du chargement de ses données :
-- on attend un peu au lieu de reporter tout de suite l'achat.
local function waitForData(player: Player, timeout: number)
	local deadline = os.clock() + timeout
	local data = PlayerData.get(player)
	while not data and player.Parent and os.clock() < deadline do
		task.wait(0.5)
		data = PlayerData.get(player)
	end
	return data
end

MarketplaceService.ProcessReceipt = function(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local data = player and waitForData(player, 15)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- réessayé plus tard, par exemple à sa prochaine connexion
	end

	if not data.purchaseIds[receipt.PurchaseId] then
		local grant = PRODUCTS[receipt.ProductId]
		if not grant then
			warn("Produit inconnu", receipt.ProductId)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		grant(player, data)
		data.purchaseIds[receipt.PurchaseId] = os.time()
		trimPurchaseIds(data)
		player:SetAttribute("Coins", data.coins)
	end

	-- Sauvegarder avant de confirmer. Si la sauvegarde échoue, Roblox renvoie le reçu,
	-- et la vérification de purchaseIds ci-dessus empêche un second gain.
	if PlayerData.save(player) then
		purchaseGranted:FireClient(player, receipt.ProductId) -- le client affiche « Merci ! +10 000 pièces »
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end
```

- **Retour au joueur.** Confirme l'achat avec le remote `PurchaseGranted`, déclenché seulement après la sauvegarde. L'événement `MarketplaceService.PromptProductPurchaseFinished` (fenêtre d'achat fermée) ne sert qu'à l'interface, par exemple retirer un indicateur d'attente si le joueur annule : il ne prouve pas que l'achat a été accordé.
- **ProfileStore.** Pour un jeu en production, propose ProfileStore (`roblox-datastores`, section 6) plutôt qu'un verrou écrit à la main. Le principe du handler reste le même ; suis l'exemple de produits développeur de la documentation de ProfileStore pour attendre la sauvegarde avant de confirmer.
- Dans Studio, les achats de test sont gratuits et exécutent quand même ce code : teste chaque produit avant la sortie.
- Autres revenus : les Premium Payouts (temps de jeu des abonnés Premium, sans code à écrire ; avantages réservés aux Premium via `player.MembershipType` en option), les serveurs privés, et les abonnements si l'expérience y est éligible.
- Reste honnête : montre ce que donne un achat avant de le proposer, évite la fausse rareté et le pay-to-win en PvP direct. C'est meilleur pour la rétention et cela garde le jeu dans les règles de Roblox.

## 7. Récompenses liées au temps (toujours à l'heure du serveur)

- **Gains hors ligne** à l'arrivée : `elapsed = math.clamp(os.time() - data.lastSeen, 0, OFFLINE_CAP_SECONDS)`, puis accorde `elapsed × passiveIncome × OFFLINE_RATE` (par exemple un taux de 50 %, plafonné à 8 h). Mets à jour `data.lastSeen` à chaque sauvegarde.
- **Récompense quotidienne ou série** : `local today = os.time() // 86400` (le jour UTC). Réclamable si `data.lastClaimDay < today`. La série continue si `data.lastClaimDay == today - 1`, sinon elle repart à 1.
- **Boosts** : stocke un horodatage d'expiration (`boostExpiresAt`). Le boost est actif tant que `os.time() < boostExpiresAt`. Un horodatage continue de s'écouler quand le joueur est hors ligne. Si les boosts ne doivent s'écouler qu'en jeu, stocke plutôt `boostSecondsLeft` et décrémente-le côté serveur, et précise quel comportement le jeu applique.
- N'accepte jamais d'heures ou de durées venant du client.

## 8. Puits de monnaie et inflation

La monnaie gonfle aussi vite que les multiplicateurs, donc les puits (ce qui retire de la monnaie) doivent suivre : améliorations à prix exponentiel, œufs dont le prix dépend du palier de la zone, remises à zéro des rebirths (le plus gros puits), boosts consommables et taxes sur les échanges. Si les joueurs avancés accumulent de la monnaie sans rien à acheter, ajoute un nouveau palier de puits, pas un nombre plus grand sur le même.

## 9. Des échanges sécurisés

- Utilise une session d'échange gérée par le serveur : les deux joueurs ajoutent des objets, et **toute** modification annule les deux confirmations. Lance un court compte à rebours une fois que les deux ont confirmé.
- Au moment de l'exécution, revérifie côté serveur que les deux joueurs possèdent toujours chaque objet, puis échange les deux côtés en une seule étape ininterrompue (aucun yield entre le retrait et l'ajout), puis sauvegarde les deux joueurs.
- Utilise des données avec verrou de session (ProfileStore ou le verrou de `roblox-datastores`), sinon un objet peut être dupliqué en se reconnectant pendant une sauvegarde.
- Journalise chaque échange (ID des joueurs, ID des objets, heure) pour pouvoir enquêter sur les duplications. N'autorise pas les échanges entre serveurs, sauf si tu es prêt à affronter un problème de cohérence bien plus difficile.
- Vérifie `IsPaidItemTradingAllowed` pour les objets achetés en Robux (section 5).

## 10. Analytics

- `AnalyticsService:LogEconomyEvent` : journalise les entrées et sorties de monnaie avec un type de transaction (par exemple `Enum.AnalyticsEconomyTransactionType.Shop.Name`) et un SKU d'objet. Cela alimente le tableau de bord Economy du Creator Hub. Journalise des résumés agrégés plutôt qu'un événement par clic.
- Utilise `LogOnboardingFunnelStepEvent` pour l'entonnoir de la première session (arrivée, premier clic, première amélioration, premier œuf, premier rebirth) et `LogFunnelStepEvent` pour les entonnoirs de boutique. Les signatures exactes sont dans la Creator Documentation.
- Compare l'entonnoir avec les temps de jalons prévus par le simulateur. Un gros écart signale en général un problème d'ergonomie, pas d'équilibrage.

## 11. Comment répondre

- Questions de design : donne des formules avec des chiffres de départ concrets, fixe les objectifs de rythme **avant** de proposer les chiffres, et vérifie-les avec `scripts/simulate_pacing.py`.
- Quand tu as utilisé le simulateur, mets dans ta réponse la config JSON utilisée et les lignes clés du résultat (jalons, tableau des rebirths). L'utilisateur n'a pas le script : ne le renvoie jamais vers `simulate_pacing.py` comme s'il l'avait. S'il veut refaire les calculs, joins le script complet (un seul fichier Python, bibliothèque standard).
- Décris le joueur simulé exactement comme le script le simule (la première ligne de sa sortie), et donne les chiffres de la dernière simulation, faite sur la config finale, pas ceux d'une version intermédiaire. Si un objectif n'est pas atteint, dis-le.
- Vérifie la boucle de rebirth : runs de durée stable, récupération courte, et un bouton « Acheter max » si un run dépasse 30 achats.
- Si le jeu est déjà en ligne, dis comment traiter les sauvegardes existantes (niveaux et monnaie gagnés avec l'ancienne courbe) : conversion dans `migrate` (`roblox-datastores`) ou compensation annoncée aux joueurs.
- Questions d'implémentation : fais passer chaque changement de monnaie par `Economy.grant` et `Economy.trySpend` côté serveur, et chaque gain en Robux par un `ProcessReceipt` idempotent qui sauvegarde avant de confirmer, garde un historique de reçus borné et prévient le joueur. Recommande ProfileStore pour la sauvegarde d'un jeu en production, et donne le module `PlayerData` de `roblox-datastores` comme alternative sans dépendance.
- Mentionne les règles (affichage des probabilités, vérifications PolicyService, filtrage du texte pour les noms de pets) dès qu'une fonctionnalité touche aux objets aléatoires payants, aux échanges ou au texte saisi par les joueurs.
