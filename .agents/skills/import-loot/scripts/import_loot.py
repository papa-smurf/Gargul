#!/usr/bin/env python3
"""Import curated raid loot from other add-ons into Data/Loot.

Usage:
    python3 import_loot.py check [version ...]
    python3 import_loot.py verify [version ...] [--refresh]
    python3 import_loot.py write [version ...]

check   reads the add-ons in .agents/local and lists what differs from Data/Loot.
verify  checks every item against Wowhead's tooltip data for its game version.
write   generates Data/Loot/<Version>.lua and Data/Loot/Names/<locale>.lua.

Sources, versions, name aliases and corrections live in ../sources.json.
Downloads are cached outside the repo, in ~/.cache/gargul-import-loot.
"""

import argparse
import csv
import io
import json
import re
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

SKILL_DIR = Path(__file__).resolve().parent.parent
ROOT = SKILL_DIR.parents[2]
CONFIG = json.loads((SKILL_DIR / "sources.json").read_text(encoding="utf-8"))
CACHE = Path.home() / ".cache" / "gargul-import-loot"
READER = SKILL_DIR / "scripts" / "read_source.lua"
LUA = ROOT / "Scripts" / "bin" / ("lua5.1.exe" if sys.platform == "win32" else "lua5.1")
LOOT_DIR = ROOT / "Data" / "Loot"
REPORT_DIR = CACHE / "reports"

# Gargul's locale files and the game locale they cover (es also covers esMX).
LOCALES = {
    "cn": "zhCN", "de": "deDE", "es": "esES", "fr": "frFR", "it": "itIT",
    "ko": "koKR", "pt": "ptBR", "ru": "ruRU", "tw": "zhTW",
}
LOCALE_GUARDS = {"es": ["esES", "esMX"]}

GUARDS = {
    "era": "if (not GL.isEra or GL.isForever or GL.isSoD) then return; end",
    "sod": "if (not GL.isSoD) then return; end",
    "forever": "if (not GL.isForever) then return; end",
    "tbc": "if (math.floor(GL.tocVersion / 10000) ~= 2) then return; end",
    "wrath": "if (math.floor(GL.tocVersion / 10000) ~= 3) then return; end",
    "cata": "if (math.floor(GL.tocVersion / 10000) ~= 4) then return; end",
    "mists": "if (math.floor(GL.tocVersion / 10000) ~= 5) then return; end",
}

USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"


class ImportError_(Exception):
    pass


# ---------------------------------------------------------------- helpers

def http(url, retries=3):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            if error.code == 404:
                return None
            if error.code in (403, 429, 503) and attempt < retries - 1:
                time.sleep(5 * (attempt + 1))
                continue
            raise ImportError_(f"HTTP {error.code} for {url}")
        except (urllib.error.URLError, TimeoutError) as error:
            if attempt == retries - 1:
                raise ImportError_(f"Can't reach {url} ({error}). Does this shell have network access?")
            time.sleep(2)


def cached(path, fetch):
    path = CACHE / path
    if path.exists():
        return path.read_bytes()
    data = fetch()
    if data is not None:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    return data


def norm(name):
    name = (name or "").lower().replace("\u2019", "'")
    name = re.sub(r"^the ", "", name)
    return re.sub(r"[^a-z0-9]+", "", name)


def matches_any(name, patterns):
    return any(re.search(pattern, name.strip(), re.IGNORECASE) for pattern in patterns)


def read_lua(*args):
    result = subprocess.run([str(LUA), str(READER), *args], capture_output=True, cwd=ROOT)
    if result.returncode != 0:
        raise ImportError_(f"Reading {args[1]} failed: {result.stderr.decode('utf-8', 'replace').strip()}")
    return json.loads(result.stdout.decode("utf-8"))


# ---------------------------------------------------------------- game data (wago.tools)

_builds = None


def wago_build(version):
    """The build wago.tools serves for this version, nil for the latest of its product."""
    global _builds
    settings = CONFIG["versions"][version]["wago"]
    if "version" not in settings:
        return None
    if _builds is None:
        _builds = json.loads(http("https://wago.tools/api/builds"))
    for build in _builds.get(settings["product"], []):
        if build["version"].startswith(settings["version"]):
            return build["version"]
    raise ImportError_(f"wago.tools has no {settings['product']} build starting with {settings['version']}")


def wago_table(version, table, locale="enUS"):
    settings = CONFIG["versions"][version]["wago"]
    build = wago_build(version)
    query = f"build={build}" if build else f"product={settings['product']}"
    if locale != "enUS":
        query += f"&locale={locale}"
    key = f"wago/{build or settings['product']}/{table}.{locale}.csv"
    data = cached(key, lambda: http(f"https://wago.tools/db2/{table}/csv?{query}"))
    return list(csv.DictReader(io.StringIO(data.decode("utf-8"))))


def game_maps(version, locale="enUS"):
    return {int(row["ID"]): row for row in wago_table(version, "Map", locale)}


def game_encounters(version, locale="enUS"):
    return {int(row["ID"]): row for row in wago_table(version, "DungeonEncounter", locale)}


def lfg_icons(product):
    """Map ID > dungeon finder icon file ID from one product's LfgDungeons table."""
    data = cached(f"wago/{product}/LfgDungeons.enUS.csv",
                  lambda: http(f"https://wago.tools/db2/LfgDungeons/csv?product={product}"))
    icons = {}
    for row in csv.DictReader(io.StringIO(data.decode("utf-8"))):
        if row["IconTextureFileID"] not in ("", "0") and row["MapID"] not in ("", "0"):
            icons.setdefault(int(row["MapID"]), int(row["IconTextureFileID"]))
    return icons


def file_exists(version, file_id):
    """Whether this version's client ships the file, asked once and remembered."""
    settings = CONFIG["versions"][version]["wago"]
    build = wago_build(version)
    key = build or settings["product"]
    path = CACHE / "wago" / key / "files.json"
    known = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
    if str(file_id) not in known:
        query = f"build={build}" if build else f"product={settings['product']}"
        known[str(file_id)] = http(f"https://wago.tools/api/casc/{file_id}?{query}") is not None
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(known), encoding="utf-8")
    return known[str(file_id)]


def instance_icons(version, instances):
    """Give every instance an icon: its own dungeon finder icon, else the generic raid or dungeon one.

    Era, TBC and Forever ship the icons without linking them to their maps, so the links come from the
    version's own table first and then from the later clients. Files the client doesn't have are skipped.
    """
    settings = CONFIG["icons"]
    products = [CONFIG["versions"][version]["wago"]["product"]] + settings["products"]
    by_map = {}
    for product in products:
        for map_id, file_id in lfg_icons(product).items():
            by_map.setdefault(map_id, file_id)

    generic = []
    for instance in instances:
        wanted = [settings["instances"].get(instance["name"]), by_map.get(instance["id"])]
        fallback = settings["raid"] if instance["isRaid"] else settings["dungeon"]
        instance["icon"] = next((f for f in wanted if f and file_exists(version, f)), None)
        if instance["icon"] is None:
            instance["icon"] = fallback if file_exists(version, fallback) else None
            generic.append(instance["name"])
    return generic


def product_table(product, table):
    """A table of a product's latest build, empty when that client doesn't have it (Era has no journal)."""
    key = f"wago/{product}/{table}.enUS.csv"
    try:
        data = cached(key, lambda: http(f"https://wago.tools/db2/{table}/csv?product={product}"))
    except ImportError_:
        return []
    return list(csv.DictReader(io.StringIO(data.decode("utf-8")))) if data else []


def journal_portraits(version, product):
    """The encounter journal's boss portraits: by encounter ID, by (map ID, name) and by name."""
    if product == CONFIG["versions"][version]["wago"]["product"]:
        def table(name):
            try:
                return wago_table(version, name)
            except ImportError_:
                return []
    else:
        def table(name):
            return product_table(product, name)

    maps = {int(r["ID"]): int(r["MapID"] or 0) for r in table("JournalInstance")}
    first = {}
    for row in sorted(table("JournalEncounterCreature"), key=lambda r: int(r["OrderIndex"] or 0)):
        if row["FileDataID"] not in ("", "0"):
            first.setdefault(int(row["JournalEncounterID"]), row)

    by_encounter, by_map, by_name = {}, {}, {}
    for row in table("JournalEncounter"):
        creature = first.get(int(row["ID"]))
        if not creature:
            continue
        file_id = int(creature["FileDataID"])
        map_id = maps.get(int(row["JournalInstanceID"] or 0))
        if row["DungeonEncounterID"] not in ("", "0"):
            by_encounter.setdefault(int(row["DungeonEncounterID"]), file_id)
        for name in {norm(row["Name_lang"]), norm(creature["Name_lang"])}:
            by_map.setdefault((map_id, name), file_id)
            by_name.setdefault(name, set()).add(file_id)
    return by_encounter, by_map, by_name


def boss_icons(version, instances):
    """Give bosses the encounter journal's portrait when this client has it. Returns (with, without) counts.

    Only Cata and later clients have a journal, so the earlier ones use the later clients' portraits: by encounter
    ID, else by name in the same instance, else by a name only one portrait has. Files the client doesn't have
    are skipped, the browser shows the instance icon for those bosses.
    """
    products = [CONFIG["versions"][version]["wago"]["product"]] + CONFIG["icons"]["journal"]
    journals = [journal_portraits(version, product) for product in products]
    encounters = game_encounters(version)
    found = missing = 0

    for instance in instances:
        for group in instance["groups"]:
            if group["kind"] != "boss":
                continue
            names = {norm(group["name"]), norm(CONFIG["bossAliases"].get(group["name"], group["name"]))}
            if group["encounter"] in encounters:
                names.add(norm(encounters[group["encounter"]]["Name_lang"]))
            wanted = []
            for by_encounter, by_map, by_name in journals:
                wanted.append(by_encounter.get(group["encounter"]))
                wanted += [by_map.get((instance["id"], name)) for name in names]
            for _, _, by_name in journals:
                wanted += [next(iter(by_name[name])) for name in names if len(by_name.get(name, ())) == 1]
            if group["name"] in CONFIG["icons"]["bosses"]:
                wanted = [CONFIG["icons"]["bosses"][group["name"]]]
            group["icon"] = next((f for f in wanted if f and file_exists(version, f)), None)
            if group["icon"]:
                found += 1
            else:
                missing += 1
    return found, missing


class WowheadRefused(Exception):
    pass


def wowhead_search(path, name):
    """Wowhead's search suggestions for a name, remembered once answered. Slow on purpose: it refuses fast scripts."""
    key = CACHE / "wowhead" / path / "search" / (re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-") + ".json")
    if key.exists():
        return json.loads(key.read_text(encoding="utf-8"))
    time.sleep(3)
    url = f"https://www.wowhead.com/{path}/search/suggestions-template?q={urllib.parse.quote(name)}"
    # The full browser agent gets refused here, as a browser without a browser's other headers
    request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            data = json.loads(response.read())
    except urllib.error.HTTPError as error:
        if error.code in (403, 429, 503):
            raise WowheadRefused(f"HTTP {error.code}")
        raise ImportError_(f"HTTP {error.code} for {url}")
    except (urllib.error.URLError, TimeoutError) as error:
        raise ImportError_(f"Can't reach {url} ({error}). Does this shell have network access?")
    key.parent.mkdir(parents=True, exist_ok=True)
    key.write_text(json.dumps(data), encoding="utf-8")
    return data


def boss_npcs(version, instances):
    """Give bosses without a portrait their NPC ID, the browser shows their 3D model. Returns (found, not found).

    Nothing in the game files links a boss to its NPC, so it's Wowhead's search: an NPC with exactly that name,
    bosses first. Encounters named after several NPCs ("Ravus and Darlissa") use the first. When Wowhead refuses,
    the rest keep their instance icon until the next run.
    """
    path = CONFIG["versions"][version]["wowhead"]
    manual = CONFIG["icons"]["npcs"]
    encounters = game_encounters(version)
    found = missing = 0
    refused = None

    for instance in instances:
        for group in instance["groups"]:
            if group["kind"] != "boss" or group.get("icon"):
                continue
            names = [group["name"], CONFIG["bossAliases"].get(group["name"], group["name"])]
            if group["encounter"] in encounters:
                names.append(encounters[group["encounter"]]["Name_lang"].strip())
            names += [re.split(r"\s+(?:and|&)\s+", n)[0] for n in names]
            names = list(dict.fromkeys(n for n in names if n))

            group["npc"] = manual.get(group["name"])
            for name in names:
                if group["npc"] is not None or refused:
                    break
                try:
                    results = wowhead_search(path, name).get("results", [])
                except WowheadRefused as error:
                    refused = error
                    break
                npcs = [r for r in results if r.get("type") == 1 and norm(r.get("name")) == norm(name)]
                npcs.sort(key=lambda r: not r.get("boss"))
                group["npc"] = npcs[0]["id"] if npcs else None
            if group["npc"]:
                found += 1
            else:
                group["npc"] = None
                missing += 1

    if refused:
        print(f"   ! Wowhead refused the NPC search ({refused}), run write again later for the rest")
    return found, missing


# ---------------------------------------------------------------- reading the sources

def group_kind(name):
    if matches_any(name, CONFIG["trashNames"]):
        return "trash"
    if matches_any(name, CONFIG["otherNames"]):
        return "other"
    return "boss"


def lootreserve_instances(version):
    settings = CONFIG["versions"][version]
    options = settings["lootreserve"]
    source = CONFIG["sources"]["lootreserve"]
    categories, hidden = {}, set()

    for phase in options["phases"]:
        data = read_lua("lootreserve", source["path"], str(options["season"]),
                        "1" if options["forever"] else "0", str(settings["expansion"]), phase)
        hidden.update(data["hidden"])
        for category in data["categories"]:
            if category["expansion"] != settings["expansion"]:
                continue
            known = categories.setdefault(category["key"], {"name": category["name"], "children": [], "keys": {}})
            parent = None
            for child in category["children"]:
                if child["separator"]:
                    known["children"].append(child)
                    continue
                if child["indent"] == 0:
                    parent = child["name"]
                # "Normal" and "Heroic" repeat under every boss, so the boss is part of the key.
                key = (parent if child["indent"] else None, child["name"], child["header"], child["indent"])
                same = known["keys"].get(key)
                if same:
                    same["loot"] += [i for i in child["loot"] if i not in same["loot"]]
                else:
                    known["keys"][key] = child
                    known["children"].append(child)

    instances = []
    for key in sorted(categories):
        category = categories[key]
        name = re.sub(r"\s+(10|25)$", "", category["name"])
        instance = next((i for i in instances if i["name"] == name), None)
        if not instance:
            instance = {"name": name, "groups": [], "sources": [f"LootReserve {key}"]}
            instances.append(instance)
        else:
            instance["sources"].append(f"LootReserve {key}")

        current = None
        for child in category["children"]:
            if child["separator"] or child["hidden"]:
                continue
            kind = group_kind(child["name"])
            if child["header"]:
                current = add_group(instance, kind, child["name"])
            elif child["indent"] == 0 or current is None:
                current = add_group(instance, kind, child["name"])
            elif child["indent"] >= 2 and current["kind"] == "boss":
                # Set pieces and quest rewards listed under a boss aren't that boss' drops.
                current = add_group(instance, "other", child["name"])
            current["names"].add(child["name"])
            current["items"] += [i for i in child["loot"] if i not in current["items"] and i not in hidden]

    return instances, hidden


def add_group(instance, kind, name):
    if kind != "boss":
        name = kind
    group = next((g for g in instance["groups"] if g["kind"] == kind and g["name"] == name), None)
    if not group:
        group = {"kind": kind, "name": name, "names": set(), "items": []}
        instance["groups"].append(group)
    return group


def gargulsrforever_instances():
    source = CONFIG["sources"]["gargulsrforever"]
    instances = []
    for entry in read_lua("gargulsrforever", source["path"]):
        if entry["pending"]:
            continue
        instance = {
            "name": entry["name"], "groups": [], "sources": [f"GargulInGameSRForever {entry['key']}"],
            "isRaid": entry["kind"] == "Raids",
        }
        for group in entry["sources"]:
            target = add_group(instance, group_kind(group["name"]), group["name"])
            target["names"].add(group["name"])
            target["items"] += [i for i in group["items"] if i not in target["items"]]
        instances.append(instance)
    return instances


def merge_instance(into, extra):
    """Add items `into` doesn't have yet, matched by boss name."""
    known = {i for g in into["groups"] for i in g["items"]}
    into["sources"] += extra["sources"]
    for group in extra["groups"]:
        new = [i for i in group["items"] if i not in known]
        if not new:
            continue
        target = None
        if group["kind"] == "boss":
            target = next((g for g in into["groups"] if g["kind"] == "boss"
                           and (norm(g["name"]) == norm(group["name"])
                                or any(norm(n) == norm(group["name"]) for n in g["names"]))), None)
        if target is None:
            target = add_group(into, group["kind"], group["name"])
        target["names"] |= group["names"]
        target["items"] += new
        known.update(new)


# ---------------------------------------------------------------- resolving map and encounter IDs

def resolve(version, instances):
    maps = game_maps(version)
    encounters = game_encounters(version)
    by_name = {}
    for map_id, row in maps.items():
        if row["InstanceType"] in ("1", "2"):
            by_name.setdefault(norm(row["MapName_lang"]), map_id)

    problems = []
    for instance in instances:
        name = CONFIG["instanceAliases"].get(instance["name"], instance["name"])
        map_id = CONFIG["instanceIDs"].get(instance["name"]) or by_name.get(norm(name))
        instance["id"] = map_id
        if map_id:
            instance["gameName"] = maps[map_id]["MapName_lang"].replace("\n", " ")
            instance["isRaid"] = maps[map_id]["InstanceType"] == "2"
        else:
            instance["isRaid"] = instance.get("isRaid", True)
            problems.append(f"instance without a map ID: {instance['name']}")

        options = [(eid, row) for eid, row in encounters.items() if map_id and int(row["MapID"]) == map_id]
        for group in instance["groups"]:
            group["encounter"] = None
            if group["kind"] != "boss":
                continue
            wanted = norm(CONFIG["bossAliases"].get(group["name"], group["name"]))
            found = next((eid for eid, row in options if norm(row["Name_lang"]) == wanted), None)
            if found is None:
                found = next((eid for eid, row in options if wanted and (wanted in norm(row["Name_lang"])
                              or norm(row["Name_lang"]) in wanted) and len(norm(row["Name_lang"])) > 3), None)
            group["encounter"] = found
            if found is None:
                problems.append(f"boss without an encounter: {instance['name']} > {group['name']}")
    return problems


def import_version(version):
    instances, _ = lootreserve_instances(version)
    if CONFIG["versions"][version].get("gargulsrforever"):
        extra = gargulsrforever_instances()
        resolve(version, extra)
        resolve(version, instances)
        # Dungeon wings share a map ID, so only merge into the other source's instances.
        base = list(instances)
        for instance in extra:
            same = next((i for i in base if instance["id"] and i["id"] == instance["id"]), None)
            if same is None:
                same = next((i for i in base if norm(i["name"]) == norm(instance["name"])), None)
            if same:
                merge_instance(same, instance)
            else:
                instances.append(instance)
    problems = resolve(version, instances)

    removals = set(CONFIG["corrections"].get(version, {}).get("remove", []))
    for instance in instances:
        for group in instance["groups"]:
            group["items"] = [i for i in group["items"] if i not in removals]
        instance["groups"] = [g for g in instance["groups"] if g["items"]]
        # Bosses in source order, then trash, then everything else.
        order = {"boss": 0, "trash": 1, "other": 2}
        instance["groups"].sort(key=lambda g: order[g["kind"]])

    instances = [i for i in instances if i["groups"]]
    # Raids, then instances without a map (World Bosses), then dungeons
    instances.sort(key=lambda i: 0 if i["isRaid"] and i["id"] else 1 if i["isRaid"] else 2)
    return instances, problems


# ---------------------------------------------------------------- reading what Gargul ships now

def current_loot(version):
    path = LOOT_DIR / f"{CONFIG['versions'][version]['file']}.lua"
    if not path.exists():
        return []
    return read_lua("gargul", str(path.relative_to(ROOT)), version)


def items_of(instances):
    result = {}
    for instance in instances:
        for group in instance.get("groups") or instance.get("Bosses") or []:
            label = group.get("name") or group.get("kind") or ("trash" if group.get("trash") else "other")
            for item_id in group.get("items") or group.get("Items") or []:
                result.setdefault(item_id, set()).add(f"{instance['name']} > {label}")
    return result


# ---------------------------------------------------------------- commands

def command_check(versions):
    for version in versions:
        instances, problems = import_version(version)
        fresh, now = items_of(instances), items_of(current_loot(version))
        added = sorted(set(fresh) - set(now))
        removed = sorted(set(now) - set(fresh))
        moved = sorted(i for i in set(fresh) & set(now) if fresh[i] != now[i])
        print(f"== {version}: {len(fresh)} items in {len(instances)} instances "
              f"({len(added)} new, {len(removed)} removed, {len(moved)} moved)")
        for instance in instances:
            bosses = sum(1 for g in instance["groups"] if g["kind"] == "boss")
            items = len({i for g in instance["groups"] for i in g["items"]})
            print(f"   {instance['name']} (map {instance['id']}): {bosses} bosses, {items} items")
        for item_id in added[:50]:
            print(f"   + {item_id} {', '.join(sorted(fresh[item_id]))}")
        for item_id in removed[:50]:
            print(f"   - {item_id} {', '.join(sorted(now[item_id]))}")
        for item_id in moved[:50]:
            print(f"   ~ {item_id} {', '.join(sorted(now[item_id]))} -> {', '.join(sorted(fresh[item_id]))}")
        for problem in problems:
            print(f"   ! {problem}")


def wowhead_item(version, item_id, refresh=False):
    path = CONFIG["versions"][version]["wowhead"]
    key = f"wowhead/{path}/{item_id}.json"
    if refresh and (CACHE / key).exists():
        (CACHE / key).unlink()
    data = cached(key, lambda: http(f"https://nether.wowhead.com/{path}/tooltip/item/{item_id}") or b"{}")
    return json.loads(data or b"{}")


def verify_version(version, refresh=False):
    instances, _ = import_version(version)
    encounters = game_encounters(version)
    checks = []
    for instance in instances:
        for group in instance["groups"]:
            names = {norm(n) for n in group["names"] | {group["name"]}}
            if group["encounter"]:
                names.add(norm(encounters[group["encounter"]]["Name_lang"]))
            for item_id in group["items"]:
                checks.append((instance, group, names, item_id))

    lock, done = threading.Lock(), [0]

    def check(entry):
        instance, group, names, item_id = entry
        data = wowhead_item(version, item_id, refresh)
        with lock:
            done[0] += 1
            if done[0] % 250 == 0:
                print(f"   {done[0]}/{len(checks)}", flush=True)
        if not data.get("name"):
            return ("missing", instance, group, item_id, None, None)
        dropped = re.search(r"Dropped by: ([^<]+)<", data.get("tooltip", ""))
        dropped = dropped.group(1).strip() if dropped else None
        if group["kind"] != "boss" or not dropped:
            return ("exists", instance, group, item_id, data["name"], dropped)
        wanted = norm(dropped)
        if any(wanted == n or (len(n) > 3 and (n in wanted or wanted in n)) for n in names):
            return ("confirmed", instance, group, item_id, data["name"], dropped)
        return ("other boss", instance, group, item_id, data["name"], dropped)

    with ThreadPoolExecutor(max_workers=4) as pool:
        results = list(pool.map(check, checks))

    summary = {}
    lines = []
    for status, instance, group, item_id, name, dropped in results:
        summary[status] = summary.get(status, 0) + 1
        if status in ("missing", "other boss"):
            lines.append(f"{status}: {item_id} {name or ''} | {instance['name']} > {group['name']}"
                         + (f" | Wowhead: dropped by {dropped}" if dropped else ""))
    missing = sorted({item_id for status, _, _, item_id, _, _ in results if status == "missing"})

    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    (REPORT_DIR / f"{version}.json").write_text(json.dumps({"missing": missing}, indent=1), encoding="utf-8")
    (REPORT_DIR / f"{version}.txt").write_text("\n".join(sorted(lines)) + "\n", encoding="utf-8")
    print(f"== {version}: " + ", ".join(f"{count} {status}" for status, count in sorted(summary.items()))
          + f" (details: {REPORT_DIR / (version + '.txt')})")


def command_verify(versions, refresh):
    for version in versions:
        verify_version(version, refresh)


def lua_string(value):
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def lua_items(items, indent):
    lines, line = [], []
    for item_id in items:
        line.append(f"{item_id},")
        if len(line) == 12:
            lines.append(indent + " ".join(line))
            line = []
    if line:
        lines.append(indent + " ".join(line))
    return "\n".join(lines)


def write_version(version, instances):
    report = REPORT_DIR / f"{version}.json"
    missing = set(json.loads(report.read_text(encoding="utf-8"))["missing"]) if report.exists() else set()
    out = [
        "local _, GL = ...;",
        "",
        GUARDS[version],
        "",
        "GL.Data.Loot = {",
    ]
    for instance in instances:
        out.append("    {")
        if instance["id"]:
            out.append(f"        id = {instance['id']},")
        out.append(f"        name = {lua_string(instance['name'])},")
        out.append(f"        isRaid = {'true' if instance['isRaid'] else 'false'},")
        if instance.get("icon"):
            out.append(f"        icon = {instance['icon']},")
        out.append("        Bosses = {")
        for group in instance["groups"]:
            items = [i for i in group["items"] if i not in missing]
            if not items:
                continue
            out.append("            {")
            if group["kind"] == "boss":
                out.append(f"                name = {lua_string(group['name'])},")
                if group.get("icon"):
                    out.append(f"                icon = {group['icon']},")
                elif group.get("npc"):
                    out.append(f"                npc = {group['npc']},")
            else:
                out.append(f"                {group['kind']} = true,")
            out.append("                Items = {")
            out.append(lua_items(items, "                    "))
            out.append("                },")
            out.append("            },")
        out.append("        },")
        out.append("    },")
    out.append("};")
    path = LOOT_DIR / f"{CONFIG['versions'][version]['file']}.lua"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")
    print(f"   wrote {path.relative_to(ROOT)} ({len(missing)} items left out that Wowhead doesn't know)")


def translations(version, instances):
    """English name > { locale: translated name } from the game's own tables.

    wago.tools answers in English for locales a client doesn't have (Italian on the classic clients). Those
    aren't translations, and would show Blizzard's English name instead of the source's, so they're left out.
    """
    def map_name(maps, map_id):
        return maps[map_id]["MapName_lang"].replace("\n", " ").strip() if map_id in maps else None

    def encounter_name(encounters, encounter_id):
        return encounters[encounter_id]["Name_lang"].strip() if encounter_id in encounters else None

    english_maps, english_encounters = game_maps(version), game_encounters(version)
    result = {}
    for locale in LOCALES.values():
        maps = game_maps(version, locale)
        encounters = game_encounters(version, locale)
        for instance in instances:
            if instance["id"]:
                name = map_name(maps, instance["id"])
                if name and name != map_name(english_maps, instance["id"]):
                    result.setdefault(instance["name"], {})[locale] = name
            for group in instance["groups"]:
                if group["encounter"]:
                    name = encounter_name(encounters, group["encounter"])
                    if name and name != encounter_name(english_encounters, group["encounter"]):
                        result.setdefault(group["name"], {})[locale] = name
    return result


def command_write(versions):
    names, untranslated = {}, set()
    all_versions = list(CONFIG["versions"])

    for version in all_versions:
        instances, problems = import_version(version)
        if version in versions:
            print(f"== {version}")
            generic = instance_icons(version, instances)
            portraits, _ = boss_icons(version, instances)
            models, without = boss_npcs(version, instances)
            write_version(version, instances)
            print(f"   boss portraits: {portraits}, 3D models: {models}, {without} bosses show their instance icon")
            for problem in problems:
                print(f"   ! {problem}")
            if generic:
                print(f"   generic icon: {', '.join(generic)}")
            for instance in instances:
                if not instance["icon"]:
                    print(f"   ! no icon: {instance['name']}")
        found = translations(version, instances)
        for instance in instances:
            wanted = [instance["name"]] + [g["name"] for g in instance["groups"] if g["kind"] == "boss"]
            for english in wanted:
                manual = CONFIG["names"].get(english, {})
                translated = False
                for locale in LOCALES.values():
                    value = manual.get(locale) or found.get(english, {}).get(locale)
                    if value is not None:
                        translated = True
                        names.setdefault(locale, {}).setdefault(english, value)
                if not translated:
                    untranslated.add(english)

    # Another version can have the translation
    untranslated = {e for e in untranslated if not any(e in n for n in names.values())}

    names_dir = LOOT_DIR / "Names"
    names_dir.mkdir(parents=True, exist_ok=True)
    for short, locale in LOCALES.items():
        guard = " and ".join(f'GetLocale() ~= "{l}"' for l in LOCALE_GUARDS.get(short, [locale]))
        out = [
            f"if ({guard}) then return; end",
            "local _, GL = ...;",
            "",
            "GL.Data.LootNames = {",
        ]
        for english, value in sorted(names.get(locale, {}).items()):
            if value != english:
                out.append(f"    [{lua_string(english)}] = {lua_string(value)},")
        out.append("};")
        (names_dir / f"{short}.lua").write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")
    print(f"== names: wrote Data/Loot/Names/*.lua, {len(untranslated)} names without a translation")
    for english in sorted(untranslated):
        print(f"   ? {english}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["check", "verify", "write"])
    parser.add_argument("versions", nargs="*", help=", ".join(CONFIG["versions"]))
    parser.add_argument("--refresh", action="store_true", help="verify: ask Wowhead again instead of using the cache")
    args = parser.parse_args()
    versions = args.versions or list(CONFIG["versions"])
    unknown = [v for v in versions if v not in CONFIG["versions"]]
    if unknown:
        parser.error(f"unknown version: {', '.join(unknown)}")
    try:
        if args.command == "check":
            command_check(versions)
        elif args.command == "verify":
            command_verify(versions, args.refresh)
        else:
            command_write(versions)
    except ImportError_ as error:
        print(f"error: {error}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
