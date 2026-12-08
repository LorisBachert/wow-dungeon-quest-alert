# UI redesign (3.0.0) - design

Date: 2026-12-08. Mockups chosen in the visual companion: `.superpowers/brainstorm/341-1796714980/content/`
(`main-window-layout.html` C, `tracker.html` B, `dungeons-tab.html` A, `route-tab.html` B, `party-tab.html` A).

## Intent

The addon grew feature by feature (alerts, Overview, route guide, mini tracker, checklist, turn-in route, party
check). Each feature brought its own window or frame and its own entry point, so a player cannot see what the
addon offers or where to find it. The redesign makes it **one place to look (a main window with a home page)
and one thing on screen (a tracker)**, with a suggested next action and consistent words.

## Goals

- One main window "Dungeon Quests" with tabs **Now · Dungeons · Route · Party · Options**.
- The window reopens on the **last active tab** (saved across sessions; first ever open: Now).
- A **Now** home page with cards for what matters right now, each with one action button.
- One on-screen **Tracker** (frameless, like WoW's quest tracker) replacing the mini route tracker and the
  dungeon checklist.
- Redesigned pages: Dungeons (list + detail), Route (steps grouped into stages by place), Party (grid).
- First-run intro, "?" button to reopen it.
- One vocabulary everywhere; every empty list says what to do next.

## Non-goals

- No change to planning, quest status, data, travel graph, party protocol, alert detection (logic modules stay;
  only their UI callers change).
- No new features beyond the pages described here; route still not persisted across `/reload`.
- No layout for raids beyond 5 players (Party grid shows 4 others + "+N more").

## Anti-goals

- Losing a feature that is reachable today (see the inventory below).
- Logic changes smuggled into the UI rewrite (all non-UI test checks stay green unchanged).
- Closing the main window ending a route (only the Route tab's End button, the tracker's close button or
  entering conditions defined for automatic turn-in routes end a route).
- Unicode glyphs, unguarded client APIs, buttons without tooltips (project rules in CLAUDE.md).

## Approaches

- A. Shell window hosting the existing Overview / Route / Options code as pages: least work, keeps tested UI.
- B. Fake tabs (separate windows sharing a tab strip and position): cheapest, feels stitched together.
- **C. Rewrite the UI layer (picked by the player):** new page modules designed for one window, free to
  redesign each page. Costs more and resets the in-game UI checks; logic modules are kept as they are.

## Architecture

Keep (logic, unchanged except the UI calls they make): `Data/*`, `Core.lua` (slash routing updated),
`Utils.lua`, `UIKit.lua` (extended), `Database.lua`, `Travel.lua`, `Chains.lua`, `Planner.lua`,
`QuestTracker.lua`, `NPCScanner.lua`, `SoundManager.lua`, `PartyCheck.lua` (logic), `AlertManager.lua`
(popup buttons retargeted).

Split:
- `RouteUI.lua` -> **`Route.lua`** (controller, no frames: `Open(area, turnIn)`, `Replan`, `Recalculate`,
  `End`, `Navigate`/auto-pin/TomTom, progress refresh, `route`, `area`, `turnIn`, `OnChange` listeners) + the
  Route page. The controller keeps these field and method names; tests that drive `DQA.RouteUI` are renamed
  mechanically to `DQA.Route` with their assertions unchanged.
- `DungeonChecklist.lua` keeps its logic (`CurrentArea`, `QuestIds`, `ReadyCount`, `Collect`, leave detection,
  `TryTurnIn`, `LEAVE_DISTANCE`) and loses its frame to the Tracker.
- `Config.lua` keeps defaults / saved-variable setup; its window becomes the Options page.

New (folder `UI/`, after the logic in the TOC): `MainWindow.lua` (shell, tabs, intro), `NowPage.lua`,
`DungeonsPage.lua`, `RoutePage.lua`, `PartyPage.lua`, `OptionsPage.lua`, `Tracker.lua`.
Removed: `Overview.lua`, `RouteUI.lua` (replaced as above). `MinimapButton.lua` rewritten for the new targets.
Other entry points retargeted: the game's AddOns settings panel (`RegisterSettingsPanel`: buttons
"Open Dungeon Quests" and "Options", help text updated) and the addon compartment
(`DungeonQuestAlert_OnAddonCompartmentClick`: toggles the main window).

Pages register with the main window (`MainWindow:AddPage(key, title, module)`); a page builds its content
lazily in `Build(parent)` and redraws in `Refresh()`; the window refreshes only the visible page. Logic
modules notify through listeners (QuestTracker `OnChange`, Route `OnChange`, a new public
`PartyCheck:OnChange(fn)` replacing its private Overview refresh; the protocol is unchanged), never by
reaching into frames.

## Main window

- 800 x 560, title "Dungeon Quests", title-bar buttons "?" (intro) and close; Escape closes; movable,
  position saved (`settings.mainPos`).
- Tab strip under the title: Now, Dungeons, Route, Party, Options. Active tab saved in `settings.mainTab`
  (default `"now"`); opening the window shows it.
- API: `MainWindow:Show(tab?, arg?)` (arg: dungeon area for Dungeons/Party), `Toggle()`, `Hide()`.
- **First-run intro:** on the first open (`settings.introSeen` false) an overlay page inside the window:
  three short points (1. Alerts tell you when a dungeon quest giver is near. 2. Pick a dungeon and plan a
  route: it collects all its quests and ends at the entrance. 3. After the run a turn-in route takes you
  back. Plus: check your party before going in.) and a "Got it" button (sets `introSeen`). "?" reopens it.

## Now page (home)

Cards top to bottom, each a title, one line, one button; a card is hidden when it has nothing to say:

1. **Inside a dungeon:** "You are in <dungeon> - <n> of <m> quests ready" -> button "Show quests" (Dungeons
   tab on it).
2. **Ready to turn in:** dungeon (not hidden) with the most ready quests (`DungeonChecklist:ReadyCount`), plus
   "+N other dungeons" -> "Turn in" (turn-in route, Route tab).
3. **Current route:** "Route: <dungeon> - stage a of b, about N min left" -> "Continue" (Route tab).
4. **Best dungeon for you (level L):** in range, not hidden, most quests to pick up = the same "to pick up"
   count as the Dungeons list (status AVAILABLE; ties: nearer entrance)
   -> "Plan route"; secondary link "Show" (Dungeons tab).
5. **Your group:** when in a group: "Sam, Alex - not checked yet" or the last result summary
   ("2 can pick up quests you could share", for the card's target dungeon when it has a result) -> "Check party" (Party tab, dungeon = route's dungeon, else card
   4's dungeon).
- Nothing to show: "Nothing to do right now. Browse all dungeons in the Dungeons tab." + button.

## Dungeons page (list + detail, mockup A)

- Filter row: "Only my level range", "Show completed", "Show hidden (N)" (existing settings
  `ovOnlyRange`, `ovShowCompleted`, `ovShowHidden`).
- Left list (as today): name, level range, one status line ("3 to pick up · 1 ready", "all done",
  "Horde only", ...); right-click a row toggles hidden.
- Right detail: name + buttons **Plan route**, **Turn in** (disabled with reason when nothing is ready),
  **"..."** menu (Hide/Unhide, Check party). Info line "Level 17-26 · Westfall · your level range".
  Collapsible sections To pick up / In your quest log / Not available yet / Completed (session-remembered),
  each quest with level, giver and place, map pin button, existing tooltips. No Party section any more.

## Route page (stages, mockup B)

- Header: "Route: <dungeon>" or "Turn in: <dungeon>", "stage a of b · about N min left", progress bar,
  buttons **Recalculate** and **End**.
- **Stages:** consecutive steps grouped by place. A stage is a run of steps whose positions lie in the same
  zone; a travel leg (walk to another zone, fly, boat, zeppelin, tram, hearth) closes the stage it leaves
  from and is its last line. Stage title = zone name (no subzone data exists); the stage holding the `enter`
  step is titled "To the dungeon". `run` steps (objectives in another instance) belong to the stage they
  appear in.
  Done stages are folded to one line "v <zone> - <summary>" (summary: counts like "2 pick-ups, flight to
  Sentinel Hill"); the current stage is open with every step (current step highlighted, done steps greyed);
  later stages folded with summary. Any stage can be clicked open/closed (session only).
- Warnings as one banner under the header; Notes (blocked / no position / unreachable) as a final folded
  "Notes" stage. "Include quests for other dungeons on the way" checkbox at the bottom (disabled with the
  existing explanation on turn-in routes). Step pins as today.
- No route: "No route yet. Pick a dungeon in the Dungeons tab and click Plan route." + button.

## Party page (grid, mockup A)

- Header: dungeon picker (own simple dropdown built from UIKit, no `UIDropDownMenu`), default = route's
  dungeon, else Dungeons selection, else Now's best dungeon; button **Check party** (disabled with reason:
  not in a group / API missing / still asking).
- Grid: rows = the dungeon's quests (filter as in 2.7.0), columns = You + up to 4 members (raid: first 4,
  note "+N more not shown"); column header marks "(no addon)" after the check. Cells one short coloured word:
  can take, in log, ready, done, prereq., level, faction, other quest, ignored, has it, missing, ?, ...
  (waiting). Cell tooltip: full text.
- Hints below the grid (share / missing prerequisite), as in 2.7.0.
- Not in a group: "Join a party to compare quests with your group."

## Options page

Same settings as the 2.7.0 Options window, two columns, groups: Alerts (enable, popup, sound, master
channel, chat, target detection, radius outside / in cities, repeat), Quests (faction, prerequisites, level,
already accepted), Route (auto-pin, TomTom, turn-in route after a dungeon, other dungeons default),
Tracker (show checklist in dungeons, reset tracker position), Minimap button (show), plus the existing
"Test Alert", "Reset popup position" and "Debug mode" controls (Alerts / an "Advanced" group). Builder may
rearrange within this grouping.

## Tracker (frameless, mockup B)

- One frame, text only with outlined font, width ~240, up to 8 lines then "+N more"; position
  `settings.trackerPos` (migrated from `routeMiniPos` on first load). Shows a faint backdrop, a drag handle
  and a close "x" only on mouse-over. Child of UIParent, so Alt-Z and cinematics hide it; no other hiding.
- **Modes**, first that applies:
  1. **Checklist:** inside a dungeon with at least one checklist quest and `settings.checklist` on and not
     closed for this instance: "<dungeon> - n of m ready", then quests with objectives (2.5.0 rules).
  2. **Route:** a route is active: "<dungeon> - step x of n" (or "Turn in - x of n"), current step text,
     place + distance.
  3. otherwise hidden.
  Closing the checklist with "x" while a route is active falls through to Route mode. A normal route stays
  active after its enter step until End (inside the dungeon the checklist wins; leaving may replace it with
  the automatic turn-in route for the same dungeon, 2.6.0 rules).
- Click: checklist -> main window Dungeons tab on that dungeon; route -> Route tab. Close "x": checklist ->
  hidden until the next instance entry (`/dqa checklist` reopens); route -> ends the route (tooltip says so).
- The mini-vs-full mode of 2.3.0 goes away: the tracker shows whenever a route is active; the Route tab is
  the full view.

## Behaviour changes

- Automatic turn-in route after a dungeon (2.6.0 rules unchanged) starts the route and shows it in the
  tracker with a chat line; it does not pop the main window open.
- Alert popup buttons: "Plan route" (starts the route, opens the Route tab), "Show" (Dungeons tab on it).
- Minimap button: left-click toggles the main window (last tab), right-click opens the Options tab,
  shift-click opens the Route tab. Tooltip lists these.
- Slash: `/dqa` toggles the main window; `/dqa dungeons`, `/dqa route <d>`, `/dqa turnin <d>`,
  `/dqa party [d]`, `/dqa options` open the matching tab; all other commands unchanged.

## Vocabulary

Dungeon Quests (window) · Now · Dungeons · Route / Turn-in route · Party check · Options · Tracker ·
Checklist (tracker mode in a dungeon). Buttons are verbs: Plan route, Turn in, Check party, Recalculate,
End, Continue, Show.

## Feature inventory (must stay reachable)

Dungeon list with filters and hidden dungeons; quest detail with pins; plan route (+ other dungeons option);
turn-in route (auto, button, command); route progress, recalculate, end, auto-pin, TomTom; checklist in
dungeons; party check with hints; alerts (popup, sound, chat) with test/near/list commands; ignore/unignore,
quest info, reset/forget, status, radius/interval/faction commands; minimap button (square minimaps, hide).

## Tests

- All logic checks (Planner, Chains, QuestTracker, PartyCheck protocol, turn-in planning, leave detection)
  stay green unchanged.
- UI checks rewritten against the new modules: tab switching and last-tab persistence; Now cards appear /
  hide per state and their buttons act; Dungeons filters, detail buttons and states; Route stage grouping
  (pure function `RoutePage.Stages(route)` tested on synthetic routes: zone changes, travel legs closing a
  stage, folded summaries, current stage); Party grid cells and disabled states; tracker mode priority,
  click and close behaviour, position migration; intro shown once; minimap and slash targets; no Lua errors
  with APIs missing.

## Left to the builder

Pixel layout within these pages, stage summary wording, card ordering ties, how lazily pages build, the
"..." menu implementation, file split inside `UI/`.
