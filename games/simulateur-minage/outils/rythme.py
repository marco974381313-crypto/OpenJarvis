#!/usr/bin/env python3
"""Simule le rythme du simulateur de minage à partir de src/shared/GameConfig.json.

Joueur simulé : il donne une fraction des coups possibles (60 % par défaut, pour tenir
compte des déplacements entre les rochers), mine toujours le rocher qui rapporte le plus
par coup avec sa pioche, achète chaque pioche dès qu'il peut, et fait un rebirth dès
qu'il a assez de pièces. Le calcul suit les règles du serveur (Mining.luau) : un coup
inflige min(puissance, PV restants), et rapporte dégâts × coinsPerDamage
× multiplicateur de rebirth.
Il ne tient pas compte de la concurrence entre joueurs sur les mêmes rochers.

Utilisation :
    python3 outils/rythme.py
    python3 outils/rythme.py --efficacite 0.8 --heures 3
"""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

CONFIG = Path(__file__).resolve().parent.parent / "src" / "shared" / "GameConfig.json"


def duree(seconds: float) -> str:
    seconds = int(round(seconds))
    h, rest = divmod(seconds, 3600)
    m, s = divmod(rest, 60)
    return f"{h}h{m:02d}m{s:02d}s" if h else f"{m}m{s:02d}s"


def abrege(n: float) -> str:
    suffixes = ["", "K", "M", "B", "T", "Qa", "Qi"]
    if n < 1000:
        return f"{n:.0f}"
    tier = min(int(math.log10(n) // 3), len(suffixes) - 1)
    return f"{n / 10 ** (tier * 3):.2f}".rstrip("0").rstrip(".") + suffixes[tier]


def gain_par_coup(config: dict, tier: int) -> tuple[float, str]:
    """Meilleur gain par coup (hors multiplicateur) avec la pioche n° `tier`."""
    pickaxes = config["pickaxes"]
    tiers = {p["id"]: i for i, p in enumerate(pickaxes)}
    power = pickaxes[tier]["power"]
    best, best_rock = 0.0, ""
    for rock in config["rocks"]:
        if tiers[rock["minPickaxe"]] > tier:
            continue
        hits = math.ceil(rock["hp"] / power)
        per_hit = rock["hp"] * rock["coinsPerDamage"] / hits
        if per_hit > best:
            best, best_rock = per_hit, rock["name"]
    return best, best_rock


def simuler(config: dict, efficacite: float, heures: float):
    coups_par_seconde = efficacite / config["mining"]["cooldown"]
    reb = config["rebirth"]
    pickaxes = config["pickaxes"]
    fin = heures * 3600

    t, coins, tier, rebirths = 0.0, 0.0, 0, 0
    run_start = 0.0
    run1 = []  # (moment, événement)
    rebirth_rows = []  # (n°, moment, durée du run, remontée jusqu'à la dernière pioche)
    remontee = None
    while True:
        mult = reb["multiplierGrowth"] ** rebirths
        par_coup, _ = gain_par_coup(config, tier)
        rate = par_coup * mult * coups_par_seconde
        if tier + 1 < len(pickaxes):
            goal, kind = pickaxes[tier + 1]["price"], "pioche"
        else:
            goal, kind = reb["baseCost"] * reb["costGrowth"] ** rebirths, "rebirth"
        dt = max(0.0, (goal - coins) / rate)
        if t + dt > fin:
            break
        t += dt
        coins += rate * dt
        if kind == "pioche":
            coins -= goal
            tier += 1
            if rebirths == 0:
                run1.append((t, f"{pickaxes[tier]['name']} ({abrege(goal)} pièces)"))
            if tier == len(pickaxes) - 1:
                remontee = t - run_start
        else:
            rebirths += 1
            if rebirths == 1:
                run1.append((t, f"Rebirth 1 ({abrege(goal)} pièces)"))
            rebirth_rows.append((rebirths, t, t - run_start, remontee))
            coins, tier, run_start = 0.0, 0, t
    return coups_par_seconde, run1, rebirth_rows


def main() -> None:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument(
        "--efficacite",
        type=float,
        default=0.6,
        help="fraction des coups possibles (0 à 1)",
    )
    parser.add_argument("--heures", type=float, default=2.0, help="durée simulée")
    parser.add_argument("--config", type=Path, default=CONFIG)
    args = parser.parse_args()

    config = json.loads(args.config.read_text(encoding="utf-8"))
    cps, run1, rows = simuler(config, args.efficacite, args.heures)
    last = config["pickaxes"][-1]["name"].lower()

    print(
        f"Joueur simulé : {args.efficacite:.0%} des coups possibles "
        f"({cps:.2f} coups/s), toujours sur le meilleur rocher accessible, "
        "achète chaque pioche dès qu'il peut, rebirth dès que possible."
    )
    print()
    print("Premier run :")
    print()
    print("| Moment | Événement |")
    print("|---|---|")
    for moment, event in run1:
        print(f"| {duree(moment)} | {event} |")
    print()
    print(f"Rebirths en {args.heures:g} h :")
    print()
    print(f"| n° | Moment | Durée du run | Remontée jusqu'à la {last} |")
    print("|---|---|---|---|")
    for n, moment, run, climb in rows:
        climb_text = duree(climb) if climb is not None else "-"
        print(f"| {n} | {duree(moment)} | {duree(run)} | {climb_text} |")
    if len(rows) >= 2:
        ratios = [rows[i][2] / rows[i - 1][2] for i in range(2, len(rows))]
        if ratios:
            print()
            mean = sum(ratios) / len(ratios)
            print(
                f"À partir du 2e, chaque run dure environ {mean:.2f} fois le précédent."
            )


if __name__ == "__main__":
    main()
