# DungeonQuestAlert

A World of Warcraft: Forever addon. When you get close to an NPC who offers a dungeon quest you
have not accepted yet, it shows a popup and plays a sound. It works in any client language.

## Features

- **Automatic proximity alerts**: a popup and a sound when you enter the radius of a dungeon quest
  giver (10/20/30/40/50/100 yards, default 40).
- **Target/mouseover recognition** by NPC ID. This also works inside instances.
- **Server-accurate quest status**. Accepted and completed quests never trigger alerts, including
  quests completed before you installed the addon.
- **Dungeon Overview** window (`/dqa dungeons`) with every Vanilla dungeon:
  - green highlight for **Ready** dungeons: in your level range, not completed, and every
    obtainable quest already in your log
  - **Open** and **Completed** states, a progress bar, and the level range
  - for the selected dungeon: quests in your log (with "ready to turn in"), quests still to pick
    up (giver, zone, distance, **Map Pin** button), locked quests with the reason, and completed
    quests
- **Route Guide** (`/dqa route <dungeon>`, or the **Route** button in the Dungeon Overview): plans an
  ordered route through every quest stop for a dungeon (pick-ups, objectives, hand-ins, full quest
  chains) and the travel between them (walking, flights, boats, zeppelins, trams, a hearthstone at
  the start if it is off cooldown), ending at the dungeon entrance.
  - Names are matched in your client language or English, case-insensitive; unique partial names work.
  - Optional checkbox "Add quests for other dungeons": adds in-range dungeons whose quest stops all
    lie in zones the route visits anyway.
  - Done steps are ticked off live; the order only changes when you press **Recalculate**.
  - Every stop has a **Pin** button. Quests that are too high-level, have no known position or are
    unreachable are listed in separate sections.
  - Flight paths: the addon learns which flight paths you know when you open a flight master. Until
    you have seen a continent's flight master, all flight points of your faction are assumed known
    and the route shows "Flight paths not verified for <continent> - open any flight master".
  - Verify in game: dock and entrance coordinates that are marked as approximate (about 2%) and
    the Dalaran / Valanaar transports, which are disabled.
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
DUNGEON QUEST DETECTED!
Quest: The Defias Brotherhood (level 22)
Quest Giver: Gryan Stoutmantle
Dungeon: The Deadmines
Distance: about 25 yards (north-east)
[Set Map Pin] [Dungeon Overview]
```

The popup fades after a few seconds. Drag it to move it, and right-click it to close it.
Hovering keeps it open.

**Open the windows:** `/dqa` opens the options, and `/dqa dungeons` opens the Dungeon Overview.
You can also use the addon compartment button next to the minimap (left-click for the overview,
right-click for the options), or Game Menu → Options → AddOns → DungeonQuestAlert.

### Commands

| Command | Effect |
|---|---|
| `/dqa` | Options window |
| `/dqa dungeons` | Dungeon Overview |
| `/dqa route <dungeon>` | Route Guide window for a dungeon |
| `/dqa on` / `off` | Enable or disable the addon |
| `/dqa popup [on\|off]`, `/dqa sound [on\|off]`, `/dqa chat [on\|off]` | Toggle outputs |
| `/dqa radius <10\|20\|30\|40\|50\|100>` | Detection radius in yards |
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

Enable addon · Show popup · Play sound · Play sound even when sound effects are muted ·
Show chat message · Detect quest givers on target/mouseover · Hide quests with missing
prerequisites · Hide quests above my level · Also alert for quests already accepted ·
Debug mode · Detection radius · Repeat interval · Faction filter · Alert sound · Popup duration.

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
