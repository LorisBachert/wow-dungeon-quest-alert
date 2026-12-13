# Dungeon Done Popup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** When the last checklist quest of the current dungeon turns ready, show a "Dungeon done" popup with the turn-in route's first stop and whether walking out or leaving the group (ported to the graveyard) is faster.

**Architecture:** New hand-maintained data (`T.walkOut`, `T.graveyards`, `T.LEAVE_DELAY`) in `Data/TravelData.lua`; `DungeonChecklist:ExitAdvice(area)` plans the turn-in route twice with `Planner:Plan(area, { turnIn = true, start = pos })` and compares; `DC:Update()` triggers once per visit; new frame module `UI/DonePopup.lua` mirrors `UI/LootPopup.lua`; the tracker's "All done" line uses the cached advice.

**Tech Stack:** Lua 5.1 (WoW: Forever, Interface 16001), Python 3 test runner with lupa, mocked WoW API (`tests/wow_mock.lua`).

**Spec:** `docs/superpowers/specs/2026-12-13-dungeon-done-popup-design.md`

## Global Constraints

- Lua 5.1 only: no `goto`, `//`, bit operators; guard every client API that may be missing.
- No Unicode symbols in UI text; ASCII, Latin-1 `·` (`K.DOT`) or inline textures.
- Build frames from `UIKit` helpers; one palette (`K.Paint("ready", ...)` for the faster option, `"muted"` for secondary lines); every button has a tooltip.
- Logic modules build no frames: frames only in `UI/DonePopup.lua`.
- Planning inside an instance has no player position: always pass `start`.
- Hand-maintained coordinates and times carry `-- verify`.
- `T.LEAVE_DELAY = 60`; tie threshold `DC.EXIT_TIE = 30` seconds (difference below it -> "walk").
- Option `settings.donePopup` default `true`; position `settings.donePopupPos` (no default).
- Version bump to `3.12.0` in the TOC (the working tree holds uncommitted 3.11.0 loot popup work: build on it, do not revert or restructure it).
- **No per-task commits**: the 3.11.0 changes sit uncommitted in the same files (`Tracker.lua`, `Config.lua`, `OptionsPage.lua`, TOC). Commit only when the user asks, after 3.11.0 is committed.
- Tests: `python -I tests/run_tests.py` and `python -I tools/test_travel_data.py` must pass after every task.

## Review Focus

- **Dungeon entered with every quest already ready** (re-entering after a wipe, or a second wing): popup shows once on entry, not again on every `QUEST_LOG_UPDATE`. Test in Task 3 (D5).
- **All ready quests are turned in inside** (`turnInHere`): the turn-in plan is empty -> no popup, tracker keeps its old behaviour. Test in Task 2 (X6) and Task 3 (D6).
- **Player not in a group**: no "Leave group" option, only walk out. Test in Task 2 (X4).
- **Dungeon without graveyard / walk-out data** (a new Forever dungeon added later): no comparison, no error, first stop still shown. Test in Task 2 (X5).
- **Popup still up when leaving the instance**: it hides so the automatic turn-in route takes over; no stale popup in the open world. Test in Task 3 (D7).

---

### Task 1: Walk-out times, graveyards and leave delay

**Files:**
- Modify: `DungeonQuestAlert/Data/TravelData.lua` (after `T.entrances`)
- Modify: `tools/test_travel_data.py` (next to the entrance checks, ~line 54)

**Interfaces:**
- Produces: `TravelData.walkOut[area] = seconds` (number > 0), `TravelData.graveyards[area] = { zoneArea, x, y }` (same shape as `T.entrances`), `TravelData.LEAVE_DELAY = 60`.

- [ ] **Step 1: Write the failing checks in `tools/test_travel_data.py`**

```python
walk_out = {int(k): v for k, v in items(T.walkOut)}
graveyards = {int(k): v for k, v in items(T.graveyards)}
check(set(walk_out) == dungeons, 'walkOut must be exactly the dungeon areas')
for k, s in walk_out.items():
    check(0 < s <= 900, 'walkOut %s seconds' % k)
check(set(graveyards) <= dungeons, 'graveyard for an unknown dungeon')
for k, g in graveyards.items():
    check(int(g[1]) in zones, 'graveyard %s area %s unknown' % (k, g[1]))
    check(0 < g[2] <= 100 and 0 < g[3] <= 100, 'graveyard %s coords' % k)
check(T.LEAVE_DELAY == 60, 'LEAVE_DELAY')
```

Also add the graveyards to the existing "lies on its zone map" bounds check the entrances use, if the file has one for entrances.

- [ ] **Step 2: Run** `python -I tools/test_travel_data.py` — Expected: FAIL (`walkOut` missing).

- [ ] **Step 3: Add the data**

- `T.LEAVE_DELAY = 60  -- verify: seconds until a player who left the group is removed from the instance`
- `T.walkOut`: one entry per area in `Data.dungeons` (28), seconds from the end boss to the exit, comment with the dungeon name and `-- verify`. Wing dungeons: the usual quest end boss.
- `T.graveyards`: the graveyard a player released / removed from the instance lands at, `{ zoneArea, x%, y% }`, `-- verify` each. Research (Warcraft Tavern / wowhead Classic guides; Forever dungeons: the fan guides already cited in CLAUDE.md). Leave a dungeon out when no source gives the spot (allowed by the `<=` check).

- [ ] **Step 4: Run** `python -I tools/test_travel_data.py` and `python -I tests/run_tests.py` — Expected: both pass.

---

### Task 2: `DC:ExitAdvice(area)`

**Files:**
- Modify: `DungeonQuestAlert/DungeonChecklist.lua` (after `DC:TryTurnIn`)
- Test: `tests/route_scenarios.lua` (new block at the end, before the results print)

**Interfaces:**
- Consumes: Task 1 data; `Planner:Plan(area, { turnIn = true, start = Pos })`; `Route:RemainingSeconds(route)` (works on a fresh plan: no step is done, so it sums all timed costs); `DB:ResolvePoint(area, x, y)`; `IsInGroup()`.
- Produces: `DC.EXIT_TIE = 30`; `DC:ExitAdvice(area, data?) -> nil | { first = RouteStep, walk = number?, leave = number?, best = "walk"|"leave"|nil, graveyardZone = string? }`. `data` defaults to `DQA.TravelData` (tests pass their own `{ entrances, graveyards, walkOut, LEAVE_DELAY }`).

Rules:
- `walk = walkOut[area] + RemainingSeconds(plan from entrance)` when both an entrance and a walk-out time exist.
- `leave = LEAVE_DELAY + RemainingSeconds(plan from graveyard)` only when `IsInGroup()` and a graveyard exists.
- `first` = first step of the entrance plan, else of the graveyard plan; nil result when neither plan has steps.
- `best` only when both `walk` and `leave`: `"leave"` when `walk - leave >= EXIT_TIE`, else `"walk"`.
- `graveyardZone` = zone name of the graveyard (`DB:GetZoneName` or the name the entrances use), for the tooltip.

- [ ] **Step 1: Write the failing tests** (synthetic dungeon area in mocked Westfall 40 like the turn-in tests at ~line 666: a ready quest with its turn-in NPC in Westfall; entrance at `{40, 90, 90}`, graveyard at `{40, 20, 15}` close to the NPC)

```lua
check("X1 leave faster", adv.best == "leave" and adv.leave < adv.walk and adv.first.kind == "handin")
check("X2 walk faster", adv2.best == "walk")              -- graveyard far, entrance near the NPC
check("X3 tie counts as walk", adv3.best == "walk")         -- walk - leave = 20 s
check("X4 not in a group: no leave", adv4.leave == nil and adv4.best == nil and adv4.walk ~= nil)
check("X5 no graveyard / walk-out: no comparison, no error", adv5 and adv5.first and adv5.best == nil)
check("X6 nothing to turn in outside: nil", DC:ExitAdvice(area, d) == nil)  -- all ready quests turnInHere
```

Group via `MOCK.party = { ... }`; restore `MOCK.party = {}` and any `Data` entries afterwards.

- [ ] **Step 2: Run** `python -I tests/run_tests.py` — Expected: FAIL on X1 (`ExitAdvice` nil).
- [ ] **Step 3: Implement** `DC:ExitAdvice` per the rules above.
- [ ] **Step 4: Run** `python -I tests/run_tests.py` — Expected: all pass.

---

### Task 3: Trigger, `UI/DonePopup.lua`, option

**Files:**
- Create: `DungeonQuestAlert/UI/DonePopup.lua` (module `DonePopup`, frame `DungeonQuestAlertDonePopup`)
- Modify: `DungeonQuestAlert/DungeonChecklist.lua` (`DC:Update`), `DungeonQuestAlert/Config.lua` (default `donePopup = true`), `DungeonQuestAlert/UI/OptionsPage.lua` (Route section checkbox "Popup when a dungeon is done", tooltip "When the last quest of a dungeon is ready, show where the turn-in route starts and whether walking out or leaving the group is faster."; the "Reset popup position" button also calls `DQA.DonePopup:ResetPosition()` and its tooltip names the done popup), `DungeonQuestAlert/DungeonQuestAlert.toc` (`UI\DonePopup.lua` after `UI\LootPopup.lua`)
- Test: `tests/route_scenarios.lua`

**Interfaces:**
- Consumes: `DC:ExitAdvice` (Task 2), `Route:StepIconOf(step)`, `Utils.ShowOnMap(pos, label)`, `SoundManager:Play(true)`.
- Produces: `DC.advice` (cached advice of the current visit, nil outside / before done), `DC.doneShown` (area or nil; reset on instance change); `DonePopup:Show(area, advice)`, `:Hide()`, `:Lines() -> { string... }`, `:IsShown()`, `:ResetPosition()`; `DonePopup.Format(seconds) -> "~N min"` (`math.ceil(s / 60)`).

Trigger in `DC:Update()` (after the area change handling): inside a dungeon, `settings.donePopup`, `doneShown ~= area`, `Collect(area).allReady` and at least one ready quest without `turnInHere` -> `self.advice = self:ExitAdvice(area)`; when non-nil: `doneShown = area`, `DonePopup:Show(area, advice)`, sound when `settings.sound`. On instance change: `advice, doneShown = nil, nil` and `DonePopup:Hide()`.

Popup lines (`Lines()`, plain text before painting is fine for tests):
1. title `"Dungeon done - " .. dungeon name`
2. `"Turn-in starts: " .. first.text`
3. zone line (muted): `first.sub` or the zone name
4. comparison: `"Walk out: ~9 min    Leave group: ~5 min (faster)"`; the faster one painted `"ready"`; only `"Walk out: ~N min"` when no `leave`; omitted when neither.

Buttons: "Show on map" (`Utils.ShowOnMap(first.pos, first.text)`, disabled with tooltip "This stop has no map position." when `first.pos` is nil), close button, right-click hides. Tooltip on the comparison line: "Walk out: end boss to the door (fixed estimate) + travel. Leave group: 60 s until you are removed + travel from the graveyard in <zone>. Travel time only, estimates." Draggable, `settings.donePopupPos`, same pattern as `LootPopup:RestorePosition`.

- [ ] **Step 1: Write the failing tests**

```lua
check("D1 last quest turns ready inside: popup + sound", DQA.DonePopup:IsShown() and #MOCK.sounds == 1)
check("D2 first stop line", lines[2]:find("Turn-in starts: Turn in", 1, true) ~= nil)
check("D3 comparison marks the faster option", lines[4]:find("(faster)", 1, true) ~= nil)
check("D4 another QUEST_LOG_UPDATE: no second popup / sound", #MOCK.sounds == 1)
check("D5 entering with all ready: shown once on entry", shownOnEntry and #MOCK.sounds == 1)
check("D6 all ready quests turned in inside: no popup", not DQA.DonePopup:IsShown())
check("D7 leaving the instance hides it", not DQA.DonePopup:IsShown())
check("D8 option off: no popup", not DQA.DonePopup:IsShown())
```

Use the `enter()` / `leave()` helpers pattern of the loot popup block (~line 2042) and restore `settings.donePopup`, `MOCK.sounds`, quest mocks.

- [ ] **Step 2: Run** `python -I tests/run_tests.py` — Expected: FAIL on D1.
- [ ] **Step 3: Implement** the trigger, `UI/DonePopup.lua`, option, reset and TOC entry.
- [ ] **Step 4: Run** `python -I tests/run_tests.py` — Expected: all pass.

---

### Task 4: Tracker "All done" line, docs, version

**Files:**
- Modify: `DungeonQuestAlert/UI/Tracker.lua` (the `c.allReady` line, ~line 174), `DungeonQuestAlert/DungeonQuestAlert.toc` (`## Version: 3.12.0`), `CLAUDE.md`, `README.md`
- Test: `tests/route_scenarios.lua`

**Interfaces:**
- Consumes: `DC.advice` (Task 3), `DonePopup.Format`.

Line text (painted `"ready"`), from `DC.advice` without re-planning:
- `best == "leave"`: `"All done - leaving the group is " .. Format(walk - leave) .. " faster"`
- `best == "walk"` or only `walk`: `"All done - walk out to turn in"`
- no advice: unchanged `"All done - leave the dungeon to turn in"`

- [ ] **Step 1: Write the failing tests**

```lua
check("T1 tracker: leave faster", hasLine(lines, "All done - leaving the group is ~"))
check("T2 tracker: walk", hasLine(lines, "All done - walk out to turn in"))
check("T3 tracker: no advice keeps the old line", hasLine(lines, "All done - leave the dungeon to turn in"))
```

- [ ] **Step 2: Run** `python -I tests/run_tests.py` — Expected: FAIL on T1.
- [ ] **Step 3: Implement** the tracker line.
- [ ] **Step 4: Docs.** CLAUDE.md: `UI/DonePopup.lua` row in the layout table; `DC:ExitAdvice` / trigger in the `DungeonChecklist.lua` row; `T.walkOut` / `T.graveyards` / `T.LEAVE_DELAY` under TravelData; version 3.12.0; new in-game checks (where leaving the group ports you on Forever and after how long; graveyard spots; walk-out times; popup layout). README: a short player-facing paragraph and the option. Bump the TOC version.
- [ ] **Step 5: Run** `python -I tests/run_tests.py` and `python -I tools/test_travel_data.py` — Expected: both pass; report the check counts.
