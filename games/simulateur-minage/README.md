# Simulateur de minage (Roblox)

Un simulateur de minage complet, construit avec les skills Roblox de ce dépôt. Les joueurs cassent des rochers pour gagner des pièces. Ils achètent des pioches (bois, pierre, fer, diamant), peuvent faire des rebirths pour multiplier leurs gains, et peuvent acheter 5 000 pièces pour 49 Robux.

- **Sauvegarde** des pièces, des pioches débloquées, de la pioche équipée et du nombre de rebirths. Elle utilise un verrou de session : un seul serveur écrit les données d'un joueur, et rien n'est jamais sauvegardé à partir de données mal chargées.
- **Minage décidé par le serveur.** Le client n'envoie aucun dégât ni aucun gain. Le serveur vérifie le délai entre deux coups, la distance, la pioche équipée et le niveau de pioche demandé par le rocher.
- **Limite de fréquence** sur chaque remote (`RemoteGuard`). Le client envoie seulement des intentions (« acheter la pioche Fer »), et le serveur relit le prix et le solde.
- **Produit développeur** traité par un `ProcessReceipt` idempotent. L'historique des reçus est borné, l'achat n'est confirmé qu'après une sauvegarde réussie, et le joueur reçoit un message « Merci ! ».
- **Interface construite en code**, en tailles relatives pour téléphone, PC et console : compteur, barre de progression du rebirth, boutique de pioches, fenêtre de rebirth, bouton d'achat et notifications. Au-dessus de chaque rocher, une étiquette indique ses points de vie et la pioche requise.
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
    Rules                   règles communes : niveau de pioche, coût et multiplicateur de rebirth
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
      Shop                  achat, équipement de pioche et rebirth (remotes limités)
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
| `rocks` | Un type de rocher par zone : `hp`, `coinsPerDamage` (pièces par point de dégât), `minPickaxe` (pioche requise) |
| `mining` | `cooldown` (secondes entre deux coups), `range` (portée en studs depuis le bord du rocher), `respawnSeconds` |
| `rebirth` | Le prix du rebirth n vaut `baseCost × costGrowth^n` ; les gains sont multipliés par `multiplierGrowth^rebirths` |
| `map` | Position et taille des zones, nombre de rochers par zone |
| `products` | Produits développeur : `id`, pièces données, prix affiché, texte du bouton |

Après un changement, relance `python3 outils/rythme.py` pour voir l'effet sur le rythme, puis `python3 build_place.py` pour régénérer le `.rbxlx`. `python3 build_place.py --check` vérifie que le `.rbxlx` est à jour.

## Rythme (simulé)

Sortie de `python3 outils/rythme.py`. Le joueur est **simulé** : il donne 60 % des coups possibles, soit 1,5 coup par seconde, pour tenir compte des déplacements entre les rochers. Il mine toujours le meilleur rocher accessible et achète chaque pioche dès qu'il peut. Ce sont des estimations, pas des mesures sur de vrais joueurs.

| Moment | Premier run |
|---|---|
| 0m17s | Pioche en pierre (25 pièces) |
| 1m40s | Pioche en fer (750 pièces) |
| 4m16s | Pioche en diamant (7.5K pièces) |
| 14m41s | Rebirth 1 (150K pièces) |

| Rebirth | Moment | Durée du run | Remontée jusqu'à la pioche en diamant |
|---|---|---|---|
| 1 | 14m41s | 14m41s | 4m16s |
| 2 | 27m36s | 12m55s | 1m33s |
| 3 | 40m34s | 12m58s | 0m34s |
| 4 | 54m18s | 13m44s | 0m12s |
| 5 | 1h09m07s | 14m50s | 0m04s |
| 6 | 1h25m15s | 16m07s | 0m02s |
| 7 | 1h42m49s | 17m34s | 0m01s |

Le prix des rebirths est multiplié par 3 à chaque fois, et les gains par 2,75. Chaque run dure donc environ 1,06 fois le précédent : la progression ralentit doucement, sans mur. Un joueur plus actif (90 % des coups) fait son premier rebirth vers 9m48s.

**Le point faible à corriger ensuite :** il n'y a plus rien à acheter entre la pioche en diamant et le rebirth, soit environ 10 minutes dans le premier run. Après quelques rebirths, la remontée ne prend plus que quelques secondes, et un run entier se passe sans achat. Seule la barre de rebirth sert d'objectif. La prochaine étape conseillée est une amélioration répétable, par exemple « Force de frappe » (+25 % de dégâts par niveau, prix ×1,5) avec un bouton « Acheter max ». Elle donnerait un achat toutes les 30 à 60 secondes. D'autres pioches ou des pets peuvent compléter.

Le produit à 49 Robux donne 5 000 pièces fixes, comme demandé. C'est beaucoup au début, mais peu après quelques rebirths (le 2e rebirth coûte 450K). Pour qu'il garde sa valeur, on peut multiplier le gain par le multiplicateur de rebirth du joueur dans `Purchases`. Il faut alors aussi changer le texte du bouton, et toujours montrer ce que l'achat donne avant le paiement.

## Tester dans Studio

1. **Play** : tu apparais avec la pioche en bois en main. Clique près d'un rocher de la zone 1 : le compteur monte et les points de vie du rocher baissent. Le rocher disparaît, puis revient 8 s plus tard.
2. Va à la zone 2 avec la pioche en bois : l'étiquette passe au rouge et un message indique la pioche requise.
3. Boutique : achète la pioche en pierre. Elle arrive en main, et la ligne passe à « Équipée ».
4. **Test > Clients and Servers**, avec 2 joueurs (Local Server) : vérifie que chacun a ses propres pièces et que l'Output ne montre aucune erreur.
5. Une fois l'accès aux API activé : joue, arrête, relance. Les pièces, les pioches et les rebirths doivent revenir.
6. Avec le vrai ID de produit : clique sur « +5 000 pièces ». Après l'achat de test, le message « Merci ! » s'affiche et le compteur augmente.
7. Pour tester un rebirth sans attendre 15 minutes, baisse temporairement `rebirth.baseCost` à 100 dans la config.

## Ce qui n'a pas été vérifié

Ce jeu a été écrit sans Roblox Studio.

- Les 16 scripts passent l'analyseur syntaxique Luau (`full_moon`, celui qu'utilise StyLua). Le `.rbxlx` est relu par `build_place.py` pour vérifier que chaque script en ressort identique.
- Le code n'est passé ni par le vérificateur de types Luau, ni par Studio, ni par une vraie partie. Des erreurs d'exécution restent possibles : ouvre l'Output dès le premier Play.
- Deux réglages visuels pourront demander une retouche : l'orientation de la pioche dans la main (`tool.Grip` dans `Pickaxes`) et la taille de l'interface sur certains écrans (vérifie dans le Device Emulator).
- Le rythme vient d'un joueur simulé, et non de mesures.
