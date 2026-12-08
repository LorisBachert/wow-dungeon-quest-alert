# Party quest check - design

Date: 2026-12-08. Third of three follow-ups (checklist -> turn-in route -> party quest check).

## Intent

Before a dungeon run (forming the group, at the entrance), the player wants to know who in the party has
which of the dungeon's quests and who is missing some, so quests get shared or picked up before going in.
Used on request, not permanently on screen.

## Goals

- **Check party** button in the Overview dungeon detail and `/dqa party [dungeon]` (default: the Overview's
  selected dungeon, else usage) ask the party for their status on that dungeon's quests.
- Party members with the addon answer with their full status per quest.
- Party members without the addon (no answer within 2 s): for quests in *your* log, whether they have them
  too (game API), marked "no addon - partial"; everything else "?".
- A **Party** section in the Overview detail: one line per quest, players' statuses below it; then hints:
  "<name> can pick up <quest> - you have it: share it", "<name> is missing a prerequisite for <quest>".
- Results kept for the session per dungeon; every click refreshes.

## Non-goals

- Live updates / broadcasting on quest log changes.
- An actual "share quest" button (whether addons may push quests on Forever is unverified; reminder only).
- Raid groups beyond 5 (works in raids, but the layout targets 5).

## Anti-goals

- No traffic unless the player clicks; answers only to requests from current group members.
- Incoming messages are untrusted: strict parsing, no errors or UI breakage on malformed input.
- No chat output for other players (hidden addon messages only).

## Approach

Request / response on demand (the only fit for "on request"; broadcasting on change contradicts it and costs
more traffic and code; AceComm is excluded because the addon is library-free and the messages are tiny).

## Design

- **Module** `PartyCheck.lua` (after `DungeonChecklist.lua`).
- **Transport:** prefix `"DQAP"` (`C_ChatInfo.RegisterAddonMessagePrefix`, legacy `RegisterAddonMessagePrefix`
  fallback), `C_ChatInfo.SendAddonMessage(prefix, msg, IsInRaid() and "RAID" or "PARTY")`, event
  `CHAT_MSG_ADDON`. All guarded; without the API the button is disabled with a tooltip explaining why.
- **Protocol v1** (ASCII, <= 250 bytes per message):
  - request `1|R|<area>|<nonce>`
  - reply `1|S|<area>|<nonce>|<part>/<parts>|<level>|<qid><code>,<qid><code>,...`
  - codes: `A` can pick up, `Q` in log, `R` ready to turn in, `C` completed, `P` missing prerequisite,
    `L` level too low, `F` faction/class, `X` exclusive quest done, `I` ignored/not offered.
  - Replies list the dungeon's quests (`Data.quests[q].d == area`), mapped from `QuestTracker:GetStatus`.
- **Receiving:** only from current group members (`UnitInParty`/`UnitInRaid` by name, own messages ignored);
  replies only for the latest nonce; qids must be quests of that dungeon; unknown codes ignored; at most one
  answered request per sender per 2 s.
- **No addon:** after 2 s (`C_Timer.After`), members without a reply get, for each quest the player has in
  the log, `C_QuestLog.IsUnitOnQuest(unit, qid)` (fallback: legacy `IsUnitOnQuest(logIndex, unit)`) ->
  "has it" / "not in their log"; other quests "?".
- **Overview:** collapsible "Party (N)" section (session-remembered like "Completed"), filled from
  `PartyCheck.results[area]`; button "Check party" in the section header row (disabled outside a group:
  "Join a party first."). While waiting: "Asking the party...". Status words use the palette
  (can pick up = available, in log = accepted, ready = ready, completed = completed, blocked reasons = blocked,
  ? = muted).
- **Slash:** `/dqa party [dungeon]` triggers the check and opens the Overview on that dungeon.

## Tests

- Protocol encode/decode round trip, chunking for a dungeon with many quests, malformed messages ignored,
  replies from non-members / stale nonce ignored, request rate limit.
- Two simulated addons via the mock (`SendAddonMessage` loops back to `CHAT_MSG_ADDON` with a sender name):
  request -> reply -> results; timeout -> "no addon" with `IsUnitOnQuest` partial info; hints text.
- Overview section renders; button disabled outside a group; `/dqa party`.

## Left to the builder

Exact layout of the section, nonce generation, chunk size constant.
