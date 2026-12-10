#!/usr/bin/env python3
"""Simulateur de rythme pour les économies de jeux Roblox de type simulateur.

Simule un joueur « glouton », seconde par seconde : il gagne de la monnaie,
achète dès qu'il le peut l'amélioration qui rapporte le plus de revenu par
pièce dépensée, et fait un rebirth dès qu'il atteint le seuil requis. Affiche
le moment où chaque jalon est atteint et combien de temps le joueur attend
entre deux achats : c'est ce chiffre qui décide si un simulateur paraît
gratifiant ou interminable.

Utilisation :
    python simulate_pacing.py config.json
    python simulate_pacing.py --example > config.json   # config de départ

Bibliothèque standard uniquement. Tous les nombres sont des flottants, comme
en Luau. Les clés du fichier JSON restent en anglais.
"""

from __future__ import annotations

import argparse
import json
import math
import statistics
import sys

EXAMPLE_CONFIG = {
    "duration_minutes": 120,
    "report_every_minutes": 10,
    "income": {
        "clicks_per_second": 5,
        "base_per_click": 1,
        "passive_per_second": 0,
    },
    "upgrades": [
        {
            "name": "Outil",
            "category": "tool",
            "base_cost": 15,
            "growth": 1.18,
            "bonus_per_level": 0.5,
        },
        {
            "name": "Sac à dos",
            "category": "capacity",
            "base_cost": 50,
            "growth": 1.22,
            "bonus_per_level": 0.35,
        },
        {
            "name": "Emplacement de pet",
            "category": "pets",
            "base_cost": 500,
            "growth": 1.6,
            "bonus_per_level": 1.0,
            "max_level": 8,
        },
    ],
    "rebirth": {
        "base_requirement": 250000,
        "requirement_growth": 4.0,
        "bonus_per_rebirth": 1.0,
        "resets_upgrades": True,
    },
    "milestones": [1e3, 1e5, 1e7, 1e9],
}


def abbreviate(n: float) -> str:
    suffixes = ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"]
    if n < 1000:
        return f"{n:.0f}"
    tier = min(int(math.log10(n) // 3), len(suffixes) - 1)
    return f"{n / 10 ** (tier * 3):.2f}".rstrip("0").rstrip(".") + suffixes[tier]


def fmt_time(seconds: float) -> str:
    seconds = int(seconds)
    h, rem = divmod(seconds, 3600)
    m, s = divmod(rem, 60)
    return f"{h}h{m:02d}m{s:02d}s" if h else f"{m}m{s:02d}s"


class Sim:
    def __init__(self, cfg: dict):
        self.cfg = cfg
        self.upgrades = cfg.get("upgrades", [])
        self.levels = [0] * len(self.upgrades)
        self.rebirths = 0
        self.coins = 0.0
        self.lifetime = 0.0

    def cost(self, i: int) -> float:
        u = self.upgrades[i]
        return u["base_cost"] * u["growth"] ** self.levels[i]

    def multiplier(self, levels: list[int] | None = None) -> float:
        levels = self.levels if levels is None else levels
        # Les bonus s'additionnent dans une catégorie et se multiplient entre
        # catégories.
        by_category: dict[str, float] = {}
        for u, lvl in zip(self.upgrades, levels):
            cat = u.get("category", u["name"])
            by_category[cat] = by_category.get(cat, 0.0) + u["bonus_per_level"] * lvl
        mult = 1.0
        for bonus in by_category.values():
            mult *= 1.0 + bonus
        rb = self.cfg.get("rebirth") or {}
        mult *= 1.0 + rb.get("bonus_per_rebirth", 0.0) * self.rebirths
        return mult

    def income_per_second(self, levels: list[int] | None = None) -> float:
        inc = self.cfg["income"]
        active = inc.get("clicks_per_second", 0) * inc.get("base_per_click", 0)
        return (active + inc.get("passive_per_second", 0)) * self.multiplier(levels)

    def best_affordable(self) -> int | None:
        base = self.income_per_second()
        best, best_score = None, 0.0
        for i, u in enumerate(self.upgrades):
            if "max_level" in u and self.levels[i] >= u["max_level"]:
                continue
            c = self.cost(i)
            if c > self.coins:
                continue
            trial = list(self.levels)
            trial[i] += 1
            gain = self.income_per_second(trial) - base
            score = gain / c
            if score > best_score:
                best, best_score = i, score
        return best

    def rebirth_requirement(self) -> float | None:
        rb = self.cfg.get("rebirth")
        if not rb:
            return None
        return rb["base_requirement"] * rb["requirement_growth"] ** self.rebirths


def run(cfg: dict) -> None:
    sim = Sim(cfg)
    duration = int(cfg.get("duration_minutes", 60) * 60)
    window = int(cfg.get("report_every_minutes", 10) * 60)
    milestones = sorted(cfg.get("milestones", []))
    next_milestone = 0

    events: list[str] = []
    first_buy: dict[str, int] = {}
    rows = []
    window_purchases: list[int] = []

    for t in range(1, duration + 1):
        earned = sim.income_per_second()
        sim.coins += earned
        sim.lifetime += earned

        while (
            next_milestone < len(milestones)
            and sim.lifetime >= milestones[next_milestone]
        ):
            reached = abbreviate(milestones[next_milestone])
            events.append(f"{fmt_time(t):>10}  gains cumulés : {reached} atteints")
            next_milestone += 1

        req = sim.rebirth_requirement()
        if req is not None and sim.coins >= req:
            sim.rebirths += 1
            sim.coins = 0.0
            if cfg["rebirth"].get("resets_upgrades", True):
                sim.levels = [0] * len(sim.upgrades)
            events.append(
                f"{fmt_time(t):>10}  REBIRTH n°{sim.rebirths}"
                f" (requis : {abbreviate(req)}), multiplicateur x{sim.multiplier():.2f}"
            )
            continue

        while (i := sim.best_affordable()) is not None:
            sim.coins -= sim.cost(i)
            sim.levels[i] += 1
            window_purchases.append(t)
            name = sim.upgrades[i]["name"]
            if name not in first_buy:
                first_buy[name] = t
                events.append(f"{fmt_time(t):>10}  premier achat : {name}")

        if t % window == 0:
            gaps = [b - a for a, b in zip(window_purchases, window_purchases[1:])]
            rows.append(
                (
                    fmt_time(t),
                    len(window_purchases),
                    f"{statistics.median(gaps):.0f}s" if gaps else "-",
                    abbreviate(sim.income_per_second()) + "/s",
                    sim.rebirths,
                    abbreviate(sim.coins),
                )
            )
            window_purchases = []

    print("Jalons")
    print("------")
    print("\n".join(events) if events else "(aucun atteint)")
    print()
    print("Rythme par période")
    print("------------------")
    header = ("temps", "achats", "écart méd.", "revenu", "rebirths", "pièces")
    print("{:>10} {:>10} {:>11} {:>12} {:>9} {:>10}".format(*header))
    for row in rows:
        print("{:>10} {:>10} {:>11} {:>12} {:>9} {:>10}".format(*row))
    print()
    never = [u["name"] for u in sim.upgrades if u["name"] not in first_buy]
    if never:
        print("Jamais acheté :", ", ".join(never))
    req = sim.rebirth_requirement()
    if req is not None and sim.rebirths == 0:
        print(
            f"Aucun rebirth atteint en {fmt_time(duration)}"
            f" (requis : {abbreviate(req)})."
        )
    print(
        "Niveaux finaux :",
        {u["name"]: lvl for u, lvl in zip(sim.upgrades, sim.levels)},
    )


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("config", nargs="?", help="fichier de config JSON")
    parser.add_argument(
        "--example",
        action="store_true",
        help="affiche une config de départ et quitte",
    )
    args = parser.parse_args()
    if args.example:
        json.dump(EXAMPLE_CONFIG, sys.stdout, indent=2, ensure_ascii=False)
        print()
        return 0
    if not args.config:
        parser.error("indique un fichier de config, ou --example pour en obtenir un")
    with open(args.config, encoding="utf-8") as fh:
        run(json.load(fh))
    return 0


if __name__ == "__main__":
    sys.exit(main())
