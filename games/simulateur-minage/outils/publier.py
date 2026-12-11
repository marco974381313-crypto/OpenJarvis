#!/usr/bin/env python3
"""Publie SimulateurMinage.rbxlx sur Roblox avec l'API Open Cloud, sans ouvrir Studio.

La toute première mise en ligne se fait dans Roblox Studio (Fichier > Publier sur
Roblox) : c'est elle qui crée l'expérience. Ce script sert ensuite aux mises à jour.

Il faut :
- l'ID de l'univers et l'ID du lieu de l'expérience, visibles dans le Creator Hub ;
- une clé API Open Cloud avec l'accès « universe-places » en écriture pour cette
  expérience, dans la variable d'environnement ROBLOX_API_KEY. Le script ne
  l'affiche jamais.

Le script vérifie d'abord que le .rbxlx est à jour (build_place.py --check).

Utilisation :
    ROBLOX_API_KEY=... python3 outils/publier.py --univers 123 --lieu 456
    ROBLOX_API_KEY=... python3 outils/publier.py --univers 123 --lieu 456 --brouillon
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

GAME = Path(__file__).resolve().parent.parent
PLACE_FILE = GAME / "SimulateurMinage.rbxlx"
API = "https://apis.roblox.com/universes/v1/{univers}/places/{lieu}/versions"


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("--univers", type=int, required=True, help="ID de l'univers")
    parser.add_argument("--lieu", type=int, required=True, help="ID du lieu (place)")
    parser.add_argument(
        "--brouillon",
        action="store_true",
        help="enregistre la version sans la mettre en ligne pour les joueurs",
    )
    parser.add_argument("--fichier", type=Path, default=PLACE_FILE)
    args = parser.parse_args()

    key = os.environ.get("ROBLOX_API_KEY", "").strip()
    if not key:
        print("Il manque la clé API : définis ROBLOX_API_KEY.", file=sys.stderr)
        return 1

    if args.fichier == PLACE_FILE:
        check = subprocess.run(
            [sys.executable, str(GAME / "build_place.py"), "--check"],
            capture_output=True,
            text=True,
        )
        if check.returncode != 0:
            print(check.stdout + check.stderr, file=sys.stderr)
            print("Régénère d'abord le place : python3 build_place.py", file=sys.stderr)
            return 1

    version_type = "Saved" if args.brouillon else "Published"
    url = API.format(univers=args.univers, lieu=args.lieu)
    request = urllib.request.Request(
        f"{url}?versionType={version_type}",
        data=args.fichier.read_bytes(),
        method="POST",
        headers={"x-api-key": key, "Content-Type": "application/xml"},
    )
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            body = json.loads(response.read().decode("utf-8") or "{}")
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", errors="replace")[:500]
        print(f"Refusé par Roblox (HTTP {error.code}) : {detail}", file=sys.stderr)
        if error.code in (401, 403):
            print(
                "Vérifie que la clé a l'accès « universe-places » en écriture pour "
                "cette expérience, et que son adresse IP est autorisée.",
                file=sys.stderr,
            )
        return 1
    except urllib.error.URLError as error:
        print(f"Impossible de joindre Roblox : {error.reason}", file=sys.stderr)
        return 1

    version = body.get("versionNumber", "?")
    if args.brouillon:
        print(f"Version {version} enregistrée (pas encore en ligne).")
    else:
        print(f"Version {version} publiée : les nouveaux serveurs l'utilisent.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
