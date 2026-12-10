# Regenerating the quest database

`DungeonQuestAlert/Data/QuestData.lua` is generated from the vanilla database of
[pfQuest](https://github.com/shagu/pfQuest) (MIT). The data files are parsed as plain data and
never executed.

1. `python -I tools/fetch_pfquest.py <new empty dir outside the repo>` downloads the pfQuest files
   (`db/quests.lua units.lua items.lua objects.lua zones.lua meta.lua` and `db/enUS/quests.lua
   units.lua zones.lua objects.lua`) and pickles them to `<dir>/pf.pickle`. The files are untrusted
   data: they are parsed with `luadata.py` only, never executed.
2. `python -I tools/build.py <pf.pickle> DungeonQuestAlert/Data/QuestData.lua DungeonQuestAlert/Data/ChainData.lua report`
   writes both generated files (`ChainData.lua` holds the prerequisite chains, `Data.steps`, built by `chains.py`).
3. `python -I tools/test_chains.py` and `python -I tools/test_spawns.py` run the chain and spawn tests.

How quests are selected:

- `classify.py` finds quests whose objectives exist only inside instances and assigns the dungeon
  from the quest text or from `UNIT_DUNGEON`.
- `curation.py` holds a hand-picked list (`CURATED`, matched by title + giver), exclusions
  (`EXCLUDE`), and the area ID → uiMap ID table (`ZONE_MAPS`).
- When a title matches several steps of a quest chain, only the dungeon step is kept.
- pfQuest lists a spawn on every zone map that covers it. `spawns.py` merges those copies (world bounds from
  `map_bounds.py`) and keeps one zone: `SPAWN_ZONE` in `curation.py`, else the city, else the most central map.
- `forever_extras.py` holds WoW: Forever quests that pfQuest lacks (hand-maintained from foreverdb.net, wowf.io,
  everlookdb.com): units, quests and names in pfQuest's own shape, added to the data before classifying, plus
  `INS` (objectives inside an instance whose source is unknown). Prerequisites missing from the data stay in
  `p`, so the addon shows "Prerequisites Missing" and the route blocks the quest until they are done. List the
  whole chain from its first step (foreverdb.net quest pages: "Earlier quests", pick-up / hand-in NPCs and
  objective pins), with `OBJECTS` and `op` (objective spots without an NPC or object), so the route can lead
  through it. Add a `CURATED` line for each new dungeon quest. The build stops if pfQuest gains one of the IDs:
  then drop the entry.
