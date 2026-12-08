# In-Dungeon Quest Checklist Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show a small, live checklist of the dungeon quests the player carries (with objective progress) while inside a dungeon instance.

**Architecture:** New module `DungeonChecklist.lua` with its own frame built by a new `UIKit.TrackerFrame` helper (also used by the mini route tracker). Instance -> dungeon area via a new `TravelData.instances` table. Pure data function `DungeonChecklist:Collect(area)` builds the rows; `Refresh` renders them.

**Tech Stack:** Lua 5.1, WoW: Forever client API, `python -I tests/run_tests.py` (lupa + `tests/wow_mock.lua`).

**Spec:** `docs/superpowers/specs/2026-12-08-dungeon-checklist-design.md`

## Global Constraints

- Lua 5.1 only; no `~` in `--[[ ]]` comments; guard every API (`IsInInstance`, `GetInstanceInfo`, `C_QuestLog.GetQuestObjectives`, legacy leaderboard API).
- No Unicode glyphs in UI text; ticks via `RouteUI.CHECK` texture; palette from `UIKit.COLOR`; every button has a tooltip.
- Never touch `RouteUI.route`, `Planner.active` or the Blizzard quest watch list.
- Commit per task; messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. Entering a dungeon while a route is active (mini or full) leaves the route state unchanged - test K9.
2. Instance whose ID is not in the table, or `GetInstanceInfo` missing: no checklist, no error - test K5.
3. `GetQuestObjectives` missing or returning nil for a quest: falls back / shows the title only, no error - test K7.
4. Close button then a quest update inside the same dungeon: stays closed until the next entry - test K10.
5. Leaving the instance (zone change without loading screen event order guarantees): frame hides - test K6.

---

### Task 1: `UIKit.TrackerFrame` and mini route tracker refactor

**Files:**
- Modify: `DungeonQuestAlert/UIKit.lua` (new helper after `UIKit.Panel`)
- Modify: `DungeonQuestAlert/RouteUI.lua` (`CreateMini` uses the helper)
- Test: existing M-checks in `tests/route_scenarios.lua` must stay green (pure refactor)

**Interfaces:**
- Produces: `UIKit.TrackerFrame(name, width, posKey, defaultPoint) -> Button frame` - `BackdropTemplate` button on `UIParent`, strata MEDIUM, clamped, movable, left-drag moves it, saves `{ point, relPoint, x, y }` to `DQA.settings[posKey]` on drag stop and restores it on create (else `defaultPoint = { point, relPoint, x, y }`); sets `frame.dragging` true on drag start and nil on mouse down (callers ignore the click that ends a drag); adds `frame.close` (`UIPanelCloseButton`, 20x20, TOPRIGHT -2,-2; caller sets OnClick and tooltip). Starts hidden.

- [ ] Step 1: Implement the helper; make `RouteUI:CreateMini` use it with `posKey = "routeMiniPos"`, default `{ "TOP", "TOP", 0, -180 }`.
- [ ] Step 2: Run `python -I tests/run_tests.py` - expected: all checks pass (108 + 188).
- [ ] Step 3: Commit `Extract UIKit.TrackerFrame from the mini route tracker`.

---

### Task 2: Instance mapping and checklist data (`Collect`)

**Files:**
- Modify: `DungeonQuestAlert/Data/TravelData.lua` (new `T.instances` after `T.entrances`)
- Create: `DungeonQuestAlert/DungeonChecklist.lua`; add to TOC after `RouteUI.lua`
- Modify: `tests/wow_mock.lua` (`IsInInstance`, `GetInstanceInfo`, `C_QuestLog.GetQuestObjectives`, legacy `GetQuestLogIndexByID` / `GetNumQuestLeaderBoards` / `GetQuestLogLeaderBoard` driven by `MOCK.instance = { type, id }` and `MOCK.objectives[qid] = { {text, finished, numFulfilled, numRequired}, ... }`; `MOCK.noModernObjectives` disables the modern call)
- Test: `tests/route_scenarios.lua` (new "Dungeon checklist" block at the end)

**Interfaces:**
- Produces:
  - `TravelData.instances = { [instanceMapID] = area }` with the 19 IDs from the spec, both BRS areas -> 1583, all `-- verify`.
  - `DungeonChecklist:CurrentArea() -> area|nil` - `IsInInstance()` true with type `"party"`/`"raid"` and `GetInstanceInfo()` 8th return in `TravelData.instances`.
  - `DungeonChecklist:Collect(area) -> { quests = { { qid, title, ready, objectives = { { text, done } } } }, allReady }` - quests in the log (`QT:IsOnQuest`) from `Data.quests` with `d == area` and from `Data.quests`/`Data.steps` with `ins == area`, sorted by qid, de-duplicated; `ready = QT:IsReadyForTurnIn(qid)`; objectives from `GetQuestObjectives`, else legacy API, else `{}`. `allReady` = at least one quest and all ready.

- [ ] Step 1: Failing tests:

```lua
-- K1 mapping
MOCK.instance = { type = "party", id = 36 }
check("K1 Deadmines instance maps to 1581", DC:CurrentArea() == 1581)
-- K2 collect: own quest with objectives
MOCK.onQuest[166] = true
MOCK.objectives[166] = { { text = "Edwin VanCleef slain: 0/1", finished = false } }
local c = DC:Collect(1581)
check("K2 own dungeon quest listed with objectives", #c.quests == 1 and c.quests[1].qid == 166
  and c.quests[1].objectives[1].text == "Edwin VanCleef slain: 0/1" and c.quests[1].objectives[1].done == false
  and c.allReady == false)
-- K3 ready
MOCK.questComplete[166] = true
check("K3 all ready", DC:Collect(1581).allReady == true and DC:Collect(1581).quests[1].ready == true)
-- K4 ins quest from another dungeon (pick any real Data.steps/quests entry with ins == 1581 if one exists,
--    else inject a synthetic DQA.Data.steps[990001] = { n = "Inside", ins = 1581 } and remove it after)
-- K5 unknown instance / missing API
MOCK.instance = { type = "party", id = 99999 }; check("K5 unknown instance -> nil", DC:CurrentArea() == nil)
-- K7 legacy fallback
MOCK.noModernObjectives = true; ... check("K7 legacy objectives", <text from leaderboard>)
```
Restore all `MOCK` fields at the end of the block.
- [ ] Step 2: Run tests - expected: FAIL (`DungeonChecklist` nil).
- [ ] Step 3: Implement.
- [ ] Step 4: Run tests - expected: all pass.
- [ ] Step 5: Commit `Add dungeon checklist data: instance mapping and quest objectives`.

---

### Task 3: Checklist frame, events, option, slash command, docs

**Files:**
- Modify: `DungeonQuestAlert/DungeonChecklist.lua`, `DungeonQuestAlert/Config.lua` (default `checklist = true`, Options Route section check "Show quest checklist in dungeons"), `DungeonQuestAlert/Core.lua` (`/dqa checklist`, help line), `README.md`, `CLAUDE.md`, TOC version 2.5.0
- Test: same block in `tests/route_scenarios.lua`

**Interfaces:**
- Consumes: `UIKit.TrackerFrame` (Task 1), `CurrentArea`/`Collect` (Task 2).
- Produces:
  - `DungeonChecklist:Create() -> frame` (`DungeonQuestAlertChecklist`, width 260, `posKey = "checklistPos"`, default `{ "TOPRIGHT", "TOPRIGHT", -220, -220 }`): `frame.title` ("<Dungeon> quests", header colour), `frame.body` (one FontString, lines joined by `\n`): quest title (accepted colour, or ready colour + " - ready"), objectives indented, done ones `CHECK` + completed colour; last line "All done - leave the dungeon to turn in" (ready colour) when `allReady`; at most 12 lines then "+N more". Tooltip on frame and close button.
  - `DungeonChecklist:Update()` - area = `CurrentArea()`; if area changed: `closed = nil`; show when `settings.checklist`, area, not `closed` and `#quests > 0`; otherwise hide. Called on `PLAYER_ENTERING_WORLD`, `ZONE_CHANGED_NEW_AREA`, `QUEST_LOG_UPDATE` and `QuestTracker:OnChange`.
  - close button -> `closed = true`, hide. `/dqa checklist` -> `closed = nil`, `Update()`; outside a dungeon prints "The quest checklist is shown inside dungeons."
- [ ] Step 1: Failing tests K6 (leave -> hidden), K8 (option off -> hidden), K9 (route state unchanged: open route outside, enter instance, `Planner.active`/`RouteUI.route` unchanged), K10 (close then `QUEST_LOG_UPDATE` -> still hidden; leave and re-enter -> shown), K11 (frame text has title, objective text, "All done" when ready), K12 (no quests -> hidden), K13 (`/dqa checklist` re-shows after close).
- [ ] Step 2: Run - expected FAIL.
- [ ] Step 3: Implement; docs: README feature bullet + command + option; CLAUDE.md layout row, rules, test counts, in-game checks (instance IDs, objective API on Forever); version 2.5.0.
- [ ] Step 4: Run `python -I tests/run_tests.py` - expected: all pass.
- [ ] Step 5: Commit `Add in-dungeon quest checklist (2.5.0)`.
