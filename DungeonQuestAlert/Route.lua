--[[
  DungeonQuestAlert - Route.lua
  Route controller (no frames): the active route, planning / recalculating / ending it, progress, the map pin
  and the TomTom waypoint. Views (Route page, tracker) listen through Route:OnChange.

  The order is only recomputed by Recalculate; progress (done / current step) updates live through
  Planner:RefreshActive, which calls Route:Refresh.
  Time left = sum of the `cost` of the steps not done yet that carry the travel time from the previous
  stop (pickup / objective / handin / enter; their cost already includes the travel legs before them),
  so it equals route.seconds before any progress; done legs are subtracted from the next timed step.
  It is travel time only (shown as "travel"): doing the objectives and the dungeon runs is not estimated.

  More dungeons (Route.with, 3.1.0): AddDungeon / RemoveDungeon plan other dungeons' quests into the open route
  (it still ends at the entrance of Route.area). Skipped quests (Route.skip, 3.1.0): Skip(qid, true) leaves a
  quest and everything that needs it out of this route. Both re-plan the route (like Recalculate), are kept by
  Recalculate and saved with the route, and are reset when another route is opened.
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
  teleport  = { "Interface\\Icons\\Spell_Arcane_TeleportOrgrimmar", true }, -- vanilla mage teleport icon; in-game check
}

-- Steps whose cost is the travel time from the previous stop (legs included).
Route.TIMED = { pickup = true, objective = true, handin = true, enter = true }

-- Mage teleport spell -> its icon (fallback when GetSpellTexture is missing). Vanilla icons; in-game check.
Route.TELEPORT_ICON = {
  [3561] = "Interface\\Icons\\Spell_Arcane_TeleportStormWind",
  [3562] = "Interface\\Icons\\Spell_Arcane_TeleportIronForge",
  [3565] = "Interface\\Icons\\Spell_Arcane_TeleportDarnassus",
  [3567] = "Interface\\Icons\\Spell_Arcane_TeleportOrgrimmar",
  [3563] = "Interface\\Icons\\Spell_Arcane_TeleportUnderCity",
  [3566] = "Interface\\Icons\\Spell_Arcane_TeleportThunderBluff",
}

-- Icon of a shortcut hint: the teleport's own spell icon (per city), else the step kind's icon.
function Route:HintIcon(hint)
  if hint and hint.kind == "teleport" and hint.spell then
    local tex = (GetSpellTexture and GetSpellTexture(hint.spell)) or self.TELEPORT_ICON[hint.spell]
    if tex then return DQA.UIKit.IconTex(tex, 14) end
  end
  return self:StepIcon(hint and hint.kind)
end

-- Icon of a route step: a teleport step shows its own city's teleport icon.
function Route:StepIconOf(step)
  if step and step.kind == "teleport" and step.spell then return self:HintIcon(step) end
  return self:StepIcon(step and step.kind)
end

function Route:StepIcon(kind)
  local K, t = DQA.UIKit, self.STEP_ICON[kind]
  if not t then return "" end
  if t[2] then return K.IconTex(t[1], 14) end
  return K.Tex(t[1], 14)
end

Route.with = {}   -- more dungeons planned into the route: { area... }
Route.skip = {}   -- quests skipped on this route: { [qid] = true }

-- "The Deadmines", "The Deadmines + The Stockade", "The Deadmines + 2 more".
function Route:DungeonNames(route)
  local DB = DQA.Database
  local name = DB:GetDungeonName(route.area)
  local with = route.with or {}
  if #with == 1 then return name .. " + " .. DB:GetDungeonName(with[1]) end
  if #with > 1 then return name .. " + " .. #with .. " more" end
  return name
end

-- Short form for the tracker: "The Deadmines" or "The Deadmines +2".
function Route:ShortName(route)
  local n = #(route.with or {})
  return DQA.Database:GetDungeonName(route.area) .. (n > 0 and (" +" .. n) or "")
end

-- "Route: <dungeon>" or "Turn in: <dungeon>" (with "+ <dungeon>" / "+ N more" for added dungeons).
function Route:Title(route)
  return (route.turnIn and "Turn in: " or "Route: ") .. self:DungeonNames(route)
end

-- Is the area the open route's dungeon or one of the dungeons added to it?
function Route:Includes(area)
  if not (self.route and area) then return false end
  if self.area == area then return true end
  for _, w in ipairs(self.with) do
    if w == area then return true end
  end
  return false
end

-- fn(route, current, changed) after every change; route nil when the route ended.
function Route:OnChange(fn)
  self.listeners[#self.listeners + 1] = fn
end

local function Fire(route, current, changed)
  for _, fn in ipairs(Route.listeners) do DQA:SafeCall("Route", fn, route, current, changed) end
end

-- The open route's pick-up step for one of these quests that is not done yet: index, step (nil when none).
function Route:PickupStep(questIDs)
  if not (self.route and questIDs) then return nil end
  local want = {}
  for _, q in ipairs(questIDs) do want[q] = true end
  for i, s in ipairs(self.route.steps) do
    if s.kind == "pickup" and not s.done and s.qid and want[s.qid] then return i, s end
  end
  return nil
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

-- "Step X of N · ~M min travel left" / all done / nothing to do. Travel time only: the time spent on
-- objectives, pick-ups, hand-ins and dungeon runs is not estimated.
function Route:ProgressText(route, current)
  local K = DQA.UIKit
  local total = #route.steps
  if current then
    local text = string.format("Step %d of %d", current, total)
    local left = self:RemainingSeconds(route)
    if route.seconds and route.seconds < 24 * 3600 and left > 0 then
      text = text .. string.format(K.DOT .. "~%d min travel left", math.ceil(left / 60))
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
    turnIn = turnIn and true or nil, with = self.with, skip = self.skip })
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
-- keep: { with, skip } to plan with (a restored route); otherwise a new route starts without added dungeons
-- and skipped quests.
function Route:Open(area, turnIn, show, keep)
  if not area then return false end
  local oldWith, oldSkip = self.with, self.skip
  self.with, self.skip = (keep and keep.with) or {}, (keep and keep.skip) or {}
  if not self:Replan(area, turnIn) then
    self.with, self.skip = oldWith, oldSkip
    return false
  end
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
  if not r then c.route = nil return end
  local skip = {}
  for qid in pairs(self.skip) do skip[#skip + 1] = qid end
  table.sort(skip)
  local with = {}
  for i, w in ipairs(self.with) do with[i] = w end
  c.route = { area = self.area, turnIn = self.turnIn or nil, auto = r.auto or nil,
    with = #with > 0 and with or nil, skip = #skip > 0 and skip or nil }
end

function Route:OnLogin()
  local saved = DQA.charDB and DQA.charDB.route
  if type(saved) == "table" and type(saved.area) == "number" and DQA.Data.dungeons[saved.area] then
    -- saved data is checked: only known dungeons and numeric quest IDs
    local with, skip = {}, {}
    for _, w in ipairs(type(saved.with) == "table" and saved.with or {}) do
      if type(w) == "number" and DQA.Data.dungeons[w] and w ~= saved.area then with[#with + 1] = w end
    end
    for _, q in ipairs(type(saved.skip) == "table" and saved.skip or {}) do
      if type(q) == "number" then skip[q] = true end
    end
    self.pendingRestore = { area = saved.area, turnIn = saved.turnIn and true or false, auto = saved.auto,
      with = with, skip = skip }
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
  if self:Open(p.area, p.turnIn, false, { with = p.with, skip = p.skip }) then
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
  self.with, self.skip = {}, {}
  if DQA.charDB then DQA.charDB.route = nil end
  DQA.Utils.TomTom.Clear()
  Fire(nil, nil, true)
end

------------------------------------------------------------------------
-- Skipping quests and adding dungeons (both re-plan the open route)
------------------------------------------------------------------------

local function Replanned(self)
  local auto = self.route and self.route.auto
  if self:Replan(self.area, self.turnIn) then
    self.route.auto = auto
    self:Save()
    self:Refresh()
    return true
  end
  return false
end

------------------------------------------------------------------------
-- Off-route jumps: a mage teleport or Hearthstone (the optional shortcut hints), a spirit healer, a summon.
-- The route's legs no longer fit, so it is planned again from the new position (keeps added dungeons,
-- skips and route.auto). A jump onto a step of the route (a boat or zeppelin arriving) is normal progress.
------------------------------------------------------------------------

Route.JUMP_YARDS = 500      -- moved farther than this between two scanner ticks (or another continent)
Route.ON_ROUTE_YARDS = 250  -- landing this close to an open step's position is not off the route

-- Called by the scanner tick with the player's position (nil inside instances / loading screens).
-- Returns true when the route was re-planned.
function Route:CheckJump(pos)
  if not pos then return false end
  local last = self.lastPos
  self.lastPos = pos
  local route = self.route
  if not (route and last) or route.noStart then return false end
  local U = DQA.Utils
  if last.continent == pos.continent and U.Distance(last.x, last.y, pos.x, pos.y) <= self.JUMP_YARDS then
    return false
  end
  for _, s in ipairs(route.steps or {}) do
    if not s.done and s.pos and s.pos.continent == pos.continent
        and U.Distance(s.pos.x, s.pos.y, pos.x, pos.y) <= self.ON_ROUTE_YARDS then
      return false
    end
  end
  if Replanned(self) then
    DQA:Print("Route updated from your new position.")
    return true
  end
  return false
end

-- Flight path (gryphon / wind rider / hippogryph) just landed: plan the route again from the landing spot,
-- so it continues from where the flight really ended. Called by the scanner tick; returns true when re-planned.
function Route:CheckTaxi()
  local on = UnitOnTaxi and DQA.Utils.Readable(UnitOnTaxi("player")) == true
  if on then self.onTaxi = true return false end
  if not self.onTaxi then return false end
  if not self.route or self.route.noStart then self.onTaxi = nil return false end
  if not DQA.NPCScanner:GetPlayerWorldPosition() then return false end   -- no position yet: next tick
  self.onTaxi = nil
  return Replanned(self)
end

-- Skips (skipped = true) or restores a quest on the open route. Returns true when the route was re-planned.
function Route:Skip(qid, skipped)
  if not (self.route and qid) then return false end
  skipped = skipped ~= false
  if (self.skip[qid] and true or false) == skipped then return false end
  self.skip[qid] = skipped or nil
  if not Replanned(self) then
    self.skip[qid] = (not skipped) or nil
    return false
  end
  local name = DQA.Database:GetQuestName(qid)
  if skipped then
    DQA:Print("Skipped " .. name .. " on this route. Find it under Notes > Skipped to add it back.")
  else
    DQA:Print(name .. " is back on the route.")
  end
  return true
end

function Route:IsSkipped(qid)
  return self.skip[qid] and true or false
end

-- Ignores (ignored = true) or un-ignores a dungeon quest (per character, QuestTracker) and re-plans the open
-- route when it includes the quest's dungeon. Returns true when the route was re-planned.
function Route:SetIgnored(qid, ignored)
  if not qid then return false end
  DQA.QuestTracker:SetIgnored(qid, ignored)
  local q = DQA.Database:GetQuest(qid)
  if not (self.route and q and q.d and self:Includes(q.d)) then return false end
  return Replanned(self)
end

-- Why area cannot be added to the open route (nil = it can).
function Route:AddBlocked(area)
  if not self.route then return "Plan a route first, then add more dungeons to it." end
  if self.area == area then return "This dungeon is the route's destination." end
  if self:Includes(area) then return nil end
  if #self.with >= self.MAX_WITH then
    return "A route can include at most " .. self.MAX_WITH .. " more dungeons."
  end
  return nil
end
Route.MAX_WITH = 4

-- Plans another dungeon's quests into the open route (it still ends at the route's own dungeon).
function Route:AddDungeon(area)
  if not area or self:AddBlocked(area) or self:Includes(area) then return false end
  self.with[#self.with + 1] = area
  if Replanned(self) then
    DQA:Print(DQA.Database:GetDungeonName(area) .. " added to the route.")
    return true
  end
  table.remove(self.with)
  return false
end

function Route:RemoveDungeon(area)
  for i, w in ipairs(self.with) do
    if w == area then
      table.remove(self.with, i)
      Replanned(self)
      DQA:Print(DQA.Database:GetDungeonName(area) .. " removed from the route.")
      return true
    end
  end
  return false
end
