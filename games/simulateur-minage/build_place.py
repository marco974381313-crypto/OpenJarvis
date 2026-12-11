#!/usr/bin/env python3
"""Construit SimulateurMinage.rbxlx à partir de default.project.json, sans Rojo.

Ce script ne gère que ce dont ce projet a besoin, avec les règles de nommage de Rojo :
dossiers, `*.server.luau` (Script), `*.client.luau` (LocalScript),
`*.luau` (ModuleScript) et modules JSON (`*.json`, ModuleScript qui renvoie la table).
Si Rojo est installé, `rojo build -o SimulateurMinage.rbxlx` donne le même place.

Utilisation :
    python3 build_place.py            # écrit SimulateurMinage.rbxlx
    python3 build_place.py --check    # échoue si le fichier .rbxlx n'est pas à jour
"""

from __future__ import annotations

import argparse
import json
import math
import re
import sys
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from pathlib import Path
from xml.sax.saxutils import escape, quoteattr

ROOT = Path(__file__).resolve().parent
PROJECT = ROOT / "default.project.json"
OUTPUT = ROOT / "SimulateurMinage.rbxlx"

SCRIPT_SUFFIXES = {
    ".server.luau": "Script",
    ".server.lua": "Script",
    ".client.luau": "LocalScript",
    ".client.lua": "LocalScript",
    ".luau": "ModuleScript",
    ".lua": "ModuleScript",
}
IGNORED_JSON = (".project.json", ".meta.json", ".model.json")
LUAU_KEYWORDS = set(
    "and break continue do else elseif end false for function if in local nil not or"
    " repeat return then true until while".split()
)
IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


@dataclass
class Item:
    class_name: str
    name: str
    source: str | None = None
    children: list[Item] = field(default_factory=list)


def luau_string(text: str) -> str:
    out = []
    for char in text:
        if char == "\\":
            out.append("\\\\")
        elif char == '"':
            out.append('\\"')
        elif char == "\n":
            out.append("\\n")
        elif char == "\r":
            out.append("\\r")
        elif char == "\t":
            out.append("\\t")
        elif ord(char) < 32:
            out.append(f"\\{ord(char):03d}")
        else:
            out.append(char)
    return '"' + "".join(out) + '"'


def luau_literal(value, indent: int = 0) -> str:
    """Convertit une valeur JSON en littéral Luau."""
    inner = "\t" * (indent + 1)
    outer = "\t" * indent
    if value is None:
        raise ValueError("null n'a pas d'équivalent dans une table Luau")
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        if isinstance(value, float) and not math.isfinite(value):
            raise ValueError(f"nombre non fini : {value}")
        return repr(value)
    if isinstance(value, str):
        return luau_string(value)
    if isinstance(value, list):
        if not value:
            return "{}"
        parts = [f"{inner}{luau_literal(v, indent + 1)}," for v in value]
        return "{\n" + "\n".join(parts) + f"\n{outer}}}"
    if isinstance(value, dict):
        if not value:
            return "{}"
        parts = []
        for key, v in value.items():
            if IDENTIFIER.match(key) and key not in LUAU_KEYWORDS:
                lhs = key
            else:
                lhs = f"[{luau_string(key)}]"
            parts.append(f"{inner}{lhs} = {luau_literal(v, indent + 1)},")
        return "{\n" + "\n".join(parts) + f"\n{outer}}}"
    raise TypeError(f"type JSON inattendu : {type(value).__name__}")


def json_module(path: Path) -> str:
    data = json.loads(path.read_text(encoding="utf-8"))
    header = (
        f"-- Généré depuis {path.relative_to(ROOT).as_posix()} par build_place.py.\n"
    )
    return header + "return " + luau_literal(data) + "\n"


def file_item(path: Path) -> Item | None:
    name = path.name
    for suffix, class_name in SCRIPT_SUFFIXES.items():
        if name.endswith(suffix):
            stem = name[: -len(suffix)]
            if stem == "init":
                raise SystemExit(
                    f"{path} : fichiers init.* non gérés ici, utilise Rojo"
                )
            return Item(class_name, stem, path.read_text(encoding="utf-8"))
    if name.endswith(".json") and not name.endswith(IGNORED_JSON):
        return Item("ModuleScript", name[: -len(".json")], json_module(path))
    return None


def directory_item(path: Path, name: str) -> Item:
    item = Item("Folder", name)
    for child in sorted(path.iterdir(), key=lambda p: p.name):
        if child.name.startswith("."):
            continue
        sub = directory_item(child, child.name) if child.is_dir() else file_item(child)
        if sub is not None:
            item.children.append(sub)
    return item


def node_item(name: str, node: dict) -> Item:
    if "$path" in node:
        path = (ROOT / node["$path"]).resolve()
        if path.is_dir():
            item = directory_item(path, name)
        else:
            item = file_item(path)
            if item is None:
                raise SystemExit(f"{path} : type de fichier non géré")
            item.name = name
    else:
        item = Item(node.get("$className", name), name)
    for key, child in node.items():
        if not key.startswith("$"):
            item.children.append(node_item(key, child))
    return item


def cdata(text: str) -> str:
    # « ]]> » fermerait la section CDATA : on la coupe en deux.
    return "<![CDATA[" + text.replace("]]>", "]]]]><![CDATA[>") + "]]>"


def write_item(item: Item, lines: list[str], depth: int, counter: list[int]) -> None:
    pad = "\t" * depth
    counter[0] += 1
    referent = f"RBX{counter[0]:032X}"
    lines.append(
        f"{pad}<Item class={quoteattr(item.class_name)} referent={quoteattr(referent)}>"
    )
    lines.append(f"{pad}\t<Properties>")
    lines.append(f'{pad}\t\t<string name="Name">{escape(item.name)}</string>')
    if item.source is not None:
        source = cdata(item.source)
        lines.append(
            f'{pad}\t\t<ProtectedString name="Source">{source}</ProtectedString>'
        )
    lines.append(f"{pad}\t</Properties>")
    for child in item.children:
        write_item(child, lines, depth + 1, counter)
    lines.append(f"{pad}</Item>")


def build() -> tuple[str, list[Item]]:
    project = json.loads(PROJECT.read_text(encoding="utf-8"))
    tree = project["tree"]
    services = [
        node_item(key, node) for key, node in tree.items() if not key.startswith("$")
    ]
    lines = [
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
    ]
    counter = [0]
    for service in services:
        write_item(service, lines, 1, counter)
    lines.append("</roblox>")
    return "\n".join(lines) + "\n", services


def collect_scripts(items: list[Item], prefix: str = "") -> dict[str, str]:
    scripts = {}
    for item in items:
        path = f"{prefix}{item.name}"
        if item.source is not None:
            scripts[path] = item.source
        scripts.update(collect_scripts(item.children, path + "."))
    return scripts


def verify(xml_text: str, services: list[Item]) -> int:
    """Relit le XML produit et vérifie que chaque script ressort identique."""
    root = ET.fromstring(xml_text)
    found = {}

    def walk(element: ET.Element, prefix: str) -> None:
        for child in element.findall("Item"):
            props = child.find("Properties")
            name = props.find("string[@name='Name']").text or ""
            source = props.find("ProtectedString[@name='Source']")
            path = f"{prefix}{name}"
            if source is not None:
                found[path] = source.text or ""
            walk(child, path + ".")

    walk(root, "")
    expected = collect_scripts(services)
    if found != expected:
        missing = set(expected) ^ set(found)
        changed = [k for k in expected if k in found and found[k] != expected[k]]
        raise SystemExit(
            f"Vérification du XML échouée. Différences : {sorted(missing)} {changed}"
        )
    return len(found)


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="vérifie que le .rbxlx est à jour sans l'écrire",
    )
    parser.add_argument(
        "-o", "--output", type=Path, default=OUTPUT, help="fichier de sortie"
    )
    args = parser.parse_args()

    xml_text, services = build()
    count = verify(xml_text, services)

    if args.check:
        current = (
            args.output.read_text(encoding="utf-8") if args.output.exists() else ""
        )
        if current != xml_text:
            print(f"{args.output.name} n'est pas à jour : lance python3 build_place.py")
            return 1
        print(f"{args.output.name} est à jour ({count} scripts).")
        return 0

    args.output.write_text(xml_text, encoding="utf-8")
    for path in sorted(collect_scripts(services)):
        print(f"  {path}")
    print(f"{args.output.name} écrit : {count} scripts, XML relu et vérifié.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
