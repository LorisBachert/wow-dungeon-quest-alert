# DungeonQuestAlert

A World of Warcraft: Forever addon. When you get close to an NPC who offers a dungeon quest you
have not accepted yet, it shows a popup and plays a sound. It works in any client language.

## Features

- **Automatic proximity alerts**: a popup and a sound when you enter the radius of a dungeon quest
  giver. The radius adapts to where you are: 500 m by default, 50 m in cities and inns (rested
  areas), where many quest givers stand close together. Both can be set to 20/50/100/200/300/500/1000 m.
  All distances are shown in meters. Quests your open route already picks up don't alert: the route
  takes you there anyway.
- **Target/mouseover recognition** by NPC ID. This also works inside instances.
- **Server-accurate quest status**. Accepted and completed quests never trigger alerts, including
  quests completed before you installed the addon.
- **One window, "Dungeon Quests"**, with five tabs (it reopens on the tab you used last):
  - **Now**: what to do next, as cards: the dungeon you are in, quests ready to turn in, your current
    route, the best dungeon for your level (most quests to pick up, nearer entrance first) and your group.
    Each card has one button (Show quests, Turn in, Continue, Plan route, Check party).
  - **Dungeons**: every Vanilla dungeon on the left, the selected dungeon on the right.
    - dungeons with wings are listed once per wing: Scarlet Monastery (Graveyard, Library, Armory,
      Cathedral), Dire Maul (East, West, North), Stratholme (Living, Undead) and Lower / Upper Blackrock
      Spire, each with its own quests, level range, route and checklist. A quest with objectives in
      several wings (In the Name of the Light) is listed once and shows up in the checklist of each of
      those wings
    - only real dungeon quests are listed: Tier 0.5 steps, repeatable turn-ins, raid quests and the steps
      before a quest (Kharan Mighthammer before The Fate of the Kingdom) are left out; the route still
      leads you through those steps
    - green highlight for **Ready** dungeons: in your level range, not completed, and every obtainable
      quest already in your log; **Open** and **Completed** states, a progress bar and the level range
    - the detail shows the quests to pick up (giver · zone · distance, map pin button), the quests in
      your quest log (with "ready to turn in"), the quests not available yet with the reason, and the
      completed quests (collapsed; click a section header to show or hide it)
    - quest notes: "· outside the dungeon" / "· inside or outside" when the work is done outside the
      instance (outer cave, the zone around it), "· not worth it" for quests that cost much more than
      they give (e.g. Deviate Hides); hover a quest for a tip on what to do and where
    - a quest behind a **quest chain** shows a **+** and "chain: N / M done": click it to see every
      quest of the chain in order, each with its state (done, in your quest log, pick up next with giver
      and map pin, requires level N, after the quest before); click again to close it
    - **Plan route**, **Turn in** and a **...** menu (Hide / Unhide, Check party); the **?** button
      explains the icons and colours
    - **hide dungeons** you don't care about: right-click a dungeon (or **...** > Hide, or
      `/dqa hide <dungeon>`). A hidden dungeon is no longer listed, its quest givers no longer alert, and
      routes never add it as an "other dungeon". Saved per character. **Show hidden (N)** lists hidden
      dungeons again (greyed out) so you can right-click them to show them again.
  - **Route**: the route you are following, grouped into stages by place (see Route Guide).
  - **Party**: compare a dungeon's quests with your group (see Party quest check).
  - **Options**: all settings.
  - The first time it opens, a short "How it works" explains the addon; the **?** in the title bar
    shows it again.
- **One tracker** on the screen, like the game's quest tracker (plain outlined text; a backdrop, the
  close button and dragging appear when you hover it):
  - inside a dungeon: what is left to do, one line per open objective, as an action: "(skull) Kill
    Edwin VanCleef, loot Head of VanCleef", "Kill Defias Pirate (3/8)", "Collect Red Silk Bandana
    (4/10)", with the quest it is for in grey below. Finished objectives leave the list. Quests you can
    pick up in here are listed too: "Loot Edwin VanCleef - starts The Unsent Letter" (a quest-starting
    drop) or "Talk to ... - starts ..." (a quest giver inside). Title: "<dungeon> - 1 of 3 ready"; "All
    done - leave the dungeon to turn in" when everything is ready. Its **x** hides it until your next
    dungeon (or `/dqa checklist`); turn it off in the options. Click it to open the dungeon.
    - In a dungeon with wings the tracker shows the wing you are in. It knows the wing from the map, from
      the NPCs you target or see (nameplates), from the door you came through, else from your quests. An
      objective in another wing is named: "Kill Arcanist Doan · Library". In Maraudon each line names its
      part ("Kill Celebras the Cursed · Inner").
    - Quests you hand in to someone inside the dungeon: "Turn in ... to ... - in here".
    - A short tip under each quest says what to do ("Click the underwater stone to summon Baron
      Aquanis") and where; work done outside the instance is marked "outside the dungeon". Turn the tips
      off with "Show quest tips in the checklist".
    - In a group, the addon asks the other players with the addon which of the dungeon's quests they have
      when you enter, and shows "Party: Mara can pick up X - you have it: share it".
    - The skull button next to the close button puts raid target icons (skull first) over the bosses your
      quests need. Not in combat.
    - Leaving with a boss drop still open tells you in the chat ("You left The Deadmines without looting:
      Head of VanCleef").
  - **At a dungeon entrance:** if you have not picked up some of its quests yet, the chat lists them with
    their givers and how far away they are, before you go in.
  - **Loot reminder:** when a boss dies that drops an item for one of your open quest objectives, or an
    item that starts a quest, you hear the alert sound and a popup says "Loot <boss> - <item>" (also in
    the chat) until the objective counts up, for at most 2 minutes, or until you close it. The addon notices
    the death in the combat log, when the boss fight is won, or when you target or mouse over the corpse.
    Items that many monsters drop get no reminder. Turn it off in the options. If it stays silent, type
    `/dqa debug`, kill the boss, then `/dqa loot` and report what it prints.
  - otherwise, while a route is active: the current step, where it is and how far ("<dungeon> - step
    3 of 9"). Click it to open the Route tab; right-click or shift-click it to show the current step
    on the world map; its **x** ends the route.
- **Minimap button**: left-click opens or closes the window, right-click the Options tab, shift-left-click
  the Route tab. Drag it around the minimap; hide it in the options or with `/dqa minimap`.
- One colour scheme everywhere: green = to pick up, light blue = in your quest log, bright green =
  ready to turn in, red = not available yet / blocked, grey = completed.
- **Route Guide** (`/dqa route <dungeon>`, or **Plan route** in the Dungeons tab, on the Now tab or in the
  popup): plans an ordered route through every quest stop for a dungeon (pick-ups, objectives, hand-ins,
  full quest chains) and the travel between them (walking, flights, boats, zeppelins, trams and, for
  mages, their teleports), ending at the dungeon entrance. Quests you can pick up right at the
  entrance come last, just before you go in.
  - Mages with a Rune of Teleportation travel by their known teleports whenever that is fastest: the
    route is planned around them and they are route steps ("Teleport to Orgrimmar"). Without a rune the
    route says so. The Hearthstone stays an optional hint ("Optional: Use your Hearthstone to ...").
  - Dungeon quests whose work is done outside the instance (e.g. Shadowshard Fragments in the outer
    caves of Maraudon) get a "Complete <quest> (outside the dungeon)" stop before the entrance.
  - "Leave out quests not worth the effort" (Options > Route, off by default) drops quests marked
    "not worth it"; the route lists them under Notes.
  - Names are matched in your client language or English, case-insensitive; unique partial names work.
  - Checkbox "Include quests for other dungeons on the way" (on by default): adds quests of in-range
    dungeons whose stops (the whole quest chain) lie in zones the route visits anyway.
  - No alert pops up for a quest giver whose quest is already on your route.
  - The Route tab groups the steps into **stages** by zone: a flight or boat ends a stage, and the last
    stage is "To the dungeon". All stages start open; click a stage header to fold it, or use
    **Collapse all** / **Expand all**. Untick "Group by region" for one flat list of all steps.
    Every step has an icon for its kind (pick up, turn in, objective, flight, boat...), a **Show on
    map** button (opens the world map there) and a map pin.
  - The top shows warnings (for example a full quest log), "Stage A of B · Step X of N · ~M min travel left"
    and a progress bar.
  - Done steps are ticked off live; the current step is highlighted and scrolled into view. The order
    only changes when you press **Recalculate**; **End** stops the route. Closing the window does not.
    The route survives `/reload` and logging out: it is planned again from where you are.
  - **Skip a quest**: right-click a quest step to leave that quest (and every step that needs it) out of
    the route. If a quest has another way in (an alternative prerequisite), the route takes it. Skipped
    quests are listed under **Notes > Skipped**; click one to put it back. Skips belong to the route: they
    survive Recalculate and `/reload`, and a new route starts without them.
  - **Several dungeons in one route**: open the route for the dungeon you want to end at, then pick another
    dungeon in the Dungeons tab and choose **...** > **Add to route** (up to 4 more; **Remove from route**
    takes it out again), or type `/dqa route deadmines, stockade`. All their quests and quest chains are
    collected, whatever their level range and zone; the route still ends at the first dungeon's entrance.
    In a turn-in route, the added dungeons' ready quests are turned in too. The title shows
    "Route: The Deadmines + The Stockade" and steps of added dungeons carry a [dungeon] tag.
  - **Positions you have seen**: when you have talked to a quest giver, the route uses the exact spot the
    addon learned there instead of the database coordinates (`/dqa forget` clears them).
  - **Auto-pin next step** (on by default) moves the map pin to the current step whenever it changes.
  - **TomTom** (optional): if the TomTom addon is loaded, the TomTom arrow points to the current
    step and moves on with every step. Only the addon's own waypoint is changed or removed; it is
    cleared when the route ends. Turn it off with "Use TomTom arrow" in the options.
  - Quests that are too high-level, have no known position or are unreachable are listed under
    **Notes** at the bottom (collapsed; click to show).
  - Flight paths: the addon learns which flight paths you know when you open a flight master. Until
    you have seen a continent's flight master, all flight points of your faction are assumed known
    and the route shows "Flight paths not verified for <continent> - open any flight master".
  - Verify in game: dock and entrance coordinates that are marked as approximate (about 2%) and
    the Dalaran / Valanaar transports, which are disabled.
- **Party quest check** (Party tab, **Check party** on the Now tab or in the Dungeons tab's **...** menu, or
  `/dqa party <dungeon>`): pick a dungeon and click **Check party**. Party members who also use
  DungeonQuestAlert answer with their status for every quest of that dungeon. The grid shows one row per
  quest and one column for you and each member (up to four): can take, in log, ready, done, prereq.,
  level, faction, other quest, ignored; hover a cell for the full text. For members without the addon
  ("(no addon)") the game only tells whether they have the quests that are in *your* log (has it /
  missing). Hints below the grid show who can still pick up a quest you could share. Nothing is sent
  unless you ask.
- **Dungeon done**: when the last quest of a dungeon is ready, a popup (with the alert sound) shows where
  the turn-in route will start and which way out is faster: **walk out** (a fixed time from the end boss
  to the door, plus travel from the entrance) or **leave the group** (about a minute until you are
  ported to the nearest graveyard, plus travel from there). Leaving the group is only compared in a
  group, and suggested when it saves at least 30 seconds. The tracker's "All done" line says the same.
  Both are estimates (travel time only); turn the popup off in the options (Route).
- **Turn-in route**: when you leave a dungeon with quests ready to turn in, a route to their quest givers
  starts in the tracker (a chat line tells you; open it in the Route tab), ordered by travel time and
  ending at the last turn-in. Ready quests of other dungeons (and chain steps done in them) are added when
  they cost at most 3 minutes extra; the others are listed under "Also ready to turn in", with a map pin,
  so none is forgotten. Quests without objectives (deliver a letter, talk to someone) count as ready.
  Also from the **Turn in** button in the Dungeons tab or on the Now tab and `/dqa turnin <dungeon>`;
  turn the automatic route off in the options. Follow-up quests are not included (the quest data has no
  "next quest").
- 286 dungeon quests across 28 dungeons: Ragefire Chasm, Wailing Caverns, The Deadmines,
  Shadowfang Keep, Blackfathom Deeps, The Stockade, Gnomeregan, Razorfen Kraul,
  Scarlet Monastery, Razorfen Downs, Uldaman, Zul'Farrak, Maraudon, Sunken Temple,
  Blackrock Depths, Blackrock Spire (Lower and Upper), Dire Maul, Stratholme and Scholomance,
  plus the WoW: Forever dungeons The Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands,
  City of Dalaran, The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold and
  The Shaper's Terrace.
- Each quest stores the quest ID, giver NPC/object IDs, giver positions, levels, faction, class,
  prerequisites and exclusive quests.

## Installation

1. Unzip `DungeonQuestAlert.zip`.
2. Copy the `DungeonQuestAlert` folder into the `Interface/AddOns/` folder of your WoW Forever
   installation. That is the game-version folder that contains the game executable. Create
   `Interface/AddOns` if it does not exist. The result must be
   `.../Interface/AddOns/DungeonQuestAlert/DungeonQuestAlert.toc`.
3. Restart the game, or type `/reload`. Make sure DungeonQuestAlert is enabled in the AddOns list
   on the character select screen.
4. If the addon shows as "out of date", the live client uses a different interface number.
   Tick "Load out of date AddOns", or change `## Interface: 16001` in `DungeonQuestAlert.toc`.

## Usage

Explore the world as usual. When a dungeon quest giver is near, you get:

```
Dungeon quest nearby                                  [x]
The Defias Brotherhood (level 22)
from Gryan Stoutmantle · about 25 m (north-east)
The Deadmines
[pin] [map] [Plan route] [Show] [Mark all]
```

The popup stays until you close it with the **x** or a right-click, or until you have picked up its quests. Drag it to move it. The **pin** puts a map
pin on the quest giver, the **map** button opens the world map there. If the giver's quest is already a
step of your open route, the popup says "On your route · step N of M" and **Plan route** becomes **Show
route**, which opens the Route tab instead of replacing your route. **Plan route**
plans the route for that dungeon and opens the Route tab, **Show** opens the Dungeons tab with that dungeon
selected. **Mark all** puts a raid target icon (star, circle, diamond, ...) over every nearby quest giver with
a dungeon quest, up to 8. It targets each giver by name and marks it (the game only lets addons set raid
markers through a button you click), so givers too far away to target are skipped: click again when you are
closer. Your target is cleared afterwards. Not in combat; in a raid this needs the leader or an assistant.

**Open the window:** the minimap button (left-click: the window on the last tab, right-click: Options,
shift-left-click: Route), or `/dqa`. The addon compartment button next to the minimap (left-click for
the window, right-click for the options) and Game Menu > Options > AddOns > DungeonQuestAlert
("Open Dungeon Quests", "Options") work too.

### Commands

| Command | Effect |
|---|---|
| `/dqa` | Open or close the Dungeon Quests window |
| `/dqa dungeons` | Dungeons tab |
| `/dqa options` | Options tab |
| `/dqa minimap [on\|off]` | Show or hide the minimap button |
| `/dqa route <dungeon>[, <dungeon>...]` | Plan a route to a dungeon (Route tab); more names also collect those dungeons' quests |
| `/dqa party [dungeon]` | Party tab: ask your party which quests of the dungeon they have |
| `/dqa turnin <dungeon>` | Route to turn in a dungeon's finished quests (Route tab) |
| `/dqa checklist` | Show the dungeon checklist in the tracker again (inside a dungeon) |
| `/dqa loot` | Check the loot reminder: dungeon, option, combat log and which boss drops each quest item |
| `/dqa hide <dungeon>` / `unhide <dungeon>` | Hide a dungeon (no alerts, not listed, not on routes), or show it again |
| `/dqa on` / `off` | Enable or disable the addon |
| `/dqa popup [on\|off]`, `/dqa sound [on\|off]`, `/dqa chat [on\|off]` | Toggle outputs |
| `/dqa radius <20\|50\|100\|200\|300\|500\|1000>` | Detection radius in meters outside cities |
| `/dqa cityradius <20\|50\|100\|200\|300\|500\|1000>` | Detection radius in meters in cities and inns |
| `/dqa interval <minutes>` | Repeat interval per giver (0 = once per session) |
| `/dqa faction mine\|all` | Faction filter |
| `/dqa near` | Nearest givers with eligible quests |
| `/dqa list` | Dungeon quests of the givers on your current map, with quest IDs and status |
| `/dqa quest <id>` | Status of one quest |
| `/dqa ignore <id>` / `unignore <id>` | Ignore a quest, or stop ignoring it: no alerts, and routes leave it out (also: right-click a quest in the Dungeons tab) |
| `/dqa test` | Test popup and sound |
| `/dqa reset` | Reset cooldowns and dialog observations |
| `/dqa forget` | Forget learned giver positions |
| `/dqa status` | Settings, position and zone resolution |
| `/dqa debug [on\|off]` | Diagnostic messages |

### Options

The Options tab is grouped:

- **Alerts:** Enable addon · Show popup · Play sound · Sound even when muted · Chat message · Detect on
  target/mouseover · Detection radius · Radius in cities · Repeat interval · Alert sound
- **Minimap button:** Show minimap button
- **Dungeons:** Warn at dungeon entrances · Check party on entering a dungeon
- **Quests:** Faction filter · Hide quests missing prerequisites · Hide quests above my level · Alert for
  quests already accepted
- **Route:** Auto-pin next step · Use TomTom arrow (greyed out when TomTom is not loaded) · Plan turn-in
  route after a dungeon · Popup when a dungeon is done · Add other dungeons to new routes · Suggest the Hearthstone · Mages: travel by
  teleport · Leave out quests not worth the effort
- **Tracker:** Show quest checklist in dungeons · Show quest tips in the checklist · Remind me to loot quest items · Tracker font · Tracker text size · Reset tracker position
- **Advanced:** Debug mode · Test Alert · Reset popup position

Value buttons (radius, interval, ...): left-click for the next value, right-click for the previous
one. Every option has a tooltip. The window's position and last tab and the tracker's position are saved
too.

All settings are saved (`DungeonQuestAlertDB`, account-wide). Ignored quests and dialog
observations are saved per character (`DungeonQuestAlertCharDB`).

## Technical limitations

See [docs/FEASIBILITY.md](docs/FEASIBILITY.md). In short:

- The game cannot list nearby NPCs, so proximity uses a position database. Positions self-correct
  once you talk to a giver.
- Distances are estimates.
- Inside instances, only target/mouseover detection works.
- NPC names show in English until you have seen the NPC once. Quest, zone and dungeon names are
  localized right away.

## Route Guide data sources

The travel network (`Data/TravelData.lua`, hand-maintained, checked 2026-12-07) comes from: wago.tools
DB2 TaxiNodes / TaxiPath (Classic build 1.15.7.61582, WoW: Forever build 1.60.1.71309) for flight
nodes and links; pfQuest for flight master, innkeeper and quest positions; wowforever.be/guides/flight-paths
and classicwowforever.com/boats-and-zeppelins (updated 2026-12-03) for the Forever boats and zeppelins.
Dungeon entrances are approximate outdoor portal positions. Re-verify after game patches.

## Development

- `tests/run_tests.py` runs a syntax/Lua 5.1 check and the scenario tests (alerts, route planner, route window) against a mocked WoW API
  (requires the `lupa` Python package).
- `tools/` regenerates `Data/QuestData.lua` from the pfQuest database. See `tools/README.md`.

## Credits and licenses

The quest, NPC and coordinate data is generated from [pfQuest](https://github.com/shagu/pfQuest)
by Shagu, which is MIT licensed. The license is included as
`DungeonQuestAlert/LICENSE-pfQuest.txt`. pfQuest only knows Classic quests: a few WoW: Forever dungeon
quests (Rot and Regret, Destruction in Deadmines, Past Due) and the quests of the nine new Forever
dungeons are added by hand from the Forever quest databases (foreverdb.net, wowf.io, everlookdb.com)
and the Warcraft Tavern and Method quest guides. Where those databases don't know who starts a
quest (usually a drop inside the dungeon), the addon lists it as picked up inside the dungeon.
