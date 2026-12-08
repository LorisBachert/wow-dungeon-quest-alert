# DungeonQuestAlert

A World of Warcraft: Forever addon. When you get close to an NPC who offers a dungeon quest you
have not accepted yet, it shows a popup and plays a sound. It works in any client language.

## Features

- **Automatic proximity alerts**: a popup and a sound when you enter the radius of a dungeon quest
  giver. The radius adapts to where you are: 500 m by default, 50 m in cities and inns (rested
  areas), where many quest givers stand close together. Both can be set to 20/50/100/200/300/500/1000 m.
  All distances are shown in meters.
- **Target/mouseover recognition** by NPC ID. This also works inside instances.
- **Server-accurate quest status**. Accepted and completed quests never trigger alerts, including
  quests completed before you installed the addon.
- **Minimap button**: left-click opens the Dungeon Overview, right-click the options,
  shift-left-click reopens your last route. Drag it around the minimap; hide it in the options or
  with `/dqa minimap`.
- **Dungeon Overview** window ("Dungeon Quests", `/dqa dungeons`) with every Vanilla dungeon:
  - green highlight for **Ready** dungeons: in your level range, not completed, and every
    obtainable quest already in your log
  - **Open** and **Completed** states, a progress bar (completed / total quests), and the level range
  - for the selected dungeon: a header with the level range, state and a **Plan Route** button, then
    the quests to pick up (giver · zone · distance, map pin button), the quests in your quest log
    (with "ready to turn in"), the quests not available yet with the reason, and the completed
    quests (collapsed; click a section header to show or hide it)
  - the **?** button explains the icons and colours
  - **hide dungeons** you don't care about: right-click a dungeon (or **Hide** in its header, or
    `/dqa hide <dungeon>`). A hidden dungeon is no longer listed, its quest givers no longer alert, and
    routes never add it as an "other dungeon". Saved per character. **Show hidden (N)** lists hidden
    dungeons again (greyed out) so you can right-click them to show them again.
- One colour scheme everywhere: green = to pick up, light blue = in your quest log, bright green =
  ready to turn in, red = not available yet / blocked, grey = completed.
- **Route Guide** (`/dqa route <dungeon>`, or **Plan Route** in the Dungeon Overview or the popup): plans an
  ordered route through every quest stop for a dungeon (pick-ups, objectives, hand-ins, full quest
  chains) and the travel between them (walking, flights, boats, zeppelins, trams, a hearthstone at
  the start if it is off cooldown), ending at the dungeon entrance.
  - Names are matched in your client language or English, case-insensitive; unique partial names work.
  - Optional checkbox "Include quests for other dungeons on the way": adds in-range dungeons whose
    quest stops all lie in zones the route visits anyway.
  - The top shows warnings (for example a full quest log), "Step X of N · ~M min left" and a
    progress bar. Every step has an icon for its kind (pick up, turn in, objective, flight, boat...).
  - Done steps are ticked off live and greyed out; the current step is highlighted and scrolled into
    view. The order only changes when you press **Recalculate**.
  - **Auto-pin next step** (on by default) moves the map pin to the current step whenever it
    changes. **Pin current step** and the pin button on every step place it by hand.
  - **Mini tracker:** the **-** button in the title bar shrinks the route to a small, movable tracker
    that shows only the current step and "Step X of N". Click it to expand the full route again; its
    **x** ends the route. `/dqa route` reopens the view you used last.
  - **TomTom** (optional): if the TomTom addon is loaded, the TomTom arrow points to the current
    step and moves on with every step. Only the addon's own waypoint is changed or removed; it is
    cleared when the route is closed. Turn it off with "Use TomTom arrow" in the options.
  - Quests that are too high-level, have no known position or are unreachable are listed under
    **Notes** at the bottom (collapsed; click to show).
  - Flight paths: the addon learns which flight paths you know when you open a flight master. Until
    you have seen a continent's flight master, all flight points of your faction are assumed known
    and the route shows "Flight paths not verified for <continent> - open any flight master".
  - Verify in game: dock and entrance coordinates that are marked as approximate (about 2%) and
    the Dalaran / Valanaar transports, which are disabled.
- **Party quest check**: in a group, open a dungeon in the Dungeon Overview and click **Check party** in the
  Party section (or type `/dqa party <dungeon>`). Party members who also use DungeonQuestAlert answer with
  their status for every quest of that dungeon (can pick up, in log, ready, completed, missing a
  prerequisite, level too low, ...). For members without the addon the game only tells whether they have the
  quests that are in *your* log. Hints show who can still pick up a quest you could share. Nothing is sent
  unless you ask.
- **Turn-in route**: when you leave a dungeon with quests ready to turn in, a route to their quest givers
  opens (Route window or mini tracker, with pins and TomTom), ordered by travel time and ending at the last
  turn-in. Ready quests of other dungeons are added when they cost at most 1 minute extra. Also from the
  **Turn in** button in the Dungeon Overview and `/dqa turnin <dungeon>`; turn the automatic route off in
  the options. Follow-up quests are not included (the quest data has no "next quest").
- **Quest checklist in dungeons**: when you enter a dungeon, a small movable list shows the quests you
  carry for it (and quests whose objectives are inside it) with live objective progress; done
  objectives are ticked, and "All done - leave the dungeon to turn in" appears when everything is
  ready. Close it with its **x** (it comes back on your next dungeon, or with `/dqa checklist`); turn
  it off in the options.
- 209 dungeon quests across 19 dungeons: Ragefire Chasm, Wailing Caverns, The Deadmines,
  Shadowfang Keep, Blackfathom Deeps, The Stockade, Gnomeregan, Razorfen Kraul,
  Scarlet Monastery, Razorfen Downs, Uldaman, Zul'Farrak, Maraudon, Sunken Temple,
  Blackrock Depths, Blackrock Spire (Lower and Upper), Dire Maul, Stratholme and Scholomance.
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
[pin] [Plan Route] [Overview]
```

The popup fades after a few seconds; hovering keeps it open. Drag it to move it; close it with the
**x** or a right-click. **Plan Route** opens the Route Guide for that dungeon, **Overview** opens the
Dungeon Overview with that dungeon selected.

**Open the windows:** the minimap button (left-click: Dungeon Overview, right-click: options,
shift-left-click: last route), `/dqa` for the options, `/dqa dungeons` for the Dungeon Overview.
The addon compartment button next to the minimap (left-click for the overview, right-click for the
options) and Game Menu → Options → AddOns → DungeonQuestAlert work too.

### Commands

| Command | Effect |
|---|---|
| `/dqa` | Options window |
| `/dqa dungeons` | Dungeon Overview |
| `/dqa minimap [on\|off]` | Show or hide the minimap button |
| `/dqa route <dungeon>` | Route Guide window for a dungeon |
| `/dqa party [dungeon]` | Ask your party which quests of the dungeon they have |
| `/dqa turnin <dungeon>` | Route to turn in a dungeon's finished quests |
| `/dqa checklist` | Show the quest checklist again (inside a dungeon) |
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
| `/dqa ignore <id>` / `unignore <id>` | Never, or again, alert for a quest |
| `/dqa test` | Test popup and sound |
| `/dqa reset` | Reset cooldowns and dialog observations |
| `/dqa forget` | Forget learned giver positions |
| `/dqa status` | Settings, position and zone resolution |
| `/dqa debug [on\|off]` | Diagnostic messages |

### Options

The options window ("Dungeon Quests - Options") is grouped:

- **General:** Enable addon · Show minimap button · Show popup · Play sound · Sound even when
  muted · Chat message
- **Detection:** Detection radius · Radius in cities · Repeat interval · Detect on target/mouseover · Faction filter ·
  Hide quests missing prerequisites · Hide quests above my level · Alert for quests already accepted
- **Popup:** Popup duration · Alert sound · Test Alert · Reset popup position
- **Advanced:** Debug mode
- **Route:** Auto-pin next step · Use TomTom arrow (greyed out when TomTom is not loaded) · Plan turn-in route after a dungeon · Show quest checklist in dungeons

Value buttons (radius, interval, ...): left-click for the next value, right-click for the previous
one. Every option has a tooltip. The route window's "Include quests for other dungeons on the way"
checkbox and the mini tracker's position are saved too.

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
`DungeonQuestAlert/LICENSE-pfQuest.txt`.
