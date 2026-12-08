# Dungeon loot reminder: design (short)

## Why

The player often forgets to loot a boss whose drop is a quest item (the group kills it and moves on).
The addon should say who drops each quest item and give a reminder at the moment the dropper dies.

## Goals

- **A. "Drops from" in the checklist:** under each unfinished item objective in the tracker's checklist
  mode, show a muted line, e.g. `Head of VanCleef 0/1` + `drops from Edwin VanCleef`.
- **B. Loot reminder:** inside a dungeon, when an NPC dies that drops an item for an unfinished objective
  of a quest in the log, play the alert sound and highlight the tracker line:
  `Loot Edwin VanCleef - Head of VanCleef`.

## Non-goals / anti-goals

- No room or "where" hints. pfQuest has no coordinates inside instances, and the client blocks the
  player's position there.
- No warning after leaving the dungeon (option C, deferred).
- It must not nag. B fires only for objectives that are still open, and only for items with few
  droppers (boss loot), not for trash collection quests.

## Approaches considered

- A alone: cheap and reliable, but passive, so it would not have caught the forgotten boss.
- **A + B (picked by the user):** generated drop data plus an active reminder on death.
- A + B + C (warning after leaving): deferred until B proves insufficient.

## Design

**Data (tools/chains.py, generated):**
- For every step, keep the objective items and their droppers, also for `ins` steps (today they are
  dropped): `lt = { { itemID, { npcID, ... } }, ... }`. Droppers are sorted by drop rate and capped at
  `MAX_DROPPERS`.
- Export the dropper NPCs' names to `D.npcs`, also without spawns, and the item names
  (English fallback) to a new `D.items`.
- Add a test in `tools/test_chains.py`. Regenerate both data files with `build.py` (needs `pf.pickle`).

**Matching objectives to items (DungeonChecklist):** get the localized item name with `GetItemInfo`
(request it with `C_Item.RequestLoadItemDataByID` if not cached), else use the English name, and match it
inside the objective text. If the quest has exactly one item objective and one `lt` item, match them
directly.

**Death detection (new module `LootReminder.lua`):**
- Active only while `DungeonChecklist:CurrentArea()` is set.
- `COMBAT_LOG_EVENT_UNFILTERED` with subevent `UNIT_DIED`: take the NPC ID from `destGUID`, read through
  `Utils.Readable`, and guard everything (Forever's restrictions on the combat log are unverified).
- Fallback: `UnitIsDead` on `target`, `mouseover` and `nameplate1..40` (`UNIT_HEALTH`,
  `PLAYER_TARGET_CHANGED`), matched by GUID NPC ID, else by name.
- Reminder conditions: the NPC is a dropper of an `lt` item whose objective is open, and the item has at
  most 3 droppers (my call: a boss drop, not trash).
- Each NPC GUID fires once.

**Reminder lifetime:**
- Shown as a highlighted line at the top of the checklist (`UIKit.COLOR`, bright), with the alert sound.
- Cleared when that objective's count goes up (`QUEST_LOG_UPDATE`), after 120 s, or on leaving the
  instance.

**Setting:** `settings.lootReminder`, default on, in Options > Tracker.

**Tests:** scenarios for the matching, the dropper filter, the one-shot per GUID, clearing on progress
or timeout, and the combat log path being missing.

## Left to the builder

- Exact line formatting and colour.
- Event throttling for the nameplate fallback.

## In-game checks

- Whether the combat log `UNIT_DIED` reaches addons on Forever.
- Item-name matching in the client's locale.
- The sound and highlight while in combat.
