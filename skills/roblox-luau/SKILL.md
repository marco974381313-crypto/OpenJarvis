---
name: roblox-luau
description: "Écrire, relire et déboguer du code Luau pour des expériences Roblox. Couvre le Luau moderne et idiomatique (annotations de type, --!strict, bibliothèque task, interpolation de chaînes, itération généralisée), l'emplacement de chaque type de script, les patterns ModuleScript et POO, le nettoyage des connexions, les appels bloquants et la gestion d'erreurs, les performances, et la signification des erreurs courantes. Utilise cette skill dès que l'utilisateur écrit, colle ou pose une question sur un Script, LocalScript ou ModuleScript Roblox, mentionne game:GetService, Instance.new, task.wait, WaitForChild ou « Luau », ou corrige une erreur de script Roblox, même s'il dit juste « Lua » ou « mon script Roblox »."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.2.0"
    tags: [roblox, luau, gamedev, scripting]
---

# Luau pour Roblox

Objectif : produire du code qu'un développeur Roblox peut coller dans Studio et qui marche du premier coup, au bon endroit, sans API dépréciée ni fuite cachée.

Skills liées : `roblox-networking` (remotes, confiance client/serveur), `roblox-datastores` (sauvegarde), `roblox-ui`, `roblox-physics`, `roblox-characters`, `roblox-studio-workflow`, `roblox-simulator-economy`.

Les noms de menus de Studio sont donnés tels qu'ils apparaissent dans l'interface en anglais.

## 1. Savoir où le code s'exécute avant de l'écrire

La plupart des bugs « mon script ne fait rien » viennent d'un code correct placé dans le mauvais conteneur. Indique toujours à l'utilisateur le type de script et son emplacement exact dans l'Explorer.

| Type de script | S'exécute sur | À placer dans |
|---|---|---|
| `Script` | Le serveur | `ServerScriptService` (de préférence), ou dans un modèle du Workspace |
| `LocalScript` | Le client du joueur | `StarterPlayer.StarterPlayerScripts` (une fois par session), `StarterPlayer.StarterCharacterScripts` (relancé à chaque apparition), `StarterGui` (dans un ScreenGui), `ReplicatedFirst` (écrans de chargement), ou un Tool |
| `ModuleScript` | Celui qui le `require` | `ReplicatedStorage` (partagé), `ServerScriptService` / `ServerStorage` (serveur uniquement) |

- Un `LocalScript` dans le `Workspace` ou dans `ServerScriptService` ne s'exécute jamais. Un `Script` qui lit `Players.LocalPlayer` obtient `nil`.
- `Script.RunContext` (`Server` / `Client`) permet à un `Script` de s'exécuter depuis n'importe quel conteneur, par exemple `ReplicatedStorage`. `Legacy` (la valeur par défaut) garde les règles classiques ci-dessus.
- Un ModuleScript s'exécute une fois par machine virtuelle Luau et met en cache sa valeur de retour. Le serveur et chaque client ont leur propre copie : l'état d'un module n'est jamais partagé entre eux. Chaque Actor a aussi sa propre copie.

## 2. Les réflexes du Luau moderne

| Préférer | Plutôt que | Pourquoi |
|---|---|---|
| `task.wait(s)`, `task.spawn(f, ...)`, `task.defer(f)`, `task.delay(s, f)`, `task.cancel(thread)` | `wait`, `spawn`, `delay` | Les anciennes fonctions globales sont dépréciées, bridées et imprécises |
| `` `Pièces : {coins}` `` | `"Pièces : " .. coins` | L'interpolation est plus lisible et appelle `tostring` pour toi |
| `x += 1`, `s ..= "!"` | `x = x + 1` | Affectation composée |
| `if cond then a else b` (expression) | `cond and a or b` | L'idiome `and/or` casse silencieusement quand `a` vaut `false` ou `nil` |
| `for k, v in tbl do` | `pairs(tbl)` / `ipairs(tbl)` | Itération généralisée ; les tableaux restent parcourus dans l'ordre |
| `continue` | des `if` imbriqués | Disponible dans les boucles Luau |
| `a // b` | `math.floor(a / b)` | Opérateur de division entière |
| `game:GetService("Players")` | `game.Players` | Marche même si le service est renommé ou pas encore créé |
| `local p = Instance.new("Part")` ... propriétés ... `p.Parent = workspace` en dernier | `Instance.new("Part", workspace)` | Définir le parent en premier réplique et déclenche des événements de changement pour chaque propriété écrite ensuite |
| `Animator:LoadAnimation(anim)` | `Humanoid:LoadAnimation` | Déprécié |
| `model:PivotTo(cf)` / `model:GetPivot()` | `SetPrimaryPartCFrame` | Déprécié |
| `workspace:Raycast(origin, dir, params)` | `workspace:FindPartOnRay` | Déprécié |
| `RaycastFilterType.Exclude` / `Include` | `Blacklist` / `Whitelist` | Renommés |
| `signal:Once(fn)` | se connecter puis se déconnecter dans le handler | Intégré |

## 3. Les types

Mets `--!strict` en haut des nouveaux ModuleScripts. Annote les signatures des fonctions publiques et la forme des données exportées : la Script Analysis de Studio détecte alors les erreurs avant même le test en jeu.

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

- `T?` signifie `T | nil`. `::` force un type : `gui:WaitForChild("Coins") :: TextLabel`.
- `typeof(v)` connaît les types Roblox (`"Vector3"`, `"Instance"`, `"CFrame"`). `type(v)` répond `"userdata"` pour tous.
- Utilise `inst:IsA("BasePart")` pour tester une classe : cela respecte l'héritage. Comparer `ClassName` ne le fait pas.

## 4. Pattern de module et de classe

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

On définit avec `.` et un `self` explicite, et on appelle avec `:` (`cd:tryUse()`). Appeler une méthode avec `.` au lieu de `:` est une cause fréquente de « attempt to index nil ».

Pour les jeux plus gros, une organisation courante est un `Script` d'amorçage côté serveur et un `LocalScript` d'amorçage côté client, qui chargent chacun un dossier de modules (des « services » côté serveur, des « controllers » côté client). Propose-la dès qu'il y a plus de quelques scripts, sans l'imposer aux petits projets.

## 5. Connexions, nettoyage et fuites de mémoire

- Chaque `:Connect` renvoie une `RBXScriptConnection`. Détruire une Instance déconnecte les connexions à ses propres événements. Les connexions à des signaux qui durent (`RunService.Heartbeat`, `Players.PlayerAdded`, les événements d'un autre objet) restent actives jusqu'à ce que tu les déconnectes, avec tout ce que leurs closures capturent.
- Range l'état par joueur dans des tables indexées par `Player`, et vide l'entrée dans `Players.PlayerRemoving`.
- Regroupe les connexions pour tout nettoyer d'un seul appel. Les bibliothèques de la communauté (Trove, Janitor, Maid) font la même chose.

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

- Remplace les boucles de surveillance (`while true do task.wait() ... end`) par des événements : `GetPropertyChangedSignal`, `GetAttributeChangedSignal`, `CollectionService:GetInstanceAddedSignal(tag)`, `ChildAdded`.
- Traite aussi ce qui existe déjà au moment de la connexion : parcours une fois `Players:GetPlayers()` (ou `CollectionService:GetTagged(tag)`), puis connecte-toi au signal d'ajout.

## 6. Appels bloquants et erreurs

- Tout ce qui finit par `Async`, ainsi que `WaitForChild`, `task.wait` et `InvokeServer`, bloque (yield). Ne bloque pas dans les callbacks qui l'interdisent : la fonction de transformation d'`UpdateAsync`, les comparateurs de `table.sort` et les métaméthodes.
- Entoure de `pcall` les appels qui peuvent échouer pour des raisons extérieures à ton code (DataStores, HTTP, MarketplaceService, Teleport, `ComputeAsync`), et réessaie avec un délai croissant quand c'est pertinent. N'entoure pas la logique ordinaire de `pcall` : cela cache de vrais bugs.
- `WaitForChild(name)` sans délai maximal affiche « Infinite yield possible » au bout de 5 secondes et attend pour toujours. `WaitForChild(name, 10)` renvoie `nil` au bout de 10 secondes : gère ce `nil`.
- `error(msg, 2)` attribue l'erreur à l'appelant. `assert(cond, msg)` convient aux erreurs de programmation.

### `.`, `FindFirstChild` ou `WaitForChild` ?

- **Serveur**, objet placé dans Studio : `workspace.Map.Spawn` suffit, puisqu'il existe avant le lancement des scripts.
- **Client**, tout ce que le serveur réplique (contenu de ReplicatedStorage, le personnage, les enfants de PlayerGui, le Workspace) : `WaitForChild`. L'ordre de réplication n'est pas garanti.
- **StreamingEnabled** (activé par défaut dans les nouveaux places) : les pièces éloignées du Workspace peuvent ne jamais exister sur le client. Ne les attends pas indéfiniment avec `WaitForChild`. Utilise des tags avec `CollectionService:GetInstanceAddedSignal`, ou vois `roblox-networking`.
- Quand l'absence est un état normal, utilise `FindFirstChild` et teste `nil`.

## 7. Tables et nombres

- Les tableaux commencent à 1. `#t` n'est pas fiable sur un tableau à trous. `table.remove` décale les éléments : parcours à l'envers quand tu supprimes dans une boucle.
- Les tables mixtes (partie tableau et clés texte ensemble), les clés de dictionnaire non textuelles et les tableaux à trous perdent des données quand on les envoie par un remote ou qu'on les sauvegarde dans un DataStore.
- `table.freeze(config)` pour les constantes. `table.clone(t)` fait une copie superficielle.
- Les nombres sont des flottants double précision : les entiers sont exacts jusqu'à 2^53, environ 9e15. Teste NaN avec `x ~= x`.

## 8. Performances

Mesure d'abord, avec le MicroProfiler ou le Script Profiler (voir `roblox-studio-workflow`), puis :

- Garde les services et les références très utilisées dans des variables locales en haut du script.
- Recycle les Instances créées et détruites souvent (projectiles, effets) au lieu de faire `Instance.new` et `Destroy` à chaque image.
- Utilise des événements plutôt que des vérifications à chaque image, et des requêtes spatiales périodiques plutôt que des milliers de handlers `Touched`.
- Pour du code Luau pur gourmand en calcul, la génération de code natif (`--!native` en haut du script, ou `@native` sur une fonction) peut aider. Mesure le gain.
- Pour du travail lourd parallélisable, utilise le Parallel Luau : des scripts sous des instances `Actor` avec `task.desynchronize()` et `task.synchronize()`. La plupart des écritures sur les Instances doivent se faire dans la phase synchronisée.
- Utilise la bibliothèque `buffer` pour des données binaires compactes, par exemple des messages réseau.

## 9. Lire les erreurs courantes

| Erreur | Cause habituelle |
|---|---|
| `attempt to index nil with 'X'` | Objet pas encore chargé (utilise `WaitForChild`), personnage pas encore apparu, mauvais chemin, `FindFirstChild` a renvoyé `nil`, ou `.` utilisé au lieu de `:` |
| `Infinite yield possible on 'A:WaitForChild("B")'` | Faute de frappe (les noms sont sensibles à la casse), objet qui n'existe que sur le serveur (`ServerStorage`), ou objet retiré par le streaming |
| `X is not a valid member of Y` | Faute de frappe, mauvais parent, ou pas encore répliqué |
| `attempt to perform arithmetic (add) on nil` | Données non initialisées : leaderstats pas créés, ou valeur par défaut manquante |
| `Script timeout: exhausted allowed execution time` | Une boucle sans yield |
| `attempt to call a nil value (method 'Foo')` | Faute dans le nom de la méthode, ou le module n'a pas renvoyé sa table |
| `Requested module experienced an error while loading` | Le module requis a lui-même levé une erreur : lis l'erreur affichée juste avant |
| Un LocalScript ne fait rien, sans erreur | Mauvais conteneur (voir section 1) |

## 10. Comment répondre

- Donne des scripts complets et exécutables, pas des fragments, sauf si l'utilisateur demande un extrait. Indique le type et l'emplacement du script, par exemple « Script dans ServerScriptService nommé `ShopServer` ».
- Indente avec des tabulations (le réglage par défaut de Studio). Nomme les variables en `camelCase`, les modules en `PascalCase` et les constantes en `UPPER_SNAKE`. Les commentaires peuvent être dans la langue de l'utilisateur.
- Signale tout réglage de Studio dont le code a besoin : API Services pour les DataStores, HTTP Requests pour HttpService.
- Ne fais jamais confiance au client. Si le code touche à la monnaie, aux dégâts, à l'inventaire ou à quoi que ce soit que d'autres joueurs voient, déplace la décision côté serveur et suis `roblox-networking`.
- Si tu n'es pas sûr qu'une API existe encore ou ait gardé sa signature (Roblox déprécie souvent), dis-le et renvoie l'utilisateur à la page correspondante de la Creator Documentation plutôt que d'en inventer une.
