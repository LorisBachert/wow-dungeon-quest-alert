# Mini Route Tracker and TomTom Integration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a small one-step route tracker that expands into / collapses from the full Route window, and set a TomTom waypoint on the current route step when TomTom is installed.

**Architecture:** `RouteUI` gets a second view (`RouteUI.mini`) and a mode (`"full"`/`"mini"`); both views read `RouteUI.route`. Ending a route moves into one `RouteUI:End()`. The existing "current step changed" block becomes `RouteUI:Navigate(step)`, which drives both the built-in map pin and a new `Utils.TomTom` bridge.

**Tech Stack:** Lua 5.1, WoW: Forever client API (Interface 16001), tests in Lua via `lupa` (`python -I tests/run_tests.py`).

**Spec:** `docs/superpowers/specs/2026-12-08-mini-tracker-tomtom-design.md`

## Global Constraints

- Lua 5.1 only: no `goto`, `//`, bit operators; no `~` in `--[[ ]]` comments.
- Guard every possibly-missing API (`if TomTom and TomTom.AddWaypoint then`), call TomTom through `pcall`.
- No Unicode glyphs in UI text (inline textures or ASCII; `·` = `"\194\183"` / `K.DOT` is fine).
- Build UI from `UIKit` helpers; every button has a tooltip (`UIKit.SetTooltip`).
- Titles/labels in normal case; palette from `UIKit.COLOR`.
- Never remove TomTom waypoints the addon did not create.
- Route order still changes only on Recalculate; no persistence across `/reload`.
- Commit only with the user's go-ahead per task batch (CLAUDE.md: commit when asked; the user approved this plan's commits by approving execution). Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. Hiding the full window as part of Collapse (its `OnHide` fires in the real client) must not end the route - test M3.
2. Escape / X on the full window still ends the route and clears our TomTom waypoint - test M5.
3. Hiding the whole UI (Alt-Z fires `OnHide` on the mini frame) must not end the route: the mini frame ends it only via its close button, never from `OnHide` - test M6.
4. TomTom present but erroring or returning nil uid: no Lua error, no stale uid - test T5.
5. Re-opening a route (`/dqa route`, Overview, minimap shift-click) while in mini mode shows the mini tracker, not both views - test M7.

---

### Task 1: TomTom bridge in `Utils`

**Files:**
- Modify: `DungeonQuestAlert/Utils.lua` (append after `Utils.SetWaypoint`)
- Modify: `DungeonQuestAlert/DungeonQuestAlert.toc` (add `## OptionalDeps: TomTom` after `## SavedVariablesPerCharacter`)
- Test: `tests/route_scenarios.lua` (new block at the end, before the file's final return/summary)

**Interfaces:**
- Produces:
  - `Utils.TomTom.Available() -> boolean` - `TomTom` global with `AddWaypoint` and `RemoveWaypoint` functions.
  - `Utils.TomTom.Set(pos, label) -> boolean` - removes our previous waypoint, then `TomTom:AddWaypoint(pos.mapID, pos.mapX, pos.mapY, { title = label, persistent = false, minimap = true, world = true, from = "DungeonQuestAlert" })`; stores the returned uid in `Utils.TomTom.uid`. Returns false (no call) when unavailable or `pos`/`pos.mapID` missing.
  - `Utils.TomTom.Clear()` - `TomTom:RemoveWaypoint(uid)` for our stored uid only, then `uid = nil`. No-op without a uid or without TomTom.
  - Both TomTom calls wrapped in `pcall`; on failure `uid` ends as nil.

- [ ] **Step 1: Write the failing tests** (mock TomTom; restore `TomTom = nil` at the end of the block)

```lua
do
  local U = DQA.Utils
  local calls = { add = {}, remove = {} }
  local n = 0
  TomTom = {
    AddWaypoint = function(self, m, x, y, o) n = n + 1; local uid = { id = n }
      table.insert(calls.add, { m = m, x = x, y = y, o = o, uid = uid }); return uid end,
    RemoveWaypoint = function(self, uid) table.insert(calls.remove, uid) end,
  }
  local p1 = { mapID = 1436, mapX = 0.5, mapY = 0.4 }
  local p2 = { mapID = 1436, mapX = 0.6, mapY = 0.3 }
  check("T1 TomTom available", U.TomTom.Available() == true)
  U.TomTom.Set(p1, "Pick up A")
  check("T2 Set adds a waypoint with title", #calls.add == 1 and calls.add[1].m == 1436 and calls.add[1].x == 0.5
    and calls.add[1].o.title == "Pick up A" and calls.add[1].o.from == "DungeonQuestAlert")
  U.TomTom.Set(p2, "Turn in A")
  check("T3 Set removes only our previous waypoint", #calls.remove == 1 and calls.remove[1] == calls.add[1].uid)
  U.TomTom.Clear()
  check("T4 Clear removes our waypoint; second Clear is a no-op",
    #calls.remove == 2 and calls.remove[2] == calls.add[2].uid and (U.TomTom.Clear() or true) and #calls.remove == 2)
  TomTom.AddWaypoint = function() error("boom") end
  check("T5 TomTom error is swallowed", pcall(U.TomTom.Set, p1, "x") and U.TomTom.uid == nil)
  check("T6 Set without mapID does nothing", U.TomTom.Set({}, "x") == false)
  TomTom = nil
  check("T7 not available without TomTom; Set/Clear safe",
    U.TomTom.Available() == false and U.TomTom.Set(p1, "x") == false and pcall(U.TomTom.Clear))
end
```

- [ ] **Step 2:** Run `python -I tests/run_tests.py` - expected: T1..T7 FAIL (`Utils.TomTom` is nil).
- [ ] **Step 3:** Implement `Utils.TomTom` as specified in Interfaces; add the TOC line.
- [ ] **Step 4:** Run `python -I tests/run_tests.py` - expected: all checks pass.
- [ ] **Step 5:** Commit `Add TomTom waypoint bridge`.

---

### Task 2: Mini tracker, view switching and navigation

**Files:**
- Modify: `DungeonQuestAlert/RouteUI.lua` (header comment sketch, `Create`, `Refresh`, `Open`, new functions)
- Modify: `DungeonQuestAlert/Config.lua` (`DEFAULTS`: `routeTomTom = true`)
- Modify: `tests/wow_mock.lua` (`FrameMT.Hide` fires `OnHide` when the frame was shown)
- Modify: `tests/route_scenarios.lua:777`, `tests/scenarios.lua:213`, `tests/scenarios.lua:370` (helpers call only `Hide()`; the mock now fires `OnHide`)
- Test: `tests/route_scenarios.lua` (new block after the U9 auto-pin block)

**Interfaces:**
- Consumes: `Utils.TomTom.Set/Clear/Available` (Task 1), `Utils.SetWaypoint`, `Planner:CurrentIndex(route)`, `UIKit.Window/IconButton/PinButton/SetTooltip/Paint`.
- Produces:
  - `RouteUI.mode` - `"full"` (default) or `"mini"`; session only.
  - `RouteUI:CreateMini() -> frame` - stored in `RouteUI.mini`. Fields: `mini.text` (step icon + step text), `mini.progress` (muted "Step X of N · ~M min left", or "All N steps done" in `ready`), `mini.pin` (`UIKit.PinButton`, `entry`/`label` = current step), `mini.close` (`UIKit.IconButton`, tooltip "Close route" / "Stop following this route."). Width 260, movable by drag (left button), clamped to screen; whole frame clickable: `OnMouseUp` with LeftButton and no drag -> `RouteUI:Expand()`; tooltip "Route: <dungeon>" / "Click to expand the route.". Position saved on drag stop into `DQA.settings.routeMiniPos = { point, relPoint, x, y }` and restored on create (default `"TOP", UIParent, "TOP", 0, -180`).
  - `RouteUI:Collapse()` - sets `RouteUI.switching = true`, hides `frame`, clears the flag, shows `mini`, `mode = "mini"`, `Refresh()`.
  - `RouteUI:Expand()` - hides `mini`, shows `frame` (Create if needed), `mode = "full"`, `Refresh()`.
  - `RouteUI:End()` - `Planner.active = nil` if it is `RouteUI.route`; `route = nil`; `lastStep = nil`; `Utils.TomTom.Clear()`; hides `mini`. Called from the full window's `OnHide` unless `RouteUI.switching`, and from `mini.close`. The mini frame has **no** `OnHide` that ends the route.
  - `RouteUI:Navigate(step)` - replaces the inline block at `RouteUI.lua:297-302`: built-in pin per `settings.routeAutoPin` (unchanged behaviour), plus `settings.routeTomTom`: `step.pos.mapID` -> `Utils.TomTom.Set(step.pos, step.text)`, else `Utils.TomTom.Clear()`.
  - `RouteUI:Refresh()` - refreshes the full window if shown (existing code), the mini frame if shown; the "current step changed -> scroll + Navigate" block runs once whichever view is shown (scroll only when the full window is shown).
  - `RouteUI:Open(area)` - plans as before, then shows `mini` if `mode == "mini"`, else `frame`; never both.
  - Full window: `f.collapse` = `UIKit.IconButton` in the title bar left of the close X (`TOPRIGHT, -26, -2`, size 16; texture `Interface\\Buttons\\UI-MinusButton-Up`, fallback text "-"; in-game check), tooltip "Collapse" / "Shrink the route to a small tracker that shows only the next step."
- Defaults in `Config.DEFAULTS`: `routeTomTom = true` (comment: "route: TomTom arrow on the current step, if TomTom is loaded"). `routeMiniPos` has no default (nil = default anchor).

- [ ] **Step 1: Mock change.** `FrameMT.Hide`: if `self._shown` then set false and call `OnHide` script if set; else just set false. Update the three test helpers to call only `Hide()`. Run `python -I tests/run_tests.py` - expected: all existing checks still pass.

- [ ] **Step 2: Write the failing tests** (new block; reuse `MOCK.player` from the U-block, re-open the route first; use a mocked `TomTom` as in Task 1 and restore `TomTom = nil`, `UI.mode = "full"` at the end)

```lua
-- M1 Collapse shows mini, hides full, route stays active
SlashCmdList.DUNGEONQUESTALERT("route deadmines")
local r = UI.route
UI:Collapse()
check("M1 collapse: mini shown, full hidden", UI.mini:IsShown() and not UI.frame:IsShown() and UI.mode == "mini")
-- M2 mini shows the current step
local cur = Planner:CurrentIndex(r)
check("M2 mini text = current step", UI.mini.text._text:find(r.steps[cur].text, 1, true) ~= nil
  and UI.mini.progress._text:find("^Step " .. cur .. " of " .. #r.steps) ~= nil)
check("M3 route still active after collapse", Planner.active == r and UI.route == r)
-- M4 progress updates the mini view
r.steps[cur].done = true; UI:Refresh()
local cur2 = Planner:CurrentIndex(r)
check("M4 mini follows progress", UI.mini.progress._text:find("^Step " .. cur2 .. " ") ~= nil)
-- M7 re-open while mini: mini only
SlashCmdList.DUNGEONQUESTALERT("route deadmines")
check("M7 reopen in mini mode shows only mini", UI.mini:IsShown() and not UI.frame:IsShown())
-- M6 hiding the mini frame (Alt-Z) does not end the route
UI.mini:Hide(); check("M6 mini OnHide keeps route", Planner.active ~= nil); UI.mini:Show()
-- Expand
UI:Expand()
check("M8 expand: full shown, mini hidden", UI.frame:IsShown() and not UI.mini:IsShown() and UI.mode == "full")
-- TomTom follows the current step; closing ends the route and clears our waypoint
-- (mock TomTom as in Task 1; advance one step with a position)
check("M9 TomTom waypoint on step change", <last add call matches new current step's pos and title>)
S.routeTomTom = false; <advance>; check("M10 no TomTom call when disabled", <no new add>); S.routeTomTom = true
UI.frame:Hide()
check("M5 closing the full window ends the route and clears our TomTom waypoint",
  Planner.active == nil and UI.route == nil and <last remove == last add uid>)
-- mini close button
SlashCmdList.DUNGEONQUESTALERT("route deadmines"); UI:Collapse()
UI.mini.close._scripts.OnClick(UI.mini.close)
check("M11 mini close ends the route", Planner.active == nil and not UI.mini:IsShown())
check("M12 collapse button has a tooltip", UI.frame.collapse ~= nil)  -- SetTooltip registers OnEnter
check("M13 routeTomTom defaults to on", DQA.Config.DEFAULTS.routeTomTom == true)
```

Fill the `<...>` placeholders using the same "advance until next step has a position" loop as U9b.

- [ ] **Step 3:** Run tests - expected: M-checks FAIL (`Collapse` nil).
- [ ] **Step 4:** Implement the Interfaces above in `RouteUI.lua`; update the header comment with a mini-tracker sketch:

```
    +--------------------------------------------+
    | (icon) Pick up The Defias Brotherhood [pin][x] |
    |        Step 3 of 35 · ~21 min left             |
    +--------------------------------------------+
```

  Backdrop via `UIKit.Panel`-style frame (`BackdropTemplate`), strata `MEDIUM`. Add `routeTomTom` to `Config.DEFAULTS`.
- [ ] **Step 5:** Run `python -I tests/run_tests.py` - expected: all checks pass.
- [ ] **Step 6:** Commit `Add mini route tracker with collapse/expand and TomTom navigation`.

---

### Task 3: Option, docs and version

**Files:**
- Modify: `DungeonQuestAlert/Config.lua` (layout sketch comment, `WIN_H` 400 -> 460, new "Route" section at the end of the right column)
- Modify: `DungeonQuestAlert/DungeonQuestAlert.toc` (`## Version: 2.3.0`)
- Modify: `README.md` (mini tracker + TomTom paragraph), `CLAUDE.md` (UI rules: mini tracker, `Navigate`, `End`, `Utils.TomTom`, `routeTomTom`, `routeMiniPos`, test counts, in-game checks: mini frame look/drag, collapse icon, TomTom arrow)
- Test: `tests/scenarios.lua` or `tests/route_scenarios.lua` (Config block)

**Interfaces:**
- Consumes: `Config` `Check(col, label, key, tip, get, set)`, `Utils.TomTom`, `RouteUI:Navigate`.
- Produces: options "Route" section with
  - `Check(right, "Auto-pin next step", "routeAutoPin", "Whenever the current route step changes, move the map pin to it.")`
  - `Check(right, "Use TomTom arrow", "routeTomTom", "Put a TomTom waypoint on the current route step. Needs the TomTom addon.", nil, set)` where `set(v)` saves the setting, calls `Utils.TomTom.Clear()` when false, and `RouteUI:Navigate(current step)` when true and a route is active.
  - When `Utils.TomTom.Available()` is false the TomTom checkbox is disabled on `Config:Refresh()` and its tooltip text reads "TomTom is not loaded." (disabled-buttons-explain-why rule; this replaces "shown only when loaded" from the spec so the layout stays fixed - builder's call).

- [ ] **Step 1: Write the failing tests**

```lua
check("O1 options have the TomTom checkbox", DQA.Config.checkButtons.routeTomTom ~= nil)
-- with TomTom absent the checkbox is disabled
TomTom = nil; DQA.Config:Refresh()
check("O2 TomTom checkbox disabled without TomTom", not DQA.Config.checkButtons.routeTomTom:IsEnabled())
-- turning it off clears our waypoint (mock TomTom with a stored uid)
check("O3 unchecking clears our TomTom waypoint", <remove called with our uid>)
```

- [ ] **Step 2:** Run tests - expected: O-checks FAIL.
- [ ] **Step 3:** Implement the section, disabled state, `WIN_H`, version bump, docs.
- [ ] **Step 4:** Run `python -I tests/run_tests.py` - expected: all checks pass; update the check counts in `CLAUDE.md` to the printed totals.
- [ ] **Step 5:** Commit `Add TomTom option, docs and bump to 2.3.0` (include the spec and plan files if not yet committed).
