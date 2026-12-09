#!/usr/bin/env python3
"""Generates lib/encyclopedia/coriolis_catalogue.dart from EDCD's coriolis-data.

    git clone --depth 1 https://github.com/EDCD/coriolis-data
    tool/update_coriolis.py coriolis-data
    dart format lib/encyclopedia/coriolis_catalogue.dart

coriolis-data (https://github.com/EDCD/coriolis-data) is the data behind the
Coriolis shipyard: the stats of ships and modules and the blueprints of the
engineers. Its LICENSE.md says the data is the intellectual property of
Frontier Developments plc and subject to Frontier's terms; E.D.N.A. credits
both, see lib/help/third_party.dart and doc/coriolis.md.

Modules are named as in lib/ship/module_catalogue.dart (FDevIDs), by their
journal symbol, so that the encyclopedia finds them by the names it lists.
"""

import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "lib/encyclopedia/coriolis_catalogue.dart"
FDEV = ROOT / "lib/ship/module_catalogue.dart"

# The stats shown, in this order; see moduleStatLabel in
# lib/encyclopedia/coriolis.dart for what they mean.
STATS = [
    "mass", "power", "integrity", "cost",
    "pgen", "eff", "optmass", "maxfuel", "minmass", "maxmass",
    "engcap", "engrate", "syscap", "sysrate", "wepcap", "weprate",
    "range", "time", "rate", "fuel", "cargo", "passengers", "bins", "bays",
    "shieldboost", "explres", "kinres", "thermres",
    "hullreinforcement", "shieldreinforcement", "regen", "brokenregen",
    "damage", "piercing", "falloff", "thermload", "distdraw", "fireint",
    "clip", "ammo", "reload", "protection", "jumpboost", "repair",
]
PERCENT_STATS = {"explres", "kinres", "thermres", "shieldboost"}

# Where Coriolis names a ship differently from the game (shipTypeName).
SHIP_NAMES = {"Viper": "Viper Mk III"}


def dart(s: str) -> str:
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$") + "'"


def num(v: float) -> str:
    v = round(float(v), 6)
    return str(int(v)) + ".0" if v == int(v) else repr(v)


def load(path: pathlib.Path):
    return json.loads(path.read_text(encoding="utf-8"))


def fdev_names() -> dict[str, str]:
    pattern = re.compile(r"^  '([^']+)': \(\s*\d+,\s*'[^']*',\s*'((?:[^'\\]|\\.)+)'", re.M)
    return {s: n.replace("\\'", "'") for s, n in pattern.findall(FDEV.read_text(encoding="utf-8"))}


def ships(src: pathlib.Path) -> tuple[list[str], dict[str, set[str]]]:
    rows, armour = [], {}
    for path in sorted((src / "ships").glob("*.json")):
        for ship in load(path).values():
            p = ship["properties"]
            slots = ship["slots"]
            hardpoints = [h if isinstance(h, int) else h["class"] for h in slots["hardpoints"]]
            internals = []
            for s in slots["internal"]:
                if isinstance(s, int):
                    internals.append(f"({s}, null)")
                else:
                    # Restricted: Military, Cargo, Fighter, Limpets, PlanetaryApproachSuite.
                    kind = s.get("name") or ""
                    internals.append(f"({s['class']}, {dart(kind) if kind else 'null'})")
            for b in ship.get("bulkheads", []):
                armour.setdefault("bh", set()).add(b["name"])
            rows.append(
                f"  {dart(SHIP_NAMES.get(p['name'], p['name']))}: ShipSpec("
                f"manufacturer: {dart(p['manufacturer'])}, size: {p['class']}, "
                f"cost: {ship.get('retailCost') or p.get('hullCost') or 0}, "
                f"hullMass: {num(p['hullMass'])}, speed: {num(p['speed'])}, boost: {num(p['boost'])}, "
                f"armour: {num(p['baseArmour'])}, shields: {num(p['baseShieldStrength'])}, "
                f"hardness: {num(p['hardness'])}, masslock: {p['masslock']}, crew: {p.get('crew', 1)}, "
                f"core: [{', '.join(str(c) for c in slots['standard'])}], "
                f"hardpoints: [{', '.join(str(h) for h in hardpoints if h > 0)}], "
                f"utility: {sum(1 for h in hardpoints if h == 0)}, "
                f"internals: [{', '.join(internals)}]),"
            )
    return rows, armour


def modules(src: pathlib.Path, names: dict[str, str]) -> tuple[list[str], dict[str, set[str]]]:
    variants: dict[str, list[str]] = {}
    groups: dict[str, set[str]] = {}
    unnamed = set()
    for path in sorted((src / "modules").glob("*/*.json")):
        for group in load(path).values():
            for m in group:
                symbol = (m.get("symbol") or "").lower()
                name = names.get(symbol)
                if not name:
                    unnamed.add(symbol or m.get("name", "?"))
                    continue
                groups.setdefault(m["grp"], set()).add(name)
                stats = ", ".join(
                    f"{dart(k)}: {num(m[k] * 100 if k in PERCENT_STATS else m[k])}"
                    for k in STATS
                    if isinstance(m.get(k), (int, float)) and not isinstance(m.get(k), bool)
                )
                mount = {"F": "Fixed", "G": "Gimballed", "T": "Turreted"}.get(m.get("mount", ""))
                variants.setdefault(name, []).append(
                    (m.get("class", 0), m.get("rating", ""), mount or "",
                     f"ModuleVariant({m.get('class', 0)}, {dart(m.get('rating', ''))}, "
                     f"{dart(mount) if mount else 'null'}, {dart(m['grp'])}, {{{stats}}}),")
                )
    if unnamed:
        print(f"{len(unnamed)} modules not in FDevIDs, left out: {', '.join(sorted(unnamed)[:8])} ...")
    rows = []
    for name in sorted(variants):
        rows.append(f"  {dart(name)}: [")
        rows += ["    " + v[3] for v in sorted(variants[name], key=lambda v: (v[0], v[1], v[2]))]
        rows.append("  ],")
    return rows, groups


def engineering(src: pathlib.Path, groups: dict[str, set[str]]) -> tuple[list[str], list[str], list[str]]:
    mods = src / "modifications"
    blueprints = load(mods / "blueprints.json")
    specials = load(mods / "specials.json")
    kinds = load(mods / "modifications.json")
    by_group = load(mods / "modules.json")
    engineers: dict[str, dict[str, list[str]]] = {}
    applies: dict[str, set[str]] = {}
    special_applies: dict[str, set[str]] = {}
    for grp, entry in by_group.items():
        for bp, info in entry.get("blueprints", {}).items():
            applies.setdefault(bp, set()).add(grp)
            for g, e in info.get("grades", {}).items():
                known = engineers.setdefault(bp, {}).setdefault(g, [])
                known += [n for n in e.get("engineers", []) if n not in known]
        for key in ("specials", "specials_S", "specials_D"):
            for sp in entry.get(key) or []:
                special_applies.setdefault(sp, set()).add(grp)

    def modules_of(grps: set[str]) -> str:
        return ", ".join(dart(n) for n in sorted({n for g in grps for n in groups.get(g, ())}))

    bp_rows = []
    for fd, bp in sorted(blueprints.items(), key=lambda kv: (kv[1]["name"], kv[0])):
        if not modules_of(applies.get(fd, set())):
            continue
        grades = []
        for g, grade in sorted(bp["grades"].items(), key=lambda kv: int(kv[0])):
            features = []
            for k, (lo, hi) in sorted(grade["features"].items()):
                kind = kinds.get(k, {})
                percent = kind.get("type") == "percentage"
                better = kind.get("higherbetter")
                scale = 100 if percent else 1
                strongest = hi if abs(hi) >= abs(lo) else lo
                good = "null" if better is None or strongest == 0 else str((strongest > 0) == better).lower()
                features.append(f"{dart(k)}: ({num(lo * scale)}, {num(hi * scale)}, percent: {'true' if percent else 'false'}, good: {good})")
            components = ", ".join(f"{dart(c)}: {n}" for c, n in grade["components"].items())
            names = ", ".join(dart(e) for e in engineers.get(fd, {}).get(g, []))
            grades.append(
                f"      BlueprintGrade({int(g)}, engineers: [{names}], "
                f"materials: {{{components}}}, effects: {{{', '.join(features)}}}),"
            )
        bp_rows.append(
            f"  Blueprint({dart(fd)}, {dart(bp['name'])}, modules: [{modules_of(applies[fd])}], grades: [\n"
            + "\n".join(grades)
            + "\n  ]),"
        )
    sp_rows = []
    for fd, sp in sorted(specials.items(), key=lambda kv: kv[1]["name"]):
        mods_of = modules_of(special_applies.get(fd, set()))
        if not mods_of:
            continue
        components = ", ".join(f"{dart(c)}: {n}" for c, n in sp.get("components", {}).items())
        sp_rows.append(
            f"  ExperimentalEffect({dart(fd)}, {dart(sp['name'])}, "
            f"{dart(sp.get('description', ''))}, modules: [{mods_of}], materials: {{{components}}}),"
        )
    return bp_rows, sp_rows


def main(src: pathlib.Path) -> None:
    commit = subprocess.run(
        ["git", "-C", str(src), "log", "-1", "--format=%h %cs"], capture_output=True, text=True
    ).stdout.split()
    if len(commit) != 2:
        sys.exit(f"{src} is not a git checkout of coriolis-data.")
    names = fdev_names()
    ship_rows, armour = ships(src)
    module_rows, groups = modules(src, names)
    for grp, n in armour.items():
        groups.setdefault(grp, set()).update(n)
    bp_rows, sp_rows = engineering(src, groups)
    OUT.write_text(
        "// Generated by tool/update_coriolis.py from EDCD's coriolis-data\n"
        f"// (https://github.com/EDCD/coriolis-data, {commit[0]} of {commit[1]}).\n"
        "// The data is the intellectual property of Frontier Developments plc.\n"
        "// Do not edit by hand.\n\n"
        "import 'package:edna/encyclopedia/coriolis.dart';\n\n"
        f"/// The day of the coriolis-data these tables come from.\nconst coriolisAsOf = {dart(commit[1])};\n\n"
        "/// Ships by name.\nconst Map<String, ShipSpec> coriolisShips = {\n" + "\n".join(ship_rows) + "\n};\n\n"
        "/// Modules by name (as in FDevIDs): every size, rating and mount.\n"
        "const Map<String, List<ModuleVariant>> coriolisModules = {\n" + "\n".join(module_rows) + "\n};\n\n"
        "/// The blueprints of the engineers.\nconst List<Blueprint> coriolisBlueprints = [\n" + "\n".join(bp_rows) + "\n];\n\n"
        "/// The experimental effects.\nconst List<ExperimentalEffect> coriolisExperimentals = [\n" + "\n".join(sp_rows) + "\n];\n",
        encoding="utf-8",
    )
    print(f"{len(ship_rows)} ships, {sum(r.startswith('  ' + chr(39)) for r in module_rows)} modules, "
          f"{len(bp_rows)} blueprints, {len(sp_rows)} experimental effects written to {OUT}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(pathlib.Path(sys.argv[1]))
