# Simulateur de minage (Roblox)

Un simulateur de minage complet, construit avec les skills Roblox de ce dépôt. Les joueurs cassent des rochers pour gagner des pièces. Ils achètent des pioches et des niveaux de **Force de frappe** (+25 % de dégâts par niveau, avec « Acheter max »). Ils font des rebirths pour multiplier leurs gains et **débloquer de nouvelles zones** : Améthyste après 1 rebirth, Rubis après 3, Météorite après 6. Ils peuvent aussi acheter 5 000 pièces pour 49 Robux.

- **Sauvegarde** des pièces, des pioches débloquées, de la pioche équipée, des niveaux de Force de frappe et du nombre de rebirths. Elle utilise un verrou de session : un seul serveur écrit les données d'un joueur, et rien n'est jamais sauvegardé à partir de données mal chargées.
- **Minage décidé par le serveur.** Le client n'envoie aucun dégât ni aucun gain. Le serveur vérifie le délai entre deux coups, la distance, la pioche équipée, le niveau de pioche demandé par le rocher et les rebirths demandés par la zone.
- **Limite de fréquence** sur chaque remote (`RemoteGuard`). Le client envoie seulement des intentions (« acheter la pioche Fer »), et le serveur relit le prix et le solde.
- **Produit développeur** traité par un `ProcessReceipt` idempotent. L'historique des reçus est borné, l'achat n'est confirmé qu'après une sauvegarde réussie, et le joueur reçoit un message « Merci ! ».
- **Force de frappe et « Acheter max ».** Dans la boutique, « +1 » achète un niveau et « Max » tous les niveaux abordables. Le bouton « Force » du menu fait un « Acheter max » en un clic. Le client n'envoie que l'intention : le serveur recalcule le nombre de niveaux et le prix.
- **Interface construite en code**, en tailles relatives pour téléphone, PC et console : compteur, barre de progression du rebirth, boutique, fenêtre de rebirth, bouton d'achat et notifications. Au-dessus de chaque rocher, une étiquette indique ses points de vie et la pioche requise.
- **Zones débloquées par les rebirths.** Chaque nouvelle zone a sa pioche, qu'on ne peut acheter qu'avec assez de rebirths. Les zones verrouillées sont entourées de barrières lumineuses. Le script client `ZoneGates` les ouvre pour le joueur qui a assez de rebirths, et seulement chez lui : les autres restent bloqués. La fenêtre de rebirth annonce la zone que le prochain rebirth débloque.
- **Carte construite au lancement de la partie** : 7 zones de 12 rochers, avec des panneaux. Il n'y a aucun modèle à importer.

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

## Mettre en ligne

Deux façons de créer le jeu sur ton compte :

- **Sans ordinateur** : crée une clé API (voir « Publier sans Studio » plus bas), puis lance `outils/publier.py --creer`, `--produit` et enfin sans option. Le script crée le jeu, lui donne son nom, crée le produit Robux et publie le place. La création de jeu par l'API est marquée « expérimentale » par Roblox : si elle est refusée, il faut passer par Studio.
- **Avec Studio**, sur ordinateur : suis l'étape 1 ci-dessous.

Ensuite, les étapes 2 à 6 se font avec ton compte, en partie depuis le Creator Hub dans un navigateur.

1. **Publie.** Ouvre `SimulateurMinage.rbxlx` dans Studio, puis **File > Publish to Roblox** (Fichier > Publier sur Roblox). Choisis de créer une nouvelle expérience, puis donne-lui un nom et une description.
2. **Teste en ligne, encore en privé.** Lance une partie depuis la page de l'expérience. Le bandeau rouge « Mode test » ne doit plus apparaître, car en ligne la sauvegarde fonctionne toujours. Joue, quitte, puis reviens : tes pièces doivent être là.
3. **Remplis le questionnaire de maturité** dans le Creator Hub (create.roblox.com, page de ton expérience, partie « Maturity & Compliance »). Ce jeu ne contient ni violence, ni sang, ni contenu effrayant, ni jeu d'argent.
4. **Rends le jeu public** dans Studio : **Game Settings > Permissions**, puis **Public**. Si Roblox demande une autre étape pour ton compte, il l'indique à ce moment-là.
5. **Ajoute une icône et des miniatures** dans le Creator Hub. C'est ce que les joueurs voient avant de cliquer : sans elles, très peu de joueurs entrent.
6. **Produit Robux (facultatif).** Tant que son ID vaut `0`, le bouton « +5 000 pièces » est caché. Pour l'activer, crée un produit développeur à 49 Robux dans le Creator Hub (ton expérience > **Monetization > Developer Products**) et copie son ID. Mets ensuite cet ID à la place du `0` : dans `src/shared/GameConfig.json` (`products[1].id`) puis `python3 build_place.py`, ou directement dans le ModuleScript `ReplicatedStorage > Shared > GameConfig` dans Studio. Republie, puis teste un achat dans Studio : les achats de test sont gratuits et exécutent le vrai `ProcessReceipt`.

Pour tester la sauvegarde dans Studio, active **Game Settings > Security > Enable Studio Access to API Services**. Dans Studio, les données vont dans le magasin `Minage_dev`, et en ligne dans `Minage_v1` : tes tests ne touchent jamais aux données des joueurs.

### Mettre à jour le jeu

Les fichiers de `src/` sont la référence : un changement fait seulement dans Studio disparaît à la prochaine génération du `.rbxlx`. Après un changement, lance `python3 build_place.py`, puis publie de l'une de ces deux façons :

- **Avec Studio** : ouvre le nouveau `.rbxlx`, puis **File > Publish to Roblox**, et choisis l'expérience existante.
- **Sans Studio** : `ROBLOX_API_KEY=ta_cle python3 outils/publier.py` (voir ci-dessous).

### Publier sans Studio

`outils/publier.py` utilise l'API Open Cloud de Roblox. La clé se crée dans le Creator Hub : **create.roblox.com/dashboard/credentials**, onglet **API Keys**, bouton **Create API Key**. Ajoute ces permissions, avec **Restrict by Experience** désactivé tant que le jeu n'existe pas :

| API | Opérations | Sert à |
|---|---|---|
| `universe` | write, publish | créer le jeu, publier |
| `universe-places` | write | publier le place |
| `universe.place` | write | donner son nom au jeu (facultatif) |
| `developer-product` | write | créer le produit Robux (facultatif) |

Laisse « Restrict IP addresses » désactivé, et choisis une date d'expiration. La clé ne s'affiche qu'une fois.

```
export ROBLOX_API_KEY=ta_cle
python3 outils/publier.py --creer      # une seule fois : crée le jeu, ID dans outils/experience.json
python3 outils/publier.py --produit    # une seule fois : crée le produit, ID dans GameConfig.json
python3 build_place.py
python3 outils/publier.py              # publie (à refaire après chaque changement)
```

Pour un jeu créé avec Studio, passe ses ID : `--univers 1234567 --lieu 7654321` (page de l'expérience dans le Creator Hub). Le script essaie l'ancienne méthode de publication de Roblox, puis la nouvelle (envoi asynchrone suivi jusqu'au bout) si la clé n'a pas l'accès à l'ancienne.

Avec `--brouillon`, la version est enregistrée sans être mise en ligne. Les serveurs déjà ouverts gardent l'ancienne version, et les nouveaux prennent la nouvelle. Pour l'appliquer tout de suite, redémarre les serveurs depuis le Creator Hub.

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
      Map                   construit la mine, ses panneaux et les barrières des zones
      Remotes, RemoteGuard  remotes et limite de fréquence
StarterPlayer > StarterPlayerScripts
  Client/
    Hud (LocalScript)       toute l'interface
    RockLabels (LocalScript) étiquettes au-dessus des rochers
    ZoneGates (LocalScript) ouvre les barrières des zones débloquées, pour ce joueur seulement
```

## Régler le jeu

Tous les chiffres sont dans `src/shared/GameConfig.json`.

| Champ | Rôle |
|---|---|
| `pickaxes` | Pioches, dans l'ordre de progression : `power` (dégâts par coup), `price`, couleur et matériau du fer, `minRebirths` facultatif (rebirths nécessaires pour l'acheter, en croissant d'une pioche à la suivante) |
| `rocks` | Un type de rocher par zone, dans l'ordre des zones : `hp` (nombre de coups pour le casser), `coinsPerDamage` (pièces par point de dégât), `minPickaxe` (pioche requise), `minRebirths` facultatif (rebirths nécessaires pour entrer dans la zone et y miner) |
| `upgrades` | Améliorations répétables : `bonusPerLevel` (+0,25 = +25 % de dégâts par niveau), `baseCost`, `growth` (prix ×1,15 par niveau, doit dépasser 1), `maxLevel` facultatif |
| `mining` | `cooldown` (secondes entre deux coups), `range` (portée en studs depuis le bord du rocher), `respawnSeconds` |
| `rebirth` | Le prix du rebirth n vaut `baseCost × costGrowth^n` ; les gains sont multipliés par `multiplierGrowth^rebirths`. Un rebirth remet à zéro les pièces, les pioches et les améliorations |
| `map` | Position et taille des zones, nombre de rochers par zone |
| `products` | Produits développeur : `id` (0 tant que le produit n'existe pas : le bouton est alors caché), pièces données, prix affiché, texte du bouton |

Chaque coup rapporte `puissance de la pioche × (1 + bonus de Force) × coinsPerDamage × multiplicateur de rebirth`. Le coup qui casse un rocher rapporte lui aussi ses dégâts complets : sinon la Force ne servirait plus à rien dès qu'un coup suffit à casser un rocher. Les PV d'un rocher ne fixent donc que le nombre de coups nécessaires.

Après un changement, relance `python3 outils/rythme.py` pour voir l'effet sur le rythme, puis `python3 build_place.py` pour régénérer le `.rbxlx`. `python3 build_place.py --check` vérifie que le `.rbxlx` est à jour.

## Rythme (simulé)

Sortie de `python3 outils/rythme.py`. Le joueur est **simulé** : il donne 60 % des coups possibles, soit 1,5 coup par seconde, pour tenir compte des déplacements entre les rochers. Il mine toujours le meilleur rocher accessible avec ses pioches et ses rebirths, achète dès qu'il peut l'achat le plus rentable (pioche ou niveau de Force), et fait un rebirth dès que le rebirth coûte moins que cet achat. Ce sont des estimations, pas des mesures sur de vrais joueurs.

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

| n° | Moment | Durée du run | Moments d'achat | Écart médian | Plus long écart | Niveaux achetés | Meilleure pioche | Temps pour l'avoir |
|---|---|---|---|---|---|---|---|---|
| 1 | 13m33s | 13m33s | 32 | 0m17s | 1m23s | 76 | Pioche en diamant | 1m32s |
| 2 | 24m15s | 10m42s | 31 | 0m12s | 1m04s | 85 | Pioche en améthyste | 1m47s |
| 3 | 35m18s | 11m03s | 31 | 0m12s | 1m13s | 94 | Pioche en améthyste | 0m39s |
| 4 | 44m31s | 9m13s | 28 | 0m11s | 0m57s | 103 | Pioche en rubis | 1m13s |
| 5 | 54m25s | 9m54s | 28 | 0m13s | 1m07s | 112 | Pioche en rubis | 0m27s |
| 6 | 1h05m47s | 11m22s | 29 | 0m12s | 1m19s | 121 | Pioche en rubis | 0m10s |
| 7 | 1h15m37s | 9m50s | 28 | 0m12s | 1m03s | 130 | Pioche en météorite | 1m03s |
| 8 | 1h26m34s | 10m57s | 28 | 0m14s | 1m15s | 139 | Pioche en météorite | 0m23s |
| 9 | 1h39m24s | 12m50s | 30 | 0m13s | 1m29s | 148 | Pioche en météorite | 0m08s |
| 10 | 1h54m44s | 15m20s | 30 | 0m16s | 1m48s | 157 | Pioche en météorite | 0m03s |

La colonne « Temps pour l'avoir » donne le temps qu'il faut, dans le run, pour acheter la meilleure pioche disponible.

Le premier achat arrive à 17 s. Ensuite, l'écart médian entre deux moments d'achat est de 11 à 16 secondes, avec 28 à 32 moments d'achat par run. Chaque nouvelle zone apporte une pioche à acheter en 1 à 2 minutes ; avec elle, chaque coup rapporte 1,5 fois plus. Les runs durent ainsi de 9 à 13 minutes jusqu'au 9e rebirth, vers 1 h 40 de jeu. Un joueur plus actif (90 % des coups) fait son premier rebirth en 9 minutes, puis des runs de 6 à 9 minutes. Un joueur qui achète toujours le moins cher met 15 min 43 s pour le premier rebirth.

Le prix des rebirths est multiplié par 3,5 à chaque fois, et les gains par 2,75. Sans les nouvelles zones, les runs s'allongeraient donc vite : les zones compensent cet écart.

Avant la Force de frappe, un run comptait 4 achats, puis environ 10 minutes sans rien à acheter avant le rebirth.

**Ce qu'il reste à surveiller :** après la dernière zone (6 rebirths), plus rien ne compense la hausse du prix des rebirths. Les runs passent de 13 minutes au 9e rebirth à environ 22 minutes au 12e, puis s'allongent d'environ 20 % à chaque fois. Ajouter une zone (une ligne dans `pickaxes` et une dans `rocks`, avec `minRebirths`) repousse ce moment. Relance `outils/rythme.py --heures 4` pour vérifier.

Le produit à 49 Robux donne 5 000 pièces fixes, comme demandé. C'est beaucoup au début, mais peu après quelques rebirths (le 2e rebirth coûte 1,4M). Pour qu'il garde sa valeur, on peut multiplier le gain par le multiplicateur de rebirth du joueur dans `Purchases`. Il faut alors aussi changer le texte du bouton, et toujours montrer ce que l'achat donne avant le paiement.

## Tester dans Studio

1. **Play** : tu apparais avec la pioche en bois en main. Clique près d'un rocher de la zone 1 : le compteur monte et les points de vie du rocher baissent. Le rocher disparaît, puis revient 6 s plus tard.
2. Va à la zone 2 avec la pioche en bois : l'étiquette passe au rouge et un message indique la pioche requise.
3. Boutique : achète la pioche en pierre. Elle arrive en main, et la ligne passe à « Équipée ».
4. Achète un niveau de Force avec « +1 », puis plusieurs avec « Max » ou le bouton « Force » du menu. Le nombre affiché (« Force +5 ») doit correspondre aux niveaux reçus, et les gains par coup doivent augmenter.
5. **Test > Clients and Servers**, avec 2 joueurs (Local Server) : vérifie que chacun a ses propres pièces et que l'Output ne montre aucune erreur.
6. Une fois l'accès aux API activé : joue, arrête, relance. Les pièces, les pioches, les niveaux de Force et les rebirths doivent revenir.
7. Une fois le vrai ID de produit mis dans la config : clique sur « +5 000 pièces ». Après l'achat de test, le message « Merci ! » s'affiche et le compteur augmente.
8. Pour tester un rebirth sans attendre 13 minutes, baisse temporairement `rebirth.baseCost` à 100 dans la config. Après le rebirth, les pièces, les pioches et la Force repartent de zéro.
9. Zones : avant le premier rebirth, la barrière de la zone Améthyste bloque le passage, et miner au travers affiche « Il te faut 1 rebirth ». Après le rebirth, elle disparaît pour toi seul : un 2e joueur (Local Server) sans rebirth reste bloqué. La pioche en améthyste devient achetable, et la barrière de la zone Rubis reste fermée.

## Ce qui n'a pas été vérifié

Ce jeu a été écrit sans Roblox Studio.

- Les 17 scripts passent l'analyseur syntaxique Luau (`full_moon`, celui qu'utilise StyLua). Le `.rbxlx` est relu par `build_place.py` pour vérifier que chaque script en ressort identique.
- La formule « Acheter max » (`Rules.maxAffordable`) a été recopiée en Python et comparée à un achat niveau par niveau sur 20 000 cas aléatoires : même nombre de niveaux à chaque fois, sans jamais dépenser plus que le solde.
- Le code n'est passé ni par le vérificateur de types Luau, ni par Studio, ni par une vraie partie. Des erreurs d'exécution restent possibles : ouvre l'Output dès le premier Play.
- Deux réglages visuels pourront demander une retouche : l'orientation de la pioche dans la main (`tool.Grip` dans `Pickaxes`) et la taille de l'interface sur certains écrans (vérifie dans le Device Emulator).
- Le rythme vient d'un joueur simulé, et non de mesures.
- Les barrières ouvertes côté client reposent sur le fait que chaque joueur simule son propre personnage. C'est le fonctionnement normal de Roblox, mais cela n'a pas été essayé ici : vérifie l'étape 9 des tests.
- `outils/publier.py` suit la spécification OpenAPI officielle de Roblox (dépôt `Roblox/creator-docs`). Chaque étape (création du jeu, nom, produit, publication par les deux méthodes) a été testée contre un faux serveur local, mais pas contre l'API de Roblox, faute de clé.
