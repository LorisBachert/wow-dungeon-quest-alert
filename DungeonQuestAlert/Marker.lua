--[[
  DungeonQuestAlert - Marker.lua
  "Mark all" on the alert popup: puts raid target icons over the nearby quest givers (no frames here).

  Marker:MarkNearby() picks every NPC giver with alertable quests within the detection radius (plus the givers
  in the popup), nearest first, at most 8 (one raid icon each: star, circle, diamond, ...). WoW can only mark a
  unit it has a token for, so givers are marked when they are the target, under the mouse or have a visible
  nameplate; the rest stay pending and are marked when one of those events shows them.

  Friendly NPC nameplates are off by default, so Mark all turns them on (CVars nameplateShowFriends /
  nameplateShowFriendlyNPCs, never in combat) while marks are pending and restores the player's values when
  every giver is marked, after NAMEPLATE_SECONDS, on a zone change, on the next Mark all or at the next login
  (the old values are saved in settings.markerCVars until restored).

  A unit is matched by the NPC ID from its GUID, else (GUID unreadable: secret value) by its name. After
  SetRaidTarget the icon is read back; a blocked call (ADDON_ACTION_BLOCKED / _FORBIDDEN) is reported once.
]]

local _, ns = ...
local DQA = ns
local Marker = DQA:RegisterModule("Marker", {})

Marker.MAX = 8                  -- raid target icons 1..8
Marker.NAMEPLATES = 40
Marker.NAMEPLATE_SECONDS = 180  -- friendly nameplates stay on at most this long for pending marks
Marker.CVARS = { "nameplateShowFriends", "nameplateShowFriendlyNPCs" }
Marker.wanted = {}              -- [npcID] = icon index (this Mark all)
Marker.byName = {}              -- [lower-case giver name] = npcID (fallback when the GUID is unreadable)
Marker.marked = {}              -- [npcID] = true once its icon is set
Marker.order = {}               -- npcIDs in icon order
Marker.generation = 0

local function Icon(index) return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index end
Marker.Icon = Icon

local function GetCV(name)
  if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(name) end
  if GetCVar then return GetCVar(name) end
end
local function SetCV(name, value)
  local fn = (C_CVar and C_CVar.SetCVar) or SetCVar
  if fn then pcall(fn, name, value) end
end

-- Why marking is not possible right now, or nil.
function Marker:Blocked()
  if not SetRaidTarget then return "Raid target markers are not available." end
  local raid = IsInRaid and IsInRaid()
  if raid then
    local lead = UnitIsGroupLeader and UnitIsGroupLeader("player")
    local assist = UnitIsGroupAssistant and UnitIsGroupAssistant("player")
    if not (lead or assist) then return "In a raid only the leader or an assistant can set raid markers." end
  end
  return nil
end

-- Icon index wanted for an NPC (shown next to its name in the popup), or nil.
function Marker:IconFor(kind, id)
  return kind == "npc" and self.wanted[id] or nil
end

-- Nearby NPC givers with alertable quests: { npcID, ... } nearest first.
function Marker:Nearby()
  local DB, QT = DQA.Database, DQA.QuestTracker
  local list, seen = {}, {}
  local pos = DQA.NPCScanner:GetPlayerWorldPosition()
  if pos then
    local radius = DQA.Config:RadiusYards()
    local best = {}
    for _, e in ipairs(DB:GetGiversOnContinent(pos.continent)) do
      if e.kind == "npc" then
        local d = DQA.Utils.Distance(pos.x, pos.y, e.x, e.y)
        if d <= radius and (not best[e.id] or d < best[e.id]) then best[e.id] = d end
      end
    end
    for id, d in pairs(best) do
      if #QT:GetAlertableQuests("npc", id) > 0 then list[#list + 1] = { id = id, d = d } end
    end
    table.sort(list, function(a, b) return a.d < b.d or (a.d == b.d and a.id < b.id) end)
    for i, v in ipairs(list) do list[i] = v.id; seen[v.id] = true end
  end
  -- the popup's givers too (a target alert may have no position)
  for _, e in ipairs(DQA.AlertManager.entries or {}) do
    if e.kind == "npc" and not seen[e.id] then
      seen[e.id] = true
      list[#list + 1] = e.id
    end
  end
  return list
end

-- The wanted NPC ID shown by a unit token, or nil.
function Marker:UnitGiver(unit)
  if not UnitExists(unit) then return nil end
  if DQA.Utils.Readable(UnitIsPlayer(unit)) ~= false then return nil end
  local kind, id = DQA.Utils.UnitID(unit)
  if kind == "npc" and self.wanted[id] then return id end
  if kind then return nil end
  -- GUID unreadable: match by name
  local name = DQA.Utils.Readable(UnitName(unit))
  return type(name) == "string" and self.byName[name:lower()] or nil
end

-- Marks a unit if it is a wanted giver. Returns true when its icon is set.
function Marker:ApplyUnit(unit)
  if not next(self.wanted) or not unit or self.blockedByGame then return false end
  local id = self:UnitGiver(unit)
  local index = id and self.wanted[id]
  if not index or self.marked[id] then return false end
  -- SetRaidTarget toggles: setting the icon a unit already has would remove it
  local cur = GetRaidTargetIndex and DQA.Utils.Readable(GetRaidTargetIndex(unit))
  if cur ~= index then
    self.setting = true
    local ok = pcall(SetRaidTarget, unit, index)
    self.setting = nil
    if not ok or self.blockedByGame then return false end
    -- read it back where possible: a silently ignored call must not count as marked
    local now = GetRaidTargetIndex and DQA.Utils.Readable(GetRaidTargetIndex(unit))
    if GetRaidTargetIndex and now ~= nil and now ~= index then
      DQA:Debug("Mark all: icon " .. index .. " did not stick on " .. tostring(unit))
      return false
    end
  end
  self.marked[id] = true
  if self:Pending() == 0 then self:RestoreNameplates() end
  if DQA.AlertManager.popup and DQA.AlertManager.popup:IsShown() then DQA.AlertManager:RefreshPopup() end
  return true
end

-- All unit tokens that can show a giver right now.
function Marker:ApplyAll()
  local n = 0
  if self:ApplyUnit("target") then n = n + 1 end
  if self:ApplyUnit("mouseover") then n = n + 1 end
  for i = 1, self.NAMEPLATES do
    if self:ApplyUnit("nameplate" .. i) then n = n + 1 end
  end
  return n
end

function Marker:Pending()
  local n = 0
  for id in pairs(self.wanted) do
    if not self.marked[id] then n = n + 1 end
  end
  return n
end

------------------------------------------------------------------------
-- Friendly NPC nameplates while marks are pending
------------------------------------------------------------------------

function Marker:ShowNameplates()
  local s = DQA.settings
  if s.markerCVars or (InCombatLockdown and InCombatLockdown()) then return false end
  local saved, any = {}, false
  for _, name in ipairs(self.CVARS) do
    local v = GetCV(name)
    if v ~= nil then
      saved[name] = v
      if tostring(v) ~= "1" then any = true end
    end
  end
  if not any then return false end
  s.markerCVars = saved
  for name in pairs(saved) do SetCV(name, "1") end
  self.generation = self.generation + 1
  local gen = self.generation
  if C_Timer and C_Timer.After then
    C_Timer.After(self.NAMEPLATE_SECONDS, function()
      if Marker.generation == gen then Marker:RestoreNameplates() end
    end)
  end
  return true
end

function Marker:RestoreNameplates()
  local s = DQA.settings
  if not (s and s.markerCVars) then return end
  if InCombatLockdown and InCombatLockdown() then
    self.restoreAfterCombat = true
    return
  end
  for name, v in pairs(s.markerCVars) do SetCV(name, v) end
  s.markerCVars = nil
  self.restoreAfterCombat = nil
end

------------------------------------------------------------------------
-- The button
------------------------------------------------------------------------

-- The "Mark all" button. Returns the number of givers chosen (0: none nearby or blocked).
function Marker:MarkNearby()
  local why = self:Blocked()
  if why then
    DQA:Print(why)
    return 0
  end
  self.blockedByGame = nil
  self:RestoreNameplates()
  local ids = self:Nearby()
  self:Clear(true)
  local DB = DQA.Database
  for i = 1, math.min(#ids, self.MAX) do
    local id = ids[i]
    self.wanted[id] = i
    self.order[i] = id
    self.byName[DB:GetGiverName("npc", id):lower()] = id
  end
  local total = #self.order
  if total == 0 then
    DQA:Print("No quest givers nearby to mark.")
    return 0
  end
  self:ApplyAll()
  if self.blockedByGame then return total end
  local shown = false
  if self:Pending() > 0 then shown = self:ShowNameplates() end
  local done = total - self:Pending()
  local msg = "Marked " .. done .. " of " .. total .. " nearby quest giver" .. (total == 1 and "" or "s") .. "."
  if done < total then
    local names = {}
    for _, id in ipairs(self.order) do
      if not self.marked[id] then names[#names + 1] = DB:GetGiverName("npc", id) end
    end
    msg = msg .. " Not in sight yet: " .. table.concat(names, ", ") .. ". They are marked when you get close" ..
      (shown and " (friendly nameplates are on for a few minutes)" or ", target them or mouse over them") .. "."
  end
  if #ids > self.MAX then msg = msg .. " (" .. (#ids - self.MAX) .. " more: only 8 raid icons exist.)" end
  DQA:Print(msg)
  if DQA.AlertManager.popup and DQA.AlertManager.popup:IsShown() then DQA.AlertManager:RefreshPopup() end
  return total
end

function Marker:Clear(keepNameplates)
  wipe(self.wanted); wipe(self.marked); wipe(self.order); wipe(self.byName)
  if keepNameplates ~= true then self:RestoreNameplates() end
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------

function Marker:OnUnit(_, unit)
  if next(self.wanted) and self:Pending() > 0 then self:ApplyUnit(unit) end
end
function Marker:OnTarget() self:OnUnit(nil, "target") end
function Marker:OnMouseover() self:OnUnit(nil, "mouseover") end
function Marker:OnZoneChanged() self:Clear() end

function Marker:OnBlocked(_, addon, func)
  if not self.setting then return end
  addon = DQA.Utils.Readable(addon)
  if addon ~= nil and addon ~= "DungeonQuestAlert" then return end
  self.blockedByGame = true
  self:Clear()
  DQA:Print("WoW blocked raid markers for addons here" .. (func and (" (" .. tostring(func) .. ")") or "") ..
    ". Mark all can't work on this client.")
end

function Marker:OnCombatEnd()
  if self.restoreAfterCombat then self:RestoreNameplates() end
end

function Marker:OnInitialize()
  DQA:RegisterEvent("PLAYER_TARGET_CHANGED", self, "OnTarget")
  DQA:RegisterEvent("UPDATE_MOUSEOVER_UNIT", self, "OnMouseover")
  DQA:RegisterEvent("NAME_PLATE_UNIT_ADDED", self, "OnUnit")
  DQA:RegisterEvent("ZONE_CHANGED_NEW_AREA", self, "OnZoneChanged")
  DQA:RegisterEvent("ADDON_ACTION_BLOCKED", self, "OnBlocked")
  DQA:RegisterEvent("ADDON_ACTION_FORBIDDEN", self, "OnBlocked")
  DQA:RegisterEvent("PLAYER_REGEN_ENABLED", self, "OnCombatEnd")
end

-- Nameplate CVars changed by a Mark all before a logout or /reload are put back.
function Marker:OnLogin()
  self:RestoreNameplates()
end
