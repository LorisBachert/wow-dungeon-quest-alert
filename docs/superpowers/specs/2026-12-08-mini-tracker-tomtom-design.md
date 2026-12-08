# Mini route tracker and TomTom integration - design

Date: 2026-12-08. Builds on the Route Guide (2.1.0) and UI overhaul (2.2.0).

## Intent

While following a route, the player wants a tiny, unobtrusive tracker that only shows the next step,
instead of the full Route window. Clicking it expands to the full window; a button collapses it again.
Players who use TomTom should get the TomTom arrow on the current step automatically.

## Goals

- Mini tracker: one small movable frame showing the current step (icon, step text, "Step X/N", pin button).
- Click the mini tracker -> full Route window opens, mini hides.
- "Collapse" button in the full Route window's title bar -> full window hides, mini tracker shows.
- TomTom: while a route is active (either view shown), each new current step gets a TomTom waypoint;
  our previous TomTom waypoint is removed. Other TomTom waypoints are never touched.

## Non-goals

- Persisting the active route across `/reload` or relog (possible later; would need a re-plan on login).
- Changing route planning, ordering or progress rules.
- A hard dependency on TomTom.

## Anti-goals

- Closing the full window when switching to mini must not end the route or stop progress ticking.
- Must not clear waypoints the player set in TomTom themselves.
- No Lua errors when TomTom is missing or its API differs.

## Approaches

- **A. Separate mini frame sharing `RouteUI.route` (picked).** New small frame; both views read the same
  route; route ends only when the visible view is closed. Full window stays as it is.
- B. Collapse the existing `UIKit.Window` in place: fewer frames, but fiddly re-layout of a window built
  with a title bar and fixed panels; still looks like a window.
- C. Inject into Blizzard's quest watch frame: native look, but fragile on the Forever client and
  untestable in the mocks. Dropped.

## Design

- **State:** `RouteUI.mode = "full" | "mini"`. `RouteUI.route` / `Planner.active` stay set while either
  view is shown. The full window's `OnHide` only ends the route when it is not switching to mini
  (a `switching` flag); the mini frame's close (right-click menu or small [x]) ends the route the same way.
- **Mini frame** (in `RouteUI.lua` or a new `RouteTracker.lua`, built from `UIKit` helpers):
  - Layout: `[step icon] <step text>` on line 1, `Step 3 of 35 · ~21 min left` muted on line 2,
    `UIKit.PinButton` and a small close button on the right. Width ~260, grows in height if the text wraps.
  - Movable (drag), position saved in `settings.routeMini = { point, x, y }`.
  - Tooltip: "Click to expand the route".
  - Done route: shows "All N steps done" in the ready colour.
- **Refresh:** `RouteUI:Refresh()` updates whichever view is shown; the current-step-changed block
  (auto-pin) runs once regardless of the view, and also drives TomTom.
- **Collapse button:** `UIKit.IconButton` in the full window's title bar, tooltip "Collapse to the mini tracker".
- **Open:** `/dqa route` and the Overview "Plan Route" button open the view the player last used this
  session (`RouteUI.mode`, default "full").
- **TomTom helper** (`Utils` or small `TomTomBridge` section):
  - `Available()`: `TomTom and TomTom.AddWaypoint` present.
  - `Set(pos, label)`: removes our previous uid (`TomTom:RemoveWaypoint(uid)`, guarded), then
    `TomTom:AddWaypoint(pos.mapID, pos.mapX, pos.mapY, { title = label, persistent = false, minimap = true, world = true, from = "DungeonQuestAlert" })`, keeps the uid.
  - `Clear()`: removes our uid only. Called when the step has no position, when the route ends, and
    when the option is turned off.
  - Option `settings.routeTomTom` (default true), checkbox in the Options window's route group, shown
    only when TomTom is loaded; independent of `routeAutoPin`.
- **TOC:** `## OptionalDeps: TomTom` so TomTom loads first.

## Tests

- Mock: mini/full switching keeps `Planner.active`; closing the visible view clears it.
- Mock TomTom (`AddWaypoint` returning a uid table, `RemoveWaypoint` recording calls): waypoint set on
  step change, previous one removed, cleared on route end / no position / option off, nothing called
  when TomTom is absent.
- In-game check: mini frame look, dragging, TomTom arrow on the Forever client.

## Left to the builder

Exact pixel layout, file split (inside `RouteUI.lua` vs new file), close affordance of the mini frame.
