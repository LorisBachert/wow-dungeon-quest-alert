# UI Redesign (3.0.0) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the Overview / Route window / mini tracker / checklist frame / Options window with one main window (tabs Now, Dungeons, Route, Party, Options) and one frameless tracker.

**Architecture:** Logic modules stay. `RouteUI` becomes the frameless controller `Route`. New `UI/` modules register pages with `MainWindow`. Each task leaves the addon working and the suite green; old UI files are deleted in the task that replaces them.

**Tech Stack:** Lua 5.1, WoW: Forever client API, `python -I tests/run_tests.py`.

**Spec:** `docs/superpowers/specs/2026-12-08-ui-redesign-design.md`

## Global Constraints

- Lua 5.1; no `~` in block comments; guard every client API; no Unicode glyphs; palette `UIKit.COLOR`; every button / clickable line has a tooltip (disabled ones say why).
- Logic checks keep their assertions; tests that drive `DQA.RouteUI` are renamed to `DQA.Route` only.
- Window 800 x 560, title "Dungeon Quests"; tabs `now`, `dungeons`, `route`, `party`, `options`; `settings.mainTab` default `"now"`, `settings.mainPos`, `settings.introSeen` false, `settings.trackerPos` (from `routeMiniPos`).
- Closing the main window never ends a route.
- Commit per task, message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. A client without `C_QuestLog.GetQuestObjectives`, `C_Map.SetUserWaypoint`, TomTom or `C_ChatInfo`: pages and tracker render without Lua errors - test N9.
2. Alt-Z / cinematic hiding UIParent must not end the route or reset the tracker - test T7.
3. A route whose every step is done, and an empty route (all blocked): Route page and tracker show a sensible text, no error - tests R8, T8.
4. Switching tabs while a party check is pending or a route recalculates: only the visible page refreshes, no error - test W6.
5. Upgrading with 2.x saved variables (`routeMiniPos`, no `mainTab`): defaults filled, position migrated - test W7.

---

### Task 1: Route controller without frames

**Files:** Create `DungeonQuestAlert/Route.lua` (from the logic half of `RouteUI.lua`); `RouteUI.lua` keeps only its frames and delegates (`RouteUI.route` etc. read through `DQA.Route`); update callers (`DungeonChecklist`, `Overview`, `Core`, `MinimapButton`, `AlertManager`, `NPCScanner`/`Planner` refresh) and tests (`DQA.RouteUI:Open/Recalculate/End/.route/.area/.turnIn` -> `DQA.Route`).

**Interfaces - Produces:** `DQA.Route` with `route`, `area`, `turnIn`, `lastStep`, `Open(area, turnIn) -> bool`, `Replan(area, turnIn) -> bool`, `Recalculate()`, `End()`, `Title(route)`, `RemainingSeconds(route)`, `CurrentIndex()`, `PinCurrent(quiet)`, `Navigate(step)`, `Refresh()` (progress + auto-pin + TomTom, then `fire listeners`), `OnChange(fn)` (fn(route) after every change incl. End with nil).

- [ ] Step 1: Rename the route tests to `DQA.Route` and add RC1 "Route:OnChange fires on Open, progress and End (nil)", RC2 "Route works with no UI frames created" (Open/End without RouteUI:Create). Step 2: run - FAIL. Step 3: implement. Step 4: run - PASS (all old checks). Step 5: commit `Extract the route controller from the route window`.

### Task 2: UIKit additions and the main window shell

**Files:** `UIKit.lua` (`Tabs(parent, defs, onSelect)`, `Card(parent)`, `Dropdown(parent, width, getItems, onPick, tip)`, `Grid`-free helpers as needed), create `UI/MainWindow.lua`, TOC (`UI\MainWindow.lua` after logic, before pages), `Config.lua` defaults (`mainTab`, `mainPos`, `introSeen`, `trackerPos` + migration from `routeMiniPos`).

**Interfaces - Produces:** `DQA.MainWindow`: `AddPage(key, title, page)` (page: `Build(parent)`, `Refresh()`, optional `OnShow(arg)`), `Show(tab?, arg?)`, `Toggle()`, `Hide()`, `IsShown()`, `Select(tab, arg)`, `Refresh(tab?)` (refreshes only the visible page; `tab` given -> only if it is visible), `current`; intro overlay `ShowIntro()`, "Got it" sets `settings.introSeen`.

- [ ] Tests W1 window title "Dungeon Quests" and 5 tabs in order; W2 first open shows `now` and the intro; W3 "Got it" hides intro and saves; W4 Select("party") saves `mainTab`, Hide + Show reopens on party; W5 Escape (`UISpecialFrames`) / close never ends a route; W6 `Refresh("route")` while Party visible does not build/refresh Route; W7 2.x saved variables: defaults filled and `trackerPos` = old `routeMiniPos`. Commit `Add the main window shell`.

### Task 3: Dungeons page

**Files:** create `UI/DungeonsPage.lua` (port of Overview list + detail, mockup A: filters row incl. "Show hidden (N)", list rows with status line, right-click hide; detail header buttons Plan route, Turn in, "..." menu with Hide/Unhide and Check party; collapsible sections To pick up / In your quest log / Not available yet / Completed with pins and tooltips; no Party section); delete `Overview.lua`; retarget `AlertManager` ("Show" -> `MainWindow:Show("dungeons", area)`), `MinimapButton`, `Core` (`/dqa dungeons`, `/dqa hide/unhide` refresh), settings panel buttons, compartment; port existing Overview tests to `MainWindow`/`DungeonsPage`.

**Interfaces - Produces:** `DQA.DungeonsPage`: `selected`, `collapsed`, `Select(area)`, `Rows()` (visible areas in order), buttons `planBtn`, `turnInBtn`, `moreBtn`; `Summary(area)` status text used by Now.

- [ ] Tests: ported Overview checks (filters, hidden, detail sections, Plan route / Turn in enabling) plus D1 "..." menu Check party opens Party tab on that dungeon; D2 alert popup Show opens Dungeons tab with it selected; D3 no Overview global remains (`DQA.Overview == nil`). Commit `Add the Dungeons page and remove the Overview`.

### Task 4: Route page with stages

**Files:** create `UI/RoutePage.lua`; `RouteUI.lua` full window removed (mini stays until Task 5); `Route:Open` selects the Route tab when the window is shown or when opened by a user action (`Open(area, turnIn, {show = true})`); automatic turn-in route does not open the window.

**Interfaces - Produces:** `RoutePage.Stages(route) -> { { title, steps = { index... }, done, current, summary } }` (pure): a stage is a run of steps in one zone (`step.pos.area` -> `Database:GetZoneName`; steps without pos join the open stage); a travel step (`walk` to another zone, `fly`, `boat`, `zeppelin`, `tram`, `hearth`) closes its stage as last line; stage with `enter` titled "To the dungeon"; summary like "2 pick-ups, 1 turn-in, flight to <dest>". Page: header (title via `Route:Title`, "stage a of b · about N min left", progress bar, Recalculate, End), warnings banner, stages (folded unless current or toggled in `RoutePage.open[stageIndex]`, session), Notes stage, "Include quests for other dungeons" checkbox (disabled on turn-in with the 2.6.0 tooltip), empty state "No route yet. Pick a dungeon in the Dungeons tab and click Plan route." + button.

- [ ] Tests R1 stages split on zone change; R2 flight closes stage and is its last line; R3 enter stage "To the dungeon"; R4 done stages folded with summary, current open; R5 page header texts; R6 End ends route, Recalculate keeps turn-in mode (renamed X6 etc. stay green); R7 empty state; R8 all-done route "All N steps done"; R9 auto turn-in route does not show the window. Commit `Add the Route page with stages`.

### Task 5: Tracker

**Files:** create `UI/Tracker.lua`; remove `RouteUI.lua` (mini) and `DungeonChecklist` frame code (`Create`, `Lines`, frame parts of `Update`; logic stays, `Update` calls `Tracker:Refresh()`); `settings.trackerPos`.

**Interfaces - Produces:** `DQA.Tracker`: `Mode() -> "checklist"|"route"|nil`, `Lines() -> { {text, color} }` (<= 8 + "+N more"), `Refresh()`, click (checklist -> Dungeons tab on area; route -> Route tab), close (checklist -> `DungeonChecklist.closed = true`; route -> `Route:End()`), hover shows backdrop / drag / close; `/dqa checklist` reopens.

- [ ] Tests T1 mode priority (in dungeon with quests -> checklist, else route, else hidden); T2 checklist lines and "+N more"; T3 route lines ("<dungeon> - step x of n", step text, place + distance; turn-in "Turn in - x of n"); T4 click targets; T5 close semantics and fall-through to route; T6 position migration and drag save; T7 parent hide (Alt-Z) keeps route and position; T8 route with no current step (all done) shows "Route complete"; ported checklist K tests. Commit `Add the frameless tracker`.

### Task 6: Party page

**Files:** create `UI/PartyPage.lua`; `PartyCheck.lua`: public `OnChange(fn)` replaces private Overview refresh; remove Overview party code remnants; `/dqa party` -> Party tab.

**Interfaces - Produces:** `PartyPage.area`, `PartyPage.Cells(area) -> { header = {names...}, rows = { { qid, cells = { {code, word, color, tip} } } }, more = n }` (pure over `PartyCheck.results`); short words: A can take, Q in log, R ready, C done, P prereq., L level, F faction, X other quest, I ignored, q has it, n missing, nil "?" (pending: "..."); header "(no addon)" marks; hints below; disabled Check party reasons; not-in-group empty state.

- [ ] Tests P1 grid cells for You/Sam/Alex from replies + Finish; P2 raid > 4 others -> 4 columns + "+N more"; P3 default dungeon (route > dungeons selection > best); P4 Check party disabled reasons (not in group, pending); P5 `/dqa party deadmines` opens Party tab and requests; ported Z/Y UI checks. Commit `Add the Party page`.

### Task 7: Options page

**Files:** create `UI/OptionsPage.lua` (groups: Alerts, Quests, Route, Tracker, Minimap button, Advanced with Test Alert, Reset popup position, Debug); `Config.lua` keeps defaults, `Set`, radius helpers, settings panel registration (buttons "Open Dungeon Quests", "Options"); window code removed; `/dqa options`, minimap right-click -> Options tab.

- [ ] Tests O1 every 2.7.0 option present and toggles its setting; O2 TomTom option greyed without TomTom; O3 Reset tracker position; O4 settings panel buttons target the main window. Commit `Add the Options page`.

### Task 8: Now page

**Files:** create `UI/NowPage.lua`.

**Interfaces - Produces:** `NowPage.Cards() -> { { key, title, text, button, action } }` (pure-ish, reads state): keys `inside`, `turnin`, `route`, `best`, `group`; empty -> one `empty` card.

- [ ] Tests N1 inside-dungeon card; N2 turn-in card with "+N other dungeons"; N3 route card text and Continue -> Route tab; N4 best dungeon = most AVAILABLE in range, not hidden, tie nearer; N5 group card "not checked yet" / result summary for the card's dungeon; N6 empty state; N7 card buttons act; N8 cards refresh on quest / route / party changes while visible; N9 APIs missing -> no errors (all pages + tracker). Commit `Add the Now page`.

### Task 9: Docs and release

**Files:** TOC 3.0.0 and file list; `README.md` (new window, tabs, tracker, minimap / commands); `CLAUDE.md` (layout table, UI rules replaced, mini tracker / Overview sections rewritten, test counts, in-game checks reset for 3.0.0: every page, tracker look and drag, intro, dropdown, grid, stages, minimap / compartment / settings panel); memory note.

- [ ] Run full suite; commit `UI redesign: one window and one tracker (3.0.0)`.
