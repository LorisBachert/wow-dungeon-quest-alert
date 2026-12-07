# Dungeon Route Guide Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A "Route" guide that lists, in order, every step needed to collect all quests (including
full quest chains) of a chosen dungeon, with travel legs, from the player's position to the
dungeon entrance.

**Architecture:** The Python generator exports chain steps from pfQuest into `Data/ChainData.lua`;
the travel network is hand-maintained in `Data/TravelData.lua`. In game, `Travel.lua` builds a
cost graph (walk, flights, transports, hearth), `Chains.lua` expands quest chains,
`Planner.lua` turns them into ordered stops interleaved with travel legs and tracks progress,
`RouteUI.lua` shows the window.

**Tech Stack:** Lua 5.1 (WoW: Forever client, Interface 16001, modern `C_*` API), Python 3 for
the generator, `lupa` for offline tests (`tests/run_tests.py`).

**Spec:** `docs/superpowers/specs/2026-12-07-dungeon-route-guide-design.md`

**Version control:** the project is not a git repository. Each task ends with a full test run
instead of a commit. If the user runs `git init` first, commit at the end of each task.

## Global Constraints

- Lua 5.1 only (the test runner rejects `goto`, `//`, bit operators). No new libraries.
- Generated files (`Data/QuestData.lua`, `Data/ChainData.lua`) are never edited by hand.
- Guide ends at the dungeon entrance; hearthstone used at most once, at the start, only if off cooldown.
- No class teleports, no mage portals. Only the player's faction's flights/transports plus neutral ones.
- Unseen continent → assume all faction flight points known and add the warning
  `"Flight paths not verified for <continent> - open any flight master"`.
- Other-dungeon additions (checkbox): dungeon `inRange` by `DB.LEVEL_RANGES`, and *every* stop of
  its chain in the route's zone set (stop zones + arrival zones of travel legs; flown-over zones excluded).
- Branching: "any one of" prerequisites → cheapest branch; never two mutually exclusive quests;
  breadcrumbs only if all their stops are in the zone set.
- Steps with min level > character level: listed as blocked ("requires level N") with all dependents, not routed.
- Order is recomputed only on Recalculate. Travel steps tick off on arrival (≤ 60 yards of the leg end).
- Dalaran ↔ Valanaar ships with `off = true`.
- Cost constants (seconds): run 7 yd/s, walk detour factor 1.3, flight 30 yd/s + 20 s overhead per
  flight, hearth 30 s, transport cost from data (ride + average wait).
- Routing a ~40-stop route must stay under ~100 ms; no all-pairs Dijkstra per pair (see Task 3).

## Review Focus

1. Player opens the route inside an instance (no map position) → message "Leave the instance to
   plan a route" and no window content crash. Test in Task 7.
2. Bind location not in `inns` or a non-English client → hearth simply not used, no error. Test in Task 3.
3. A giver/target without spawn coordinates (e.g. inside Blackrock Mountain) → stop listed under
   "No known position", not routed, its dependents still listed. Test in Task 5.
4. Destination unreachable for the faction (no transport across continents) → listed under
   "Unreachable", not an infinite cost or a stuck loop. Tests in Task 3 and Task 5.
5. Quest log limit: current log entries + pickups on the route > 20 → warning
   `"Your quest log will be full (N/20)"`. Test in Task 5.

---

## Shared shapes (defined once, used by all tasks)

- **Pos** = `{ continent, x, y, mapID, mapX, mapY, area }` — world yards + map coords + zone areaID.
  Produced by `DB:ResolvePoint(area, xPct, yPct) -> Pos|nil` (Task 3).
- **Data.steps** (`Data/ChainData.lua`, Task 1):
  `[qid] = { n, l, m, f, c, g = {npc}, o = {obj}, gi = {npc/obj that drop the starting item},
  e = {end npc}, eo = {end obj}, p = {any-one pre}, x = {exclusive}, t = {target npc},
  to = {target obj}, ins = dungeonArea (objectives only inside that instance), bc = qid (breadcrumb for) }`.
  Positions for every referenced NPC/object are added to `D.npcs` / `D.objects`.
- **ns.Travel** (`Data/TravelData.lua`, Task 2):
  ```lua
  T.flights   = { [taxiNodeID] = { n = "Sentinel Hill, Westfall", f = "A"|"H"|"N", a = area, x = %, y = % [, off = true] } }
  T.links     = { { nodeA, nodeB }, ... }                       -- bidirectional flight links
  T.transports= { { k = "boat"|"zeppelin"|"tram", f = "A"|"H"|"N", cost = seconds,
                    a = { area, x, y, "Menethil Harbor" }, b = { area, x, y, "Auberdine" } [, off = true] } }
  T.inns      = { { sub = subzoneAreaID, a = area, x = %, y = % } }   -- matched via C_Map.GetAreaInfo(sub) == GetBindLocation()
  T.entrances = { [dungeonArea] = { area, x, y } }             -- all 19 dungeons
  T.zones     = { [area] = { "The Riverglades", uiMapID } }     -- Forever-only zones not in D.zones
  ```
- **Leg** = `{ kind = "walk"|"fly"|"boat"|"zeppelin"|"tram"|"hearth", from = name, to = name, pos = Pos, area }`.
- **RouteStep** = `{ kind = "pickup"|"objective"|"handin"|"run"|"enter"|<Leg kind>, qid?, owner = dungeonArea,
  text, sub, pos = Pos?, done = false }`.
- **Route** = `{ area, steps = {RouteStep}, blocked = { {qid, reason} }, noPos = {qid}, unreachable = {qid},
  warnings = {string}, seconds, extra = { [dungeonArea] = questCount } }`.

---

### Task 1: Generator exports quest chains (`Data/ChainData.lua`)

**Files:**
- Create: `tools/fetch_pfquest.py`, `tools/chains.py`, `tools/test_chains.py`
- Modify: `tools/build.py` (write a second output file), `tools/README.md`, `DungeonQuestAlert/DungeonQuestAlert.toc` (add `Data\ChainData.lua` after `Data\QuestData.lua`)
- Generated: `DungeonQuestAlert/Data/ChainData.lua`, regenerated `Data/QuestData.lua`

**Interfaces:**
- Produces: `chains.collect_steps(d, dungeon_qids) -> dict[qid, step]`, `Data.steps` (shape above).

- [ ] **Step 1: Write failing tests** in `tools/test_chains.py` (plain `assert`, run with `python -I`), using a tiny synthetic pfQuest dict:
  - `test_walks_prereqs_backwards`: dungeon quest 3 with `pre = {2}`, 2 with `pre = {1}` → `collect_steps` returns keys `{1, 2, 3}`, `steps[3]['p'] == [2]`.
  - `test_any_one_pre_keeps_all_branches`: quest 3 `pre = {1, 2}` → both 1 and 2 exported.
  - `test_item_objective_resolves_to_droppers`: quest 2 `obj = {I: [500]}`, item 500 dropped by unit 77 → `steps[2]['t'] == [77]`.
  - `test_item_started_quest`: `start = {I: [600]}`, item 600 from unit 88 → `steps[q]['gi'] == [88]`.
  - `test_instance_objective_flagged`: all objective units have no coords and belong to Deadmines → `ins == 1581`.
  - `test_breadcrumb`: quest 9 with `next = 3` and 9 not in `pre` of 3 → `steps[9]['bc'] == 3`.
- [ ] **Step 2:** `python -I tools/test_chains.py` → fails (module missing).
- [ ] **Step 3: Implement `tools/chains.py`.** Reuse `classify.lst` and the instance test from `classify.py` (units/objects without coords). If pfQuest records have no `next` field, skip breadcrumbs and print `"breadcrumbs: no 'next' field in pfQuest data"` in the report.
- [ ] **Step 4:** tests pass.
- [ ] **Step 5: Implement `tools/fetch_pfquest.py <outdir>`**: downloads the nine files listed in `tools/README.md` plus `db/items.lua` (already listed) from `https://raw.githubusercontent.com/shagu/pfQuest/master/` into `<outdir>/db/...`, then pickles `{key: table}` from `luadata.load_assignments` for each file into `<outdir>/pf.pickle`. `<outdir>` must be a new empty directory outside the repo (untrusted downloads).
- [ ] **Step 6: Extend `build.py`**: after `quests` is built, call `collect_steps`, add every NPC/object referenced by `g, gi, e, eo, t, to` to `npcs`/`objs`, write `Data/ChainData.lua` (`ns.Data.steps = {...}`, same header/licence lines). New argv: `build.py <pickle> <QuestData.lua> <ChainData.lua> [report]`. Report prints step count, steps without any position, and file sizes.
- [ ] **Step 7:** run `python -I tools/fetch_pfquest.py <scratch dir>` then `python -I tools/build.py <scratch>/pf.pickle DungeonQuestAlert/Data/QuestData.lua DungeonQuestAlert/Data/ChainData.lua report`. Expected: QuestData still lists 209 quests; ChainData > 209 steps; `steps[155]` exists (Defias chain).
- [ ] **Step 8:** `python -I tests/run_tests.py` → 51 passed, syntax check includes the new file.

### Task 2: Travel network data (`Data/TravelData.lua`)

**Files:**
- Create: `DungeonQuestAlert/Data/TravelData.lua`, `tools/travel_seed.py`, `tools/test_travel_data.py`
- Modify: `DungeonQuestAlert.toc` (add `Data\TravelData.lua`)

**Interfaces:**
- Produces: `ns.Travel` (shape above).

- [ ] **Step 1: Write failing `tools/test_travel_data.py`** that parses `TravelData.lua` with `luadata` (adapt: the file uses `T.x = {...}` assignments; give `load_assignments` a pattern or have the test strip to `pfDB`-style keys) and asserts:
  - every `links` endpoint exists in `flights`;
  - `entrances` has exactly the 19 area IDs of `D.dungeons`;
  - every `f` in {"A","H","N"}; every transport `k` in {"boat","zeppelin","tram"}; `cost > 0`;
  - every `a` area is in `D.zones` (QuestData) or `T.zones`;
  - the Forever additions from spec §1b are present (Farholde Keep, Rog'mar, Tainted Foothills, Summit of Eternity; Stormwind Harbor ↔ Auberdine, Menethil ↔ Southshore, Southshore ↔ Auberdine, Steamwheedle Port ↔ Powderfuse Port, Valanaar ↔ Skywatcher Plateau) and Dalaran ↔ Valanaar has `off = true`.
- [ ] **Step 2:** run → fails (file missing).
- [ ] **Step 3: `tools/travel_seed.py <pf.pickle>`** prints Lua lines for flight masters from pfQuest `meta` (flight master NPC → faction) with their coordinates, to paste into `flights`. Taxi node IDs and `n` names come from the Classic Era `TaxiNodes` table (wago.tools); links from the Classic flight map. Forever-only zone uiMapIDs from wago.tools for build 1.60.x; any ID that cannot be found ships with `off = true` and a `-- verify in game` comment.
- [ ] **Step 4: Write `TravelData.lua`**: header comment with sources and check date 2026-12-07; all Classic flight points, links, transports (spec §1b list), inns of both factions' capitals and main towns, 19 entrances (Blackrock Mountain entrance for BRD/BRS; Wailing Caverns cave mouth; Dire Maul/Maraudon outer entrances).
- [ ] **Step 5:** `python -I tools/test_travel_data.py` passes; `python -I tests/run_tests.py` still 51 passed.

### Task 3: Travel graph and flight knowledge (`Travel.lua`)

**Files:**
- Create: `DungeonQuestAlert/Travel.lua`, `tests/route_scenarios.lua`
- Modify: `DungeonQuestAlert/Database.lua` (add `DB:ResolvePoint`, resolve `ns.Travel.zones`), `tests/run_tests.py` (also execute `route_scenarios.lua`, sum failures), `tests/wow_mock.lua`, `.toc` (add `Travel.lua` after `Database.lua`), `Config.lua`/`Core.lua` defaults: `charDB.flights = {}`

**Interfaces:**
- Consumes: `DB.WorldPos`, `DB.zoneMap`, `ns.Travel`.
- Produces:
  - `DB:ResolvePoint(area, xPct, yPct) -> Pos|nil`
  - `Travel.CONST = { RUN = 7, DETOUR = 1.3, FLY = 30, FLY_OVERHEAD = 20, HEARTH = 30, HEARTH_ITEM = 6948, ARRIVE = 60 }`
  - `Travel:GetContext() -> ctx` `{ faction = "A"|"H", known = charDB.flights, hearth = Pos|nil }`
  - `Travel:NewGraph(data, ctx) -> graph`; `graph.warnings`
  - `graph:From(pos, allowHearth) -> tree`; `graph:Cost(tree, toPos) -> seconds|math.huge, legs`
  - `Travel:OnTaxiMapOpened()` (event `TAXIMAP_OPENED`)

- [ ] **Step 1: Mock additions** in `wow_mock.lua`: `MAPS` for Elwynn (1429), Redridge (1433), Wetlands (1437), Ironforge (1455), Darkshore (1439, continent 1) with non-overlapping offsets; `GetBindLocation()` → `MOCK.bind`; `GetItemCooldown(id)` → `MOCK.hearthCD or 0, 3600, 1`; `C_TaxiMap.GetAllTaxiNodes(mapID)` → `MOCK.taxiNodes`; `Enum.FlightPathState = { Current = 0, Reachable = 1, Unreachable = 2 }`; `C_Map.GetAreaInfo` names for the mocked inns' subzones.
- [ ] **Step 2: Failing tests** in `tests/route_scenarios.lua` using a synthetic travel table (two flight nodes 3000 yd apart on continent 0, one boat to continent 1, one inn):
  - `walk cost`: two points 700 yd apart → `seconds == 700 * 1.3 / 7` (±0.01), one `walk` leg.
  - `flight beats walking`: start near node A, target near node B → legs `walk, fly, walk`, `fly` cost `3000/30 + 20`.
  - `unknown flight not used`: `ctx.known[0] = { [A] = true }` (B missing) → no `fly` leg.
  - `unseen continent warns`: `ctx.known = {}` → flight used and `graph.warnings[1]` contains `"Flight paths not verified"`.
  - `hearth used once from start`: hearth inn next to target, `allowHearth = true` → first leg `hearth`; `graph:From(pos, false)` → no hearth leg.
  - `hearth on cooldown`: `MOCK.hearthCD = 100` → `Travel:GetContext().hearth == nil`.
  - `unknown bind location` (Review 2): `MOCK.bind = "Somewhere"` → `ctx.hearth == nil`, no error.
  - `cross-continent via boat`: target on continent 1 → contains a `boat` leg.
  - `unreachable` (Review 4): continent 1 target, boat is Horde-only, Alliance ctx → `seconds == math.huge`.
  - `off entries ignored`: transport with `off = true` never appears.
  - `taxi map learning`: `MOCK.taxiNodes` with one Reachable and one Unreachable node, fire `TAXIMAP_OPENED` → `charDB.flights[0]` contains only the reachable node ID.
- [ ] **Step 3:** `python -I tests/run_tests.py` → new tests fail.
- [ ] **Step 4: Implement.** `NewGraph` builds hub nodes (usable flight nodes per continent, transport endpoints) and an all-pairs table between hubs once (Floyd–Warshall over hubs; hub↔hub walking edges on the same continent, flight edges = Dijkstra over `links` among known nodes, transport edges). `From(pos)` = cost to every hub: `min(walk(pos, hub), hearth + walk(inn, hub'), …)` combined with the hub table. `Cost(tree, to)` = `min(direct walk, min over hubs h: tree[h] + walk(h, to))`; reconstruct legs from stored predecessors. Faction filter: `f == "N"` or matches ctx.
- [ ] **Step 5:** all tests pass (51 old + new).

### Task 4: Chain expansion (`Chains.lua`)

**Files:**
- Create: `DungeonQuestAlert/Chains.lua`
- Modify: `.toc` (after `Travel.lua`), `tests/route_scenarios.lua`

**Interfaces:**
- Consumes: `Data.quests`, `Data.steps`, `QT:IsCompleted`, `QT:IsOnQuest`, `QT:IsReadyForTurnIn`.
- Produces: `Chains:Expand(area, ctx) -> { plans = {StepPlan}, blocked = { {qid, reason} }, runs = { {qid, dungeon} } }`
  - `ctx = { quests, steps, level, faction = "A"|"H", classID, isDone(qid), isActive(qid), isReady(qid), distanceTo(qid) -> yards }`
  - `StepPlan = { qid, owner, pickup = bool, objective = bool, handin = bool, target = bool, after = qid|nil, breadcrumbFor = qid|nil }`

- [ ] **Step 1: Failing tests** with synthetic `quests`/`steps`:
  - `chain from first step`: target 3 ← 2 ← 1, nothing done → plans for 1, 2, 3 in that dependency order; 3 has `target = true, handin = false`; `plans[2].after == 1`.
  - `skips finished steps`: 1 completed → plans start at 2.
  - `active step`: 2 in log → plan for 2 has `pickup = false, objective = true`; if `isReady(2)` → `objective = false, handin = true`.
  - `cheapest branch`: 3 needs any of {1 (one step), 4 ← 5 (two steps)} → only 1 planned. Tie on step count → smaller `distanceTo`.
  - `exclusive`: candidate whose `x` contains an active/done quest is never chosen; two targets whose chains would pick an exclusive pair → second target in `blocked` with reason `"excludes <name>"`.
  - `level block`: step 2 `m = 30`, level 20 → 2 and 3 in `blocked` with `"requires level 30"`, not in plans.
  - `instance objective`: step 2 `ins = 1584` → `runs` contains `{2, 1584}`, 3 blocked with reason `"needs a <dungeon> run"`.
  - `faction/class filtered`: Horde step for Alliance ctx → excluded silently.
  - `breadcrumbs listed`: step 9 `bc = 3` → returned plan with `breadcrumbFor = 3` (inclusion decided in Task 5).
- [ ] **Step 2:** run → fail. **Step 3:** implement. **Step 4:** all pass.

### Task 5: Planner — stops, ordering, other dungeons, route output (`Planner.lua`)

**Files:**
- Create: `DungeonQuestAlert/Planner.lua`
- Modify: `.toc` (after `Chains.lua`), `tests/route_scenarios.lua`, `tests/wow_mock.lua` (`C_QuestLog.GetNumQuestLogEntries` → `MOCK.logCount or 0, MOCK.logCount or 0`)

**Interfaces:**
- Consumes: `Chains:Expand`, `Travel:NewGraph/From/Cost`, `DB:ResolvePoint`, `QT:GetDungeonSummary(area).inRange`.
- Produces:
  - `Planner:Plan(area, opts) -> Route` — `opts = { includeOthers = bool, start = Pos, data = { quests, steps, travel }?, ctx = ctx? }` (defaults: `ns.Data`, `ns.Travel`, `Travel:GetContext()`).
  - `Planner:OrderStops(stops, costFn, startKey, finishKey) -> ordered stops` (pure).
  - `Planner:ZoneSet(route) -> { [area] = true }`.

- [ ] **Step 1: Failing tests:**
  - `OrderStops respects deps`: stops a(→none), b(deps a), c(deps b) where c is nearest to start → order a, b, c.
  - `OrderStops greedy + improvement`: 4 independent stops on a line, start at one end → visited in line order.
  - `stop positions`: pickup/handin at giver/ender spawn; objective at the target spawn nearest to its pickup; item-started quest uses `gi` positions with text `"Loot <item> from <npc>"`.
  - `route interleaves legs`: synthetic 2-step chain in two zones with a flight → steps alternate quest stops and legs; last step `kind == "enter"`.
  - `other dungeons rule A`: with `includeOthers`, an in-range dungeon whose chain lies in visited zones is added (`extra[area] == n`); one whose single stop is in an unvisited zone is not; out-of-range dungeon never.
  - `arrival zone counts, flyover does not`: zone reached only as a flight's end counts; zone only between flight nodes does not.
  - `breadcrumb included only when on the route`.
  - `no position` (Review 3): giver without spawns → `route.noPos` contains qid, dependents listed in `blocked`, no error.
  - `unreachable` (Review 4): stop with `math.huge` cost → in `route.unreachable`, not in `steps`.
  - `quest log warning` (Review 5): `MOCK.logCount = 18`, 3 pickups → warning `"Your quest log will be full (21/20)"`.
  - `nothing to collect`: all done → steps = travel legs + `enter` only.
  - `speed`: 40 synthetic stops on 2 continents plan in < 0.1 s of `os.clock()` in the test runtime.
- [ ] **Step 2:** run → fail. **Step 3:** implement (greedy nearest-feasible, then or-opt moves that keep every stop after its deps; build `extra` after the main order, then re-order once). **Step 4:** all pass.

### Task 6: Progress tracking

**Files:**
- Modify: `DungeonQuestAlert/Planner.lua`, `DungeonQuestAlert/NPCScanner.lua` (call progress from `Tick`), `tests/route_scenarios.lua`

**Interfaces:**
- Produces: `Planner:UpdateProgress(route, pos) -> changed bool`; `Planner:CurrentIndex(route) -> i|nil`; `Planner.active` = the open route (set by RouteUI).

- [ ] **Step 1: Failing tests:** pickup done when `IsOnQuest` or completed; objective done when `IsReadyForTurnIn` or completed; handin done when completed; travel leg done when `pos` within 60 yd of `leg.pos`, or when any later quest stop is done; `CurrentIndex` = first not-done step; order unchanged after updates.
- [ ] **Step 2:** fail. **Step 3:** implement; `QT:OnChange` and `NPCScanner:Tick` call `UpdateProgress(Planner.active, pos)` and refresh the UI if changed. **Step 4:** pass.

### Task 7: Route window, Overview button, slash command, README

**Files:**
- Create: `DungeonQuestAlert/RouteUI.lua`
- Modify: `Overview.lua` (Route button in the detail header), `Core.lua` (`/dqa route <dungeon>`, help line), `.toc` (after `Overview.lua`), `README.md`, `tests/route_scenarios.lua`

**Interfaces:**
- Consumes: `Planner:Plan`, `Planner:UpdateProgress`, `Planner:CurrentIndex`, `Utils.SetWaypoint`.
- Produces: `RouteUI:Open(area)`, `RouteUI:Refresh()`, `RouteUI.frame`.

- [ ] **Step 1: Failing tests:**
  - `/dqa route deadmines` (case-insensitive match on localized or enUS name) opens the window for 1581; unknown name prints `"Unknown dungeon"`.
  - Overview Route button opens the window for the selected dungeon.
  - window rows: header `"Route: The Deadmines"`, summary line `"~N stops · M quests"` plus `"(+k <dungeon>)"` per extra dungeon; done rows prefixed `✓`, current `▶`; `[S]`-style tag shows the other dungeon's name; Pin button calls `C_Map.SetUserWaypoint`.
  - checkbox toggles `includeOthers` and re-plans; Recalculate re-plans from the current position.
  - instance (Review 1): `MOCK.player.mapID = nil` → chat `"Leave the instance to plan a route"`, no error.
  - **integration, real data:** Alliance level 20 in Westfall, nothing completed → route for 1581 has handin of 155 before pickup of 166, last step `enter`, no Lua error.
  - blocked/noPos/unreachable/warnings render as sections below the steps.
- [ ] **Step 2:** fail. **Step 3:** implement (movable frame, scroll list reusing the Overview row pattern). **Step 4:** pass.
- [ ] **Step 5:** README: feature section, `/dqa route`, flight-path note, data sources (TravelData sources + date). Bump `## Version: 2.1.0`.
- [ ] **Step 6:** `python -I tests/run_tests.py` → all pass; `build_and_install.bat` builds `dist/DungeonQuestAlert-2.1.0.zip`. Ask the user to verify in game: a Deadmines route, a Horde route via zeppelin, flight learning at a flight master, and the Forever-only entries marked `-- verify in game`.
