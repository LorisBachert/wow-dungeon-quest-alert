# Dungeon Loot Reminder Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Inside a dungeon, show who drops each quest item in the checklist, and remind the player
to loot when a boss that drops an open quest item dies.

**Architecture:** The data pipeline keeps each step's objective items and their droppers (`lt`) and
exports item names (`D.items`) and the dropper NPC names. `DungeonChecklist` maps objectives to items,
which gives the checklist's "drops from" lines. A new `LootReminder.lua` module watches deaths (combat
log, falling back to unit scanning) and keeps a list of active reminders. The tracker shows them first.

**Tech Stack:** Lua 5.1 (WoW: Forever, Interface 16001), Python 3 data tools, `lupa` test harness.

**Spec:** `docs/superpowers/specs/2026-12-08-dungeon-loot-reminder-design.md`

## Global Constraints

- Lua 5.1 only: no `goto`, `//`, bit operators. ASCII or Latin-1 only in UI text (no ✓ → etc.).
- Guard every client API that may be missing (`if C_X and C_X.Fn then`), and read API results
  through `Utils.Readable` (secret values).
- Never hand-edit `Data/QuestData.lua` / `Data/ChainData.lua`: regenerate them with `tools/build.py`.
- Run pfQuest downloads and tools with `python -I`. Downloads go to a new empty directory outside the
  repo.
- Reminder only for items with **at most 3 droppers in total** (`LootReminder.MAX_DROPPERS = 3`).
- Reminder lifetime is **120 s** (`LootReminder.TIMEOUT = 120`), one reminder per corpse GUID.
- Setting `lootReminder`, default `true`, under Options > Tracker.
- Colours come from `UIKit.COLOR` / `K.Paint` only.
- Version bump to 3.2.0 in the TOC. CLAUDE.md is updated in the last task.

## Review Focus

1. **Item names not cached yet** (`GetItemInfo` returns nil on first login): use the English
   `D.items` name, and refresh once `GET_ITEM_INFO_RECEIVED` fires. Test: in Task 2, the English
   fallback matches when the mock's `GetItemInfo` returns nil.
2. **The combat log is missing or returns secret values on Forever:** the module must not error, and
   the fallback paths still fire. Test: in Task 3, `CombatLogGetCurrentEventInfo = nil` still lets a
   dead `target` trigger the reminder.
3. **The same boss is seen dead by several paths** (combat log, then target, then nameplate): one
   reminder, one sound. Test: in Task 3, the combat log plus a `target` death of the same GUID gives
   one reminder.
4. **An objective already finished when the boss dies** (looted by a party member's roll, or done
   earlier): no reminder. Test: in Task 3.
5. **Leaving the instance while a reminder is active:** the reminder line must not stay in the
   tracker in route mode. Test: in Task 3, after `leave()` `LootReminder.active` is empty.

---

### Task 1: Drop data in the pipeline

**Files:**
- Modify: `tools/fetch_pfquest.py` (FILES: add `'db/enUS/items.lua'`)
- Modify: `tools/chains.py` (in `collect_steps`, around the `obj` handling at lines 168-190)
- Modify: `tools/build.py` (npc export at lines ~85-92, the ChainData writer at lines ~209-212,
  QuestData writer: new `D.items` table, header comments)
- Modify: `DungeonQuestAlert/Database.lua` only if an NPC record without `s` breaks `addSpawns`
  (line 258) or anything else (make it treat `s` as `{}`)
- Test: `tools/test_chains.py`
- Regenerate: `DungeonQuestAlert/Data/QuestData.lua`, `DungeonQuestAlert/Data/ChainData.lua`

**Interfaces:**
- Produces: step field `lt = { { itemID, { npcID, ... }, total }, ... }`, one entry per objective
  item (`obj.I`) that has unit droppers. The NPC list is sorted by drop rate descending, then ID, and
  capped at `MAX_DROPPERS` (6). `total` is the full number of unit droppers before the cap. Set on
  every step, **including `ins` steps**.
- Produces: `D.items = { [itemID] = "English name" }` for every `lt` item (in QuestData.lua).
- Produces: every NPC in any `lt` list is in `D.npcs`; records without coordinates are
  `{ n = "Name" }` (no `s`).

- [ ] **Step 1: Write the failing tests** in `tools/test_chains.py` (register them in the file's run
  list the way the existing tests are):

```python
def test_loot_table_for_instance_item():
    d = world({7: {'obj': {'I': {1: 700}}}},
              units={90: {'coords': {}}, 91: {'coords': {}}},
              items={700: {'U': {90: 100, 91: 5}}})
    st = collect_steps(d, {7: 1581}, {90: 1581, 91: 1581})[7]
    assert st['ins'] == 1581
    assert st['lt'] == [(700, [90, 91], 2)], st['lt']

def test_loot_table_caps_droppers_keeps_total():
    d = world({8: {'obj': {'I': {1: 800}}}},
              units={u: {'coords': {}} for u in range(100, 110)},
              items={800: {'U': {u: u for u in range(100, 110)}}})
    lt = collect_steps(d, {8: 1581})[8]['lt']
    assert lt[0][0] == 800 and len(lt[0][1]) == 6 and lt[0][2] == 10
    assert lt[0][1][0] == 109   # highest rate first

def test_no_loot_table_without_item_objective():
    d = world({9: {'obj': {'U': {1: 99}}}}, units={99: {'coords': {}}})
    assert 'lt' not in collect_steps(d, {9: 1581})[9]
```

  (Use whatever tuple/list shape the writer serialises, but keep it `(item, [npcs], total)`.)

- [ ] **Step 2: Run them to see them fail.** Run `python -I tools/test_chains.py`. Expected: the three
  new tests FAIL (`KeyError: 'lt'` / assertion).

- [ ] **Step 3: Implement `lt` in `chains.py`.** Use the raw `droppers(it)` unit rates (not `pick`,
  which prefers placed units). Sort by `(-rate, id)` and cap at `MAX_DROPPERS`.

- [ ] **Step 4: Run them to see them pass.** Run `python -I tools/test_chains.py`. Expected: all PASS.

- [ ] **Step 5: Export in `build.py`.**
  - Write `lt = { { 700, { 90, 91 }, 2 } }` in the ChainData step line.
  - Add every `lt` NPC to `npcs` (names from `('units','enUS')`).
  - Write `D.items` from `('items','enUS')`.
  - Document `lt` and `D.items` in both files' header comments.
  - NPCs without spawns are written as `{ n = "..." }`.

- [ ] **Step 6: Re-fetch and regenerate.**
  - `python -I tools/fetch_pfquest.py C:/Users/loris/AppData/Local/Temp/claude/s/580020774444/scratchpad/pfq2`
    (a new empty directory).
  - Then `python -I tools/build.py <that dir>/pf.pickle DungeonQuestAlert/Data/QuestData.lua DungeonQuestAlert/Data/ChainData.lua report`.
  - Expected: no new warnings. `git diff --stat` shows only additions in the data files (plus the
    header). Spot-check: quest 166 "The Defias Brotherhood" (the VanCleef chain) or a Deadmines quest
    with an item objective has `lt`.

- [ ] **Step 7: Run every test.** Run `python -I tests/run_tests.py`, `python -I tools/test_chains.py`,
  `python -I tools/test_spawns.py`, `python -I tools/test_travel_data.py`. Expected: all pass. If
  `run_tests.py` fails because an NPC has no `s`, fix the consumer in `Database.lua`.

- [ ] **Step 8: Commit.** Message: `Data: quest item droppers (lt) and item names`.

---

### Task 2: "Drops from" lines in the checklist

**Files:**
- Modify: `DungeonQuestAlert/DungeonChecklist.lua` (`Objectives`, `Collect`)
- Modify: `DungeonQuestAlert/UI/Tracker.lua` (`T:Lines`, checklist branch)
- Modify: `tests/wow_mock.lua` (`GetItemInfo` from `MOCK.items[id]`, `C_Item.RequestLoadItemDataByID` no-op)
- Test: `tests/route_scenarios.lua` (new block after the dungeon checklist blocks, IDs `L1..`)

**Interfaces:**
- Consumes: `Data.steps[qid].lt`, `Data.items`, `DB:GetGiverName("npc", id)`.
- Produces: `DC:ItemName(itemID) -> string|nil`: localized via `GetItemInfo`, else `Data.items`.
  When uncached, it requests the item (`C_Item.RequestLoadItemDataByID`, guarded).
- Produces: `DC:LootFor(qid, objectiveText, itemObjectiveCount) -> entry|nil`, where entry is an `lt`
  record `{ itemID, npcs, total }`. It matches when the item name is a plain substring
  (`string.find(text, name, 1, true)`) of the objective text. Otherwise, when the quest has exactly one
  `lt` entry and one unfinished objective whose type is `"item"` (or the legacy type), it returns that
  entry.
- Produces: each objective in `DC:Collect` gets `loot = entry|nil` and `droppers = "A, B"|nil` (the
  first 2 NPC names, plus " and N more" if `total > 2`).
- Produces: `Objectives(qid)` also returns `type` (from `o.type` or the legacy second return).
- Produces: the tracker prints, under an unfinished objective with `droppers`, the line
  `"        " .. K.Paint("muted", "drops from " .. droppers)`.
- Re-check: `GET_ITEM_INFO_RECEIVED` triggers `DC:Update()` while inside a dungeon.

- [ ] **Step 1: Write the failing tests:**
  - `L1`: inside id 36 (Deadmines in the mock) with an `lt` quest in the log and objective
    `"Head of VanCleef: 0/1"`, `T:Lines()` contains a line with `"drops from Edwin VanCleef"`.
    Use the real data's quest/item/NPC IDs from Task 1's regenerated data, or a test-local
    `DQA.Data.steps` entry that is restored afterwards.
  - `L2`: `MOCK.items` empty (`GetItemInfo` nil) still matches via `Data.items`.
  - `L3`: a finished objective has no "drops from" line.
  - `L4`: a quest with two `lt` items matches each objective by name.
  - `L5`: more than 2 droppers -> `"A, B and N more"`.
  - Restore all `MOCK` state afterwards.

- [ ] **Step 2: Run them to see them fail.** Run `python -I tests/run_tests.py`. Expected: L1-L5 FAIL.

- [ ] **Step 3: Implement** `DC:ItemName`, `DC:LootFor`, the `Collect` additions and the Tracker line.

- [ ] **Step 4: Run them to see them pass.** Run `python -I tests/run_tests.py`. Expected: all pass,
  no Lua 5.1 check failures.

- [ ] **Step 5: Commit.** Message: `Checklist: show who drops quest items`.

---

### Task 3: Loot reminder module

**Files:**
- Create: `DungeonQuestAlert/LootReminder.lua` (in the TOC after `DungeonChecklist.lua`)
- Modify: `DungeonQuestAlert/DungeonQuestAlert.toc` (add the file, `## Version: 3.2.0`)
- Modify: `DungeonQuestAlert/Config.lua` (`lootReminder = true` in DEFAULTS)
- Modify: `DungeonQuestAlert/UI/OptionsPage.lua` (Tracker group: checkbox "Remind me to loot quest
  items", with a tooltip explaining it: bosses only, sound + tracker line)
- Modify: `DungeonQuestAlert/UI/Tracker.lua` (checklist mode: reminder lines first)
- Modify: `DungeonQuestAlert/DungeonChecklist.lua` (`Update`: on area change call `LootReminder:Clear()`)
- Modify: `tests/wow_mock.lua` (`CombatLogGetCurrentEventInfo` returning `MOCK.cleu` (a list of the
  11 base values), `UnitIsDead(u)` from `MOCK.units[u].dead`, `C_NamePlate.GetNamePlates` if not
  mocked yet, `MOCK.time` for `GetTime` if not mocked yet)
- Test: `tests/route_scenarios.lua` (IDs `M1..`), and the options key list at line ~1514 gets
  `"lootReminder"`

**Interfaces:**
- Consumes: `DC:CurrentArea()`, `DC:Collect(area)` objectives with `loot` / `done` (Task 2),
  `Utils.ParseGUID(guid) -> kind, id`, `Utils.Readable`, `DB:RememberGiverName("npc", id, name)`,
  `DB:GetGiverName`, `DQA.SoundManager:Play(force)`, `DQA.Tracker:Refresh()`.
- Produces: the module `DQA.LootReminder` (`DQA:RegisterModule("LootReminder", {})`) with:
  - `LR.MAX_DROPPERS = 3`, `LR.TIMEOUT = 120`
  - `LR.active = { { guid, npcID, qid, itemID, text, at }, ... }` (`text` = objective text at the time)
  - `LR:OnDeath(guid, name)`: the single entry point for all detection paths. It does nothing when
    `settings.lootReminder` is off, outside a dungeon, or when the GUID was already seen
    (`LR.seen[guid]`). Otherwise it adds one entry per open objective whose `loot` has
    `total <= MAX_DROPPERS` and lists that NPC ID. If anything was added: `SoundManager:Play(true)`
    (heard even when proximity alerts are off; the reminder has its own switch), a chat line
    `"Loot <npc>: <item>"`, and `Tracker:Refresh()`.
  - `LR:Prune()`: drops entries whose objective is now done or whose count text changed, or that are
    older than `TIMEOUT`. Runs on `QUEST_LOG_UPDATE` / `UNIT_QUEST_LOG_CHANGED` and from
    `NPCScanner:Tick` (or its own `C_Timer` ticker, guarded).
  - `LR:Clear()`: empties `active` and `seen`.
  - `LR:Lines() -> { painted string, ... }`, one per entry:
    `K.Paint("ready", "Loot " .. npcName .. " - " .. itemName)`.
- Detection paths (all `pcall`/guarded):
  - `COMBAT_LOG_EVENT_UNFILTERED` registered only while inside a dungeon: subevent `UNIT_DIED`,
    `destGUID` / `destName`.
  - `UNIT_HEALTH` / `PLAYER_TARGET_CHANGED` / `UPDATE_MOUSEOVER_UNIT` / `NAME_PLATE_UNIT_REMOVED`:
    `UnitIsDead(unit)` on that unit -> `OnDeath(UnitGUID(unit), UnitName(unit))`.
  - Unreadable GUID: match by name against the open `lt` droppers' names, with the key `name`
    instead of the GUID for `seen`.
- Tracker: in checklist mode, `LR:Lines()` come before the quest lines. If the checklist is closed or
  empty while reminders are active, the tracker still shows checklist mode (reminders only).

- [ ] **Step 1: Write the failing tests** (`M1..M10`; set `S.lootReminder = true`, enter id 36 with a
  quest whose objective's `lt` has 1 dropper NPC `X`):
  - `M1`: CLEU `UNIT_DIED` of a GUID with NPC ID `X` -> `#LR.active == 1`, `#MOCK.sounds == 1`,
    `T:Lines()` first line contains `"Loot "`.
  - `M2`: the same GUID again via a dead `target` -> still 1 entry, 1 sound.
  - `M3`: `CombatLogGetCurrentEventInfo = nil`, a dead `target` with NPC ID `X` -> reminder (restore it).
  - `M4`: objective already `finished` -> no reminder.
  - `M5`: an item with `total = 4` droppers -> no reminder; the "drops from" line still shows.
  - `M6`: objective numFulfilled goes 0 -> 1, then `QUEST_LOG_UPDATE` -> the entry is gone.
  - `M7`: `MOCK.time` + 121 s, then `LR:Prune()` -> gone.
  - `M8`: leaving the instance -> `#LR.active == 0` and `T:Mode() ~= "checklist"` without a route.
  - `M9`: `S.lootReminder = false` -> no reminder.
  - `M10`: death outside an instance -> no reminder.
  - Restore all `MOCK` / settings state.

- [ ] **Step 2: Run them to see them fail.** Run `python -I tests/run_tests.py`. Expected: M1-M10 FAIL
  (module missing).

- [ ] **Step 3: Implement** `LootReminder.lua`, the TOC, Config, Options, Tracker and DC hook. Follow
  the module and event pattern of `Marker.lua` (`DQA:RegisterEvent(event, obj, method)`).

- [ ] **Step 4: Run them to see them pass.** Run `python -I tests/run_tests.py`. Expected: all pass,
  and the check counts went up by the new checks.

- [ ] **Step 5: Commit.** Message: `Loot reminder: sound and tracker line when a quest-item boss dies (3.2.0)`.

---

### Task 4: Docs

**Files:**
- Modify: `CLAUDE.md`:
  - layout table: `LootReminder.lua` row, `lt` in the quest record table, `D.items` in the
    QuestData row;
  - the in-game checks list: a 3.2.0 entry with CLEU `UNIT_DIED` on Forever, item-name matching in
    the client locale, sound and line in combat;
  - the check counts in Tests.
- Modify: `README.md` (a short player-facing paragraph on the loot reminder and its option).
- Modify: memory file `route-guide-ingame-checks.md` (add the 3.2.0 checks).

- [ ] **Step 1: Update the docs.**
- [ ] **Step 2: Run** `python -I tests/run_tests.py`. Expected: pass.
- [ ] **Step 3: Commit.** Message: `Docs: loot reminder`.
