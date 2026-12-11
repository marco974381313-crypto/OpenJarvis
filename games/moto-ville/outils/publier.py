#!/usr/bin/env python3
"""Met Moto Ville en ligne sur Roblox avec l'API Open Cloud, sans Studio.

Il faut une clé API Open Cloud, créée dans le Creator Hub (Open Cloud > API Keys) et
placée dans la variable d'environnement ROBLOX_API_KEY. Le script ne l'affiche jamais.
Permissions utiles (« Restrict by Experience » désactivé tant que le jeu n'existe pas) :
- universe : write (créer le jeu) et publish ;
- universe-places : write (publier le place) ;
- universe.place : write (facultatif, donner son nom au jeu) ;
- developer-product : write (facultatif, créer les produits Robux).

Étapes, dans l'ordre :
    python3 outils/publier.py --creer     crée le jeu (une seule fois) et enregistre
                                          ses ID dans outils/experience.json
    python3 outils/publier.py --produit   crée les produits Robux et met leurs ID dans
                                          GameConfig.json (relance build_place.py)
    python3 outils/publier.py             publie le .rbxl sur ce jeu

Options : --univers et --lieu pour un jeu existant, --brouillon pour enregistrer une
version sans la mettre en ligne. Avant de publier, le script vérifie que le place est
à jour (build_place.py --check). Il envoie le .rbxl (binaire) : l'API refuse les
places XML (.rbxlx) avec l'erreur « Place Content Corrupted ».

La création de jeu par l'API est marquée « expérimentale » par Roblox : si elle est
refusée, crée le jeu avec Studio et passe ses ID avec --univers et --lieu.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

GAME = Path(__file__).resolve().parent.parent
PLACE_FILE = GAME / "MotoVille.rbxl"
PLACE_TYPE = "application/octet-stream"
CONFIG_FILE = GAME / "src" / "shared" / "GameConfig.json"
IDS_FILE = Path(__file__).resolve().parent / "experience.json"
API = "https://apis.roblox.com"
TEMPLATE_BASEPLATE = 95206881  # modèle « Baseplate » de Studio
GAME_NAME = "Moto Ville"
GAME_DESCRIPTION = (
    "Roule à moto dans la ville de Bellerive : livraisons, courses contre la montre, "
    "sauts et roues arrière. Gagne de l'argent pour t'offrir des motos plus rapides, "
    "du scooter à la superbike !"
)


class ApiError(Exception):
    def __init__(self, code: int, detail: str):
        super().__init__(f"HTTP {code} : {detail}")
        self.code = code


def call(
    method: str,
    path: str,
    key: str,
    body: bytes | None = None,
    content_type: str | None = None,
) -> dict:
    headers = {"x-api-key": key}
    if content_type:
        headers["Content-Type"] = content_type
    request = urllib.request.Request(
        API + path, data=body, method=method, headers=headers
    )
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            text = response.read().decode("utf-8")
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", errors="replace")[:500]
        raise ApiError(error.code, detail) from None
    return json.loads(text) if text.strip() else {}


def multipart(fields: list[tuple[str, bytes, str | None, str | None]]):
    """Corps multipart/form-data : (nom, contenu, nom de fichier, type)."""
    boundary = f"publier-{uuid.uuid4().hex}"
    chunks = []
    for name, payload, filename, ctype in fields:
        head = f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"'
        if filename:
            head += f'; filename="{filename}"'
        head += "\r\n"
        if ctype:
            head += f"Content-Type: {ctype}\r\n"
        chunks.append(head.encode() + b"\r\n" + payload + b"\r\n")
    chunks.append(f"--{boundary}--\r\n".encode())
    return b"".join(chunks), f"multipart/form-data; boundary={boundary}"


def load_ids() -> tuple[int, int] | None:
    if not IDS_FILE.exists():
        return None
    ids = json.loads(IDS_FILE.read_text(encoding="utf-8"))
    return int(ids["universeId"]), int(ids["placeId"])


def creer(key: str) -> tuple[int, int]:
    if IDS_FILE.exists():
        raise SystemExit(f"Le jeu existe déjà ({IDS_FILE.name}) : rien à créer.")
    body = json.dumps({"templatePlaceId": TEMPLATE_BASEPLATE}).encode()
    result = call(
        "POST", "/universes/v1/universes/create", key, body, "application/json"
    )
    universe, place = int(result["universeId"]), int(result["rootPlaceId"])
    IDS_FILE.write_text(
        json.dumps({"universeId": universe, "placeId": place}, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"Jeu créé : univers {universe}, lieu {place} (dans {IDS_FILE.name}).")
    try:
        body = json.dumps(
            {"displayName": GAME_NAME, "description": GAME_DESCRIPTION}
        ).encode()
        call(
            "PATCH",
            f"/cloud/v2/universes/{universe}/places/{place}"
            "?updateMask=displayName,description",
            key,
            body,
            "application/json",
        )
        print(f"Nom du jeu : {GAME_NAME}.")
    except ApiError as error:
        print(f"Nom non modifié ({error}). Renomme le jeu dans le Creator Hub.")
    return universe, place


def creer_produit(key: str, universe: int) -> list[int]:
    """Crée chaque produit de GameConfig.products dont l'ID vaut encore 0."""
    text = CONFIG_FILE.read_text(encoding="utf-8")
    products = [p for p in json.loads(text)["products"] if p["id"] <= 0]
    if not products:
        raise SystemExit("Tous les produits existent déjà.")
    created = []
    for product in products:
        body, ctype = multipart(
            [
                ("name", product["label"].encode(), None, None),
                (
                    "description",
                    f"{product['money']} € dans le jeu".encode(),
                    None,
                    None,
                ),
                ("price", str(product["robux"]).encode(), None, None),
                ("isForSale", b"true", None, None),
            ]
        )
        result = call(
            "POST",
            f"/developer-products/v2/universes/{universe}/developer-products",
            key,
            body,
            ctype,
        )
        product_id = int(result["productId"])
        created.append(product_id)
        pattern = rf'(\{{ "id": )0(, "money": {product["money"]},)'
        text, count = re.subn(pattern, rf"\g<1>{product_id}\g<2>", text, count=1)
        if count == 1:
            print(f"Produit « {product['label']} » créé : ID {product_id}.")
        else:
            print(f"Produit créé : ID {product_id}. Mets-le dans GameConfig.json.")
    CONFIG_FILE.write_text(text, encoding="utf-8")
    print("IDs écrits dans GameConfig.json. Régénère le place, puis publie.")
    return created


def publier_v1(key: str, universe: int, place: int, content: bytes, live: bool):
    version_type = "Published" if live else "Saved"
    result = call(
        "POST",
        f"/universes/v1/{universe}/places/{place}/versions?versionType={version_type}",
        key,
        content,
        PLACE_TYPE,
    )
    return result.get("versionNumber", "?")


def publier_assets(key: str, place: int, content: bytes, live: bool):
    """Méthode récente de la documentation : envoi asynchrone, puis suivi."""
    request = {"assetId": place, "assetType": "Place", "published": live}
    body, ctype = multipart(
        [
            ("request", json.dumps(request).encode(), None, None),
            ("fileContent", content, PLACE_FILE.name, PLACE_TYPE),
        ]
    )
    operation = call("PATCH", f"/assets/v1/assets/{place}", key, body, ctype)
    path = operation.get("path", "")
    for _ in range(90):
        if operation.get("done"):
            break
        time.sleep(2)
        operation = call("GET", f"/assets/v1/{path}", key)
    if not operation.get("done"):
        raise SystemExit(f"Publication toujours en cours après 3 min ({path}).")
    if "error" in operation:
        raise SystemExit(f"Publication refusée : {operation['error']}")
    return operation.get("response", {}).get("revisionId", "?")


def place_is_current() -> bool:
    check = subprocess.run(
        [sys.executable, str(GAME / "build_place.py"), "--check"],
        capture_output=True,
        text=True,
    )
    if check.returncode != 0:
        print(check.stdout + check.stderr, file=sys.stderr)
        print("Régénère d'abord le place : python3 build_place.py", file=sys.stderr)
    return check.returncode == 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("--creer", action="store_true", help="crée le jeu")
    parser.add_argument(
        "--produit", action="store_true", help="crée les produits Robux"
    )
    parser.add_argument("--univers", type=int, help="ID de l'univers d'un jeu existant")
    parser.add_argument("--lieu", type=int, help="ID du lieu (place) d'un jeu existant")
    parser.add_argument(
        "--brouillon",
        action="store_true",
        help="enregistre la version sans la mettre en ligne pour les joueurs",
    )
    args = parser.parse_args()

    key = os.environ.get("ROBLOX_API_KEY", "").strip()
    if not key:
        print("Il manque la clé API : définis ROBLOX_API_KEY.", file=sys.stderr)
        return 1

    try:
        if args.creer:
            creer(key)
            return 0
        if args.univers and args.lieu:
            universe, place = args.univers, args.lieu
        elif ids := load_ids():
            universe, place = ids
        else:
            print(
                "Aucun jeu : lance --creer, ou passe --univers et --lieu.",
                file=sys.stderr,
            )
            return 1
        if args.produit:
            creer_produit(key, universe)
            return 0
        if not place_is_current():
            return 1
        content = PLACE_FILE.read_bytes()
        live = not args.brouillon
        try:
            version = publier_v1(key, universe, place, content, live)
        except ApiError as error:
            if error.code not in (401, 403):
                raise
            print(f"Ancienne méthode refusée ({error.code}), essai de la nouvelle.")
            version = publier_assets(key, place, content, live)
    except ApiError as error:
        print(f"Refusé par Roblox ({error}).", file=sys.stderr)
        if error.code in (401, 403):
            print(
                "Vérifie les permissions de la clé (voir l'aide : --help).",
                file=sys.stderr,
            )
        return 1
    except urllib.error.URLError as error:
        print(f"Impossible de joindre Roblox : {error.reason}", file=sys.stderr)
        return 1

    if live:
        print(f"Version {version} publiée : https://www.roblox.com/games/{place}")
    else:
        print(f"Version {version} enregistrée (pas encore en ligne).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
