# Dungeon done popup — design

Date: 2026-12-13. Target version: 3.12.0 (on top of the uncommitted 3.11.0 loot popup work).

## Intent

When the player finishes a dungeon's quests, they want to know right away, while still inside, where the
turn-in route will start and how best to get out: walk out through the entrance, or leave the group and be
ported out to the graveyard. Today the addon only says "All done - leave the dungeon to turn in" and plans
the turn-in route after the player is outside, when the exit choice is already made.

## Goals

- A popup "Dungeon done" the moment the last checklist quest of the current dungeon turns ready.
- It names the first stop of the turn-in route (step text, zone / subzone).
- It compares two ways out and marks the faster one:
  - **Walk out** = fixed walk-out time of the dungeon (from the end boss) + turn-in route travel time from the
    entrance.
  - **Leave group** = removal delay + turn-in route travel time from the dungeon's graveyard.
- The tracker's "All done" line carries a short version of the advice.

## Non-goals

- No position tracking inside instances (the client gives none): the walk-out time is a fixed per-dungeon
  value, assuming the player stands at the end boss.
- No Hearthstone / death option in the comparison (the turn-in route's own Hearthstone hint still applies
  once the route is planned). Can be added later.
- The popup does not start the route. The existing automatic turn-in on leaving (`DC:TryTurnIn`) is unchanged.
- No "leave group" button (leaving the group is the player's decision; `LeaveParty` stays untouched).

## Anti-goals

- Advice that is confidently wrong: when a dungeon has no graveyard or walk-out time in the data, the popup
  shows what it knows (first stop, walk out if known) and no comparison, rather than guessing.
- Spamming: the popup shows once per dungeon visit.

## Constraints

- Inside an instance `GetPlayerWorldPosition` is nil, so both turn-in routes are planned with explicit starts:
  `Planner:Plan(area, { turnIn = true, start = pos })` (`opts.start` already exists).
- Lua 5.1, guard APIs, ASCII / inline textures only, `UIKit` helpers, one palette, tooltips on every button.
- Planning twice must stay well under ~100 ms each.

## Approaches considered

1. **Popup "Dungeon done" styled like `UI/LootPopup.lua`** (picked by the user): hard to miss, stays until
   closed, one more frame and a saved position.
2. Tracker + chat line only: least UI, easy to miss in combat.
3. Popup + a comparison block on the Route tab: more work, little value once the player has left.

## Design

### Data (`Data/TravelData.lua`, hand-maintained, all `-- verify`)

- `T.walkOut[area] = seconds`: time from the end boss to the instance exit (incl. nothing else), for every
  dungeon in `Data.dungeons`. Wing dungeons (SM, DM, Maraudon, BRS, Stratholme): one value per dungeon for
  the longest usual wing end; good enough for "usually at the end boss".
- `T.graveyards[area] = { zoneArea, x%, y% }`: where a player removed from the instance lands, resolved via
  `DB:ResolvePoint` like the entrances.
- `T.LEAVE_DELAY = 60` seconds: the grace period before a player who left the group is removed from the
  instance (`-- verify` on Forever, also *where* one lands: graveyard vs entrance vs hearth bind point).
- `tools/test_travel_data.py`: each graveyard lies on its zone map; every key is a known dungeon area.

### Logic (`DungeonChecklist.lua`)

- `DC:ExitAdvice(area)` (pure apart from `Planner:Plan`) returns
  `{ first = step, walk = seconds?, leave = seconds?, best = "walk"|"leave"|nil }`:
  - plans the turn-in route from the entrance (walk) and from the graveyard (leave); `first` = first step of
    the entrance plan (else the graveyard plan);
  - travel seconds via the same sum `Route:RemainingSeconds` uses (helper factored out so a route not being
    open works);
  - `leave` only when the player is in a group (`IsInGroup`) and a graveyard is known; `walk` only when a
    walk-out time is known; `best` only when both exist, ties (< 30 s difference) count as "walk"
    (no reason to leave the group for nothing);
  - nil when the turn-in plan has no steps (e.g. everything turned in "in here").
- Trigger in `DC:Update()`: inside a dungeon, `Collect(area).allReady` goes from false to true (or is true
  on entry with at least one quest not turned in here) and `doneShown ~= area` -> compute advice, show the
  popup, sound when `settings.sound`. `doneShown` resets on instance change. Option
  `settings.donePopup` (default on), Options > Route "Popup when a dungeon is done".

### UI (`UI/DonePopup.lua`, module `DonePopup`, mirrors `LootPopup`)

```
Dungeon done - Deadmines
Turn-in starts: Turn in Red Silk Bandanas to Scout Riell
  Westfall, Sentinel Hill
Walk out: ~9 min    Leave group: ~5 min  (faster)
[Show on map]                                   [x]
```

- Title "Dungeon done - <dungeon>"; first-stop line with the step icon (`Route:StepIconOf`); zone line muted;
  comparison line: the faster option in "ready" green with "(faster)", the other plain; only "Walk out: ~N min"
  when no comparison.
- Tooltip on the comparison: what each number contains ("end boss to the door + travel", "60 s until you are
  removed + travel from <graveyard zone>") and that both are estimates.
- Button **Show on map** (`Utils.ShowOnMap` on the first stop), not "Show route": routes are planned
  outside instances only, so there is no route to open yet. Close button / right-click hides it.
- Draggable, `settings.donePopupPos`, reset by Options "Reset popup position" (together with the loot popup).
- Hides on leaving the instance (the auto turn-in route takes over).

### Tracker

The "All done - leave the dungeon to turn in" line gains the advice: "All done - walk out to turn in" /
"All done - leaving the group is ~4 min faster" (from the cached advice of `DC`, no re-plan per refresh).

### Tests

- `tests/route_scenarios.lua`: `ExitAdvice` with mocked entrance / graveyard / walk-out data: walk faster,
  leave faster, tie -> walk, not in group -> no leave, no graveyard -> no comparison, nothing to turn in ->
  nil; trigger fires once per visit; popup lines.
- `tools/test_travel_data.py` checks above.

## Left to the builder

- Researching graveyard spots and walk-out times for all 28 dungeons (sources: Warcraft Tavern / wowhead
  Classic guides; Forever-only dungeons from the fan guides already used), all `-- verify`.
- Exact popup layout within `UIKit`.

## In-game checks (add to CLAUDE.md)

- Where leaving the group inside a dungeon ports you on Forever, and the delay.
- The graveyard spots and walk-out times.
