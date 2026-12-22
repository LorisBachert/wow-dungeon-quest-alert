--[[
  DungeonQuestAlert - NPCScanner.lua
  Detects nearby dungeon quest givers. The client API does not list nearby NPCs or their
  positions, so detection combines:
    1. Proximity: player world position (C_Map) vs. known giver world positions.
    2. ID recognition: target / mouseover -> UnitGUID -> NPC ID (any client language,
       also inside instances where no map position exists).
    3. Learning: talking to a known giver stores its exact world position.
]]

local _, ns = ...
local DQA = ns
local Scanner = DQA:RegisterModule("NPCScanner", {})

Scanner.inRange = {}    -- giver key -> true while inside the alert radius
Scanner.paused = true

------------------------------------------------------------------------
-- Player position
------------------------------------------------------------------------

-- Returns { continent, x, y (world yards), mapID, mapX, mapY (0..1) } or nil
-- (instances and restricted areas have no map position).
function Scanner:GetPlayerWorldPosition()
  if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
  local mapID = DQA.Utils.Readable(C_Map.GetBestMapForUnit("player"))
  if not mapID then return nil end
  local pos = C_Map.GetPlayerMapPosition(mapID, "player")
  if not pos then return nil end
  local mx, my = pos:GetXY()
  mx, my = DQA.Utils.Readable(mx), DQA.Utils.Readable(my)
  if not mx or not my or (mx == 0 and my == 0) then return nil end
  local continent, wx, wy = DQA.Database.WorldPos(mapID, mx, my)
  if not continent then return nil end
  return { continent = continent, x = wx, y = wy, mapID = mapID, mapX = mx, mapY = my }
end

local function DistanceText(pos, e)
  local U = DQA.Utils
  local d = U.Distance(pos.x, pos.y, e.x, e.y)
  return U.FormatDistance(d, U.Direction(pos.x, pos.y, e.x, e.y)), d
end

------------------------------------------------------------------------
-- 1. Proximity scan
------------------------------------------------------------------------

-- Leaves out quests the open route still picks up: the route leads there, no alert for them
-- (3.7.0 proximity, 3.9.1 also target / mouseover).
function Scanner:OffRoute(quests)
  if not (DQA.Route and DQA.Route.route) then return quests end
  local keep = {}
  for _, qid in ipairs(quests) do
    if not DQA.Route:PickupStep({ qid }) then keep[#keep + 1] = qid end
  end
  return keep
end

function Scanner:Tick()
  local s = DQA.settings
  if self.paused then return end
  -- A pending turn-in route after leaving a dungeon (waits for walking away from the entrance).
  local DC = DQA.DungeonChecklist
  if DC and DC.leftArea then DC:TryTurnIn() end
  if DQA.LootReminder then DQA.LootReminder:Prune() end   -- loot reminders time out
  -- a route saved before /reload or logout (waits for a map position, outside instances)
  if DQA.Route and DQA.Route.pendingRestore then DQA.Route:TryRestore() end
  local pos = self:GetPlayerWorldPosition()
  -- the last spot outside tells a dungeon's wing by its door (3.14.0)
  if DC and pos and not (IsInInstance and IsInInstance()) then DC:NoteOutside(pos) end
  -- teleported / hearthed off the route: plan it again from here
  if DQA.Route then
    DQA.Route:CheckJump(pos)
    DQA.Route:CheckTaxi()   -- a flight path just landed: plan again from the landing spot
  end
  -- Route progress is independent of the alert settings (also runs with alerts disabled).
  if DQA.Planner then DQA.Planner:RefreshActive(pos) end
  -- the tracker's distance to the current step changes while moving
  if DQA.Tracker and DQA.Route and DQA.Route.route then DQA.Tracker:Refresh() end
  if not s.enabled or UnitAffectingCombat("player") then return end
  if not pos then
    if next(self.inRange) then wipe(self.inRange) end
    return
  end
  if DQA.EntranceCheck then DQA.EntranceCheck:Check(pos) end   -- quests left behind at a dungeon entrance

  -- Nearest spawn per giver on this continent.
  local nearest = {}
  for _, e in ipairs(DQA.Database:GetGiversOnContinent(pos.continent)) do
    local d = DQA.Utils.Distance(pos.x, pos.y, e.x, e.y)
    local key = DQA.Database.GiverKey(e.kind, e.id)
    if not nearest[key] or d < nearest[key].d then nearest[key] = { e = e, d = d } end
  end

  local radius = DQA.Config:RadiusYards()   -- yards; smaller in cities (rested areas)
  local leaveRadius = radius * 1.2 + 5     -- hysteresis against flickering at the border
  for key, n in pairs(nearest) do
    if n.d <= radius then
      if not self.inRange[key] then
        local quests = self:OffRoute(DQA.QuestTracker:GetAlertableQuests(n.e.kind, n.e.id))
        if #quests > 0 then
          self.inRange[key] = true
          DQA.AlertManager:Trigger({
            kind = n.e.kind, id = n.e.id, quests = quests, position = n.e,
            distanceText = (DistanceText(pos, n.e)), source = "proximity",
          })
        end
      end
    elseif self.inRange[key] and n.d > leaveRadius then
      self.inRange[key] = nil
    end
  end
end

function Scanner:ResetRangeState()
  wipe(self.inRange)
end

function Scanner:RestartTimer()
  if self.ticker then self.ticker:Cancel() end
  local interval = math.max(0.25, DQA.settings.scanInterval or 1)
  self.ticker = C_Timer.NewTicker(interval, function() DQA:SafeCall("scan", Scanner.Tick, Scanner) end)
end

------------------------------------------------------------------------
-- 2. Target / mouseover recognition by NPC ID
------------------------------------------------------------------------

function Scanner:CheckUnit(unit)
  local s = DQA.settings
  if not s.enabled or not s.detectTarget or self.paused then return end
  if DQA.Utils.Readable(UnitIsPlayer(unit)) ~= false then return end
  local kind, id = DQA.Utils.UnitID(unit)
  if not kind or not DQA.Database:IsGiver(kind, id) then return end
  DQA.Database:RememberGiverName(kind, id, UnitName(unit))
  local quests = self:OffRoute(DQA.QuestTracker:GetAlertableQuests(kind, id))
  if #quests == 0 then return end

  local text, position
  local pos = self:GetPlayerWorldPosition()
  if pos then
    local e, d = DQA.Database:GetNearestSpawn(kind, id, pos)
    if e and d and d <= 100 then
      text = (DistanceText(pos, e))
      position = e
    end
  end
  DQA.AlertManager:Trigger({ kind = kind, id = id, quests = quests, position = position,
                             distanceText = text or "in sight", source = unit })
end

function Scanner:OnTargetChanged() self:CheckUnit("target") end
function Scanner:OnMouseover() self:CheckUnit("mouseover") end

------------------------------------------------------------------------
-- 3. Learning from NPC dialogs
------------------------------------------------------------------------

function Scanner:OnNPCDialog()
  local kind, id = DQA.Utils.UnitID("npc")
  if not kind or not DQA.Database:IsGiver(kind, id) then return end
  DQA.Database:RememberGiverName(kind, id, UnitName("npc"))
  -- Standing next to the giver: no alert needed for it now.
  local key = DQA.Database.GiverKey(kind, id)
  self.inRange[key] = true
  DQA.AlertManager:MarkSeen(key)
  local pos = self:GetPlayerWorldPosition()
  if pos then DQA.Database:Learn(kind, id, pos) end
end

------------------------------------------------------------------------
-- Zone changes and loading screens
------------------------------------------------------------------------

function Scanner:OnLoadingStart()
  self.paused = true
  wipe(self.inRange)
end

function Scanner:OnLoadingEnd()
  wipe(self.inRange)
  C_Timer.After(2, function()
    Scanner.paused = false
    DQA:SafeCall("scan", Scanner.Tick, Scanner)
  end)
end

function Scanner:OnZoneChanged()
  wipe(self.inRange)
end

------------------------------------------------------------------------
-- Slash command output
------------------------------------------------------------------------

function Scanner:PrintNearby()
  local pos = self:GetPlayerWorldPosition()
  if not pos then
    DQA:Print("No map position available here (instance or restricted area).")
    return
  end
  local list, seen = {}, {}
  for _, e in ipairs(DQA.Database:GetGiversOnContinent(pos.continent)) do
    local key = DQA.Database.GiverKey(e.kind, e.id)
    local quests = DQA.QuestTracker:GetAlertableQuests(e.kind, e.id)
    if #quests > 0 then
      local text, d = DistanceText(pos, e)
      if not seen[key] or d < seen[key].d then
        seen[key] = { e = e, d = d, text = text, quests = quests }
      end
    end
  end
  for _, v in pairs(seen) do table.insert(list, v) end
  table.sort(list, function(a, b) return a.d < b.d end)
  if #list == 0 then
    DQA:Print("No quest givers with eligible dungeon quests on this continent.")
    return
  end
  DQA:Print("Nearest dungeon quest givers:")
  for i = 1, math.min(#list, 10) do
    local v = list[i]
    local names = {}
    for _, q in ipairs(v.quests) do table.insert(names, DQA.Database:GetQuestName(q)) end
    DEFAULT_CHAT_FRAME:AddMessage("  |cff00ff00" .. DQA.Database:GetGiverName(v.e.kind, v.e.id) .. "|r - " ..
      v.text .. ": " .. table.concat(names, ", "))
  end
end

function Scanner:PrintZoneQuests()
  local pos = self:GetPlayerWorldPosition()
  if not pos then
    DQA:Print("No map position available here (instance or restricted area).")
    return
  end
  local QT, DB = DQA.QuestTracker, DQA.Database
  local count, done = 0, {}
  DQA:Print("Dungeon quests from quest givers on this map:")
  for _, e in ipairs(DB:GetGiversOnContinent(pos.continent)) do
    local key = DB.GiverKey(e.kind, e.id)
    if e.mapID == pos.mapID and not done[key] then
      done[key] = true
      for _, questID in ipairs(DB:GetQuestsForGiver(e.kind, e.id) or {}) do
        local st = QT:GetStatus(questID)
        if not QT:IsUnavailable(st) then
          local q = DB:GetQuest(questID)
          local color = st == QT.STATUS.AVAILABLE and "|cff40ff40" or "|cffff6060"
          DEFAULT_CHAT_FRAME:AddMessage(string.format("  |cffffff00%s|r (%d, %s, level %s) - %s - %s%s|r",
            DB:GetQuestName(questID), questID, DB:GetDungeonName(q.d), tostring(q.l or "?"),
            DB:GetGiverName(e.kind, e.id), color, QT.STATUS_TEXT[st]))
          count = count + 1
        end
      end
    end
  end
  if count == 0 then DEFAULT_CHAT_FRAME:AddMessage("  none") end
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

function Scanner:OnInitialize()
  DQA:RegisterEvent("LOADING_SCREEN_ENABLED", self, "OnLoadingStart")
  DQA:RegisterEvent("LOADING_SCREEN_DISABLED", self, "OnLoadingEnd")
  DQA:RegisterEvent("PLAYER_ENTERING_WORLD", self, "OnLoadingEnd")
  DQA:RegisterEvent("ZONE_CHANGED_NEW_AREA", self, "OnZoneChanged")
  DQA:RegisterEvent("PLAYER_TARGET_CHANGED", self, "OnTargetChanged")
  DQA:RegisterEvent("UPDATE_MOUSEOVER_UNIT", self, "OnMouseover")
  for _, ev in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do
    DQA:RegisterEvent(ev, self, "OnNPCDialog")
  end
end

function Scanner:OnLogin()
  self:RestartTimer()
end
