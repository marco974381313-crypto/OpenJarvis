#!/usr/bin/env python3
"""Simule le rythme du simulateur de minage à partir de src/shared/GameConfig.json.

Le joueur simulé donne une fraction des coups possibles. Par défaut c'est 60 %, pour
tenir compte des déplacements entre les rochers. Il mine toujours le rocher qui rapporte
le plus et achète dès qu'il peut l'achat le plus rentable : pioche ou niveau
d'amélioration, au meilleur gain par pièce dépensée. Il fait un rebirth dès que le
rebirth coûte moins que cet achat. Avec la stratégie « moins-cher », il achète toujours
l'option la moins chère.

Le calcul suit les règles du serveur (Rules.luau et Mining.luau) : chaque coup rapporte
puissance × (1 + bonus des améliorations) × coinsPerDamage × multiplicateur de rebirth.
Les pioches et les zones qui demandent des rebirths (minRebirths) ne sont prises en
compte qu'une fois ce nombre de rebirths atteint. Le calcul ne tient pas compte de la
concurrence entre joueurs sur les mêmes rochers.

Utilisation :
    python3 outils/rythme.py
    python3 outils/rythme.py --efficacite 0.8 --heures 3 --strategie moins-cher
"""

from __future__ import annotations

import argparse
import json
import math
import statistics
from dataclasses import dataclass, field
from pathlib import Path

CONFIG = Path(__file__).resolve().parent.parent / "src" / "shared" / "GameConfig.json"
MERGE_SECONDS = 5  # des achats à moins de 5 s d'écart comptent comme un seul moment


def duree(seconds: float) -> str:
    seconds = int(round(seconds))
    h, rest = divmod(seconds, 3600)
    m, s = divmod(rest, 60)
    return f"{h}h{m:02d}m{s:02d}s" if h else f"{m}m{s:02d}s"


def abrege(n: float) -> str:
    suffixes = ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"]
    if n < 1000:
        return f"{n:.0f}"
    tier = min(int(math.log10(n) // 3), len(suffixes) - 1)
    return f"{n / 10 ** (tier * 3):.2f}".rstrip("0").rstrip(".") + suffixes[tier]


@dataclass
class Run:
    start: float
    end: float = 0.0
    buys: list[float] = field(default_factory=list)
    climb: float | None = None  # temps pour atteindre la meilleure pioche accessible
    best: str = ""  # meilleure pioche atteinte pendant le run
    levels: dict[str, int] = field(default_factory=dict)

    def moments(self) -> list[float]:
        merged: list[float] = []
        for t in self.buys:
            if not merged or t - merged[-1] > MERGE_SECONDS:
                merged.append(t)
        return merged

    def gaps(self) -> list[float]:
        points = [self.start, *self.moments(), self.end]
        return [b - a for a, b in zip(points, points[1:])]


class Jeu:
    def __init__(self, config: dict, efficacite: float):
        self.c = config
        self.cps = efficacite / config["mining"]["cooldown"]
        self.pickaxes = config["pickaxes"]
        self.upgrades = config.get("upgrades", [])
        self.tiers = {p["id"]: i for i, p in enumerate(self.pickaxes)}
        needs = [p.get("minRebirths", 0) for p in self.pickaxes]
        if needs != sorted(needs):
            raise SystemExit("Les minRebirths des pioches doivent aller en croissant.")

    def max_tier(self, rebirths: int) -> int:
        """Indice de la meilleure pioche que l'on peut acheter avec `rebirths`."""
        return max(
            i
            for i, p in enumerate(self.pickaxes)
            if p.get("minRebirths", 0) <= rebirths
        )

    def best_cpd(self, tier: int, rebirths: int) -> float:
        return max(
            r["coinsPerDamage"]
            for r in self.c["rocks"]
            if self.tiers[r["minPickaxe"]] <= tier
            and r.get("minRebirths", 0) <= rebirths
        )

    def damage_multiplier(self, levels: dict[str, int]) -> float:
        return 1 + sum(
            u["bonusPerLevel"] * levels.get(u["id"], 0) for u in self.upgrades
        )

    def rate(self, tier: int, levels: dict[str, int], rebirths: int) -> float:
        power = self.pickaxes[tier]["power"] * self.damage_multiplier(levels)
        mult = self.c["rebirth"]["multiplierGrowth"] ** rebirths
        return power * self.best_cpd(tier, rebirths) * mult * self.cps

    def upgrade_cost(self, upgrade: dict, level: int) -> float:
        return upgrade["baseCost"] * upgrade["growth"] ** level

    def rebirth_cost(self, rebirths: int) -> float:
        reb = self.c["rebirth"]
        return reb["baseCost"] * reb["costGrowth"] ** rebirths


def simuler(jeu: Jeu, heures: float, strategie: str):
    fin = heures * 3600
    t, coins, tier, rebirths = 0.0, 0.0, 0, 0
    levels: dict[str, int] = {}
    runs = [Run(start=0.0)]
    first_run: list[tuple[float, str]] = []
    next_milestone = 10
    while True:
        rate = jeu.rate(tier, levels, rebirths)
        options = []  # (prix, gain de revenu, genre, id)
        if tier + 1 <= jeu.max_tier(rebirths):
            price = jeu.pickaxes[tier + 1]["price"]
            gain = jeu.rate(tier + 1, levels, rebirths) - rate
            options.append((price, gain, "pioche", jeu.pickaxes[tier + 1]["id"]))
        for u in jeu.upgrades:
            level = levels.get(u["id"], 0)
            if u.get("maxLevel") is not None and level >= u["maxLevel"]:
                continue
            after = dict(levels, **{u["id"]: level + 1})
            gain = jeu.rate(tier, after, rebirths) - rate
            options.append((jeu.upgrade_cost(u, level), gain, "amélioration", u["id"]))
        if strategie == "moins-cher":
            best = min(options, key=lambda o: o[0]) if options else None
        else:
            best = max(options, key=lambda o: o[1] / o[0]) if options else None
        rebirth_cost = jeu.rebirth_cost(rebirths)
        if best is None or rebirth_cost <= best[0]:
            goal, kind, ident = rebirth_cost, "rebirth", ""
        else:
            goal, kind, ident = best[0], best[2], best[3]

        dt = max(0.0, (goal - coins) / rate)
        if t + dt > fin:
            break
        t += dt
        coins += rate * dt
        run = runs[-1]
        if kind == "rebirth":
            rebirths += 1
            run.end, run.levels = t, dict(levels)
            run.best = jeu.pickaxes[tier]["name"]
            if rebirths == 1:
                first_run.append((t, f"Rebirth 1 ({abrege(goal)} pièces)"))
            coins, tier, levels = 0.0, 0, {}
            runs.append(Run(start=t))
            continue
        coins -= goal
        run.buys.append(t)
        if kind == "pioche":
            tier += 1
            if tier == jeu.max_tier(rebirths):
                run.climb = t - run.start
            if rebirths == 0:
                name = jeu.pickaxes[tier]["name"]
                first_run.append((t, f"{name} ({abrege(goal)} pièces)"))
        else:
            levels[ident] = levels.get(ident, 0) + 1
            total = sum(levels.values())
            if rebirths == 0 and total == 1:
                first_run.append(
                    (t, f"Premier niveau de {ident} ({abrege(goal)} pièces)")
                )
            if rebirths == 0 and total >= next_milestone:
                mult = jeu.damage_multiplier(levels)
                first_run.append(
                    (t, f"{total} niveaux d'amélioration (dégâts ×{mult:g})")
                )
                next_milestone += 10
    return first_run, [r for r in runs if r.end > 0]


def main() -> None:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument(
        "--efficacite", type=float, default=0.6, help="coups donnés (0-1)"
    )
    parser.add_argument("--heures", type=float, default=2.0, help="durée simulée")
    parser.add_argument(
        "--strategie", choices=["rentable", "moins-cher"], default="rentable"
    )
    parser.add_argument("--config", type=Path, default=CONFIG)
    args = parser.parse_args()

    config = json.loads(args.config.read_text(encoding="utf-8"))
    jeu = Jeu(config, args.efficacite)
    first_run, runs = simuler(jeu, args.heures, args.strategie)

    print(
        f"Joueur simulé : {args.efficacite:.0%} des coups possibles "
        f"({jeu.cps:.2f} coups/s), stratégie « {args.strategie} »."
    )
    print()
    print("Premier run :")
    print()
    print("| Moment | Événement |")
    print("|---|---|")
    for moment, event in sorted(first_run):
        print(f"| {duree(moment)} | {event} |")
    print()
    regroupes = f"achats à moins de {MERGE_SECONDS} s regroupés"
    print(f"Rebirths en {args.heures:g} h ({regroupes}) :")
    print()
    print(
        "| n° | Moment | Durée du run | Moments d'achat | Écart médian "
        "| Plus long écart | Niveaux achetés | Meilleure pioche | Temps pour l'avoir |"
    )
    print("|---|---|---|---|---|---|---|---|---|")
    for n, run in enumerate(runs, start=1):
        gaps = run.gaps()
        climb = duree(run.climb) if run.climb is not None else "-"
        print(
            f"| {n} | {duree(run.end)} | {duree(run.end - run.start)} "
            f"| {len(run.moments())} | {duree(statistics.median(gaps))} "
            f"| {duree(max(gaps))} | {sum(run.levels.values())} | {run.best} "
            f"| {climb} |"
        )
    if len(runs) >= 3:
        ratios = [
            (runs[i].end - runs[i].start) / (runs[i - 1].end - runs[i - 1].start)
            for i in range(2, len(runs))
        ]
        mean = sum(ratios) / len(ratios)
        print()
        print(f"À partir du 2e, chaque run dure environ {mean:.2f} fois le précédent.")


if __name__ == "__main__":
    main()
