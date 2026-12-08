# Turn-in route - design

Date: 2026-12-08. Second of three follow-ups (checklist -> turn-in route -> party quest check).

## Intent

After a dungeon run, the player wants to hand in the finished quests without working out where each turn-in
NPC is and in which order to visit them. The route guide already gets the player *to* the dungeon; this closes
the loop: collect, run, turn in.

## Goals

- A turn-in route for one dungeon: from the player's position to the turn-in NPC/object of every quest of that
  dungeon that is ready to turn in, ordered by travel time, with travel legs (walk, flights, boats, hearthstone).
- Quests of other dungeons that are ready to turn in are added when inserting their turn-in costs at most
  **60 seconds** of extra travel ("on the way"). They carry the usual `[Dungeon]` tag and count in `route.extra`.
- Opens **automatically** when leaving a dungeon with at least one of its quests ready (option
  "Plan turn-in route after a dungeon", `settings.routeTurnIn`, default on), plus manually via a **Turn in**
  button in the Overview detail header and `/dqa turnin <dungeon>`.
- Shown in the existing Route window / mini tracker (title "Turn in: <dungeon>"), with pins, TomTom,
  progress ticking and Recalculate working as for normal routes.

## Non-goals

- Follow-up quests offered at the turn-in: the data has no "next quest" information (pfQuest has no `next`).
- Quests that are not dungeon quests.
- Persisting the route across `/reload`.

## Anti-goals

- The normal collect route must not change (all existing route checks stay green).
- Never route to a quest that is not ready; never add a hidden dungeon's quest "on the way".
- Leaving a dungeon must not replace an active route for a *different* dungeon.

## Approaches

- **A. Turn-in mode inside `Planner:Plan` (picked):** `Plan(area, { turnIn = true })` reuses every helper
  (spawn positions, travel graph, leg building, ordering); routes without an end point are already supported.
- B. Extract shared helpers and write `PlanTurnIn`: cleanest in the end, but a risky refactor of the
  400-line closure-based `Plan` first. Rejected.
- C. Separate `PlanTurnIn` copying helpers: ~100 lines duplicated, fixes needed twice. Rejected.

## Design

- **Quests of the main dungeon:** quests in the log with `Data.quests[q].d == area`, plus quests / chain steps
  with `ins == area` (the same set the checklist shows). Ready (`QT:IsReadyForTurnIn`) -> a `handin` stop at the
  nearest turn-in spawn (`e` / `eo`); not ready -> Notes ("not ready yet"); no position -> Notes (no known
  position); unreachable -> Notes.
- **Ordering:** `OrderStops` with no finish key; no `enter` step. Route ends at the last turn-in.
- **On the way:** candidates = ready quests in the log with `d` set, `d ~= area`, dungeon not hidden.
  Repeatedly insert the candidate with the cheapest insertion cost (best position in the current order, travel
  seconds via the graph) while that cost is <= 60 s; then rebuild legs. Exclusive quests are irrelevant
  (both are already in the log).
- **Route shape:** `route.turnIn = true`; everything else as today. No quest-log warning.
  `RouteUI` title "Turn in: <dungeon>"; `Replan` / Recalculate keep the mode.
- **Automatic open:** `DungeonChecklist` already tracks the current instance area; when it changes from a
  dungeon to outside, and `settings.routeTurnIn`, and the left dungeon has >= 1 ready quest, and no route is
  active or the active route is for the same dungeon -> `RouteUI:OpenTurnIn(area)` (respects mini/full mode).
  Planning needs a position, so the call runs on the first update after leaving that has one; it gives up
  quietly if none comes within the same session state (no chat spam).
- **Manual:** Overview detail header **Turn in** button (enabled when the dungeon has ready quests; tooltip
  explains otherwise), `/dqa turnin <dungeon>` (prints "No quests of <dungeon> are ready to turn in." if none).
- **Option:** `settings.routeTurnIn` (default true) in the Options Route section.

## Tests

- Planner (synthetic data): only ready quests routed; not-ready in Notes; no `enter`; ends at last turn-in;
  candidate within 60 s added with owner tag and `extra`; candidate beyond 60 s not added; hidden dungeon's
  candidate not added; normal plan unchanged.
- Integration: leaving the instance with a ready quest opens "Turn in: The Deadmines"; no ready quest -> nothing;
  option off -> nothing; active route for another dungeon untouched; Recalculate keeps the mode; Overview
  button state; `/dqa turnin`.

## Left to the builder

Pixel layout of the third header button, exact insertion bookkeeping, where `OpenTurnIn` lives in RouteUI.
