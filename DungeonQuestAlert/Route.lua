--[[
  DungeonQuestAlert - Route.lua
  Route controller (no frames): the active route, planning / recalculating / ending it, progress, the map pin
  and the TomTom waypoint. Views (Route page, tracker) listen through Route:OnChange.

  The order is only recomputed by Recalculate; progress (done / current step) updates live through
  Planner:RefreshActive, which calls Route:Refresh.
  Time left = sum of the `cost` of the steps not done yet that carry the travel time from the previous
  stop (pickup / objective / handin / enter; their cost already includes the travel legs before them),
  so it equals route.seconds before any progress; done legs are subtracted from the next timed step.
]]

local _, ns = ...
local DQA = ns
local Route = DQA:RegisterModule("Route", {})

Route.listeners = {}

-- Inline textures: the check mark / triangle glyphs are missing from WoW's default fonts.
Route.CHECK = "|TInterface\\Buttons\\UI-CheckBox-Check:14|t"
Route.CURRENT = "|TInterface\\ChatFrame\\ChatFrameExpandArrow:14|t"

-- Step kind -> icon. Textures that are not part of the Classic Era UI art are "in-game check".
Route.STEP_ICON = {
  pickup    = { "Interface\\GossipFrame\\AvailableQuestIcon" },           -- gossip "!" (Classic UI art)
  handin    = { "Interface\\GossipFrame\\ActiveQuestIcon" },              -- gossip "?" (Classic UI art)
  objective = { "Interface\\Icons\\INV_Sword_04", true },                 -- vanilla sword icon; in-game check
  run       = { "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" },   -- skull (Classic UI art)
  enter     = { "Interface\\Icons\\Spell_Arcane_PortalIronForge", true }, -- vanilla portal icon; in-game check
  walk      = { "Interface\\Icons\\Ability_Rogue_Sprint", true },         -- vanilla Sprint icon; in-game check
  fly       = { "Interface\\TaxiFrame\\UI-Taxi-Icon-Green" },             -- flight master map node (Classic UI art)
  boat      = { "Interface\\Icons\\INV_Misc_Spyglass_02", true },         -- vanilla spyglass icon; in-game check
  zeppelin  = { "Interface\\Icons\\INV_Misc_Spyglass_02", true },         -- same as boat; in-game check
  tram      = { "Interface\\Icons\\INV_Misc_Gear_01", true },             -- vanilla gear icon; in-game check
  hearth    = { "Interface\\Icons\\INV_Misc_Rune_01", true },             -- Hearthstone item icon; in-game check
}

-- Steps whose cost is the travel time from the previous stop (legs included).
Route.TIMED = { pickup = true, objective = true, handin = true, enter = true }

function Route:StepIcon(kind)
  local K, t = DQA.UIKit, self.STEP_ICON[kind]
  if not t then return "" end
  if t[2] then return K.IconTex(t[1], 14) end
  return K.Tex(t[1], 14)
end

-- "Route: <dungeon>" or "Turn in: <dungeon>".
function Route:Title(route)
  return (route.turnIn and "Turn in: " or "Route: ") .. DQA.Database:GetDungeonName(route.area)
end

-- fn(route, current, changed) after every change; route nil when the route ended.
function Route:OnChange(fn)
  self.listeners[#self.listeners + 1] = fn
end

local function Fire(route, current, changed)
  for _, fn in ipairs(Route.listeners) do DQA:SafeCall("Route", fn, route, current, changed) end
end

function Route:CurrentIndex()
  return self.route and DQA.Planner:CurrentIndex(self.route) or nil
end

-- Seconds left: see the file header.
function Route:RemainingSeconds(route)
  local sum, doneLegs = 0, 0
  for _, s in ipairs(route.steps) do
    if self.TIMED[s.kind] then
      if not s.done and s.cost then sum = sum + math.max(0, s.cost - doneLegs) end
      doneLegs = 0
    elseif s.done and s.cost and s.kind ~= "run" then
      doneLegs = doneLegs + s.cost
    end
  end
  return sum
end

-- "Step X of N · ~M min left" / all done / nothing to do.
function Route:ProgressText(route, current)
  local K = DQA.UIKit
  local total = #route.steps
  if current then
    local text = string.format("Step %d of %d", current, total)
    local left = self:RemainingSeconds(route)
    if route.seconds and route.seconds < 24 * 3600 and left > 0 then
      text = text .. string.format(K.DOT .. "~%d min left", math.ceil(left / 60))
    end
    return text
  elseif total > 0 then
    return K.Paint("ready", "All " .. total .. " steps done")
  end
  return K.Paint("muted", "Nothing to do for this dungeon")
end

-- Map pin on the current step. quiet: no chat output (auto-pin).
function Route:PinCurrent(quiet)
  local i = self:CurrentIndex()
  local s = i and self.route.steps[i]
  if s and s.pos and s.pos.mapID then
    return DQA.Utils.SetWaypoint(s.pos, s.text, quiet)
  end
  if not quiet then DQA:Print("The current step has no map position.") end
  return false
end

-- Opens the world map on the current step (tracker shift-click / right-click).
function Route:ShowCurrentOnMap()
  local i = self.route and self:CurrentIndex()
  local s = i and self.route.steps[i]
  if s and s.pos and s.pos.mapID then return DQA.Utils.ShowOnMap(s.pos, s.text) end
  DQA:Print("The current step has no map position.")
  return false
end

-- "Show on map" moved the map pin: put it back on the current step (auto-pin only) once the map is closed.
function Route:RestorePin()
  if not (self.route and DQA.settings.routeAutoPin) then return end
  local i = self:CurrentIndex()
  self:Navigate(i and self.route.steps[i] or nil)
end

-- Moves the map pin (settings.routeAutoPin) and our TomTom waypoint (settings.routeTomTom) to a step.
-- A step without a position clears them, so no pin is left on a step that is done.
function Route:Navigate(step)
  local S = DQA.settings
  local pos = step and step.pos
  local has = pos and pos.mapID and true or false
  if S.routeAutoPin then
    if has then
      DQA.Utils.SetWaypoint(pos, step.text, true)
    elseif C_Map and C_Map.ClearUserWaypoint then
      C_Map.ClearUserWaypoint()
    end
  end
  if S.routeTomTom and has then
    DQA.Utils.TomTom.Set(pos, step.text)
  else
    DQA.Utils.TomTom.Clear()
  end
end

-- Progress changed (or a new route): move pin / TomTom when the current step changed, then tell the views.
function Route:Refresh()
  local route = self.route
  if not route then return end
  local current = DQA.Planner:CurrentIndex(route)
  local step = current and route.steps[current] or nil
  local changed = step ~= self.lastStep
  if changed then
    self.lastStep = step
    self:Navigate(step)
  end
  Fire(route, current, changed)
end

-- Plans the route; returns false (after telling the player) when there is no start position.
-- turnIn: a turn-in route (Planner turnIn mode) instead of the collect route.
function Route:Replan(area, turnIn)
  local route = DQA.Planner:Plan(area, { includeOthers = DQA.settings.routeOthers and true or false,
    turnIn = turnIn and true or nil })
  if route.noStart then
    DQA:Print(route.warnings[1])
    return false
  end
  self.area, self.turnIn = area, turnIn and true or false
  self.route = route
  DQA.Planner.active = route
  DQA.Planner:UpdateProgress(route, DQA.NPCScanner:GetPlayerWorldPosition())
  return true
end

function Route:Recalculate()
  if not self.area then return end
  if self:Replan(self.area, self.turnIn) then self:Refresh() end
end

-- Plans and activates a route; returns true on success. show: also open the Route tab (a player action).
function Route:Open(area, turnIn, show)
  if not area then return false end
  if not self:Replan(area, turnIn) then return false end
  self.lastStep = nil   -- a new route: pin / TomTom to its current step
  self.pendingRestore = nil
  self:Save()
  self:Refresh()
  if show and DQA.MainWindow then DQA.MainWindow:Show("route") end
  return true
end

------------------------------------------------------------------------
-- Persistence: the open route survives /reload and logout (per character, DungeonQuestAlertCharDB.route).
-- Only { area, turnIn, auto } is saved; the route is planned again from where the player is after login,
-- so finished quests simply drop out of it.
------------------------------------------------------------------------

function Route:Save()
  local c = DQA.charDB
  if not c then return end
  local r = self.route
  c.route = r and { area = self.area, turnIn = self.turnIn or nil, auto = r.auto or nil } or nil
end

function Route:OnLogin()
  local saved = DQA.charDB and DQA.charDB.route
  if type(saved) == "table" and type(saved.area) == "number" and DQA.Data.dungeons[saved.area] then
    self.pendingRestore = { area = saved.area, turnIn = saved.turnIn and true or false, auto = saved.auto }
  elseif DQA.charDB then
    DQA.charDB.route = nil
  end
end

-- Retried from NPCScanner:Tick until it succeeds: waits for a map position and for being outside an
-- instance (an automatic turn-in route is dropped instead: entering a dungeon would have ended it).
-- A route opened in the meantime wins.
function Route:TryRestore()
  local p = self.pendingRestore
  if not p then return end
  if self.route then self.pendingRestore = nil return end
  if DQA.DungeonChecklist and DQA.DungeonChecklist:CurrentArea() then
    if p.auto then
      self.pendingRestore = nil
      if DQA.charDB then DQA.charDB.route = nil end
    end
    return
  end
  if not DQA.NPCScanner:GetPlayerWorldPosition() then return end
  self.pendingRestore = nil
  if self:Open(p.area, p.turnIn) then
    if p.auto then
      self.route.auto = true
      self:Save()
    end
    DQA:Print("Route restored: " .. self:Title(self.route) .. " (re-planned from here).")
  elseif DQA.charDB then
    DQA.charDB.route = nil
  end
end

-- Ends the route: progress ticking stops, our TomTom waypoint is removed, views are told (route nil).
function Route:End()
  if DQA.Planner.active == self.route then DQA.Planner.active = nil end
  self.route, self.lastStep, self.pendingRestore = nil, nil, nil
  if DQA.charDB then DQA.charDB.route = nil end
  DQA.Utils.TomTom.Clear()
  Fire(nil, nil, true)
end
