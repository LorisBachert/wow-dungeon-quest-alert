# Dungeon Route Guide — Design

Date: 2026-12-07 · Status: reviewed, awaiting approval

## Intent

Before a dungeon run, the player wants to collect **all** of that dungeon's quests in one efficient
trip. Today the Dungeon Overview lists the missing quests (giver, zone, straight-line distance,
Map Pin), but unordered, without travel, and without the earlier steps of quest chains. The Route
Guide turns that into an ordered, step-by-step route from the player's current position to the
dungeon entrance, including every chain step, the travel legs between them, and optionally quests
for other dungeons that lie on the way.

## Goals

- Pick a dungeon → get an ordered list of steps: pick up, objective, hand in, travel, and the
  final walk to the dungeon entrance.
- **Full chains:** for every quest of the dungeon that the character can eventually take, start at
  the first *unfinished* step of its quest chain (decided by the user). Already completed steps
  are skipped.
- Each chain step yields up to three stops: **Pick up** (giver) → **Objective** (where the
  mobs/objects/items are) → **Hand in** (turn-in NPC). Order respects dependencies: a step must
  be handed in before the next step can be picked up; objectives come after pick up.
- **Travel** uses the most efficient combination of walking, flight paths, zeppelins, boats,
  Deeprun Tram and hearthstone.
- **Other dungeons (optional checkbox, option A, decided by the user):** add another dungeon's
  quests (including their chain steps) only if (a) that dungeon is in the player's level range and
  (b) *every* stop of that chain lies in a zone the main route already visits. These stops are
  marked as belonging to the other dungeon.
- **Live progress:** steps tick off automatically as quests are accepted, objectives complete and
  quests are handed in (via the existing `QuestTracker` change notifications). The current step is
  highlighted.
- **Recalculate** button rebuilds the route from the current position (e.g. after a detour).

## Non-goals

- Mage portals, druid Teleport: Moonglade, and other class abilities (only some characters have
  them; cooldowns). Not used for routing.
- Turn-in planning *after* the dungeon run (the guide ends at the entrance).
- Routing inside instances, cities' indoor paths, or pathing around terrain — walking is
  straight-line distance times a factor.
- Opposite-faction or contested routes the player cannot use.

## Anti-goals (would make it a failure even if it works)

- A route that asks the player to pick up a step before its prerequisite is handed in.
- Sending the player through a flight path they don't have *without telling them* (see flight-path
  handling).
- "On the way" additions that pull the route into new zones — that's option B, which was rejected.
- Freezing the game: routing must finish quickly (target < 100 ms for ~40 stops) or be spread
  over frames.

## Constraints

- Client: WoW Classic-era-based "WoW Forever" (`## Interface: 16001`). The existing addon uses the
  modern Classic API (`C_Map`, `C_Map.SetUserWaypoint`, `CreateVector2D`); the Route Guide uses
  the same API level. Lua 5.1.
- Known flight paths can only be read while a flight master window is open (`TAXIMAP_OPENED`,
  `NumTaxiNodes`, `TaxiNodeName`, `TaxiNodeGetType`). One visit per continent reveals all known
  nodes on that continent.
- Hearthstone bind location: `GetBindLocation()` (a subzone/zone name, not coordinates) → must be
  mapped to an inn position via the travel data. Hearthstone cooldown: `GetItemCooldown(6948)`;
  if on cooldown, hearth is not used.
- Quest data is generated from pfQuest (MIT). pfQuest quest records provide `start` (U/O/I),
  `end` (U/O), `pre`, `next`, `obj` (U/O/I, items with drop sources), levels, race/class masks.
  Generated files are never edited by hand.
- Tests: `tests/run_tests.py` (lupa, mocked WoW API) must keep passing and get new scenarios.

## Approaches considered

1. **Data built ahead of time, route calculated in game — CHOSEN by the user.**
   Generator exports chain steps; a hand-maintained travel network ships as data; Lua computes the
   route on demand from the live position, known flight paths, hearthstone and quest state.
   Trade-off: non-trivial routing code in Lua; inputs are small, so a heuristic is fast enough.
2. **Whole routes precomputed in Python.** Simpler Lua, easier tests, but cannot start from the
   player's position, cannot adapt to finished steps, hearthstone or missing flight paths.
   Rejected: contradicts "collect efficiently before the run".
3. **Precomputed stop-to-stop travel-time matrix.** Breaks as soon as start position or
   hearthstone change; no real gain over 1. Dropped.

## Design

### 1. Data

**a) Chain data (generated, `Data/QuestData.lua` or a new `Data/ChainData.lua`).**
For every dungeon quest, walk `pre` backwards to the chain start and export each step:
`id, name, level, minLevel, faction, classMask, start givers (npc/object/item), end NPCs/objects,
prerequisites (all/any semantics as pfQuest gives them), exclusive quests, objective targets`.
Objective targets = unit IDs / object IDs to kill/use, and for item objectives the units/objects
that drop/contain the item. Spawn coordinates for all referenced NPCs/objects go into the existing
`D.npcs` / `D.objects` tables (they may grow considerably — check file size and load time).
Quests started by an item (`start.I`) need the item's drop source as the "pick up" location.

**b) Travel network (hand-maintained, `Data/TravelData.lua`, not generated).**
- Flight points: id, faction (A/H/N), zone areaID, map x/y, client node name (for matching
  `TaxiNodeName`), continent. Flight time between two nodes = straight-line distance / flight
  speed (constant, tuned) — vanilla flights route through the network, so this is an estimate.
- Transports: zeppelins (Orgrimmar ↔ Undercity, Orgrimmar ↔ Grom'gol, Undercity ↔ Grom'gol), boats
  (Menethil ↔ Theramore, Menethil ↔ Auberdine, Auberdine ↔ Rut'theran, Booty Bay ↔ Ratchet,
  Feathermoon ferry), Deeprun Tram (Stormwind ↔ Ironforge). Each: endpoints with coordinates,
  faction, fixed cost including average wait.
- **WoW: Forever differs from vanilla** (checked 2026-12-07 against wowforever.be/guides/flight-paths
  [live build 1.60.1.70862] and classicwowforever.com/boats-and-zeppelins [updated 2026-12-03]).
  All Classic Era flight routes and transports are kept unchanged; Forever *adds*:
  - Flight points: Farholde Keep (The Riverglades, A → Lakeshire, Morgan's Vigil, Thelsamar);
    Rog'mar (The Riverglades, H → Stonard, Hammerfall, Kargath, Flame Crest); Tainted Foothills
    (Mount Hyjal, both → Everlook, Summit of Eternity); Summit of Eternity (Mount Hyjal, both →
    Tainted Foothills).
  - Transports: Stormwind Harbor ↔ Auberdine (boat, A); Menethil ↔ Southshore ↔ Auberdine (boat
    loop, A); Steamwheedle Port ↔ Powderfuse Port (boat, neutral); Valanaar (Zephras Isle) ↔
    Skywatcher Plateau, Mulgore (zeppelin, H); Dalaran ↔ Valanaar (sources disagree on type and
    faction — verify in game before enabling).
  - Ignore: Tidegear Coast (no routes), Nighthaven (druid-only).
  - New zones (Riverglades, Zephras Isle, Mount Hyjal) need area/uiMap IDs in `D.zones` for their
    travel nodes. Each travel entry carries a comment with its source; the file header records the
    check date so it can be re-verified after patches.
  - Forever's new dungeon (Krol'dok Stronghold) is **not** in the pfQuest-based quest DB and is out
    of scope for this feature.
- Inns: bind-location name → position (for hearthstone).
- Dungeon entrances: one per dungeon (19), coordinates of the instance portal or the closest
  outdoor point (Blackrock Mountain, Wailing Caverns cave mouth, Maraudon, Dire Maul…).
- Walking: straight-line distance × detour factor / run speed. Cross-continent walking is
  impossible; continent changes only via transports.

### 2. Known flight paths

On `TAXIMAP_OPENED`, store per character the set of known nodes for that continent
(`DungeonQuestAlertCharDB`). For a continent never seen, assume all faction flight points are
known and show a warning line in the guide ("Flight paths not verified for Kalimdor — open any
flight master"). Unknown flight points are excluded once a continent has been seen.

### 3. Route building (in game)

1. **Collect targets:** the selected dungeon's quests the character can do (faction, class, not
   completed, not excluded by a completed exclusive quest).
2. **Expand chains** backwards to the first unfinished step. Branching rules (decided by the user):
   - Prerequisites that are "any one of": take the branch with the cheapest travel.
   - Never route two mutually exclusive quests (`x`).
   - Optional lead-in (breadcrumb) quests are included only if their giver and turn-in lie on the
     route anyway (same zone-set rule as other dungeons, step 3).
   - **Level:** a step whose min level is above the character's level is shown as "requires level
     N"; it and every step depending on it are listed but not routed.
   Each step produces stops:
   - Pick up — skipped if the quest is in the log.
   - Objective — skipped if objectives are complete; omitted if the objective is inside an
     instance (marked "dungeon run required" instead, see below) or has no known location.
   - Hand in — always, unless the step is the dungeon quest itself (handed in after the run).
3. **Other dungeons (if checkbox on):** after the main route is built, compute its zone set =
   zones with a quest stop **plus** zones where the player arrives by flight, boat, zeppelin, tram
   or hearthstone (zones only flown over do not count). Add chains of other dungeons that are
   "in range" by the existing Overview rule (`inRange`, `DB.LEVEL_RANGES`) and whose every stop is
   in that set; rebuild.
4. **Shortest travel between two points:** Dijkstra over a graph of {player position, all stops,
   flight points, transport endpoints, inns, dungeon entrance} with walking edges inside a
   continent, flight edges between known flight points, transport edges, and a one-time hearth
   edge from the start (if off cooldown).
5. **Ordering:** precedence-constrained shortest tour from start to the dungeon entrance.
   Greedy nearest-feasible insertion, then local improvement (2-opt/or-opt that respects
   precedence). Exact optimality is not required.
6. **Output:** stops interleaved with travel steps (Fly A → B, Zeppelin, Boat, Tram, Hearth,
   Walk), each with a map position for the Pin button, plus an estimated total time.

Chain steps whose objectives are inside another instance are shown as a single step "Run
<dungeon> for <quest>" and do not pull the route there; the dependent later steps are listed but
marked blocked.

### 4. UI

- "Route" button in the Overview detail for the selected dungeon; `/dqa route <dungeon>` (name
  match on localized or enUS name).
- Separate, movable guide window that stays open while travelling:

```
┌ Route: The Deadmines ─────────────── [x] ┐
│ [x] Add quests for other dungeons         │
│ ~14 stops · 9 quests (+2 Stockade)        │
├───────────────────────────────────────────┤
│ ✓ 1  Pick up  "Red Silk Bandanas"        │
│       Scout Riell · Westfall              │
│ ▶ 2  Fly      Sentinel Hill → Stormwind  │
│   3  Pick up  "Quell The Uprising"  [S]  │
│       Warden Thelwater · Stormwind [Pin] │
│   4  Objective  Kill Defias Pillagers ×10│
│       Westfall, north farms        [Pin]  │
│   5  Hand in  "..." → Gryan Stoutmantle  │
│   …                                       │
│  14  Walk     Moonbrook → Deadmines entry │
├───────────────────────────────────────────┤
│ [Recalculate]                             │
└───────────────────────────────────────────┘
```

- ✓ done, ▶ current, `[S]` = stop for another dungeon (tag shows the dungeon), `[Pin]` reuses the
  existing map-pin helper in `Utils.lua`.
- Progress updates via `QuestTracker:OnChange`; the order is **not** recomputed automatically,
  only on Recalculate (keeps the list stable while following it).
- Travel steps tick off when the player arrives within a radius of the step's end point (checked
  in the existing `NPCScanner` position tick), or implicitly once a later stop completes. The
  current step (▶) is the first unfinished one.

## Decided by the user

- Full quest chains starting at the first step (option B over "only takeable quests").
- Other-dungeon quests: option A (only in-range dungeons, every stop in an already-visited zone).
- Layout and step types as sketched; no class teleports.
- Architecture: approach 1.
- Branching chains: cheapest "any one of" branch, never both exclusive quests, breadcrumbs only
  when on the route.
- Travel network: verify WoW: Forever differences from public sources (done, see 1b).

## My calls (correct if wrong)

- Guide ends at the dungeon entrance; turn-ins after the run are out of scope.
- Hearthstone used at most once, only at the start, only if off cooldown.
- Unseen continent → assume all faction flight points known, with warning.
- No auto-reordering while following the route; Recalculate is manual.
- Walking cost = straight-line × detour factor; flight cost = distance-based estimate.
- "On the way" zone set includes arrival zones of travel legs, not flown-over zones; "in range"
  reuses the Overview's `inRange`.
- Chain steps above the character's level: listed as blocked with dependents, not routed.
- Travel steps tick off on arrival near their end point.
- Dalaran ↔ Valanaar stays disabled until verified in game.

## Left to the builder

- Exact file split for the new data and modules (e.g. `Route.lua`, `RouteUI.lua`,
  `Data/TravelData.lua`).
- Speed constants and detour factor; transport wait costs.
- Heuristic details for ordering, as long as precedence holds and it stays fast.
- Test scenarios (route respects precedence, skips finished steps, uses known flight paths only,
  other-dungeon filter A, cross-continent travel via transport).
