# Turn-in Route Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Route the player from their position to the turn-in NPCs of a dungeon's ready quests, adding other ready dungeon quests that cost at most 60 s extra; opened automatically on leaving a dungeon and manually.

**Architecture:** `Planner:Plan(area, { turnIn = true })` branch reusing Plan's helpers (BuildGroup, graph, Build, OrderStops without finish). `RouteUI` carries the mode (`RouteUI.turnIn`) through Open/Replan/Recalculate. `DungeonChecklist:Update` triggers the automatic open on leaving.

**Tech Stack:** Lua 5.1, WoW: Forever client API, `python -I tests/run_tests.py`.

**Spec:** `docs/superpowers/specs/2026-12-08-turn-in-route-design.md`

## Global Constraints

- Lua 5.1; no `~` in block comments; guard client APIs; no Unicode glyphs; UIKit helpers; tooltips on every button (disabled ones explain why).
- Normal collect routes unchanged: every existing route check stays green.
- On-the-way limit: insertion cost <= 60 s (`Planner.TURNIN_DETOUR = 60`).
- Commit per task, messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. Leaving a dungeon while a route for another dungeon is active: that route is untouched - test X4.
2. Leaving a dungeon with no map position yet (loading): no error, opens on the first update with a position - test X2.
3. A ready "on the way" candidate whose turn-in is unreachable or has no position: skipped, no error - test TI6.
4. Recalculate on a turn-in route keeps the turn-in mode - test X6.
5. Hidden dungeon: not auto-opened on leaving, never added on the way - tests X5, TI5.

---

### Task 1: Planner turn-in mode

**Files:**
- Modify: `DungeonQuestAlert/Planner.lua` (header comment, `Plan`)
- Test: `tests/route_scenarios.lua` (new block after the P6 block, using `plan`/`find`/`stepKinds`/`pctx`; `plan` helper gains `turnIn = t.turnIn`)

**Interfaces:**
- Produces: `Planner:Plan(area, { turnIn = true, ... }) -> Route` with `route.turnIn = true`:
  - main quests: `quests[q].d == area` or `Field(q, "ins") == area` (quests and steps), `cctx.isActive(q)` true; ready (`cctx.isReady`) -> group from `BuildGroup({ qid = q, owner = area, handin = true })`; not ready -> `AddBlocked(q, "not ready to turn in yet")`; bad -> `noPos` / `unreachable` lists.
  - no entrance, no entrance warnings, no `enter` step, no breadcrumbs, no `includeOthers`, no quest-log warning.
  - ordered with `OrderStops(stops, Cost, "start", nil)`; the final order is kept for insertion.
  - on the way: candidates = `quests[q].d` set, `~= area`, not `IsHidden(d)`, active and ready, not already routed, group not bad. Loop: for every candidate the cheapest insertion delta over all positions in the current order (`Cost(prev, c) + Cost(c, next) - Cost(prev, next)`, `next` absent at the end -> `Cost(prev, c)`); take the overall cheapest; if `<= Planner.TURNIN_DETOUR` insert it, `route.extra[d] += 1`, repeat; else stop. Then `Build(order)` once (no re-ordering, so the detour budget holds).

- [ ] Step 1: Failing tests (synthetic data in Westfall 40, 1% map = ~85.7 yd):

```lua
-- quests: 50 (d=1581, ready, turn-in NPC 301 at 40,30,30), 51 (d=1581, active, NOT ready), 52 (d=718, ready,
-- turn-in 302 at 40,31,31 = near the path), 53 (d=718 ... ready, turn-in 303 at 40,90,90 = far),
-- 54 (d=209 hidden, ready, turn-in at 40,30,31)
TI1 "turn-in route has only handin steps for ready quests and no enter": find(r,"handin",50) and not find(r,"enter")
     and r.turnIn == true and every step kind in {handin, walk, fly, boat, zeppelin, tram, hearth}
TI2 "not ready quest listed as blocked 'not ready to turn in yet'": has(r.blocked, 51)
TI3 "ready quest of another dungeon within 60 s added with owner tag": find(r,"handin",52).owner == 718 and r.extra[718] == 1
TI4 "far quest not added": find(r,"handin",53) == nil
TI5 "hidden dungeon's quest never added": find(r,"handin",54) == nil
TI6 "candidate without position skipped without error": quest 55 (d=718, ready, e = { 999 } unknown npc) -> pcall ok, not routed
TI7 "normal plan unchanged by the mode": plan(q, ...) without turnIn still ends with enter
```
- [ ] Step 2: Run `python -I tests/run_tests.py` - expected: TI checks FAIL.
- [ ] Step 3: Implement.
- [ ] Step 4: Run - expected: all pass.
- [ ] Step 5: Commit `Add turn-in mode to the route planner`.

---

### Task 2: Turn-in route in the UI, automatic open, button, command, option, docs

**Files:**
- Modify: `DungeonQuestAlert/RouteUI.lua` (`Open(area, turnIn)`, `Replan(area, turnIn)`, `Recalculate`, titles, others checkbox disabled in turn-in mode)
- Modify: `DungeonQuestAlert/DungeonChecklist.lua` (`QuestIds(area)`, `ReadyCount(area)`, leave detection -> auto-open)
- Modify: `DungeonQuestAlert/Overview.lua` (`f.turnInBtn`), `Core.lua` (`/dqa turnin`), `Config.lua` (`routeTurnIn = true`, Options check), TOC 2.6.0, `README.md`, `CLAUDE.md`
- Test: `tests/route_scenarios.lua` (new block at the end)

**Interfaces:**
- Consumes: Task 1 `Plan(..., { turnIn = true })`, `route.turnIn`.
- Produces:
  - `RouteUI:Open(area, turnIn)`; `RouteUI.turnIn` (bool, mode of the open route); `Replan(area, turnIn)` passes `turnIn`; `Recalculate` keeps it. Title: `"Turn in: " .. name` vs `"Route: " .. name` (full window and mini tooltip). In turn-in mode `f.others` disabled with tooltip "Turn-in routes add ready quests of other dungeons automatically when they cost at most 1 minute extra."
  - `DungeonChecklist:ReadyCount(area) -> n` (quests of `QuestIds(area)` ready to turn in; `Collect` uses `QuestIds` too).
  - Auto-open in `DC:Update`: area changes from dungeon X to nil -> `self.leftArea = X`; entering any dungeon clears it. While `leftArea`: when `settings.routeTurnIn`, not `QT:IsDungeonHidden(X)`, `NPCScanner:GetPlayerWorldPosition()` non-nil: if `ReadyCount(X) > 0` and (`not RouteUI.route` or `RouteUI.route.area == X`) -> `RouteUI:Open(X, true)`; then clear `leftArea` (also when nothing ready).
  - Overview `f.turnInBtn` = `K.Button(right, "Turn in", 80, 26, ...)` left of `f.hideBtn`; enabled when `DC:ReadyCount(area) > 0`; disabled tooltip "No quests of this dungeon are ready to turn in."; name anchor `RIGHT, -302`.
  - `/dqa turnin <dungeon>`: unknown -> usage; ready 0 -> "No quests of <dungeon> are ready to turn in."; else `RouteUI:Open(area, true)`. Help line.
  - Options Route section: "Plan turn-in route after a dungeon" (`routeTurnIn`).

- [ ] Step 1: Failing tests:
  - X1 leaving Deadmines (instance 36 -> nil, ZONE_CHANGED_NEW_AREA) with 166 on quest and ready, player in Westfall -> `RouteUI.route.turnIn` and area 1581, title "Turn in: The Deadmines" (or mini shown).
  - X2 leave with no position (`MOCK.player.mapID = nil`), then position back + `QUEST_LOG_UPDATE` -> opened.
  - X3 nothing ready -> no route; option off -> no route.
  - X4 active route for another dungeon (`/dqa route stockade`) -> untouched after leaving Deadmines.
  - X5 hidden Deadmines -> no auto-open.
  - X6 Recalculate keeps `route.turnIn`.
  - X7 Overview Turn in button enabled/disabled; X8 `/dqa turnin deadmines` opens; with nothing ready prints the message.
- [ ] Step 2: Run - expected FAIL.
- [ ] Step 3: Implement + docs (README feature, command, option; CLAUDE.md rules: "Turn-ins after the run are out of scope" replaced by the turn-in route rules, test counts, in-game checks; version 2.6.0).
- [ ] Step 4: Run - expected all pass.
- [ ] Step 5: Commit `Add turn-in route after a dungeon (2.6.0)`.
