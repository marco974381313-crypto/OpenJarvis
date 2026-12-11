# Moto Ville (Roblox)

Jeu de moto dans une ville entière, Bellerive : on roule dans les rues, on fait des livraisons et des courses contre la montre, on saute sur des tremplins, et l'argent gagné paie des motos plus rapides, du scooter à la superbike.

En ligne et public (16 ans et plus) depuis le 11/12/2026 : https://www.roblox.com/games/88044880742824

## Le jeu

- **La ville** : 8 × 8 pâtés de maisons séparés par 18 rues qui ont toutes un nom (plaques bleues à chaque carrefour : Rue Victor Hugo, Avenue Foch...). Il y a des tours de verre au centre, des commerces avec vitrines et auvents, des quartiers de maisons avec jardins, une zone industrielle, deux parcs avec étang, et une Grand-Place avec l'hôtel de ville, une fontaine et le point d'apparition. On y trouve aussi la concession Moto Shop, une station-service, une zone de cascades, une plage avec palmiers face à la mer, et des montagnes à l'horizon. S'ajoutent les trottoirs, lampadaires, passages piétons, feux tricolores au centre, arbres d'alignement le long des avenues et voitures garées.
- **La circulation** : des voitures roulent à droite, tournent aux carrefours, s'arrêtent au feu rouge et derrière les autres véhicules. Les feux sont les mêmes pour tous les joueurs.
- **Jour et nuit** : un cycle de 10 minutes. La nuit, les lampadaires, les vitrines et une partie des fenêtres s'allument.
- **Les motos** : Scooter (offert), Moto urbaine (1 500 €), Trail (5 000 €), Roadster (15 000 €), Sportive (45 000 €) et Superbike (120 000 €), en 12 couleurs (plus 3 peintures VIP : Or, Chrome, Néon). On les penche dans les virages. Il y a un turbo qui se recharge, la roue arrière, et des sauts sur les tremplins.
- **Gagner de l'argent** :
  - **Livraisons** : récupérer une commande dans un commerce (Pizzeria Bella, Boulangerie Dupont, Sushi Tokyo, Burger Express), puis la livrer à une vraie adresse (« 24 rue Pasteur ») avant la fin du chrono. On gagne 50 % de plus à l'heure.
  - **Courses** : Tour du centre, Les zigzags, Grand tour de la ville, avec des médailles d'or, d'argent et de bronze et un record sauvegardé.
  - **Cascades** : sauts et roues arrière, avec un plafond par minute.
- **Interface** : argent, boutons Moto / Garage / Missions, nom de la rue où l'on roule, objectif avec chrono et distance, colonne lumineuse sur le point à atteindre, compteur de vitesse avec jauge de turbo, et mini-carte (un appui l'agrandit). Sur téléphone, il y a des boutons TURBO et ROUE AR. Au clavier : ZQSD/WASD ou les flèches, Maj pour le turbo, E pour la roue arrière, Espace pour descendre. À la manette (PlayStation, Xbox) : R2 pour accélérer, L2 pour freiner, X (Carré) pour le turbo, Y (Triangle) pour la roue arrière, A (Croix) pour descendre ; la croix directionnelle ouvre Moto (haut), Garage (gauche), Missions (droite) et agrandit la carte (bas) ; dans un panneau, A valide et B ferme. Le jeu est ouvert aux consoles (`consoleEnabled`, activé par l'API le 11/12/2026).
- **Robux**, dans le Garage :
  - « +5 000 € » (49 R$) et « +30 000 € » (199 R$) ;
  - deux passes achetés une fois et gardés pour toujours : **Argent ×2** (149 R$, double l'argent gagné en jouant, pas les euros achetés) et **VIP** (99 R$, peintures Or, Chrome et Néon, turbo rechargé 2 fois plus vite, badge « VIP » au-dessus de la tête). La clé API n'a pas le droit de créer de vrais passes de jeu (« game-pass:write ») : ce sont donc des produits développeur, que le jeu enregistre dans les données du joueur (`passes`). Leurs icônes sont dans `images/pass-*.png`.
- **Cadeau du jour** : bouton 🎁 à côté de l'argent (L1 à la manette), qui s'ouvre tout seul à l'arrivée s'il est prêt. 300, 500, 800, 1 200, 1 600, 2 200 puis 3 500 € sur 7 jours de suite, puis ça recommence ; un jour manqué remet la série à 1. Les jours sont comptés en UTC, et c'est le serveur qui vérifie (`daily` dans les données).
- **Sauvegarde** : argent, motos, moto choisie, couleur, records, médailles, nombre de livraisons, passes et série du cadeau du jour, avec un verrou de session et des réessais.

## Mettre en ligne

**Déjà fait le 11/12/2026 :** le jeu existe (univers `10784721992`, lieu `88044880742824`, dans `outils/experience.json`), il s'appelle « Moto Ville », les produits « +5 000 € » et « +30 000 € » sont créés (ID dans `GameConfig.json`), et le place est publié. Ajoutés ensuite le même jour : les passes Argent ×2 (`3743254924`) et VIP (`3743254950`), et le cadeau du jour (version 4).

`outils/publier.py` crée le jeu, les produits Robux et publie le place, sans Studio, avec une clé API Open Cloud. C'est la même méthode et la même clé que pour le Simulateur de minage : voir « Publier sans Studio » dans `../simulateur-minage/README.md`. Dans un environnement cloud de Claude Code, la clé est dans les **Secrets réseau** (site `apis.roblox.com`, en-tête `x-api-key`), et le script se lance avec `ROBLOX_API_KEY=dummy`.

```
python3 outils/publier.py --creer      # une seule fois : crée le jeu, ID dans outils/experience.json
python3 outils/publier.py --produit    # crée les produits et passes encore à 0, ID dans GameConfig.json
python3 build_place.py                 # régénère MotoVille.rbxlx et MotoVille.rbxl
python3 outils/publier.py              # publie (à refaire après chaque changement)
```

Ensuite, avec ton compte : teste le jeu en ligne, remplis le questionnaire de maturité, rends le jeu public (**Publish settings > Manage Audience**), et ajoute l'icône et les miniatures de `images/` (**Infos de base**). Les étapes sont détaillées dans le README du Simulateur de minage.

Les images sont prêtes dans `images/` : `icone.png` (512 × 512) et trois miniatures en 1920 × 1080, à mettre dans cet ordre : `miniature-1-ville.png`, `miniature-2-motos.png`, `miniature-3-missions.png`. `node outils/images.js` les redessine à partir des motos, des couleurs et du plan de `GameConfig.json` (police Lilita One, licence OFL dans `images/police/`).

Dans Studio, ouvre `MotoVille.rbxlx`. Pour tester la sauvegarde, active **Game Settings > Security > Enable Studio Access to API Services**. Les données de Studio vont dans le magasin `MotoVille_dev`, celles du jeu en ligne dans `MotoVille_v1`.

## Où est quoi

```
ReplicatedStorage
  Remotes/                  créé par le serveur au démarrage
  Shared/
    GameConfig              tous les réglages (src/shared/GameConfig.json)
    City                    plan de la ville : rues, quartiers, adresses, commerces, feux
    Rules                   motos, couleurs, gains des livraisons, temps des médailles
    CarModel                modèle de voiture (garées et circulation)
    Format                  argent (12 500 €), temps (1:23.4), distances
ServerScriptService
  Server/
    Main (Script)           point d'entrée : ville, services, préparation de chaque joueur
    Services/
      CityBuilder           construit la ville au démarrage (graine fixe : toujours la même)
      BikeBuilder           modèle et physique d'une moto
      Bikes                 appel de la moto, montée, propriété physique, stationnement
      Garage                achat de motos, choix de la moto et de la couleur
      Jobs                  livraisons et courses, vérifiées par le serveur
      Stunts                sauts et roues arrière payés, plafonnés
      DayNight              cycle jour-nuit, ambiance, éclairage de nuit
      Economy               entrées et sorties d'argent
      PlayerData            sauvegarde avec verrou de session
      PlayerState           attributs et classement (Argent, Livraisons)
      Purchases             produits Robux (ProcessReceipt)
      RemoteGuard, Remotes  limite de fréquence et création des remotes
StarterPlayer/StarterPlayerScripts
  Client/
    BikeController          pilotage de sa moto (physique côté client)
    Traffic                 voitures et feux tricolores (locaux à chaque joueur)
    Objective               colonne lumineuse sur l'objectif
    Hud                     toute l'interface
```

## Comment roule la moto

Le serveur construit la moto avec un châssis invisible et deux roues en forme de boule, sans frottement, qui montent les trottoirs. Trois contraintes sont réglées à chaque image par le client du pilote, qui a la physique de sa moto tant qu'il est dessus :

- `Moteur` (LinearVelocity) impose la vitesse dans le plan horizontal. La gravité reste libre, donc un tremplin fait sauter la moto.
- `Equilibre` (AlignOrientation) garde la moto droite, collée à la pente, penchée dans les virages ou sur la roue arrière.
- `Portance` (VectorForce) allège la moto de 35 % pour des sauts plus longs.

Contre un mur ou une voiture, la vitesse est recalée sur la vitesse réelle. Garée, la moto revient au serveur, arrêtée et droite. Les réglages sont dans `driving` de `GameConfig.json` (freinage, turbo, inclinaison, roue arrière, portance), et les stats de chaque moto dans `bikes`.

## Contre la triche

Le client n'envoie que des intentions (appeler sa moto, acheter, choisir une mission), toutes limitées en fréquence. Le serveur suit lui-même la position des joueurs pour valider les points des livraisons et des courses. Il refuse un temps plus court que la distance parcourue à 220 studs/s, et ignore les téléportations. Les cascades sont mesurées par le serveur et plafonnées à 600 € par minute.

## Ce qui n'a pas été vérifié

Le code a été relu, analysé (syntaxe Luau, linter) et le place est relu après génération, mais personne n'y a encore joué. Les points à regarder en premier lors du premier essai :

- la tenue de route : vitesse, virages, freinage, sauts (`driving` dans `GameConfig.json`) ;
- la montée sur la moto et la caméra ;
- la place que prend l'interface sur un petit téléphone ;
- les performances sur téléphone : la ville compte environ 6 000 pièces.
