# Simulateur de minage (Roblox)

Un simulateur de minage complet, construit avec les skills Roblox de ce dépôt. Les joueurs cassent des rochers pour gagner des pièces. Ils achètent des pioches (bois, pierre, fer, diamant) et des niveaux de **Force de frappe** (+25 % de dégâts par niveau, avec « Acheter max »). Ils peuvent faire des rebirths pour multiplier leurs gains, et acheter 5 000 pièces pour 49 Robux.

- **Sauvegarde** des pièces, des pioches débloquées, de la pioche équipée, des niveaux de Force de frappe et du nombre de rebirths. Elle utilise un verrou de session : un seul serveur écrit les données d'un joueur, et rien n'est jamais sauvegardé à partir de données mal chargées.
- **Minage décidé par le serveur.** Le client n'envoie aucun dégât ni aucun gain. Le serveur vérifie le délai entre deux coups, la distance, la pioche équipée et le niveau de pioche demandé par le rocher.
- **Limite de fréquence** sur chaque remote (`RemoteGuard`). Le client envoie seulement des intentions (« acheter la pioche Fer »), et le serveur relit le prix et le solde.
- **Produit développeur** traité par un `ProcessReceipt` idempotent. L'historique des reçus est borné, l'achat n'est confirmé qu'après une sauvegarde réussie, et le joueur reçoit un message « Merci ! ».
- **Force de frappe et « Acheter max ».** Dans la boutique, « +1 » achète un niveau et « Max » tous les niveaux abordables. Le bouton « Force » du menu fait un « Acheter max » en un clic. Le client n'envoie que l'intention : le serveur recalcule le nombre de niveaux et le prix.
- **Interface construite en code**, en tailles relatives pour téléphone, PC et console : compteur, barre de progression du rebirth, boutique, fenêtre de rebirth, bouton d'achat et notifications. Au-dessus de chaque rocher, une étiquette indique ses points de vie et la pioche requise.
- **Carte construite au lancement de la partie** : 4 zones de 12 rochers, avec des panneaux. Il n'y a aucun modèle à importer.

## Ouvrir le jeu dans Studio

### Le plus simple : le fichier de place

1. Ouvre `SimulateurMinage.rbxlx` dans Roblox Studio (**File > Open from File**).
2. Clique sur **Play**.

En mode édition, le Workspace est vide : la mine est construite par le script `Map` au lancement de la partie.

Tant que le place n'est pas publié avec l'accès aux API activé, le jeu tourne en **mode test**. Un bandeau rouge indique alors que la progression n'est pas sauvegardée. C'est normal : tout le reste fonctionne.

### Avec Rojo (code dans VS Code et Git)

```
rojo serve
```

Connecte ensuite le plugin Rojo dans Studio. Pour générer le place, utilise `rojo build -o SimulateurMinage.rbxlx`, ou `python3 build_place.py` si Rojo n'est pas installé.

## Avant de publier

1. **Publie le place** (**File > Publish to Roblox**).
2. Dans **Game Settings > Security**, active **Enable Studio Access to API Services**. Ce réglage ne sert qu'aux tests de sauvegarde dans Studio. Les serveurs en ligne ont toujours accès aux DataStores. Dans Studio, les données vont dans le magasin `Minage_dev`, et en ligne dans `Minage_v1` : tes tests ne touchent jamais aux données des joueurs.
3. **Crée le produit développeur** dans le Creator Hub (ton expérience > **Monetization > Developer Products**), au prix de 49 Robux. Remplace ensuite `1834567890` par son vrai ID dans `src/shared/GameConfig.json` (`products[1].id`). Si tu as ouvert le `.rbxlx` sans Rojo, modifie plutôt le ModuleScript `ReplicatedStorage > Shared > GameConfig`.
4. Teste un achat dans Studio : les achats de test sont gratuits et exécutent le vrai `ProcessReceipt`.

## Où est quoi

```
ReplicatedStorage
  Remotes/                  créé par le serveur au démarrage
  Shared/
    GameConfig              tous les réglages (src/shared/GameConfig.json)
    Rules                   règles communes : pioches, dégâts, prix des niveaux, Acheter max, rebirth
    Format                  affichage des nombres (1.25K, 3.4M)
ServerScriptService
  Server/
    Main (Script)           point d'entrée : carte, services, préparation de chaque joueur
    Services/
      PlayerData            sauvegarde avec verrou de session, sauvegarde automatique, BindToClose
      PlayerState           attributs du Player et leaderstats lus par le client
      Economy               seules fonctions qui ajoutent ou retirent des pièces
      Mining                coups de pioche (Tool.Activated côté serveur)
      Pickaxes              fabrique et donne l'outil de la pioche équipée
      Shop                  pioches, Force de frappe (+1 et max) et rebirth (remotes limités)
      Purchases             ProcessReceipt du produit développeur
      Map                   construit la mine
      Remotes, RemoteGuard  remotes et limite de fréquence
StarterPlayer > StarterPlayerScripts
  Client/
    Hud (LocalScript)       toute l'interface
    RockLabels (LocalScript) étiquettes au-dessus des rochers
```

## Régler le jeu

Tous les chiffres sont dans `src/shared/GameConfig.json`.

| Champ | Rôle |
|---|---|
| `pickaxes` | Pioches, dans l'ordre de progression : `power` (dégâts par coup), `price`, couleur et matériau du fer |
| `rocks` | Un type de rocher par zone : `hp` (nombre de coups pour le casser), `coinsPerDamage` (pièces par point de dégât), `minPickaxe` (pioche requise) |
| `upgrades` | Améliorations répétables : `bonusPerLevel` (+0,25 = +25 % de dégâts par niveau), `baseCost`, `growth` (prix ×1,15 par niveau, doit dépasser 1), `maxLevel` facultatif |
| `mining` | `cooldown` (secondes entre deux coups), `range` (portée en studs depuis le bord du rocher), `respawnSeconds` |
| `rebirth` | Le prix du rebirth n vaut `baseCost × costGrowth^n` ; les gains sont multipliés par `multiplierGrowth^rebirths`. Un rebirth remet à zéro les pièces, les pioches et les améliorations |
| `map` | Position et taille des zones, nombre de rochers par zone |
| `products` | Produits développeur : `id`, pièces données, prix affiché, texte du bouton |

Chaque coup rapporte `puissance de la pioche × (1 + bonus de Force) × coinsPerDamage × multiplicateur de rebirth`. Le coup qui casse un rocher rapporte lui aussi ses dégâts complets : sinon la Force ne servirait plus à rien dès qu'un coup suffit à casser un rocher. Les PV d'un rocher ne fixent donc que le nombre de coups nécessaires.

Après un changement, relance `python3 outils/rythme.py` pour voir l'effet sur le rythme, puis `python3 build_place.py` pour régénérer le `.rbxlx`. `python3 build_place.py --check` vérifie que le `.rbxlx` est à jour.

## Rythme (simulé)

Sortie de `python3 outils/rythme.py`. Le joueur est **simulé** : il donne 60 % des coups possibles, soit 1,5 coup par seconde, pour tenir compte des déplacements entre les rochers. Il mine toujours le meilleur rocher accessible, achète dès qu'il peut l'achat le plus rentable (pioche ou niveau de Force), et fait un rebirth dès que le rebirth coûte moins que cet achat. Ce sont des estimations, pas des mesures sur de vrais joueurs.

| Moment | Événement |
|---|---|
| 0m17s | Pioche en pierre (25 pièces) |
| 0m18s | Premier niveau de Force (10 pièces) |
| 0m59s | Pioche en fer (750 pièces) |
| 1m00s | 10 niveaux d'amélioration (dégâts ×3.5) |
| 1m32s | Pioche en diamant (7.5K pièces) |
| 1m32s | 20 niveaux d'amélioration (dégâts ×6) |
| 1m34s | 30 niveaux d'amélioration (dégâts ×8.5) |
| 1m40s | 40 niveaux d'amélioration (dégâts ×11) |
| 1m58s | 50 niveaux d'amélioration (dégâts ×13.5) |
| 3m00s | 60 niveaux d'amélioration (dégâts ×16) |
| 6m33s | 70 niveaux d'amélioration (dégâts ×18.5) |
| 13m33s | Rebirth 1 (400K pièces) |

Dans le tableau des rebirths, les achats faits à moins de 5 s d'écart comptent comme un seul moment, ce qui correspond à un « Acheter max ».

| n° | Moment | Durée du run | Moments d'achat | Écart médian | Plus long écart | Niveaux achetés | Remontée jusqu'à la pioche en diamant |
|---|---|---|---|---|---|---|---|
| 1 | 13m33s | 13m33s | 32 | 0m17s | 1m23s | 76 | 1m32s |
| 2 | 27m39s | 14m06s | 32 | 0m15s | 1m29s | 85 | 0m33s |
| 3 | 41m39s | 14m00s | 32 | 0m13s | 1m36s | 93 | 0m12s |
| 4 | 57m36s | 15m57s | 32 | 0m15s | 1m44s | 102 | 0m04s |
| 5 | 1h14m05s | 16m28s | 31 | 0m16s | 1m54s | 110 | 0m02s |
| 6 | 1h31m13s | 17m09s | 31 | 0m17s | 2m06s | 118 | 0m01s |
| 7 | 1h51m21s | 20m08s | 32 | 0m18s | 2m19s | 127 | 0m00s |

Le premier achat arrive à 17 s. Ensuite, l'écart médian entre deux moments d'achat est de 13 à 18 secondes, avec environ 32 moments d'achat par run. L'attente la plus longue, juste avant le rebirth, passe de 1 min 23 au premier run à 2 min 19 au 7e. Le prix des rebirths est multiplié par 3,25 à chaque fois, et les gains par 2,75. Chaque run dure donc environ 1,08 fois le précédent : la progression ralentit doucement, sans mur. Un joueur plus actif (90 % des coups) fait son premier rebirth vers 9 min, et un joueur qui achète toujours le moins cher vers 15 min 43 s.

Avant la Force de frappe, un run comptait 4 achats, puis environ 10 minutes sans rien à acheter avant le rebirth.

**Ce qu'il reste à surveiller :** après 4 ou 5 rebirths, les pioches se rachètent en quelques secondes et ne servent plus d'objectif ; seule la Force en reste un. Pour la suite, de nouvelles zones et pioches débloquées par les rebirths, ou des pets, donneraient de nouveaux objectifs.

Le produit à 49 Robux donne 5 000 pièces fixes, comme demandé. C'est beaucoup au début, mais peu après quelques rebirths (le 2e rebirth coûte 1,3M). Pour qu'il garde sa valeur, on peut multiplier le gain par le multiplicateur de rebirth du joueur dans `Purchases`. Il faut alors aussi changer le texte du bouton, et toujours montrer ce que l'achat donne avant le paiement.

## Tester dans Studio

1. **Play** : tu apparais avec la pioche en bois en main. Clique près d'un rocher de la zone 1 : le compteur monte et les points de vie du rocher baissent. Le rocher disparaît, puis revient 6 s plus tard.
2. Va à la zone 2 avec la pioche en bois : l'étiquette passe au rouge et un message indique la pioche requise.
3. Boutique : achète la pioche en pierre. Elle arrive en main, et la ligne passe à « Équipée ».
4. Achète un niveau de Force avec « +1 », puis plusieurs avec « Max » ou le bouton « Force » du menu. Le nombre affiché (« Force +5 ») doit correspondre aux niveaux reçus, et les gains par coup doivent augmenter.
5. **Test > Clients and Servers**, avec 2 joueurs (Local Server) : vérifie que chacun a ses propres pièces et que l'Output ne montre aucune erreur.
6. Une fois l'accès aux API activé : joue, arrête, relance. Les pièces, les pioches, les niveaux de Force et les rebirths doivent revenir.
7. Avec le vrai ID de produit : clique sur « +5 000 pièces ». Après l'achat de test, le message « Merci ! » s'affiche et le compteur augmente.
8. Pour tester un rebirth sans attendre 13 minutes, baisse temporairement `rebirth.baseCost` à 100 dans la config. Après le rebirth, les pièces, les pioches et la Force repartent de zéro.

## Ce qui n'a pas été vérifié

Ce jeu a été écrit sans Roblox Studio.

- Les 16 scripts passent l'analyseur syntaxique Luau (`full_moon`, celui qu'utilise StyLua). Le `.rbxlx` est relu par `build_place.py` pour vérifier que chaque script en ressort identique.
- La formule « Acheter max » (`Rules.maxAffordable`) a été recopiée en Python et comparée à un achat niveau par niveau sur 20 000 cas aléatoires : même nombre de niveaux à chaque fois, sans jamais dépenser plus que le solde.
- Le code n'est passé ni par le vérificateur de types Luau, ni par Studio, ni par une vraie partie. Des erreurs d'exécution restent possibles : ouvre l'Output dès le premier Play.
- Deux réglages visuels pourront demander une retouche : l'orientation de la pioche dans la main (`tool.Grip` dans `Pickaxes`) et la taille de l'interface sur certains écrans (vérifie dans le Device Emulator).
- Le rythme vient d'un joueur simulé, et non de mesures.
