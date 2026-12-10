---
name: roblox-ui
description: "Construire des interfaces Roblox qui s'adaptent au téléphone, à la tablette, au PC et à la console. Couvre la mise en place des ScreenGui et ResetOnSpawn, Scale ou Offset, AnchorPoint, les contraintes et layouts (UIListLayout, UIGridLayout, UIPadding, UIFlexItem, AutomaticSize, ScrollingFrame), le style (UICorner, UIStroke, UIGradient), les animations TweenService, la saisie multiplateforme avec Activated et ContextActionService, la navigation à la manette, BillboardGui, SurfaceGui, ProximityPrompt, le filtrage et la traduction des textes, et le lien avec le serveur par remotes. Utilise cette skill dès que l'utilisateur crée ou corrige un menu, HUD, boutique, inventaire, bouton, barre de vie, notification ou étiquette de nom Roblox, dit que son interface s'affiche mal sur mobile, disparaît à la réapparition ou ne réagit pas aux clics, ou parle de React-lua, Fusion ou Vide."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.2.0"
    tags: [roblox, luau, ui, gui, gamedev]
---

# Interfaces Roblox

Objectif : des interfaces qui s'affichent bien sur un téléphone de 5 pouces comme sur un écran 4K, qui marchent au tactile, à la souris et à la manette, et qui ne laissent jamais le client décider de ce qui compte.

Les noms de menus de Studio sont donnés tels qu'ils apparaissent dans l'interface en anglais.

## 1. Où vit l'interface

- Conçois les `ScreenGui` dans `StarterGui`. À chaque apparition du personnage, Roblox les copie dans `Players.LocalPlayer.PlayerGui`. Les scripts doivent modifier la copie dans **PlayerGui** : modifier `game.StarterGui` pendant le jeu ne change rien à l'écran, c'est un bug classique.
- `ScreenGui.ResetOnSpawn` vaut `true` par défaut : l'interface est détruite et recréée à chaque mort. Mets-le à `false` pour les HUD, boutiques et tout ce qui a un état à conserver après la réapparition.
- La logique d'interface va dans des `LocalScript`, soit dans le ScreenGui (référence `script.Parent`), soit dans `StarterPlayerScripts` avec `player.PlayerGui:WaitForChild("Hud")`.
- Le serveur ne doit pas construire ni piloter l'interface. Il envoie des données (attributs, leaderstats, RemoteEvents), et le client les affiche. Les actions de l'interface repartent vers le serveur comme des **demandes** que le serveur valide (voir `roblox-networking`).
- `ZIndexBehavior = Sibling` (par défaut pour les nouveaux ScreenGui) : `ZIndex` n'ordonne que des éléments frères, et les enfants s'affichent au-dessus de leur parent.

## 2. Des tailles qui marchent sur tous les écrans

- Utilise **Scale** pour la taille et la position, et **Offset** seulement pour de petits détails fixes (bordures, marges, espaces entre icônes) : `UDim2.fromScale(0.3, 0.1)`. Une interface tout en Offset paraît correcte dans Studio, mais énorme sur téléphone ou minuscule en 4K.
- `AnchorPoint = Vector2.new(0.5, 0.5)` avec `Position = UDim2.fromScale(0.5, 0.5)` centre un élément exactement.
- Ajoute un `UIAspectRatioConstraint` à tout ce qui doit garder sa forme (boutons carrés, icônes, panneaux), pour que Scale ne l'étire pas.
- `UISizeConstraint` borne la taille minimale et maximale en pixels. Pour le texte : soit `TextScaled = true` avec un `UITextSizeConstraint` (`MaxTextSize`) pour éviter qu'il gonfle, soit des `TextSize` fixes dans des conteneurs qui s'adaptent.
- Un `UIScale` sur un cadre racine met tout un menu à l'échelle, pratique pour un réglage unique « taille de l'interface ».
- Zone sûre : `ScreenGui.ScreenInsets` (`CoreUISafeInsets` par défaut) garde l'interface à l'écart de la barre Roblox et des encoches des téléphones. Utilise `None` uniquement pour les fonds plein écran.
- Teste dans le **Device Emulator** de Studio (téléphone, tablette, console et plusieurs formats d'écran) avant de considérer une interface comme terminée.

## 3. Les layouts

- `UIListLayout` : empile les enfants. Utilise `FillDirection`, `Padding`, `HorizontalAlignment` et `VerticalAlignment`, règle `SortOrder = LayoutOrder` et donne un `LayoutOrder` à chaque enfant. `Wraps = true` avec des enfants `UIFlexItem` donne un comportement de type flexbox (agrandir, rétrécir).
- `UIGridLayout` : inventaires et boutiques. Utilise `CellSize` (en Scale) avec `CellPadding`, et ajoute un `UIAspectRatioConstraint` dans le layout pour des cases carrées.
- `UIPadding` pour les marges intérieures. `AutomaticSize` (X, Y ou XY) fait grandir un cadre avec son contenu.
- Listes défilantes : un `ScrollingFrame` avec `AutomaticCanvasSize = Y` et `CanvasSize = UDim2.new()`. Règle `ScrollingDirection` pour que le cadre ne défile pas aussi sur les côtés.
- Listes de centaines d'éléments : réutilise un nombre fixe de lignes (virtualisation) au lieu de créer un GuiObject par élément.

## 4. Le style

- `UICorner` (coins arrondis), `UIStroke` (contours ; `ApplyStrokeMode = Border` pour les bordures de cadres, `Contextual` pour le contour du texte), `UIGradient` (couleurs, transparence, rotation).
- `ImageLabel.ScaleType = Slice` avec `SliceCenter` crée des panneaux en 9 parties qui s'étirent proprement.
- Pour faire disparaître un panneau entier en fondu, utilise `CanvasGroup.GroupTransparency`. Il rend le panneau dans une texture, donc il coûte de la mémoire : réserve-le à quelques panneaux, pas à chaque ligne d'une liste.
- `RichText = true` active les balises `<b>`, `<i>`, `<font color="#FFD700">` et similaires dans le texte.

## 5. Une saisie qui marche sur tous les appareils

- Utilise `GuiButton.Activated` pour les boutons. Il se déclenche à la souris, au tactile et à la manette. `MouseButton1Click` rate certains types de saisie.
- Actions avec raccourci clavier (sprint, ouverture de l'inventaire) : utilise `ContextActionService:BindAction(name, handler, createTouchButton, Enum.KeyCode.E, Enum.KeyCode.ButtonX)`. Passer `true` pour `createTouchButton` ajoute un bouton à l'écran sur mobile.
- Saisie brute avec `UserInputService.InputBegan` : ignore l'événement quand son second argument `gameProcessedEvent` vaut `true`, ce qui veut dire que le joueur tapait dans le chat ou cliquait sur l'interface.
- Manette : rends les boutons `Selectable`, définis `GuiService.SelectedObject` à l'ouverture d'un menu, et utilise `NextSelectionUp`, `NextSelectionDown`, `NextSelectionLeft` et `NextSelectionRight` quand la navigation automatique se trompe.
- Adapte les indications à l'appareil avec `UserInputService:GetLastInputType()` et `LastInputTypeChanged`, plutôt que de supposer que `TouchEnabled` signifie téléphone (les PC portables à écran tactile existent).
- Masque l'interface par défaut si besoin, depuis un LocalScript : `StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)`.

## 6. Exemple : HUD avec compteur de pièces et bouton d'achat

```lua
-- StarterGui/Hud (ScreenGui, ResetOnSpawn = false)
--   CoinsLabel (TextLabel)
--   BuyButton (TextButton) > UIScale
--   HudController (LocalScript) : ce script
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local gui = script.Parent
local coinsLabel = gui:WaitForChild("CoinsLabel") :: TextLabel
local buyButton = gui:WaitForChild("BuyButton") :: TextButton
local buttonScale = buyButton:WaitForChild("UIScale") :: UIScale
local requestPurchase = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RequestPurchase") :: RemoteEvent

-- Le serveur définit l'attribut "Coins" sur le Player. Le client se contente de l'afficher.
local function render()
	coinsLabel.Text = `Pièces : {player:GetAttribute("Coins") or 0}`
end
player:GetAttributeChangedSignal("Coins"):Connect(render)
render()

local pressTween = TweenService:Create(
	buttonScale,
	TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), -- joue puis revient
	{ Scale = 0.92 }
)

buyButton.Activated:Connect(function()
	pressTween:Play()
	requestPurchase:FireServer("SpeedUpgrade") -- une simple intention : le serveur vérifie le prix et le solde
end)
```

## 7. Les animations

- Utilise `TweenService:Create(instance, TweenInfo.new(durée, style, direction), objectifs):Play()` pour la taille, la position, la transparence et la couleur. Animer `Size` ou `Position` sur un enfant contrôlé par un layout entre en conflit avec le layout : anime plutôt un `UIScale` ou un cadre intérieur.
- Garde le tween dans une variable et appelle `:Cancel()` avant d'en lancer un nouveau sur la même propriété, sinon les clics rapides s'empilent.
- Ouvre et ferme les menus en animant `Position` depuis l'extérieur de l'écran, ou en animant la transparence d'un `CanvasGroup`. Bascule aussi `Visible` pour que les menus cachés n'interceptent pas les clics.

## 8. L'interface dans le monde 3D

- **BillboardGui** (étiquettes de nom, barres de vie au-dessus des têtes) : définis `Adornee` sur une pièce (ou place-le dedans), utilise une taille en Scale pour qu'il s'adapte à la distance, et règle `MaxDistance`. Désactive `AlwaysOnTop` sauf s'il doit se voir à travers les murs.
- **SurfaceGui** (écrans, panneaux, tableaux de classement) : place-le sur une face de pièce (`Face`) et utilise `SizingMode = PixelsPerStud` pour un texte d'une netteté constante. Pour un SurfaceGui cliquable, le pattern fiable est de le garder dans `StarterGui` (chaque joueur en reçoit une copie dans PlayerGui) avec son `Adornee` réglé sur la pièce. Un LocalScript à côté gère alors les boutons. Les LocalScripts ne s'exécutent pas dans le Workspace.
- **ProximityPrompt** : l'invite intégrée « appuie sur E pour interagir », avec la prise en charge du tactile et de la manette. Gère `Triggered` **côté serveur** pour les effets de jeu. Utilise `Style = Custom` avec `PromptShown` et `PromptHidden` côté client pour un look personnalisé.

## 9. Sécurité et traduction des textes

- Tout texte tapé par un joueur et affiché aux autres (noms de pets, panneaux, fonctions de type chat, notes d'échange) doit être filtré côté serveur avec `TextService:FilterStringAsync` avant d'être affiché ou sauvegardé. C'est une exigence des règles Roblox, pas une option.
- `AutoLocalize` (activé par défaut) avec une `LocalizationTable` traduit les textes fixes. Construis les phrases à partir de modèles traduisibles, pas de fragments concaténés.
- Mesure le texte avec `TextService:GetTextBoundsAsync` quand tu as besoin d'une taille exacte.

## 10. Architecture des interfaces plus grandes

- Garde une seule source de vérité (une table d'état ou des attributs), et écris des fonctions `render()` qui redessinent à partir de l'état, plutôt que de nombreux handlers qui modifient chacun leurs étiquettes.
- Pour les gros projets, une bibliothèque déclarative aide : React (`react-lua`, les paquets jsdotlua), Fusion ou Vide. Choisis-en une par projet. Ne les recommande que si l'interface est complexe ou si l'utilisateur le demande : des Instances simples suffisent pour les petits jeux.
- Un LocalScript ou module contrôleur par écran. Ouvre et ferme les écrans via un petit gestionnaire d'interface pour qu'une seule fenêtre modale soit ouverte à la fois.

## 11. Bugs courants

| Symptôme | Correction |
|---|---|
| L'interface se réinitialise ou disparaît après une mort | `ResetOnSpawn = false` |
| Les modifications du script ne s'affichent pas | Tu modifies `StarterGui`, pas `PlayerGui` |
| Parfait dans Studio, cassé sur téléphone | Tailles en Offset : passe en Scale avec des contraintes de proportions |
| Un bouton ne réagit pas | Un cadre invisible avec `Active = true` (ou un ZIndex plus élevé) le recouvre, le bouton est dans un parent `Visible = false`, ou le handler utilise `MouseButton1Click` au tactile |
| Texte trop gros ou trop petit | `TextScaled` sans `UITextSizeConstraint` |
| Le haut de l'interface est caché par la barre Roblox ou l'encoche | Vérifie `ScreenInsets` |
| Cliquer sur l'interface déclenche aussi une action de jeu | Vérifie `gameProcessedEvent` dans le handler de saisie |

## 12. Comment répondre

- Donne la hiérarchie Explorer attendue par le code (comme dans l'exemple de la section 6), en plus du script.
- Par défaut : tailles en Scale, `Activated`, `ResetOnSpawn = false` pour l'interface persistante, et des actions validées par le serveur.
- Pour une boutique ou un bouton d'achat, décris les deux moitiés : l'interface client et le handler serveur (`roblox-networking`, `roblox-simulator-economy`).
