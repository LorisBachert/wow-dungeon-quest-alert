# In-dungeon quest checklist - design

Date: 2026-12-08. First of three follow-ups (checklist -> turn-in route -> party quest check).

## Intent

Players forget quest objectives inside a dungeon and only notice after leaving. When the player enters a
dungeon, a small checklist shows the dungeon quests they carry with live objective progress, so nothing
is left behind.

## Goals

- On entering a dungeon instance, show a checklist if the player carries at least one relevant quest:
  - the dungeon's own quests (`Data.quests[q].d == area`) that are in the quest log;
  - quests from other dungeons / chain steps whose objectives are inside this instance (`ins == area`).
- Each quest: title (via `DB:GetQuestName`), then its objectives with progress ("Edwin VanCleef slain: 0/1");
  finished objectives ticked and greyed; a quest ready to turn in shows "ready" in the ready colour.
- When every listed quest is ready: "All done - leave the dungeon to turn in".
- Updates live on quest log changes; hides when leaving the instance.
- Option "Show quest checklist in dungeons" (`settings.checklist`, default on).

## Non-goals

- Quest givers standing inside dungeons ("pick up inside").
- Turn-ins after the run (next project).
- Map pins / TomTom inside instances (no map position there).

## Anti-goals

- Must not touch the route lifecycle (`RouteUI.route`, `Planner.active`, `RouteUI:End`).
- Must not change the player's Blizzard quest watch list.
- No popup when the player carries no quest for the dungeon.

## Approaches

- A. Checklist mode inside the mini route tracker: reuses the frame, but mixes two lifecycles and
  overloads the click. Rejected.
- **B. Separate module and frame (picked):** `DungeonChecklist.lua`, own frame in the mini tracker's
  style; features stay independent and can be turned off separately.
- C. Blizzard quest watch: native, but max 5 watched quests in Classic and it changes the player's own
  watch list. Rejected.

## Design

- **Module** `DungeonChecklist.lua` (`DQA:RegisterModule("DungeonChecklist", {})`), loaded after `RouteUI.lua`.
- **Instance -> dungeon area:** `IsInInstance()` + `GetInstanceInfo()` (8th return = instance map ID),
  mapped through a new hand-maintained `TravelData.instances = { [instanceMapID] = area }` (Classic instance
  IDs: RFC 389, WC 43, DM 36, SFK 33, BFD 48, Stockade 34, Gnomeregan 90, RFK 47, SM 189, RFD 129,
  Uldaman 70, ST 109, ZF 209, Maraudon 349, BRD 230, BRS 229, DM 429, Strat 329, Scholo 289; tagged `-- verify`).
  All guarded; unknown instance -> no checklist.
- **Events:** `PLAYER_ENTERING_WORLD`, `ZONE_CHANGED_NEW_AREA` (enter/leave), quest changes via
  `QuestTracker:OnChange` plus `QUEST_LOG_UPDATE` for objective progress (coalesced).
- **Objectives:** `C_QuestLog.GetQuestObjectives(questID)` -> `{ text, finished, numFulfilled, numRequired }`;
  fallback: legacy `GetQuestLogIndexByID` + `GetNumQuestLeaderBoards` / `GetQuestLogLeaderBoard`.
  Guard both; with neither, show the quest title only.
- **Frame:** movable, clamped, style shared with the mini route tracker via a new `UIKit.TrackerFrame(name, width)`
  (backdrop + drag + saved position) that the mini route tracker also uses. Title line
  "<Dungeon> quests", close button (hides until the next instance entry), position in
  `settings.checklistPos`. Height follows content; long lists cap at ~12 lines with "+N more".
- **Option:** `settings.checklist` (default true) in the Options "Route" section; turning it off hides the frame.
- **Slash:** `/dqa checklist` toggles the frame while inside a dungeon (re-shows after close).

## Tests

- Mock `IsInInstance`, `GetInstanceInfo`, `C_QuestLog.GetQuestObjectives`; enter Deadmines (36) with quest
  166 in the log -> frame shown with title and objectives; objective finished -> ticked; all ready -> "All done";
  no quests -> not shown; unknown instance -> not shown; leaving -> hidden; option off -> not shown;
  `ins` quest from another dungeon listed; legacy fallback path; route state untouched.

## Left to the builder

Pixel layout, event coalescing details, exact `UIKit.TrackerFrame` signature.
