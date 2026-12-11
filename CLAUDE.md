# CLAUDE.md — DungeonQuestAlert

World of Warcraft addon for the **WoW: Forever** client. It alerts the player (popup and sound) near NPCs offering dungeon quests not yet accepted. Since 3.0.0 the UI is **one window** "Dungeon Quests" with tabs Now · Dungeons · Route · Party · Options, and **one tracker** (dungeon checklist inside a dungeon, with inline boss hints and loot reminders since 3.2.0, else the current route step). The **Route Guide** (2.1.0, `/dqa route <dungeon>`) is an ordered, step-by-step route that collects all quests of one dungeon, including full quest chains and travel legs, ending at the dungeon entrance.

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
| `Data/QuestData.lua` | **Generated.** `ns.Data`: `dungeons` (area→name), `zones` (area→{name, classic uiMap, modern uiMap}), `quests` (243 dungeon quests, 23 dungeons incl. 4 Forever-only), `npcs`, `objects` (spawns `{area, x%, y%}`; quest item droppers without a giver role have no `s`), `items` (item→English name, for `lt`) |
| `Data/ChainData.lua` | **Generated.** `ns.Data.steps`: every quest-chain step leading to a dungeon quest (~470) |
| `Data/WingData.lua` | **Hand-maintained** (3.7.0, all `-- verify`). `ns.WingData[area] = { { name, npcs = { [npcID] = enUS name } }..., quests = { [qid] = wing index } }` for Scarlet Monastery, Dire Maul, Maraudon, Blackrock Spire, Stratholme: `DC:WingFor` |
| `Data/TravelData.lua` | **Hand-maintained.** `ns.TravelData`: flights, links, transports, inns, entrances, extra zones, zone `crossings` |
| `Core.lua` | Namespace, `DQA:RegisterModule`, events (`DQA:RegisterEvent(event, obj, method)`), `SafeCall`, slash commands |
| `Utils.lua` | Distance/direction, `SetWaypoint(entry, label, quiet)`, `Utils.TomTom` (`Available`/`Set`/`Clear`, optional TomTom addon), secret-value guards |
| `UIKit.lua` | Shared UI helpers: colour palette (`COLOR`, `Paint`, `STATUS_COLOR`), `Window`, `Panel`, `Tabs`/`SelectTab`, `CreateScroll`/`ScrollTo`, `SetTooltip` (title/text may be functions), `Button`/`IconButton`/`PinButton`/`CheckButton`, `ProgressBar`, pooled line list `NewList` (`Add`, collapsible `Header`) |
| `Database.lua` | Indexes, zone→uiMap resolution, `WorldPos`, `DB:ResolvePoint(area, x%, y%) → Pos`, giver positions, names, `LEVEL_RANGES` |
| `Travel.lua` | Travel graph, flight-path learning, hearthstone context |
| `Chains.lua` | `Chains:Expand(area, ctx)`: quest-chain expansion (pure, everything via `ctx`); `Chains:Lineage(qid, ctx)`: the whole chain in front of a quest for display, done steps kept, each `{ qid, state = done/ready/active/next/level/later/unknown }` (branch: done, else active, else most progress, else shortest; other-faction branches left out) |
| `Planner.lua` | `Planner:Plan(area, opts)`: route building, ordering and progress tracking |
| `QuestTracker.lua` | Quest status (`GetStatus`: AVAILABLE/ACCEPTED/COMPLETED/PREREQ/LEVEL/FACTION/CLASS/RACE/PROFESSION/EXCLUSIVE…; `IsUnavailable(st)` = faction/class/race/profession), `GetDungeonSummary(area).inRange`, `OnChange` listeners |
| `NPCScanner.lua` | Periodic `Tick` (proximity alerts and route progress), `GetPlayerWorldPosition()`; 3.7.0: a proximity alert leaves out quests with a not-done pickup step on the open route (`Route:PickupStep`); target / mouseover alerts still show them (with "On your route") |
| `AlertManager.lua`, `SoundManager.lua` | Popup and sound. The popup stays until closed (x / right-click; no timer, the old `popupDuration` setting is dropped on load) or until all its quests are picked up (`Alert:PruneTaken` on `QuestTracker:OnChange`: ACCEPTED/COMPLETED quests leave, a giver with none left is removed); buttons pin, Show on map (`Utils.ShowOnMap`), Plan route, Show, Mark all. Route-aware (`Alert:OnRoute()` via `Route:PickupStep(questIDs)`: a not-done pickup step on the open route): extra line "On your route · step N of M" / "your current step", title "Dungeon quest on your route", Plan route becomes **Show route** (opens the Route tab, never replaces the route); refreshed on `Route:OnChange` |
| `Marker.lua` | "Mark all" (popup). `SetRaidTarget` is protected on Forever (`ADDON_ACTION_FORBIDDEN`), so the addon never calls it: the clickable button is a secure macro button (`Marker.button`, `SecureActionButtonTemplate`, type `macro`, on `UIParent`, not a popup child: a protected child would block showing the popup in combat) laid over the popup's insecure slot button `f.mark` by `Marker:Sync()` while the popup is shown, out of combat, not dragged and not `Blocked()` (combat, raid without lead/assist). `PreClick` (once per click: press and release) builds the macro `BuildMacro()`: per nearby giver (within `Config:RadiusYards()` plus the popup's givers, nearest first, icons 1..8, <= `MACRO_MAX` 1023 chars) `/cleartarget` `/targetexact <name>` `/tm <icon>`, then `/cleartarget`; names via `DB:GetGiverName` (localized when seen). Icons stay per giver in `wanted` until a zone change; a giver seen with its icon (target / mouseover / nameplates, GUID NPC ID else name) is left out (`/tm` toggles). Success can't be read back. Overlay hidden on `PLAYER_REGEN_DISABLED` (before the lockdown), re-synced after combat. `IconFor(kind, id)` shows the icon in the popup. `OnLogin` restores `settings.markerCVars` left by the old Mark all (friendly nameplates on). 3.7.0 "Mark quest bosses": second secure button `Marker.bossButton` over the tracker's skull slot `Tracker.frame.mark` (shown in checklist mode when `Marker:BossTargets()` is not empty: droppers of open boss drops, named kill targets (need 1) found by name among the wing NPCs and the quest's `t`, droppers of quest-starting items), `BuildMacro(ids, BOSS_ORDER)` (skull, cross, ...); `Sync` places both overlays (hidden while the tracker is being dragged: `frame.moving`) |
| `Route.lua` | Route controller without frames (3.0.0): `Route.route`, `Open(area, turnIn, show)` (show = also open the Route tab; player actions pass it, the automatic turn-in does not), `Replan`, `Recalculate`, `End`, `Refresh`, `Navigate` (auto-pin + TomTom), `PinCurrent`, `ShowCurrentOnMap`, `RestorePin` (after "Show on map", auto-pin only), `Save` / `OnLogin` / `TryRestore` (persistence, see UI rules), `OnChange(fn(route, current, changed))`, `Title` / `DungeonNames` / `ShortName`, `ProgressText`, `RemainingSeconds`, `StepIcon`; 3.1.0: `Skip(qid, skipped)` / `IsSkipped` (`Route.skip`), `AddDungeon` / `RemoveDungeon` / `AddBlocked(area)` / `Includes(area)` (`Route.with`, at most `MAX_WITH` = 4) |
| `UI/MainWindow.lua` | The window "Dungeon Quests" (1040x720): `AddPage(key, title, page)` (page: `Build(parent)`, `Refresh()`, optional `OnShow(arg)`), `Show(tab?, arg?)`, `Select`, `Toggle`, `Hide`, `Refresh(key?)` (only the visible page), intro overlay (`settings.introSeen`, "?" reopens), `settings.mainTab` / `mainPos` |
| `UI/NowPage.lua` | Now tab: `NowPage.Cards()` (inside, turnin, route, prepared, best, group; else one `empty` card), `NowPage.BestDungeon()` (in range, not hidden, most AVAILABLE, ties nearer entrance), `NowPage.PreparedDungeon()` ("Ready to run": nothing AVAILABLE, quests in the log not ready yet, not hidden / inside / routed; most open, ties nearer entrance) |
| `UI/DungeonsPage.lua` | Dungeons tab (the 2.x Overview, module `DungeonsPage`, local name `Overview`): list + detail, "Plan route" / "Turn in" / "..." menu (Hide/Unhide, Check party), `Show(area)`, `selected`; a dungeon quest with a chain (`Chains:Lineage`, > 1 entry) gets a +/- and "chain: N / M done", click toggles `Overview.chainOpen[qid]` (per session, closed by default) and lists the steps (state, giver and pin for the next ones) |
| `UI/RoutePage.lua` | Route tab: `RoutePage.Stages(route, current)` (pure: a stage per zone, a travel leg closes its stage, everything after the last quest stop is "To the dungeon"), stages open by default, foldable (`RoutePage.open[k] = false`), Collapse all / Expand all (`ToggleAll`; collapse keeps the current stage open), "Group by region" checkbox (`settings.routeGrouped`, default on, also in Options; off = one flat step list), End / Recalculate, other-dungeons checkbox, Notes, empty state |
| `UI/PartyPage.lua` | Party tab: dungeon picker (own list, no `UIDropDownMenu`), Check party (disabled with `PartyCheck:CheckBlocked` reason), `PartyPage.Cells(area)` grid view model (You + up to 4 members, `more`), hints; default dungeon = route, else Dungeons selection, else best, until picked |
| `UI/OptionsPage.lua` | Options tab: groups Alerts, Minimap button, Quests, Route, Tracker, Advanced; fills `Config.checkButtons` / `Config.cycleButtons` |
| `UI/Tracker.lua` | The one frameless tracker: `Mode()` (checklist, else route, else nil), `Lines()` (title, painted lines; the checklist is not capped, the frame grows to fit; route lines <= 8 + "+N more"), `Refresh()`, click / close per mode, `ResetPosition()`, `settings.trackerPos`; font: `settings.trackerFont` (`T.FONTS` key, "default" = the template's localized font file) and `settings.trackerFontSize` (body, `T.FONT_SIZES`; title +2), Options > Tracker, `ApplyFont()` via `Config:Set` |
| `DungeonChecklist.lua` | In-dungeon quest checklist logic (2.5.0): `CurrentArea()` (`IsInInstance` + `GetInstanceInfo` 8th return via `TravelData.instances`), `Collect(area)` (3.2.0: each objective gets `loot` = its `lt` entry via `LootFor` (item name in the objective text, localized via `ItemName` else `Data.items`; a quest's only entry when it has one item objective) and `droppers` = boss hint "Edwin VanCleef" (" +N" for more droppers; nil when the item has more than `BOSS_DROPPERS` (3) droppers, i.e. trash), shown by the tracker as a small skull `Tracker.BOSS_ICON` in front of the action line (3.6.0; before: after the objective text) and named in the tracker tooltip via `Tracker:BossHints()` ("Head of VanCleef: Edwin VanCleef")), 3.6.0: action first: `Collect` sets `o.action`, `o.boss` via `DC:Action(o)` ("Kill <boss>, loot <item>" for boss drops (skull), "Collect X (n/m)", "Kill X (n/m)", "Use X", else the game text; counts only when > 1) from `DC.ParseObjective(text)` (name, have, need, killed; kill word from `QUEST_MONSTERS_KILLED`), and `result.starters` = `DC:Starters(area)`: quests to pick up inside (item-started `gi` from an NPC of `DC:DungeonNpcs(area)` = spawnless droppers/targets of the dungeon's quests, or a dungeon quest whose givers are all spawnless -> `talk`), checked by `CanTake` (steps: not done/in log/ignored, faction, level, prerequisite, exclusive); the tracker shows open objectives only, as action lines with "for <quest>" in grey below, then starters in green ("Loot X - starts Q" / "Talk to X - starts Q"); 3.7.0: `o.wing` = `DC:WingFor(area, qid, o)` (droppers, else NPC name in the text, else the quest; shown as " · Cathedral"), `q.turnInHere` = `DC:TurnInHere(qid)` for ready quests whose turn-in NPCs all have no spawn (tracker: "Turn in Q to X - in here"; then no "leave the dungeon" line unless other quests need it), `DC:WarnMissedLoot(area)` on leaving (not as a ghost; part of `settings.lootReminder`): open boss drops whose boss `LootReminder:WasKilled` -> "You left <dungeon> without looting: item (boss)" + sound, else "Still open from <dungeon>: ..."; `ReadyCount`, `closed`, leave detection and `TryTurnIn`; `Update()` on zone / quest-log events refreshes the tracker and calls `LootReminder:OnArea` on an instance change |
| `LootReminder.lua` | Loot reminder (3.2.0, `settings.lootReminder`): inside a dungeon, an NPC death (combat log `UNIT_DIED` on its own frame, registered only inside; fallback dead `target` / `mouseover` / `nameplateN` on `PLAYER_TARGET_CHANGED` / `UPDATE_MOUSEOVER_UNIT` / `UNIT_HEALTH`) and won boss encounters (`ENCOUNTER_END` success, matched by name, 3.6.0; registration `pcall`ed) -> `OnDeath(guid, name)`: a reminder per open objective (and per quest-starting drop of `DC:Starters`, "Loot <npc> - it starts <quest>", ends when the quest is picked up) whose `lt` entry has <= `MAX_DROPPERS` (= `DC.BOSS_DROPPERS`, 3) droppers and lists that NPC (GUID NPC ID, else name); once per corpse (`seen`); sound (`Play(true)` when `settings.sound`), chat line, `Lines()` ("Loot <npc> - <item>", warning colour) first in the tracker's checklist mode (shown even when the checklist is off/closed/empty); `Prune` on `QUEST_LOG_UPDATE` and `NPCScanner:Tick` (objective text changed, done, or `TIMEOUT` 120 s); `Clear` on instance change and by the tracker close button; `/dqa loot` (`Diagnose`) prints each stage (dungeon / instance ID, option, combat log registered + events + deaths, boss encounters ended, deaths whose GUID and name were both secret (`LR.hidden`), every item objective -> boss/trash/no match, active reminders), debug lines per death; combat log registration is `pcall`ed; objective text for matching is `o.plain` (`Utils.Readable`); item data requested once per session (`DC.requested`) |
| `PartyCheck.lua` | Party quest check (2.7.0): hidden addon messages (prefix `DQAP`), `CheckBlocked(area)`, `Request(area)`, `EncodeReply`/`Decode`, `results[area]`, `Hints(area)`, `OnChange(fn)`; rendered by the Party tab; 3.7.0: `AutoCheck(area)` on entering a dungeon (`settings.autoPartyCheck`, default on; once per sorted member list per dungeon, `autoDone`) and 2 s after `GROUP_ROSTER_UPDATE` inside; the hints show in the tracker as "Party: ..." lines (`Tracker:PartyHints`) |
| `EntranceCheck.lua` | Entrance warning (3.7.0, `settings.entranceWarning`, default on): `Check(pos)` from `NPCScanner:Tick` (alerts enabled, not in combat, with a position): within `RADIUS` (150 yd) of a `TravelData.entrances` point, a not hidden dungeon's AVAILABLE quests with a giver spawn outside (`Missing`, nearest first) -> chat line "Before <dungeon>: N quests not picked up - Quest (giver, zone, distance); ... Plan a route: /dqa route <dungeon>" (<= `MAX_LISTED` 4), `UIErrorsFrame` line, sound; once per approach (`warned`, re-armed beyond `REARM` 600 yd) |
| `Config.lua` | Defaults for `DungeonQuestAlertDB` (account; table defaults such as `minimap` are copied and missing keys filled; `routeMiniPos` migrated to `trackerPos`) and `DungeonQuestAlertCharDB` (per character: ignored, notOffered, `flights`, `hiddenDungeons`), `Set`, radius helpers, `Refresh` (Options tab), `ToggleOptions`, game settings panel ("Open Dungeon Quests", "Options") |
| `MinimapButton.lua` | Library-free minimap button (`settings.minimap = { hide, angle }`), `/dqa minimap` |

Modules use `DQA:RegisterModule("Name", {})` with `OnInitialize` (runs after all files load) and `OnLogin`.

### Shared shapes

- **Pos** = `{ continent, x, y, mapID, mapX, mapY, area }`. `x`/`y` are world yards; compare distances only on the same continent.
- **Party quest check (2.7.0):** on request only (Party tab "Check party", `/dqa party [dungeon]`). Protocol 1: request `1|R|area|nonce`, reply `1|S|area|nonce|i/n|level|qidC,...` (<= 250 bytes per part). Codes A/Q/R/C/P/L/F/X/I from `QuestTracker:GetStatus` (`PartyCheck.CODES`, `MyCode`). Incoming messages are untrusted: strict `Decode` (a reply with any bad item is dropped whole), only from current group members (realm suffix stripped), only the latest nonce per dungeon, only that dungeon's quests; requests answered at most once per sender and dungeon per 2 s; a new check for a dungeon is refused while its answers are pending; sender, message and member names are read through `Utils.Readable`. Members without a reply after `PartyCheck.TIMEOUT` (2 s) get `q`/`n` (has it / not in their log) from `C_QuestLog.IsUnitOnQuest` for quests in the player's log, else "?" "(no addon)". Hints: "<name> can pick up <quest> - you have it: share it", "<name> is missing a prerequisite for <quest>". No share button (whether addons may push quests on Forever is unverified). The grid also lists quests when the player has none of the dungeon; other-faction quests are listed only when a member reported them.
- **Turn-in route (2.6.0):** `Planner:Plan(area, { turnIn = true })` -> `route.turnIn`: hand-in stops for the dungeon's quests in the log (`d == area` or `ins == area`) that are ready; not ready -> blocked "not ready to turn in yet"; no entrance, chains, breadcrumbs, "other dungeons" checkbox or quest-log warning; ordered without an end point. Ready quests of other (not hidden) dungeons are inserted cheapest-first while the insertion costs <= `Planner.TURNIN_DETOUR` (60 s); they count in `route.extra`. `Route:Open(area, turnIn, show)` / `Route.turnIn` keep the mode through Recalculate; title "Turn in: <dungeon>". Starts automatically (in the tracker, with a chat line, without opening the window) on leaving a dungeon (`DungeonChecklist:TryTurnIn`, `settings.routeTurnIn`, default on) when a quest is ready, the dungeon is not hidden and no route for another dungeon is open; it waits (retried from `NPCScanner:Tick`) for a map position, for being alive (no corpse run) and for being more than `DungeonChecklist.LEAVE_DISTANCE` (200 yd) from the entrance. Such a route is marked `route.auto`; entering any dungeon ends it (walking between wings). Manual: Dungeons tab / Now card "Turn in" button, `/dqa turnin <dungeon>`. No follow-up quests (the data has no "next quest").
- **Dungeon checklist (2.5.0):** lists quests in the log with `d == area` or `ins == area` (quests and chain steps), objectives from `C_QuestLog.GetQuestObjectives`, else the legacy leaderboard API, else title only. Shown as the tracker's checklist mode when `settings.checklist` and there is at least one quest; quests ready to turn in are left out of the tracker lines (the title still counts them as "N of M ready"; all ready -> only "All done - leave the dungeon to turn in"); the tracker's close button sets `DungeonChecklist.closed` until the next instance entry (`/dqa checklist` reopens) and the tracker falls through to route mode. It never touches the route. `TravelData.instances` maps Classic instance IDs to dungeon areas (all `-- verify`).
- **Ignored quests:** per character in `DungeonQuestAlertCharDB.ignored` (`QT:IsIgnored` / `SetIgnored`; status `IGNORED` unless the quest is completed or in the log). No alerts; Dungeons tab: right-click a quest under "To pick up" / "Not available yet" to ignore it, own "Ignored" section (click to un-ignore), counted as `sum.ignored` (not `locked`). `Chains:Expand` leaves ignored dungeon quests out silently (`ctx.isIgnored`; not blocked, not in `route.skipped`) unless active. `Route:SetIgnored(qid, on)` (also `/dqa ignore|unignore`) re-plans the open route when it includes the quest's dungeon.
- **Hidden dungeons (2.4.0):** per character in `DungeonQuestAlertCharDB.hiddenDungeons` (`QT:IsDungeonHidden` / `SetDungeonHidden`). Muted everywhere: `QT:GetAlertableQuests` skips their quests, the Dungeons tab hides them unless `settings.ovShowHidden` (right-click a row or "..." > Hide toggles), they are not counted in the Dungeons summary, the Now tab or the minimap tooltip, and the Planner never adds them as other dungeons (`ctx.isHidden` in tests, else QuestTracker). An explicitly planned route to a hidden dungeon still works.
- **Units (2.4.0):** yards internally everywhere; the UI shows meters only (`Utils.YardsToMeters` / `MetersToYards`, `Utils.FormatDistance`, `UIKit.ShortDistance`). Detection radius settings are meters: `radiusMeters` (default 500) outside cities, `cityRadiusMeters` (default 50) in rested areas (`IsResting()`: capitals and inns); `Config:RadiusYards()` picks one per scan. The old yard setting `radius` is dropped on load.
- **Quest record** (`Data.quests` / `Data.steps`):

  | Key | Meaning |
  |---|---|
  | `n` | name |
  | `d` | dungeon area (quests only) |
  | `l` / `m` | level / min level |
  | `f` | `"A"`/`"H"`/`"N"` |
  | `c` | class mask |
  | `r` | race mask, classic races bits 1-8; only set when it leaves out races of a faction (e.g. 1049 Compendium of the Fallen: no Undead). Unknown race IDs are never filtered |
  | `sk` | required profession skill line (164 = Blacksmithing); checked via `GetSkillLineInfo` names vs `GetSpellInfo(QT.SKILL_SPELL[sk])`, not filtered while skills can't be read; refreshed on `SKILL_LINES_CHANGED` |
  | `g` / `o` | giver NPCs / objects |
  | `gi` / `gio` | NPCs / objects that drop the quest-starting item |
  | `it` | starting item ID |
  | `lt` | loot table (steps, also `ins` steps): `{ { itemID, { dropper NPCs, likeliest first, <= 6 }, total droppers } }` |
  | `e` / `eo` | turn-in NPCs / objects |
  | `p` | prerequisites, **any one** is enough |
  | `x` | mutually exclusive quests |
  | `t` / `to` | objective target NPCs / objects |
  | `ins` | dungeon area: objectives exist only inside that instance |
  | `bc` | breadcrumb for quest X (always empty in real data: pfQuest has no `next` field) |
  | `op` | objective spots `{ {area, x%, y%} }` without an NPC or object (Forever extras only); the Planner's "Complete" stop goes to the nearest one when there is no `t`/`to` |

- **RouteStep** = `{ kind, qid?, owner, text, pos?, done, fromId?, toId?, hint? }`.
  - `kind`: `pickup` | `objective` | `handin` | `run` | `enter` | `walk` | `fly` | `boat` | `zeppelin` | `tram` (`hearth` / `teleport` exist as leg kinds of the hint graph only).
  - `hint = { kind = "hearth"|"teleport", spell?, text, saves }` (`spell` = the teleport's spell ID, for its icon): optional shortcut (see Route Guide rules), on the first step of a stretch.
  - Step `text` already carries its verb ("Pick up X", "Turn in X", "Fly from A to B"). The UI shows it once, with no separate label column.
- **Route** = `{ area, steps, blocked, noPos, inside, unreachable, warnings, seconds, extra = {[area]=n}, noStart, with = {area...}, skipped = {qid...} }`.
- **Skipped quests (3.1.0):** `Planner:Plan(area, { skip = {[qid]=true} })` -> `ctx.isSkipped` in `Chains:Expand`: a skipped quest fails with "skipped" (it goes to `route.skipped`, not `blocked`; completed ones are not listed), everything needing it is blocked with "needs <quest> (skipped)", an "any one of" prerequisite takes another branch; skipped breadcrumbs and turn-ins are left out. UI: right-click a quest step on the Route tab (`UIKit` list lines take `onRightClick`); Notes > Skipped, click to put it back. `Route.skip` is kept by Recalculate, saved as `charDB.route.skip` (list), reset by `Open` (unless `keep`) and `End`. Skip / add / remove re-plan the route (like Recalculate) and keep `route.auto`.
- **More dungeons in one route (3.1.0):** `Planner:Plan(area, { with = {area...} })`: each added dungeon is expanded like the main one (no `inRange`, zone-set or hidden rule), counted in `route.extra`, its quests exclusive with routed ones blocked "excludes <quest>"; the route still ends at `area`'s entrance; "other dungeons" never re-adds them; in turn-in mode their ready quests are turned in like the main dungeon's (no detour limit). `Route:Open(area, turnIn, show, keep)` (`keep = { with, skip }`, used by the restore and `/dqa route a, b, c`), Dungeons tab "..." > Add to route / Remove from route. Saved as `charDB.route.with` (only known dungeons are restored).
- **Learned positions in routes (3.1.0):** `Planner:Plan` uses `DungeonQuestAlertDB.learned` (from `DB:Learn`) with the real data, or `opts.learned` in tests: a learned spot replaces the giver's static spawns; its zone is that of the nearest static spawn within `Planner.LEARNED_ZONE_RADIUS` (1500 yd), else `DB:AreaForMap(mapID)`, else the learned spot is ignored.

## UI rules (3.0.0 redesign)

- **Spec:** `docs/superpowers/specs/2026-12-08-ui-redesign-design.md`; **plan:** `docs/superpowers/plans/2026-12-08-ui-redesign.md`.
- One window, one tracker. Pages live in `UI/` and register with `MainWindow:AddPage`; logic modules never build frames. Pages listen to `QuestTracker:OnChange`, `Route:OnChange`, `PartyCheck:OnChange` and call `MainWindow:Refresh(key)` (a no-op unless that page is visible).
- Build windows from `UIKit` helpers; don't copy panel/scroll/line code into a module.
- One palette everywhere (`UIKit.COLOR`): to pick up = green, in quest log = light blue, ready to turn in = bright green plus "ready" text, completed = grey, blocked/locked = soft red, headers = gold.
- Titles in normal case ("Dungeon Quests", "Route: <dungeon>", "Turn in: <dungeon>"). Buttons are verbs: Plan route, Turn in, Check party, Recalculate, End, Continue, Show.
- Every button and icon has a `GameTooltip` (`UIKit.SetTooltip`; disabled buttons explain why).
- Minimap button supports square minimaps (`GetMinimapShape() == "SQUARE"`: position clamped to the square edge). Left-click toggles the window (last tab), right-click toggles the Options tab, shift-click opens the Route tab. `/dqa` toggles the window.
- Collapsed sections are remembered per session: Dungeons "Completed" (`Overview.collapsed`), Route "Notes" (`RoutePage.notesOpen`), Route stages (`RoutePage.open`, reset per route; all open by default).
- Route time left is **travel time only** and labelled so ("~M min travel left", "~M min travel"): objectives, pick-ups, hand-ins and dungeon runs are not estimated. It = sum of `cost` of the not-done pickup/objective/handin/enter steps (their cost includes the legs before them); done legs are subtracted from the next timed step, so the estimate drops on arrival.
- Auto-pin (`settings.routeAutoPin`, default on) pins the current step quietly whenever it changes, including when a route is opened or recalculated; if the new current step has no position the pin is cleared (`C_Map.ClearUserWaypoint`, guarded).
- Closing the window never ends a route. A route ends only via the Route tab's **End** or the tracker's close button in route mode. The tracker has no `OnHide` handler (Alt-Z and cinematics must not end the route). - The open route is saved per character (`DungeonQuestAlertCharDB.route = { area, turnIn, auto }`, written by `Route:Open` / the auto turn-in, cleared by `End`). After login or `/reload` it is planned again from the player's position (`Route:TryRestore` from `NPCScanner:Tick`: waits for a map position and for being outside an instance; an auto turn-in route found inside an instance is dropped; a route opened meanwhile wins; unknown areas are cleared). Step progress is not saved: re-planning drops finished quests.
- Tracker click: checklist -> Dungeons tab on that dungeon; route -> Route tab; route + right-click or shift-click -> `Route:ShowCurrentOnMap`. The click that ends a drag is ignored.
- TomTom (2.3.0, `## OptionalDeps: TomTom`): `Route:Navigate(step)` sets a TomTom waypoint when `settings.routeTomTom` (default on) and TomTom is loaded. `Utils.TomTom` only removes the uid it created; TomTom calls are `pcall`ed. Cleared on `End`, on a step without position and when the option is turned off. The option is greyed out without TomTom.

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
  - Stops within `Planner.ENTRANCE_NEAR` (250 yd) of the entrance come last (3.7.0, `Planner.LastStops`): the other stops are ordered first (finish = entrance), then the entrance stops from the last of them to the entrance. A near stop that a stop elsewhere needs (transitively) stays with the others.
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
  | Mage teleport | 30 s (`TELEPORT`; Rune of Teleportation = `RUNE_ITEM` 17031) |
  | Transport cost | taken from the data |
  | Arrival radius | 60 yd |

- **Zone crossings (3.2.0):** `TravelData.crossings = { { a, b = zone areas, x, y = % on a's map, n } }` (Kalimdor only, all `-- verify`). Each is a graph hub of kind `pass` with `pos.zones = { a, b }`. `Graph:Walk(a, b)` (replaces the plain straight-line cost everywhere in `Travel`): between two points whose zones both have crossings, walking directly is allowed only when they share a zone; otherwise the way leads through crossing hubs (or flights). A point in a zone without crossings (all of the Eastern Kingdoms) walks in straight lines as before. A point's zone is `pos.zones`, else `pos.area`, else `DB:AreaForMap(pos.mapID)` (the player), cached per point (`g.zcache`). Consecutive walk legs are merged into one. `tools/test_travel_data.py` checks each crossing lies on both zone maps (`tools/map_bounds.py`, 4 % margin) and that the crossing zones form two walkable groups (mainland, Teldrassil + Darnassus).

- **Hearthstone and mage teleports are optional hints, never route steps** (`settings.routeShortcuts`, default on, Options > Route):
  - The route is planned with walking, flights and transports only (`Planner:Plan` strips `ctx.hearth` / `ctx.teleports` for the main graph). When one is usable, a second graph with them (`hintGraph`) prices each stretch (previous stop -> next stop / entrance); if it saves at least `Planner.HINT_MIN` (60 s) and uses a hearth or teleport leg, the stretch's first step gets `hint` (text: up to 3 non-walk legs, "X, then y").
  - Hearthstone: only for the first stretch, only if off cooldown **and** a Hearthstone (item 6948) is in the bags.
  - Mage teleports (`Travel:GetTeleports`, `TravelData.teleports`, spell ID -> arrival point): mages only (classID 8), spells known (`IsPlayerSpell`/`IsSpellKnown`), own faction, a Rune of Teleportation in the bags; any stretch, any number of times (in the graph: an edge from every hub to the arrival hub, kind `port`).
  - Shown as a muted "Optional: ... (saves about N min)" line under the step on the Route tab (`RoutePage.HintText`) and in the tracker; route time left ignores hints.
- **Factions:** only the player's faction's quests, flights and transports, plus neutral ones. A quest whose chain is unavailable to the player is blocked with "not available for your faction, class, race or profession" (`Chains` filters `f`, `c`, `r`, `sk`; `ctx.raceID`, `ctx.hasSkill`).
- **Flight paths:**
  - Learned on `TAXIMAP_OPENED`. Uses the legacy `NumTaxiNodes`/`TaxiNodeGetType`/`TaxiNodeName` (matched against `TravelData.flights[*].n`), merged with `C_TaxiMap.GetAllTaxiNodes(continentMap)`.
  - A continent's known set is replaced only after a successful, non-empty match.
  - Until a continent has been seen, all faction flight points count as known and the route shows the warning "Flight paths not verified for <continent> - open any flight master".
- **Order:**
  - Recomputed only on **Recalculate**, and automatically after an off-route jump: `Route:CheckJump(pos)` (from `NPCScanner:Tick`, before progress) re-plans (like Skip: keeps `with`, `skip`, `route.auto`; chat "Route updated from your new position.") when the position moved more than `Route.JUMP_YARDS` (500) between two ticks or changed continent, and did not land within `Route.ON_ROUTE_YARDS` (250) of an open step (a boat arriving). Covers the optional teleport / Hearthstone hints, spirit healers, summons. Also after every flight path: `Route:CheckTaxi()` (same tick) re-plans quietly once `UnitOnTaxi("player")` goes from true to false (waits for a map position).
  - Progress ticks never reorder the route.
  - Steps never un-tick.
- **Progress ticking:** runs from `NPCScanner:Tick` even when alerts are disabled or the player is in combat; it pauses only during loading screens.
- **Quest-log warning:** "Your quest log will be full (N/max): you have X quests, the route picks up Y more before handing any in", where N is the *peak* number of quests held along the route. X = `Planner.QuestLogCount()` (walks the log, zone headers and hidden entries not counted: the entry counts include headers), max = `Planner.QuestLogMax()` (`GetMaxNumQuestsCanAccept` when it gives 20..50, else 20).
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
  - `forever_extras.py` (hand-maintained, sources foreverdb.net / wowf.io / everlookdb.com, checked 2026-12-10): Forever-only quests pfQuest lacks, in pfQuest's record shape, added by `apply(d)` before classifying (the build fails if pfQuest already has an ID). Each dungeon quest also needs a `CURATED` line. `INS` sets `ins` where the objective's source is unknown. Every quest of a chain is listed from its first step (the route leads through the whole chain), with `OBJECTS` and `op` objective spots; several earlier quests on a source page are modelled as a line. A prerequisite missing from the data stays in `p` anyway: `QuestTracker` shows PREREQ until it is completed, `Chains` blocks with "needs <quest> first" (`ctx.questName`). Current entries: Rot and Regret 93404 (Maraudon) after the Shen'dralas chain Strange Pylons 92914 (starts at the Shen'dralar Pylon object 577959) > 96010 > 96018 > 93016 > 93394 > Forlorn Gardens 93341 > Word of the Woods 93594, both factions, in Shen'dralas (area 16651, uiMap 2652, Forever zone south of Desolace); Destruction in Deadmines 92753 (Alliance) after the Toxic Soil chain Testing the Wells 92742 > 92745 > 92747 > 92748 > 92749 > 92750 > 92751 > 92752 (Westfall, Stormwind; the side quest Murloc Gills 92744 is left out); Past Due 96800 (Scarlet Monastery); the **Forever-only dungeons** (2026-12-11, foreverdb dungeon pages = instance map IDs, client build 1.60.1.71346): The Hall of Thanes (area 16919, map 3065), Ruins of Lordaeron (16611, 2999), Excavation Site: Wetlands (16732, 2998), City of Dalaran (16544, 2959); area IDs from wago.tools Map.AreaTableID. Their dungeon quests are listed by ID in `DUNGEON` (most givers are unknown or inside, so no `CURATED` line) and all get `ins`; a quest without a known giver carries a race mask (77 / 178) for its faction. `FILL_COORDS` gives spawns to pfQuest units that have none (Deathstalker Agent 13155, Lady Dena Kennedy 15991; an entry for a unit with spawns fails the build). Follow-ups after a dungeon quest (Unending Torment 97289-97292, Fallen in the Fen, Heartwoven, Prehistoric Prism, Earthen Echo) are left out. Sprite Jumpsprocket / Jasper Fel use pfQuest's Classic Stormwind spots, foreverdb shows them a few % off in Forever. QuestieDB's Forever data (GPLv3) has no Forever-only quest IDs, so it is no source.
  - `spawns.py` merges spawns that pfQuest lists once per zone map covering them (e.g. Thunder Bluff NPCs also on the Mulgore and Desolace maps): copies within 30 yd on different maps become one, in the zone from `curation.SPAWN_ZONE`, else the city, else the map where the spot is most central. World bounds per map: `tools/map_bounds.py` (Classic Era `UiMapAssignment`, wago.tools). Add a `SPAWN_ZONE` entry when a giver at a zone edge shows the wrong zone; `build.py ... report` lists every merge (`MERGE`).
  - `Data.zones` lists every `ZONE_MAPS` zone, not only zones with spawns (TravelData needs them).
  - `chains.py` walks the `pre` chains and infers each quest's **effective faction**: a neutral quest whose prerequisite chain only one faction can complete becomes that faction.
- **TravelData.lua:**
  - Flight nodes are keyed by Classic Era TaxiNodes ID (wago.tools). Flight master coordinates come from pfQuest (`tools/travel_seed.py`).
  - Forever-only additions (checked 2026-12-07 against wowforever.be and classicwowforever.com):
    - flight points: Farholde Keep, Rog'mar, Tainted Foothills, Summit of Eternity;
    - ships: Stormwind Harbor↔Auberdine, the Menethil→Southshore→Auberdine loop (the two Southshore legs are `oneway = true`, sailing a→b only; Auberdine↔Menethil is the two-way Classic boat), Steamwheedle↔Powderfuse;
    - the Valanaar transports, which are `off = true` because their position is unsourced.
  - `T.teleports`: the six Classic mage teleports (3561 Stormwind, 3562 Ironforge, 3565 Darnassus, 3567 Orgrimmar, 3563 Undercity, 3566 Thunder Bluff); arrival coordinates approximate, `-- verify`.
  - Uncertain coordinates are tagged `-- verify`.
  - Krol'dok Stronghold, The Drowned City, Alcaz Prison, Blackmaw Hold and Shaper's Terrace are not in the client build 1.60.1.71346 (foreverdb.net, 2026-12-11) and not in the data; Manor Mistmantle (map 3109, area 17191) is in the client but has no quests yet; Excavation Site - Bael Modan (map 3001) exists in the client data.
  - Seed of Life (7066, curated): its giver Zaetar's Spirit is inside Maraudon (no spawns). The Planner lists such a dungeon quest (target, every giver known with no spawn and none learned; or no giver at all and the step has `ins`) in `route.inside` (Route tab Notes > "Picked up inside the dungeon") instead of `noPos`.
  - Tier 0.5 (Dungeon Set 2) chain: Wowhead's Forever database lists Forever-only quest IDs next to the classic ones for each class step (e.g. Just Compensation 84163-84178, 97412, 97448; An Earnest Proposition 84147-...; Anthion's Parting Words 84179-84194, 97413, 97449). The data only knows the classic IDs, so a character who did the Forever versions may see In Search of Anthion / Bodley's Unfortunate Fate and their dungeon quests as "Prerequisites Missing". Unverified in-game (checked 2026-12-08).

## Tests

- `python -I tests/run_tests.py`: syntax and Lua 5.1 check, then `tests/scenarios.lua` (146 checks) and `tests/route_scenarios.lua` (570 checks).
  - The Lua 5.1 check also scans `--[[ ]]` block comments line by line: don't put `~` in them.
  - Uses the `lupa` package and the mocked WoW API in `tests/wow_mock.lua` (global `MOCK`). The mock's `Hide()` fires `OnHide` like the client; tests mock `TomTom` as a global and reset it to `nil`.
  - Mocked maps:
    - continent 0: 1436 Westfall, 1453 Stormwind, 1429 Elwynn, 1433 Redridge, 1437 Wetlands, 1455 Ironforge;
    - continent 1: 1454 Orgrimmar, 1439 Darkshore, 1411 Durotar, 1413 Barrens.
  - Add maps there when a real-data test needs them, and restore any `MOCK` state a test changes.
- `python -I tools/test_chains.py`, `python -I tools/test_spawns.py` and `python -I tools/test_travel_data.py` test the data tools and the travel data.
- `build_and_install.bat` (IntelliJ run configuration `build_and_install`, `.idea/runConfigurations/`, Shell Script type via `cmd.exe /c`) runs the tests, builds `dist/DungeonQuestAlert-<version>.zip` (`tools/make_zip.py`: forward-slash entry paths for CurseForge; don't go back to `Compress-Archive`, which writes backslashes) and mirrors the addon into the local WoW: Forever AddOns folder. It writes outside the repo, so ask before running it.
- **Mocks can't catch** in-game rendering, real API availability or coordinate errors. Open in-game checks for 3.0.0 (the 2.x window checks are obsolete):
  - tracker font: the built-in font files (`Fonts\\ARIALN.TTF`, `MORPHEUS.TTF`, `SKURRI.TTF`, `FRIZQT__.TTF`) load on Forever, the Options right column still fits with the two new rows;
  - 3.7.0: the wing table (`Data/WingData.lua`, from memory of the Classic layouts: Maraudon orange/purple/inner bosses and the BRS lower/upper quest split especially), the entrance warning radius (150 yd; the Stockade entrance is in Stormwind), the `UIErrorsFrame` line, the automatic party check on entry and after a roster change, the tracker's skull slot and its secure overlay (position at every tracker size, after a drag, hidden in combat, `/targetexact` of bosses), "Turn in ... - in here" for e.g. Deathstalkers in Shadowfang, the missed-loot chat lines when leaving through the portal;
  - 3.6.0: the action lines' width (wrapping at 300 px), the kill word stripping in the client's locale, whether `ENCOUNTER_END` fires on Forever for dungeon bosses and its name matches the boss, the "starts <quest>" lines (e.g. The Unsent Letter in the Deadmines); the loot reminder was reported not working in 3.5.0: get `/dqa loot` output after a boss kill with `/dqa debug` on;
  - 3.2.0: whether combat log `UNIT_DIED` reaches addons on Forever (else only the target/mouseover/nameplate fallback works), item-name matching of objectives in the client's locale, the reminder sound and line in combat, the boss skull icon (`UI-RaidTargetingIcon_8`) after objectives and the "Dropped by a boss" tooltip lines;
  - Mark all (secure macro button): that `/targetexact` + `/tm` run from the addon's `SecureActionButtonTemplate` macro on Forever (no `ADDON_ACTION_FORBIDDEN`), the overlay sits exactly on the popup's slot (scale, after drag), hidden in combat, `/targetexact` range, the icons in the popup;
  - shortcut hints: the "Optional: ..." line under a Route tab step and in the tracker, the per-city teleport icons (`Route:HintIcon`: `GetSpellTexture(hint.spell)`, else `Route.TELEPORT_ICON`), the teleport arrival coordinates, `IsPlayerSpell` for the teleport spells on Forever;
  - 3.1.0: right-click on a Route tab step (skip), the Notes > Skipped lines, the Dungeons "..." menu with three buttons (Hide, Add to route, Check party), a long title "Route: A + B" in the Route tab and the tracker;
  - 3.0.0: every tab's layout at 1040x720 (Now cards incl. "Ready to run", Dungeons list + detail and "..." menu, Route stages and folding, Party picker and grid with 4 members, Options two columns fit); the intro overlay and "?" button position next to the close button; tab buttons; the tracker look (outlined text at 15/13 pt with line spacing, hover backdrop, close button); the "Show on map" button (`OpenWorldMap` / `WorldMapFrame:SetMapID`, `INV_Misc_Map02` icon, pin restored on `WorldMapFrame` OnHide), tracker right-click / shift-click, the route restored after `/reload` (chat line, re-planned), dragging vs. clicking, Alt-Z; the minimap button, addon compartment and Game Menu settings panel buttons;
  - 2.7.0: addon messages between two players with the addon (`C_ChatInfo` on Forever, `CHAT_MSG_ADDON` sender format with realm), `C_QuestLog.IsUnitOnQuest` for a member without the addon;
  - 2.6.0: the turn-in route starts after leaving a dungeon (portal and hearthstone);
  - 2.5.0: the instance IDs in `TravelData.instances` (enter each dungeon), that `C_QuestLog.GetQuestObjectives` exists on Forever (else the legacy fallback);
  - 2.4.0: whether 500 m outside cities alerts too often;
  - 2.3.0: the TomTom arrow with a real TomTom;
  - the texture markers (icon paths marked "in-game check" in `UIKit.lua`, `Route.lua` and `MinimapButton.lua`);
  - flight-path learning at an Alliance and a Horde flight master;
  - planning time with "other dungeons" on;
  - the `-- verify` coordinates, including the Kalimdor zone crossings (`TravelData.crossings`; the Desolace -> Shen'dralas crossing at Valley of Bones is a guess);
  - Forever-only dungeons: the entrances in `TravelData.entrances` (from foreverdb pins; the Dalaran one is the Horde entrance at Lordamere Lake, Silverpine), the instance IDs 3065/2999/2998/2959, that the drop-started quests (Crest of Lordaeron, Titan Relic, ...) show as picked up inside, Stormwind positions (foreverdb's Forever Stormwind coordinates differ from pfQuest's Classic ones by up to ~15 %, e.g. Orphan Matron Nightingale);
  - Forever extras (`tools/forever_extras.py`): giver coordinates, levels (Rot and Regret 49 vs 43), the Past Due giver (Magus Olvek in Alterac Mountains vs Dalaran), that Shen'dralas resolves to uiMap 2652.

## Conventions

- **Version:** lives in the TOC (`## Version:`), currently 3.8.0. Bump it for releases.
- **Git:**
  - Remote `origin` = GitHub `LorisBachert/wow-dungeon-quest-alert`, branch `main`.
  - Git converts line endings to CRLF; the warnings about it are harmless.
  - `.gitignore` excludes `dist/`, `__pycache__/`, `tests/last_run.txt`, `.idea/workspace.xml` and `.superpowers/`.
- **Pins:** reuse `Utils.SetWaypoint` for map pins (`UIKit.PinButton`), `Utils.ShowOnMap` (opens the world map on the zone and pins the spot quietly; `UIKit.MapButton`) and `UIKit.NewList` for new list UIs (every list line with a position shows both buttons).

## Known limitations / deferred ideas

- Item-started quests: 11 steps have an `it` item ID; any other item-started step shows "Loot the quest item from <npc>".
- Continent names in the flight warning are hard-coded in English.
- A taxi map with zero recognised nodes always prints a chat message. This is intentional: it makes node-name or locale mismatches visible.
