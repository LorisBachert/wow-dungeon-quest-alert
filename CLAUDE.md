# CLAUDE.md — DungeonQuestAlert

World of Warcraft addon for the **WoW: Forever** client. It alerts the player (popup and sound) near NPCs offering dungeon quests not yet accepted. It also has a Dungeon Overview (`/dqa dungeons`) and, since 2.1.0, a **Route Guide** (`/dqa route <dungeon>`): an ordered, step-by-step route that collects all quests of one dungeon, including full quest chains and travel legs, ending at the dungeon entrance.

`README.md` is for players. `spec.md` (German) is the original brief for the 2.0.0 addon. `docs/FEASIBILITY.md` covers client API limits.

## Platform constraints

- **Client:** WoW: Forever, `## Interface: 16001`. It runs the *modern* Classic-era API (`C_Map`, `C_QuestLog`, `C_TaxiMap`, `C_Map.SetUserWaypoint`, `CreateVector2D`), not the 1.12 API, despite what `spec.md` says. Guard every API that may be missing (`if C_X and C_X.Fn then`).
- **Lua 5.1 only.** `tests/run_tests.py` rejects `goto`, `//` and bit operators (`<<`, `>>`, `~`, `&`); use the `bit` library.
- **"Secret values":** Midnight/Forever addon restrictions. Read API results through `Utils.Readable` / `Utils.IsSecret`.
- **Fonts:** WoW's default fonts have no Unicode symbols. Use inline textures (`|T...|t`) or ASCII; don't use ✓ ▶ →. Latin-1 characters such as `·` are fine.
- **Localized names:**
  - The addon matches everything by numeric ID.
  - English names in the data files are fallbacks only.
  - For quest titles, use `DB:GetQuestName` or `DB:GetCachedQuestTitle`. Both call `C_QuestLog.RequestLoadQuestByID` for titles that aren't cached yet.

## Layout and load order (`DungeonQuestAlert/DungeonQuestAlert.toc`)

| File | Role |
|---|---|
| `Data/QuestData.lua` | **Generated.** `ns.Data`: `dungeons` (area→name), `zones` (area→{name, classic uiMap, modern uiMap}), `quests` (209 dungeon quests), `npcs`, `objects` (spawns `{area, x%, y%}`) |
| `Data/ChainData.lua` | **Generated.** `ns.Data.steps`: every quest-chain step leading to a dungeon quest (~470) |
| `Data/TravelData.lua` | **Hand-maintained.** `ns.TravelData`: flights, links, transports, inns, entrances, extra zones |
| `Core.lua` | Namespace, `DQA:RegisterModule`, events (`DQA:RegisterEvent(event, obj, method)`), `SafeCall`, slash commands |
| `Utils.lua` | Distance/direction, `SetWaypoint(entry, label, quiet)`, `Utils.TomTom` (`Available`/`Set`/`Clear`, optional TomTom addon), secret-value guards |
| `UIKit.lua` | Shared UI helpers: colour palette (`COLOR`, `Paint`, `STATUS_COLOR`), `Window`, `Panel`, `CreateScroll`/`ScrollTo`, `SetTooltip`, `Button`/`IconButton`/`PinButton`/`CheckButton`, `ProgressBar`, pooled line list `NewList` (`Add`, collapsible `Header`) |
| `Database.lua` | Indexes, zone→uiMap resolution, `WorldPos`, `DB:ResolvePoint(area, x%, y%) → Pos`, giver positions, names, `LEVEL_RANGES` |
| `Travel.lua` | Travel graph, flight-path learning, hearthstone context |
| `Chains.lua` | `Chains:Expand(area, ctx)`: quest-chain expansion (pure, everything via `ctx`) |
| `Planner.lua` | `Planner:Plan(area, opts)`: route building, ordering and progress tracking |
| `QuestTracker.lua` | Quest status (`GetStatus`: AVAILABLE/ACCEPTED/COMPLETED/PREREQ/LEVEL/FACTION/CLASS/EXCLUSIVE…), `GetDungeonSummary(area).inRange`, `OnChange` listeners |
| `NPCScanner.lua` | Periodic `Tick` (proximity alerts and route progress), `GetPlayerWorldPosition()` |
| `AlertManager.lua`, `SoundManager.lua` | Popup and sound |
| `Overview.lua` | Dungeon Overview window ("Dungeon Quests"), `Overview:Show(area?)`, "Plan Route" button in the detail header |
| `RouteUI.lua` | Route Guide window (warnings banner, "Step X of N" progress, step icons, Notes section) and the mini tracker; `Navigate` (auto-pin + TomTom), `End`, `Collapse`/`Expand` |
| `DungeonChecklist.lua` | In-dungeon quest checklist (2.5.0): `CurrentArea()` (`IsInInstance` + `GetInstanceInfo` 8th return via `TravelData.instances`), `Collect(area)`, frame from `UIKit.TrackerFrame`, `Update()` on zone / quest-log events |
| `PartyCheck.lua` | Party quest check (2.7.0): hidden addon messages (prefix `DQAP`), `Request(area)`, `EncodeReply`/`Decode`, `results[area]`, `Hints(area)`; rendered by `Overview:RenderParty` |
| `Config.lua` | Options window (grouped, two columns), defaults for `DungeonQuestAlertDB` (account; table defaults such as `minimap` are copied and missing keys filled) and `DungeonQuestAlertCharDB` (per character: ignored, notOffered, `flights`, `hiddenDungeons`) |
| `MinimapButton.lua` | Library-free minimap button (`settings.minimap = { hide, angle }`), `/dqa minimap` |

Modules use `DQA:RegisterModule("Name", {})` with `OnInitialize` (runs after all files load) and `OnLogin`.

### Shared shapes

- **Pos** = `{ continent, x, y, mapID, mapX, mapY, area }`. `x`/`y` are world yards; compare distances only on the same continent.
- **Party quest check (2.7.0):** on request only (Overview "Party" section line "Check party", `/dqa party [dungeon]`). Protocol 1: request `1|R|area|nonce`, reply `1|S|area|nonce|i/n|level|qidC,...` (<= 250 bytes per part). Codes A/Q/R/C/P/L/F/X/I from `QuestTracker:GetStatus` (`PartyCheck.CODES`, `MyCode`). Incoming messages are untrusted: strict `Decode` (a reply with any bad item is dropped whole), only from current group members (realm suffix stripped), only the latest nonce per dungeon, only that dungeon's quests; requests answered at most once per sender and dungeon per 2 s; a new check for a dungeon is refused while its answers are pending; sender, message and member names are read through `Utils.Readable`. Members without a reply after `PartyCheck.TIMEOUT` (2 s) get `q`/`n` (has it / not in their log) from `C_QuestLog.IsUnitOnQuest` for quests in the player's log, else "?" "(no addon)". Hints: "<name> can pick up <quest> - you have it: share it", "<name> is missing a prerequisite for <quest>". No share button (whether addons may push quests on Forever is unverified). The Party section also shows when the player has no quests of the dungeon; other-faction quests are listed only when a member reported them.
- **Turn-in route (2.6.0):** `Planner:Plan(area, { turnIn = true })` -> `route.turnIn`: hand-in stops for the dungeon's quests in the log (`d == area` or `ins == area`) that are ready; not ready -> blocked "not ready to turn in yet"; no entrance, chains, breadcrumbs, "other dungeons" checkbox or quest-log warning; ordered without an end point. Ready quests of other (not hidden) dungeons are inserted cheapest-first while the insertion costs <= `Planner.TURNIN_DETOUR` (60 s); they count in `route.extra`. `RouteUI:Open(area, turnIn)` / `RouteUI.turnIn` keep the mode through Recalculate; title "Turn in: <dungeon>". Opens automatically on leaving a dungeon (`DungeonChecklist:TryTurnIn`, `settings.routeTurnIn`, default on) when a quest is ready, the dungeon is not hidden and no route for another dungeon is open; it waits (retried from `NPCScanner:Tick`) for a map position, for being alive (no corpse run) and for being more than `DungeonChecklist.LEAVE_DISTANCE` (200 yd) from the entrance. Such a route is marked `route.auto`; entering any dungeon ends it (walking between wings). Manual: Overview "Turn in" button, `/dqa turnin <dungeon>`. No follow-up quests (the data has no "next quest").
- **Dungeon checklist (2.5.0):** lists quests in the log with `d == area` or `ins == area` (quests and chain steps), objectives from `C_QuestLog.GetQuestObjectives`, else the legacy leaderboard API, else title only. Shown when `settings.checklist` and there is at least one quest; its close button hides it until the next instance entry (`/dqa checklist` reopens). It never touches the route. `TravelData.instances` maps Classic instance IDs to dungeon areas (all `-- verify`).
- **Hidden dungeons (2.4.0):** per character in `DungeonQuestAlertCharDB.hiddenDungeons` (`QT:IsDungeonHidden` / `SetDungeonHidden`). Muted everywhere: `QT:GetAlertableQuests` skips their quests, the Overview hides them unless `settings.ovShowHidden` (right-click a row or the detail Hide button toggles), they are not counted in the Overview summary or the minimap tooltip, and the Planner never adds them as other dungeons (`ctx.isHidden` in tests, else QuestTracker). An explicitly planned route to a hidden dungeon still works.
- **Units (2.4.0):** yards internally everywhere; the UI shows meters only (`Utils.YardsToMeters` / `MetersToYards`, `Utils.FormatDistance`, `UIKit.ShortDistance`). Detection radius settings are meters: `radiusMeters` (default 500) outside cities, `cityRadiusMeters` (default 50) in rested areas (`IsResting()`: capitals and inns); `Config:RadiusYards()` picks one per scan. The old yard setting `radius` is dropped on load.
- **Quest record** (`Data.quests` / `Data.steps`):

  | Key | Meaning |
  |---|---|
  | `n` | name |
  | `d` | dungeon area (quests only) |
  | `l` / `m` | level / min level |
  | `f` | `"A"`/`"H"`/`"N"` |
  | `c` | class mask |
  | `g` / `o` | giver NPCs / objects |
  | `gi` / `gio` | NPCs / objects that drop the quest-starting item |
  | `it` | starting item ID |
  | `e` / `eo` | turn-in NPCs / objects |
  | `p` | prerequisites, **any one** is enough |
  | `x` | mutually exclusive quests |
  | `t` / `to` | objective target NPCs / objects |
  | `ins` | dungeon area: objectives exist only inside that instance |
  | `bc` | breadcrumb for quest X (always empty in real data: pfQuest has no `next` field) |

- **RouteStep** = `{ kind, qid?, owner, text, pos?, done, fromId?, toId? }`.
  - `kind`: `pickup` | `objective` | `handin` | `run` | `enter` | `walk` | `fly` | `boat` | `zeppelin` | `tram` | `hearth`.
  - Step `text` already carries its verb ("Pick up X", "Turn in X", "Fly from A to B"). The UI shows it once, with no separate label column.
- **Route** = `{ area, steps, blocked, noPos, unreachable, warnings, seconds, extra = {[area]=n}, noStart }`.

## UI rules (2.2.0, mini tracker 2.3.0)

- Build windows from `UIKit` helpers; don't copy panel/scroll/line code into a module.
- One palette everywhere (`UIKit.COLOR`): to pick up = green, in quest log = light blue, ready to turn in = bright green plus "ready" text, completed = grey, blocked/locked = soft red, headers = gold.
- Titles in normal case ("Dungeon Quests", "Route: <dungeon>", "Dungeon Quests - Options").
- Every button and icon has a `GameTooltip` (`UIKit.SetTooltip`; disabled buttons explain why).
- Minimap button supports square minimaps (`GetMinimapShape() == "SQUARE"`: position clamped to the square edge).
- Collapsed sections are remembered per session: Overview "Completed" (`Overview.collapsed`), Route "Notes" (`RouteUI.notesOpen`).
- Route time left = sum of `cost` of the not-done pickup/objective/handin/enter steps (their cost includes the legs before them); done legs are subtracted from the next timed step, so the estimate drops on arrival.
- Auto-pin (`settings.routeAutoPin`, default on) pins the current step quietly whenever it changes, including when a route is opened or recalculated; if the new current step has no position the pin is cleared (`C_Map.ClearUserWaypoint`, guarded).
- Mini tracker (2.3.0): `RouteUI.mode` = `"full"`/`"mini"` (session only); both views read `RouteUI.route`. The route ends (`RouteUI:End`) only via the full window's Escape/close or the mini tracker's close button; the full window's `OnHide` skips `End` while `RouteUI.switching` or while it is still shown (parent hidden by Alt-Z or a cinematic). The mini frame has no `OnHide` handler (Alt-Z must not end the route). Position in `settings.routeMiniPos`. The route is not persisted across `/reload`.
- TomTom (2.3.0, `## OptionalDeps: TomTom`): `RouteUI:Navigate(step)` sets a TomTom waypoint when `settings.routeTomTom` (default on) and TomTom is loaded. `Utils.TomTom` only removes the uid it created; TomTom calls are `pcall`ed. Cleared on `End`, on a step without position and when the option is turned off. The option is greyed out without TomTom.

## Route Guide rules (from the approved spec)

- **Spec:** `docs/superpowers/specs/2026-12-07-dungeon-route-guide-design.md`.
- **Plan:** `docs/superpowers/plans/2026-12-07-dungeon-route-guide.md`.

Rules:
- **Start and end:**
  - The route starts at the player's position and ends at the dungeon entrance.
  - It is planned outside instances only. Inside one, the player gets "Leave the instance to plan a route".
  - Turn-ins after the run: a separate turn-in route (2.6.0), see below.
- **Full chains:** each chain starts at its first *unfinished* step. Every step becomes up to three stops: pickup → objective → handin.
  - The dungeon quest itself is **pickup only**.
  - Order rules: objective comes after pickup; step N is handed in before step N+1 is picked up.
- **Branching:**
  - "Any one of" prerequisites → take the cheapest branch: no dungeon run, then fewest unfinished stops, then nearest first giver.
  - Never route two mutually exclusive quests, including across added dungeons.
- **Level:** a step whose min level is above the player's level is blocked ("requires level N") together with everything that depends on it.
- **Objectives inside another instance:** shown as a "Run <dungeon> for <quest>" step. There is no run step for a quest's *own* dungeon.
- **Other dungeons (checkbox, saved as `settings.routeOthers`):** a dungeon is added only if both hold:
  - it is `inRange` by `DB.LEVEL_RANGES`;
  - every stop of its chains lies in the route's zone set. The zone set is the zones with stops plus the arrival zones of travel legs; zones only flown over don't count.
- **Travel costs** (`Travel.CONST`):

  | Item | Value |
  |---|---|
  | Run speed | 7 yd/s |
  | Walk detour factor | 1.3 |
  | Flight speed | 30 yd/s |
  | Flight overhead | 20 s **once per flight**, even across several hops |
  | Hearthstone | 30 s |
  | Transport cost | taken from the data |
  | Arrival radius | 60 yd |

- **Hearthstone:** used at most once, only as the first leg, only if off cooldown **and** a Hearthstone (item 6948) is in the bags.
- **Factions:** only the player's faction's quests, flights and transports, plus neutral ones. A quest whose chain is unavailable to the player is blocked with "not available for your faction or class".
- **Flight paths:**
  - Learned on `TAXIMAP_OPENED`. Uses the legacy `NumTaxiNodes`/`TaxiNodeGetType`/`TaxiNodeName` (matched against `TravelData.flights[*].n`), merged with `C_TaxiMap.GetAllTaxiNodes(continentMap)`.
  - A continent's known set is replaced only after a successful, non-empty match.
  - Until a continent has been seen, all faction flight points count as known and the route shows the warning "Flight paths not verified for <continent> - open any flight master".
- **Order:**
  - Recomputed only on **Recalculate**.
  - Progress ticks never reorder the route.
  - Steps never un-tick.
- **Progress ticking:** runs from `NPCScanner:Tick` even when alerts are disabled or the player is in combat; it pauses only during loading screens.
- **Quest-log warning:** "Your quest log will be full (N/20)", where N is the *peak* number of quests held along the route.
- **Performance:** keep planning under ~100 ms.
  - The travel graph (Floyd–Warshall over hubs) is built once per `Plan`.
  - One `graph:From` per stop. No Dijkstra per pair.

## Data pipeline (`tools/`, see `tools/README.md`)

- **Source:** the pfQuest vanilla database (MIT, Shagu).
  - `python -I tools/fetch_pfquest.py <new empty dir outside repo>` downloads it and writes `pf.pickle`.
  - The downloads are untrusted: parse them with `luadata` only, never execute them, and run Python with `-I`.
- **Regenerate data:** `python -I tools/build.py <pf.pickle> DungeonQuestAlert/Data/QuestData.lua DungeonQuestAlert/Data/ChainData.lua report`.
  - **Never hand-edit** the two generated files.
  - `classify.py` detects dungeon quests.
  - `curation.py` holds the curated, excluded and ZONE_MAPS tables.
  - `chains.py` walks the `pre` chains and infers each quest's **effective faction**: a neutral quest whose prerequisite chain only one faction can complete becomes that faction.
- **TravelData.lua:**
  - Flight nodes are keyed by Classic Era TaxiNodes ID (wago.tools). Flight master coordinates come from pfQuest (`tools/travel_seed.py`).
  - Forever-only additions (checked 2026-12-07 against wowforever.be and classicwowforever.com):
    - flight points: Farholde Keep, Rog'mar, Tainted Foothills, Summit of Eternity;
    - ships: Stormwind Harbor↔Auberdine, the Menethil↔Southshore↔Auberdine loop, Steamwheedle↔Powderfuse;
    - the Valanaar transports, which are `off = true` because their position is unsourced.
  - Uncertain coordinates are tagged `-- verify`.
  - Krol'dok Stronghold, Forever's new dungeon, is **not** in the quest data.

## Tests

- `python -I tests/run_tests.py`: syntax and Lua 5.1 check, then `tests/scenarios.lua` (108 checks) and `tests/route_scenarios.lua` (262 checks).
  - The Lua 5.1 check also scans `--[[ ]]` block comments line by line: don't put `~` in them.
  - Uses the `lupa` package and the mocked WoW API in `tests/wow_mock.lua` (global `MOCK`). The mock's `Hide()` fires `OnHide` like the client; tests mock `TomTom` as a global and reset it to `nil`.
  - Mocked maps:
    - continent 0: 1436 Westfall, 1453 Stormwind, 1429 Elwynn, 1433 Redridge, 1437 Wetlands, 1455 Ironforge;
    - continent 1: 1454 Orgrimmar, 1439 Darkshore, 1411 Durotar, 1413 Barrens.
  - Add maps there when a real-data test needs them, and restore any `MOCK` state a test changes.
- `python -I tools/test_chains.py` and `python -I tools/test_travel_data.py` test the data tools and the travel data.
- `build_and_install.bat` runs the tests, builds `dist/DungeonQuestAlert-<version>.zip` and mirrors the addon into the local WoW: Forever AddOns folder. It writes outside the repo, so ask before running it.
- **Mocks can't catch** in-game rendering, real API availability or coordinate errors. Open in-game checks for 2.1.0-2.7.0:
  - 2.7.0: addon messages between two players with the addon (`C_ChatInfo` on Forever, `CHAT_MSG_ADDON` sender format with realm), `C_QuestLog.IsUnitOnQuest` for a member without the addon, the Party section look with 4 members;
  - 2.6.0: the turn-in route opens after leaving a dungeon (portal and hearthstone), the Overview header fits three buttons, Options window height 514;
  - 2.5.0: the instance IDs in `TravelData.instances` (enter each dungeon), that `C_QuestLog.GetQuestObjectives` exists on Forever (else the legacy fallback), the checklist look and its "+N more" cap, Options window height 490;
  - 2.4.0: the Overview header fits the "Show hidden (N)" checkbox next to the other filters; Hide/Unhide button left of Plan Route; Options window with the extra "Radius in cities" row; whether 500 m outside cities alerts too often;
  - 2.3.0: the mini tracker (look, dragging, click vs. drag, wrapping), the collapse icon position in the Route title bar, and the TomTom arrow with a real TomTom;
  - the texture markers and window layout (2.2.0: all four windows, the minimap button, and the icon paths marked "in-game check" in `UIKit.lua`, `RouteUI.lua` and `MinimapButton.lua`);
  - flight-path learning at an Alliance and a Horde flight master;
  - planning time with "other dungeons" on;
  - the `-- verify` coordinates.

## Conventions

- **Version:** lives in the TOC (`## Version:`), currently 2.7.0. Bump it for releases.
- **Git:**
  - Remote `origin` = GitHub `LorisBachert/wow-dungeon-quest-alert`, branch `main`.
  - Git converts line endings to CRLF; the warnings about it are harmless.
  - `.gitignore` excludes `dist/`, `__pycache__/`, `tests/last_run.txt`, `.idea/workspace.xml` and `.superpowers/`.
- **Pins:** reuse `Utils.SetWaypoint` for map pins (`UIKit.PinButton`) and `UIKit.NewList` for new list UIs.

## Known limitations / deferred ideas

- Item-started quests: 11 steps have an `it` item ID; any other item-started step shows "Loot the quest item from <npc>".
- Route stops don't use the giver positions the addon learns by meeting NPCs (`DB:Learn`).
- The Forever Menethil↔Southshore↔Auberdine boat loop is one-way in game but modelled as two-way, so its cost can be underestimated.
- Continent names in the flight warning are hard-coded in English.
- A taxi map with zero recognised nodes always prints a chat message. This is intentional: it makes node-name or locale mismatches visible.
