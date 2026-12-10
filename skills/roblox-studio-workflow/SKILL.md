---
name: roblox-studio-workflow
description: "Organiser, tester, déboguer et publier des projets Roblox. Couvre la structure de l'Explorer et l'emplacement de chaque type de script et d'asset, les modes de test (Play, Run, Local Server multi-clients, Device Emulator), Output, Script Analysis, le débogueur, la Developer Console, le MicroProfiler et le Script Profiler, les Game Settings pour les API et HTTP, la publication, l'historique des versions, Team Create et les brouillons, les packages, l'outillage pro (Rojo, Rokit, Wally, StyLua, Selene, luau-lsp, Git, CI, tests unitaires) et les workflows assistés par IA comme le serveur MCP de Roblox Studio. Utilise cette skill dès que l'utilisateur demande comment organiser un projet Roblox, tester le multijoueur, trouver la cause d'un lag ou d'une erreur dans Studio, publier ou mettre à jour un jeu, collaborer, utiliser VS Code ou GitHub avec Roblox, ou connecter un agent IA à Studio."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.2.0"
    tags: [roblox, studio, rojo, tooling, debugging, gamedev]
---

# Workflow Roblox Studio

Objectif : un projet facile à parcourir, testé comme les vrais joueurs l'utiliseront, et publié sans casser les données en ligne.

L'interface de Studio est remaniée de temps en temps, et les noms de menus sont donnés ici tels qu'ils apparaissent dans l'interface en anglais. Décris ce qu'il faut chercher, et préviens quand un chemin a pu changer.

## 1. Organisation de l'Explorer

| Service | Contenu |
|---|---|
| `Workspace` | Le monde 3D : cartes, points d'apparition, objets interactifs tagués. Évite d'y mettre des scripts quand c'est possible |
| `ServerScriptService` | `Script`s serveur et ModuleScripts réservés au serveur |
| `ServerStorage` | Assets réservés au serveur : cartes à charger, modèles de PNJ, outils à distribuer. Jamais répliqué |
| `ReplicatedStorage` | Dossier `Remotes`, ModuleScripts partagés (config, types, utilitaires), assets que les clients clonent |
| `ReplicatedFirst` | LocalScript de l'écran de chargement et son interface |
| `StarterPlayer > StarterPlayerScripts` | LocalScripts client exécutés une fois par session (saisie, caméra, contrôleurs d'interface) |
| `StarterPlayer > StarterCharacterScripts` | Scripts client recréés à chaque apparition |
| `StarterGui` | ScreenGuis (copiés dans PlayerGui) |
| `StarterPack` | Outils donnés à chaque joueur |
| `Lighting`, `SoundService`, `Teams`, `TextChatService` | Leurs réglages respectifs |

Organisation du code conseillée dès que le jeu dépasse quelques scripts :

```
ReplicatedStorage/
  Remotes/            RemoteEvents et RemoteFunctions
  Shared/             Modules Config, Types, Util utilisés des deux côtés
ServerScriptService/
  Main (Script)       charge et démarre chaque service
  Services/           PlayerData, Economy, Combat... (ModuleScripts)
StarterPlayer/StarterPlayerScripts/
  Main (LocalScript)  charge et démarre chaque contrôleur
  Controllers/        Hud, Shop, Input... (ModuleScripts)
```

Utilise des **tags** CollectionService (le Tag Editor de Studio, dans le panneau Properties) pour les objets répétés du monde (pièces à ramasser, portes, blocs mortels), avec un seul script qui gère toutes les instances taguées, au lieu de copier un script dans chaque objet.

## 2. Tester

- **Play (F5)** : serveur et un client dans une même session. Utilise la bascule Client/Server pour inspecter la vue de chaque côté.
- **Play Here** : apparition à la position de la caméra.
- **Run (F8)** : serveur seul, sans joueur. Utile pour tester la physique et les PNJ.
- **Local Server avec N joueurs** (dans la zone Clients and Servers de l'onglet Test) : une fenêtre pour le serveur et une par client. Indispensable pour tester les remotes, les échanges, les classements et tout ce qui est multijoueur. Le mode Play solo cache de nombreux bugs de réplication.
- **Device Emulator** : tailles d'écran de téléphone, tablette et console, et saisie tactile. Vérifie chaque interface ici.
- **Team Test** : test multijoueur avec les collaborateurs en Team Create.
- Dans Studio, les DataStores touchent le stockage de production si tu ne les sépares pas (voir `roblox-datastores`).

## 3. Outils de débogage

| Outil | À utiliser pour |
|---|---|
| **Output** | Erreurs avec piles d'appels cliquables. Les erreurs indiquent si elles viennent du serveur ou du client ; lis la première erreur, pas la dernière |
| **Script Analysis** | Erreurs de type, globales inconnues et API dépréciées avant l'exécution. Ajoute `--!strict` pour en tirer davantage |
| **Points d'arrêt, Watch, Call Stack** | Clique dans la marge de l'éditeur de scripts, puis avance pas à pas pendant le test |
| **Command Bar** | Exécuter du Luau ponctuel en mode édition ou pendant le jeu. Ses modifications ne sont pas forcément annulables : sauvegarde d'abord |
| **Developer Console (F9)** | Aussi sur les serveurs en ligne : journaux serveur et client, mémoire, réseau et statistiques des scripts. Pour déboguer le jeu publié |
| **MicroProfiler** (Ctrl+F6, ou Ctrl+Alt+F6 selon la configuration) | Pics de temps par image, classés par tâche du moteur ; ton code apparaît sous des étiquettes de script. Mets en pause pour examiner une image lente |
| **Script Profiler** | Quelles fonctions consomment le plus de CPU dans la durée |
| **Luau Heap / Memory** (Developer Console) | Fuites de mémoire : prends un instantané avant et après, puis compare |
| **Réglages physiques** (Are Owners Shown, Show Decomposition Geometry, points de contact) | Problèmes de propriété physique et de collision (voir `roblox-physics`) |

Démarche de débogage : reproduis dans Studio, trouve quel côté a échoué (serveur ou client), lis la première erreur et sa pile, ajoute des `print` ou `warn` avec du contexte (valeurs et types), et utilise un point d'arrêt si ce n'est toujours pas clair. Pour « ça marche dans Studio mais pas en ligne » : vérifie la Developer Console du serveur en ligne, les Game Settings (accès aux API, HTTP) et la propriété des assets (animations, sons, meshes appartenant à un autre compte).

## 4. Les réglages qui bloquent des fonctionnalités

Dans Game Settings, généralement sous Security (publie le place d'abord) :

- **Enable Studio Access to API Services** : DataStores, MemoryStores et MessagingService dans Studio.
- **Allow HTTP Requests** : appels `HttpService` vers des URL externes.
- **Allow Third Party Sales and Teleports** : vendre des assets ou téléporter vers des places qui ne t'appartiennent pas.

Dans le Creator Hub, pour chaque expérience : le questionnaire de maturité et de conformité (obligatoire avant que le jeu puisse être public), les produits de monétisation (passes et produits développeur), les Secrets, les Analytics et le Data Stores Manager.

## 5. Sauvegarde, publication et collaboration

- **Publish to Roblox** met à jour le place en ligne. Les serveurs en cours gardent l'ancienne version jusqu'à leur redémarrage. Utilise « Restart servers for updates » du Creator Hub après les mises à jour importantes (cela déclenche `BindToClose`, donc les sauvegardes doivent être fiables).
- **Save to File** (`.rbxl` binaire ou `.rbxlx` XML) pour des copies locales. L'historique des versions des places publiés est accessible dans le Creator Hub et dans Studio.
- **Team Create** : édition collaborative en temps réel. Selon les réglages, les scripts utilisent des **Drafts** (brouillons locaux validés séparément) ou l'édition collaborative de scripts. Valide tes brouillons, sinon tes changements ne sont pas publiés.
- **Packages** : modèles ou scripts réutilisables partagés entre places, avec mise à jour automatique. Pratique pour les kits d'interface, rigs de PNJ et bibliothèques communs à une expérience multi-places.
- **Plusieurs places dans une expérience** (lobby et places de jeu) partagent les DataStores. Les joueurs passent de l'une à l'autre avec `TeleportService`.

## 6. Outillage professionnel (code en fichiers, Git, CI)

Pour les projets plus gros ou les équipes, garde le code sur disque et synchronise-le dans Studio :

- **Rojo** : synchronise une arborescence de dossiers dans Studio via son plugin (`rojo serve`), ou construit des fichiers de place (`rojo build -o game.rbxl`). Nommage des fichiers : `*.server.luau` devient un Script, `*.client.luau` un LocalScript, `*.luau` un ModuleScript, et un dossier contenant `init.luau` un ModuleScript avec des enfants.
- **Rokit** (successeur d'Aftman et Foreman) : fixe les versions des outils par projet (`rokit add rojo-rbx/rojo`).
- **Wally** : gestionnaire de paquets (`wally.toml`, `wally install` dans `Packages/`).
- **StyLua** (formatage), **Selene** (lint, avec `std = "roblox"`) et **luau-lsp** (vérification de types dans VS Code avec les définitions Roblox ; génère `sourcemap.json` avec `rojo sourcemap`).
- **Tests** : Jest-Lua ou TestEZ, exécutés dans Studio ou en mode headless via des outils de la communauté et Open Cloud.

`default.project.json` minimal :

```json
{
  "name": "my-game",
  "tree": {
    "$className": "DataModel",
    "ReplicatedStorage": {
      "Shared": { "$path": "src/shared" },
      "Packages": { "$path": "Packages" }
    },
    "ServerScriptService": {
      "Server": { "$path": "src/server" }
    },
    "StarterPlayer": {
      "StarterPlayerScripts": {
        "Client": { "$path": "src/client" }
      }
    }
  }
}
```

- `.gitignore` : `*.rbxl`, `*.rbxlx`, `*.rbxl.lock`, `*.rbxlx.lock`, `Packages/`, `sourcemap.json`. Commite `wally.lock` et `rokit.toml`. Garde les cartes et modèles dans le fichier de place (Studio) et le code dans Git. Rojo peut aussi gérer les modèles en fichiers `.rbxm` si l'équipe veut tout dans Git.
- CI (par exemple GitHub Actions) : `stylua --check src`, `selene src` et l'analyse luau-lsp sur les pull requests.
- Les versions et commandes des outils évoluent : renvoie l'utilisateur au README de chaque outil pour l'installation, plutôt que de fixer des versions de mémoire.

## 7. Workflows assistés par IA

- Roblox Studio intègre un assistant IA pour l'aide au script et à la construction.
- Roblox a publié un **serveur MCP pour Studio** en open source (sur GitHub, dans l'organisation Roblox). Il permet à des agents compatibles MCP (Claude, Cursor, etc.) d'inspecter et de modifier un place ouvert dans Studio via un plugin compagnon. Consulte son README pour l'installation et les capacités actuelles avant de donner des étapes.
- Avec Rojo, n'importe quel agent de code peut travailler directement sur les fichiers de `src/` pendant que Studio synchronise les changements en direct. C'est souvent la voie la plus simple pour un travail centré sur le code.
- Quelle que soit la voie choisie, fais tester l'utilisateur en Local Server après des modifications faites par une IA. Du code généré qui compile peut quand même casser la réplication ou la sauvegarde.

## 8. Liste de contrôle avant publication

1. Aucune erreur ni avertissement dans l'Output pendant un test en Local Server multi-clients.
2. Les données se sauvegardent et se rechargent après une reconnexion, et survivent à « Restart servers » (`BindToClose`).
3. Interface vérifiée dans le Device Emulator, sur téléphone et console.
4. Remotes validés côté serveur (`roblox-networking`). Rien de secret dans ReplicatedStorage.
5. Produits et passes créés dans le Creator Hub, avec leurs ID dans la config, et `ProcessReceipt` testé avec un achat de test (`roblox-simulator-economy`).
6. Questionnaire rempli, miniatures et icône importées, et place publié. Surveille la Developer Console et les Analytics après le lancement.

## 9. Comment répondre

- Donne les emplacements exacts dans l'Explorer et, si c'est utile, un schéma d'arborescence comme celui de la section 1.
- Pour « comment trouver ce bug ou ce pic de lag », nomme l'outil précis de la section 3 et ce qu'il faut y chercher.
- Recommande Rojo et Git quand l'utilisateur parle de VS Code, GitHub, d'équipe ou d'agents de code IA. Sinon, Studio seul suffit.
