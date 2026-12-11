#!/usr/bin/env python3
"""Construit le place à partir de default.project.json, sans Rojo.

Deux fichiers, avec le même contenu :
- SimulateurMinage.rbxlx (XML), lisible, à ouvrir dans Studio ;
- SimulateurMinage.rbxl (binaire), celui que publie outils/publier.py : l'API
  Open Cloud refuse les places XML (« Place Content Corrupted »).

Ce script ne gère que ce dont ce projet a besoin, avec les règles de nommage de Rojo :
dossiers, `*.server.luau` (Script), `*.client.luau` (LocalScript),
`*.luau` (ModuleScript) et modules JSON (`*.json`, ModuleScript qui renvoie la table).
Si Rojo est installé, `rojo build -o SimulateurMinage.rbxl` donne le même place.

Utilisation :
    python3 build_place.py            # écrit les deux fichiers et les relit
    python3 build_place.py --check    # échoue si l'un des deux n'est pas à jour
"""

from __future__ import annotations

import argparse
import json
import math
import re
import struct
import sys
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from pathlib import Path
from xml.sax.saxutils import escape, quoteattr

ROOT = Path(__file__).resolve().parent
PROJECT = ROOT / "default.project.json"
OUTPUT = ROOT / "SimulateurMinage.rbxlx"
OUTPUT_BINARY = ROOT / "SimulateurMinage.rbxl"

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


# Format binaire : en-tête, puis des blocs META, INST (une classe et ses instances),
# PROP (une propriété pour toutes les instances d'une classe), PRNT (les parents)
# et END. Les blocs sont écrits non compressés (longueur compressée 0), ce que le
# format autorise. Name et Source sont des chaînes (type 0x01).
BINARY_MAGIC = b"<roblox!\x89\xff\r\n\x1a\n"
STRING_TYPE = 0x01


def pack_string(text: str) -> bytes:
    raw = text.encode("utf-8")
    return struct.pack("<I", len(raw)) + raw


def pack_referents(refs: list[int]) -> bytes:
    """Entiers 32 bits : écarts successifs, zigzag, gros-boutiste, octets entrelacés."""
    words, last = [], 0
    for ref in refs:
        delta, last = ref - last, ref
        words.append(struct.pack(">I", ((delta << 1) ^ (delta >> 31)) & 0xFFFFFFFF))
    return bytes(word[i] for i in range(4) for word in words)


def unpack_referents(data: bytes, offset: int, count: int) -> tuple[list[int], int]:
    refs, last = [], 0
    for n in range(count):
        word = bytes(data[offset + i * count + n] for i in range(4))
        zigzag = struct.unpack(">I", word)[0]
        last += (zigzag >> 1) ^ -(zigzag & 1)
        refs.append(last)
    return refs, offset + 4 * count


def chunk(name: bytes, data: bytes) -> bytes:
    return name + struct.pack("<III", 0, len(data), 0) + data


def build_binary(services: list[Item]) -> bytes:
    nodes: list[tuple[Item, int, bool]] = []  # (élément, référent du parent, service)

    def walk(item: Item, parent: int) -> None:
        ref = len(nodes)
        nodes.append((item, parent, parent < 0))
        for child in item.children:
            walk(child, ref)

    for service in services:
        walk(service, -1)
    classes: dict[str, list[int]] = {}
    for ref, (item, _, _) in enumerate(nodes):
        classes.setdefault(item.class_name, []).append(ref)
    names = sorted(classes)

    out = bytearray(BINARY_MAGIC)
    out += struct.pack("<HII", 0, len(names), len(nodes)) + bytes(8)
    meta = pack_string("ExplicitAutoJoints") + pack_string("true")
    out += chunk(b"META", struct.pack("<I", 1) + meta)
    for class_id, name in enumerate(names):
        refs = classes[name]
        service = nodes[refs[0]][2]
        if any(nodes[ref][2] != service for ref in refs):
            raise SystemExit(f"{name} : classe à la fois service et non-service")
        data = struct.pack("<I", class_id) + pack_string(name)
        data += struct.pack("<BI", int(service), len(refs)) + pack_referents(refs)
        if service:
            data += bytes([1]) * len(refs)
        out += chunk(b"INST", data)
    for class_id, name in enumerate(names):
        items = [nodes[ref][0] for ref in classes[name]]
        props = {"Name": [item.name for item in items]}
        if any(item.source is not None for item in items):
            props["Source"] = [item.source or "" for item in items]
        for prop, values in props.items():
            data = struct.pack("<I", class_id) + pack_string(prop)
            data += bytes([STRING_TYPE]) + b"".join(pack_string(v) for v in values)
            out += chunk(b"PROP", data)
    parents = [parent for _, parent, _ in nodes]
    data = struct.pack("<BI", 0, len(nodes))
    data += pack_referents(list(range(len(nodes)))) + pack_referents(parents)
    out += chunk(b"PRNT", data)
    out += b"END\x00" + struct.pack("<III", 0, 9, 0) + b"</roblox>"
    return bytes(out)


def read_binary(data: bytes) -> dict[str, str]:
    """Relit un .rbxl écrit par build_binary : chemin de chaque script -> source."""
    if not data.startswith(BINARY_MAGIC):
        raise SystemExit("rbxl : en-tête invalide")
    offset = len(BINARY_MAGIC)
    _, class_count, instance_count = struct.unpack_from("<HII", data, offset)
    offset += 10 + 8
    class_refs: dict[int, list[int]] = {}
    names: dict[int, str] = {}
    sources: dict[int, str] = {}
    parents: dict[int, int] = {}

    def read_string(pos: int) -> tuple[str, int]:
        (size,) = struct.unpack_from("<I", body, pos)
        return body[pos + 4 : pos + 4 + size].decode("utf-8"), pos + 4 + size

    while True:
        name = data[offset : offset + 4]
        compressed, size, _ = struct.unpack_from("<III", data, offset + 4)
        if compressed:
            raise SystemExit("rbxl : bloc compressé inattendu")
        body = data[offset + 16 : offset + 16 + size]
        offset += 16 + size
        if name == b"END\x00":
            break
        if name == b"INST":
            (class_id,) = struct.unpack_from("<I", body, 0)
            _, pos = read_string(4)
            _, count = struct.unpack_from("<BI", body, pos)
            class_refs[class_id], _ = unpack_referents(body, pos + 5, count)
        elif name == b"PROP":
            (class_id,) = struct.unpack_from("<I", body, 0)
            prop, pos = read_string(4)
            if body[pos] != STRING_TYPE:
                raise SystemExit(f"rbxl : type inattendu pour {prop}")
            pos += 1
            for ref in class_refs[class_id]:
                value, pos = read_string(pos)
                if prop == "Name":
                    names[ref] = value
                elif prop == "Source":
                    sources[ref] = value
        elif name == b"PRNT":
            (count,) = struct.unpack_from("<I", body, 1)
            children, pos = unpack_referents(body, 5, count)
            owners, _ = unpack_referents(body, pos, count)
            parents.update(zip(children, owners))
    if len(class_refs) != class_count or len(names) != instance_count:
        raise SystemExit("rbxl : nombre de classes ou d'instances incohérent")

    def path(ref: int) -> str:
        parent = parents[ref]
        return names[ref] if parent < 0 else f"{path(parent)}.{names[ref]}"

    return {path(ref): source for ref, source in sources.items()}


def collect_scripts(items: list[Item], prefix: str = "") -> dict[str, str]:
    scripts = {}
    for item in items:
        path = f"{prefix}{item.name}"
        if item.source is not None:
            scripts[path] = item.source
        scripts.update(collect_scripts(item.children, path + "."))
    return scripts


def compare(label: str, found: dict[str, str], services: list[Item]) -> int:
    expected = collect_scripts(services)
    if found != expected:
        missing = set(expected) ^ set(found)
        changed = [k for k in expected if k in found and found[k] != expected[k]]
        raise SystemExit(
            f"Vérification {label} échouée. Différences : {sorted(missing)} {changed}"
        )
    return len(found)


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
    return compare("du XML", found, services)


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="vérifie que les fichiers sont à jour sans les écrire",
    )
    args = parser.parse_args()

    xml_text, services = build()
    count = verify(xml_text, services)
    binary = build_binary(services)
    compare("du rbxl", read_binary(binary), services)
    outputs = [(OUTPUT, xml_text.encode("utf-8")), (OUTPUT_BINARY, binary)]

    if args.check:
        stale = [
            f.name
            for f, content in outputs
            if not f.exists() or f.read_bytes() != content
        ]
        if stale:
            print(f"{', '.join(stale)} pas à jour : lance python3 build_place.py")
            return 1
        print(f"{OUTPUT.name} et {OUTPUT_BINARY.name} sont à jour ({count} scripts).")
        return 0

    for output, content in outputs:
        output.write_bytes(content)
    for path in sorted(collect_scripts(services)):
        print(f"  {path}")
    print(
        f"{OUTPUT.name} et {OUTPUT_BINARY.name} écrits : {count} scripts, "
        "relus et vérifiés."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
