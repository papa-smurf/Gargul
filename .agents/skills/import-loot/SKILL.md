---
name: import-loot
description: Imports curated raid and dungeon loot per client version (Era, SoD, Forever, TBC, Wrath, Cata, Mists) from the LootReserve and GargulInGameSRForever add-ons in .agents/local into Data/Loot, checks every item against Wowhead, and generates the translated boss and instance names in Data/Loot/Names. Use when the user asks to import, update, refresh or check the curated loot, loot tables, raid loot, boss loot or Data/Loot.
---

# Import Loot

`Data/Loot/<Version>.lua` holds the loot Gargul searches and browses without an item scan (`GL.LootTables`). It's generated, never edit it by hand. `scripts/import_loot.py` reads the source add-ons, resolves instances and bosses to their Blizzard IDs, and writes the files. `sources.json` holds everything that isn't code: the sources, the versions, aliases and corrections.

Run it with `required_permissions: ["all"]`. It downloads from wago.tools and nether.wowhead.com and caches in `~/.cache/gargul-import-loot`. `scripts/read_source.lua` runs with `Scripts\bin\lua5.1.exe` (Windows) or `Scripts/bin/lua5.1` (macOS).

## Sources

Both add-ons go in `.agents/local/` (ignored by git), unpacked as their own folders: `LootReserve/` and `GargulInGameSRForever/`. Their loot is Blizzard's game data, not licensed. The generated files don't name the sources or this skill, keep it that way.

- **LootReserve** (`Data.lua`): every version. The reader runs the real file in a sandbox once per phase listed for the version, and merges the phases.
- **GargulInGameSRForever** (`ForeverLoot.lua`): Forever only. Its instances are merged into LootReserve's by map ID or name, it never adds instances of its own.

## Workflow

1. **Check** (read-only) what the sources hold and what differs from `Data/Loot`:
   ```bash
   python3 .agents/skills/import-loot/scripts/import_loot.py check [version ...]
   ```
   It lists unmatched instances and bosses. Fix those with `instanceAliases`, `instanceIDs` and `bossAliases` in `sources.json`. What stays unmatched keeps its English name.
2. **Verify** every item against Wowhead's tooltip for its game version (takes a while the first time, cached after that):
   ```bash
   python3 .agents/skills/import-loot/scripts/import_loot.py verify [version ...] [--refresh]
   ```
   Per item it says: `confirmed` (Wowhead says it drops from that boss), `exists`, `other boss`, or `missing` (not in that game version). Details go to `~/.cache/gargul-import-loot/reports/<version>.txt`. `other boss` is mostly fine: encounters with several NPCs (Ring of Law, Opera Hall), summoned bosses and shared trash tables. Look for real mistakes and add them to `corrections.<version>.remove`.
3. **Write**:
   ```bash
   python3 .agents/skills/import-loot/scripts/import_loot.py write [version ...]
   ```
   Missing items are left out. It prints the boss and instance names that have no translation. Add those to `names` in `sources.json` when you know them, otherwise they stay English.
4. **Verify the output**:
   - `Scripts\bin\luac5.1.exe -p Data\Loot\*.lua Data\Loot\Names\*.lua`
   - `Scripts\bin\lua5.1.exe Tests\Offline\LootTables.lua`
   - `git diff --stat -- Data/Loot`
5. Don't commit. Report the item counts per version, the `other boss` items worth a look, missing items, and untranslated names. Tell the user to check the browser in-game on each client.

## Output

- `Data/Loot/<Version>.lua` returns early unless its client is running (`GL.isSoD`, `GL.isForever`, `GL.tocVersion`), so the TOC loads all of them. Retail has none.
- Instances: `{ id = <Map ID>, name, isRaid, icon = <file ID>, Bosses = { ... }, }`, raids first. `icon` is the instance's dungeon finder icon (`Interface\LFGFrame\LFGIcon-*`) from wago.tools' `LfgDungeons` table: the version's own, then the products in `icons.products` (Era, TBC and Forever ship the files without linking them to maps). Only files that are in the version's client build are used (`/api/casc`, remembered in `files.json` in the cache); otherwise it's the generic raid or dungeon icon, `write` lists those. Bosses: `{ name, icon, npc, Items, }`, then `{ trash = true, Items, }` and `{ other = true, Items, }` (recipes, tokens, quest rewards, sets). A boss's `icon` is its encounter journal portrait (`JournalEncounterCreature`, 128x64): from the version's own journal, then the `icons.journal` products (only Cata and later have a journal), matched by encounter ID, then by name in the same instance, then by a name only one portrait has. Only files in the version's client are used, Forever-only and SoD-only bosses mostly have none. Those get `npc`, their NPC ID from Wowhead's search (an NPC with exactly that name, bosses first, the first name of "X and Y"), and the browser shows their 3D model. The search is slow on purpose (3 seconds per name, cached in `wowhead/<path>/search/`) and needs a plain `Mozilla/5.0` user agent: Wowhead refuses fast scripts and the full browser agent. When it refuses anyway, `write` says so and the rest keep their instance icon until the next run. `write` prints the portraits, models and bosses left with the instance icon. Names are English, they're translated in game through `GL.Data.LootNames`.
- `Data/Loot/Names/<locale>.lua` fills `GL.Data.LootNames` (`["English"] = "translated"`) from wago.tools' `Map` and `DungeonEncounter` tables per locale, plus `names` from `sources.json`. esES covers esMX too.

## How the sources are grouped

- A LootReserve header starts a group. It's trash when it matches `trashNames`, other loot when it matches `otherNames`, a boss otherwise. Indented entries join the group above, deeper indents under a boss are other loot.
- "10" and "25" versions of a raid become one instance.
- Boss names are matched to `DungeonEncounter` exactly, then by containment.

## sources.json fields

| Field | Meaning |
|---|---|
| `sources` | Reader and path per source add-on |
| `versions.<v>` | `file`, `expansion`, LootReserve `season` / `forever` / `phases`, `gargulsrforever`, `wago` product (or `build`), `wowhead` path |
| `trashNames`, `otherNames` | Regexes on LootReserve header names |
| `instanceAliases`, `instanceIDs` | Source instance name to Blizzard name, or straight to a Map ID |
| `bossAliases` | Source boss name to its `DungeonEncounter` name |
| `names` | `{ English: { locale: translated } }` for names wago.tools doesn't have, or has wrong |
| `icons` | `products` to find icons in after the version's own, `raid` / `dungeon` generic icon file IDs, `instances` (`{ name: file ID }`) for an icon the tables don't link, e.g. Forever's Hyjal Summit, `journal` products to find boss portraits in, `bosses` (`{ name: file ID }`, 0 for none) for a portrait matched to the wrong creature, `npcs` (`{ name: NPC ID }`, 0 for none) for a model the search gets wrong or can't find |
| `corrections.<v>.remove` | Item IDs to leave out |
