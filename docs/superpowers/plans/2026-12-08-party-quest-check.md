# Party Quest Check Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On request, ask the party for their status on a dungeon's quests (addon messages; partial game info for members without the addon) and show it in the Overview with share hints.

**Architecture:** New module `PartyCheck.lua`: protocol encode/decode (pure), transport (guarded `C_ChatInfo`), request/response with a 2 s timeout, results per dungeon. Overview renders a "Party" section from `PartyCheck.results[area]`.

**Tech Stack:** Lua 5.1, WoW: Forever client API, `python -I tests/run_tests.py`.

**Spec:** `docs/superpowers/specs/2026-12-08-party-quest-check-design.md`

## Global Constraints

- Lua 5.1; no `~` in block comments; guard every API; no Unicode glyphs; palette; tooltips everywhere.
- Messages ASCII, <= 250 bytes; prefix `DQAP`; protocol version `1`.
- Incoming messages untrusted: strict parsing, group members only, latest nonce only, dungeon's quests only, 2 s per-sender request limit.
- Nothing is sent unless the player clicks / types the command.
- Commit per task, messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. Malformed / hostile messages (wrong field counts, huge numbers, unknown codes, non-dungeon qids, other dungeon's area): ignored without error - test Y5.
2. A reply from someone not in the group, or for an old nonce: ignored - test Y6.
3. Not in a group / API missing: no send, clear message, no error - test Y8.
4. A dungeon with many quests: reply split into parts that each fit 250 bytes and reassemble - test Y3.
5. Realm-suffixed sender names ("Sam-Realm") match party member "Sam" - test Y7.

---

### Task 1: PartyCheck protocol, transport and results

**Files:**
- Create: `DungeonQuestAlert/PartyCheck.lua`; TOC after `DungeonChecklist.lua`
- Modify: `tests/wow_mock.lua` (`C_ChatInfo` with `RegisterAddonMessagePrefix`, `SendAddonMessage` recording to `MOCK.sent`; `IsInGroup`, `IsInRaid`, `GetNumGroupMembers` from `MOCK.party = { "Sam", "Alex" }` mapped to `party1..n`; `UnitName("partyN")`; `C_QuestLog.IsUnitOnQuest(unit, qid)` from `MOCK.unitQuests[name][qid]`)
- Test: `tests/route_scenarios.lua` (new "Party check" block)

**Interfaces:**
- Produces:
  - `PartyCheck.CODES` = `{ AVAILABLE = "A", ACCEPTED = "Q", READY = "R", COMPLETED = "C", PREREQ = "P", LEVEL = "L", FACTION = "F", CLASS = "F", EXCLUSIVE = "X", IGNORED = "I", NOT_OFFERED = "I" }` (status -> code); `PartyCheck.CODE_TEXT[code] = { colorName, text }`.
  - `PartyCheck:EncodeReply(area, nonce, level) -> { msg... }` (each <= 250 bytes, `1|S|area|nonce|i/n|level|qidC,...`).
  - `PartyCheck:Decode(msg) -> table|nil` (`{ kind = "R", area, nonce }` or `{ kind = "S", area, nonce, part, parts, level, codes = { [qid] = code } }`), nil for anything malformed.
  - `PartyCheck:Members() -> { { name, unit } }` (group members other than the player).
  - `PartyCheck:Request(area) -> ok, err` (err: "not in a group" / "no addon messages"); sets `results[area] = { nonce, pending = true, players = { [name] = { unit, codes = {}, level, addon = false } } }`; sends `1|R|area|nonce`; schedules `Finish(area, nonce)` after 2 s.
  - `PartyCheck:OnAddonMessage(event, prefix, msg, channel, sender)`: request from a member -> reply (rate-limited); reply from a member for the current nonce -> merge codes, `addon = true`, `level`; `Overview:Refresh` if shown.
  - `PartyCheck:Finish(area, nonce)`: `pending = false`; for members with `addon == false`: for each quest the player has in the log, `codes[qid] = "q"` (has it) or `"n"` (not in their log) via `IsUnitOnQuest`; Overview refresh.
  - `PartyCheck:Hints(area) -> { string }`: "<name> can pick up <quest> - you have it: share it" (member `A`, you `Q`/`R`), "<name> is missing a prerequisite for <quest>" (member `P`).

- [ ] Step 1: Failing tests Y1 encode/decode round trip; Y2 request sends `1|R|1581|<nonce>` to PARTY; Y3 chunking: fake area with 60 quests -> every msg <= 250 and decode/merge restores all 60; Y4 reply merged -> Sam `addon`, codes; Y5 malformed list (`"1|S|1581"`, `"2|R|1581|x"`, `"1|S|1581|n|1/1|20|999999A"`, `"1|S|1581|n|1/1|20|166Z"`, very long string) -> no error, nothing merged; Y6 non-member / stale nonce ignored; Y7 "Sam-Realm" accepted; Y8 not in group -> `false, "not in a group"`, nothing sent; Y9 timeout: Alex without addon -> `q`/`n` for quests in your log via `IsUnitOnQuest`; Y10 responder: request from Sam -> reply sent; second within 2 s ignored; Y11 hints text.
- [ ] Step 2: Run - FAIL. Step 3: implement. Step 4: run - PASS. Step 5: commit `Add party quest check protocol`.

---

### Task 2: Overview Party section, /dqa party, docs

**Files:** `DungeonQuestAlert/Overview.lua` (Party section at the end of `RenderDetail`), `Core.lua` (`/dqa party [dungeon]` + help), TOC 2.7.0, `README.md`, `CLAUDE.md`; test block in `tests/route_scenarios.lua`.

**Interfaces:**
- Consumes: Task 1 `results`, `Request`, `Hints`, `CODE_TEXT`, `Members`.
- Produces: Overview section key `party` (collapsed state in `Overview.collapsed`, default open), header "Party (N)"; first line clickable "Check party" (`onClick` -> `Request(area)`; tooltip; when not in a group the line reads "Check party - join a party first" muted and only prints); while pending "Asking the party..."; per quest: title line + sub "You: in log · Sam: can pick up · Alex: ? (no addon)"; hints lines in the ready colour. `/dqa party [dungeon]`: dungeon name or the Overview's selection; opens the Overview on it and requests.

- [ ] Step 1: Failing tests Z1 section shows "Check party" line; Z2 click sends a request; Z3 after replies + Finish the lines show Sam/Alex statuses and a share hint; Z4 not in a group -> "join a party first"; Z5 `/dqa party deadmines`.
- [ ] Step 2: FAIL. Step 3: implement + docs (README feature/command, CLAUDE.md layout row + rules + counts + in-game checks: addon messages on Forever, `IsUnitOnQuest`, share via quest log). Step 4: PASS. Step 5: commit `Add party quest check to the Dungeon Overview (2.7.0)`.
