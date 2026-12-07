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
3. `python -I tools/test_chains.py` runs the chain tests.

How quests are selected:

- `classify.py` finds quests whose objectives exist only inside instances and assigns the dungeon
  from the quest text or from `UNIT_DUNGEON`.
- `curation.py` holds a hand-picked list (`CURATED`, matched by title + giver), exclusions
  (`EXCLUDE`), and the area ID → uiMap ID table (`ZONE_MAPS`).
- When a title matches several steps of a quest chain, only the dungeon step is kept.
