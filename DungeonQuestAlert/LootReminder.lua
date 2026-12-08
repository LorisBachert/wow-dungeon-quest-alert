--[[
  DungeonQuestAlert - LootReminder.lua
  Inside a dungeon: when an NPC dies that drops an item for an open objective of a quest in the log,
  play the alert sound and show "Loot <npc> - <item>" at the top of the tracker's checklist.

  Only items with at most MAX_DROPPERS droppers in total (boss loot, not trash collection quests); the
  data is Data.steps[qid].lt = { { itemID, { npcID... }, total } }, matched to objectives by
  DungeonChecklist (objective.loot). Deaths come from the combat log (UNIT_DIED, registered only inside
  a dungeon), else from dead units seen as target, mouseover or nameplate. Each corpse fires once.
  A reminder ends when its objective counts up or is done, after TIMEOUT seconds, or on leaving.
]]

local _, ns = ...
local DQA = ns
local LR = DQA:RegisterModule("LootReminder", {})

LR.MAX_DROPPERS = DQA.DungeonChecklist.BOSS_DROPPERS   -- more droppers = trash drop: no reminder
LR.TIMEOUT = 120      -- seconds a reminder stays
LR.NAMEPLATES = 40

LR.active = {}        -- { { key, npcID, npcName, qid, itemID, text, at }, ... }
LR.seen = {}          -- [GUID or "name:<lower-case name>"] = true

local function Now() return GetTime and GetTime() or 0 end

function LR:Clear()
  local had = #self.active > 0
  self.active, self.seen = {}, {}
  if had and DQA.Tracker then DQA.Tracker:Refresh() end
end

-- Open objectives of the current dungeon's quests that have a loot table entry: { quest, objective }.
local function OpenLoot(area)
  local out = {}
  for _, q in ipairs(DQA.DungeonChecklist:Collect(area).quests) do
    if not q.ready then
      for _, o in ipairs(q.objectives) do
        if o.loot and not o.done then out[#out + 1] = { q = q, o = o } end
      end
    end
  end
  return out
end

local function Drops(entry, npcID, name)
  local DB = DQA.Database
  for _, id in ipairs(entry[2]) do
    if npcID and id == npcID then return id end
    if not npcID and name then
      local n = DB:GetGiverName("npc", id)
      if n and n:lower() == name:lower() then return id end
    end
  end
  return nil
end

-- The one entry point for every detection path: a unit died.
function LR:OnDeath(guid, name)
  local Utils = DQA.Utils
  if not DQA.settings.lootReminder then return end
  local DC = DQA.DungeonChecklist
  local area = DC.area
  if not area then return end
  name = Utils.Readable(name)
  if type(name) ~= "string" or name == "" then name = nil end
  local kind, npcID = Utils.ParseGUID(guid)
  if kind ~= "npc" then npcID = nil end
  local readable = Utils.Readable(guid)
  local key = (npcID and type(readable) == "string" and readable) or (name and ("name:" .. name:lower()))
  if not key or self.seen[key] then return end
  self.seen[key] = true
  if npcID and name then DQA.Database:RememberGiverName("npc", npcID, name) end
  local added = {}
  for _, x in ipairs(OpenLoot(area)) do
    local e = x.o.loot
    local id = (e[3] or #e[2]) <= self.MAX_DROPPERS and Drops(e, npcID, name)
    local dup = false
    for _, a in ipairs(self.active) do
      if a.qid == x.q.qid and a.itemID == e[1] then dup = true end
    end
    if id and not dup then
      local entry = { key = key, npcID = id, npcName = name or DQA.Database:GetGiverName("npc", id),
        qid = x.q.qid, itemID = e[1], text = x.o.plain or "", at = Now() }
      self.active[#self.active + 1] = entry
      added[#added + 1] = entry
    end
  end
  if #added == 0 then return end
  -- own switch (lootReminder): heard even when proximity alerts are off, but not with the addon's sound off
  if DQA.settings.sound then DQA.SoundManager:Play(true) end
  for _, a in ipairs(added) do
    DQA:Print("Loot " .. a.npcName .. ": " .. (DC:ItemName(a.itemID) or "the quest item"))
  end
  if DQA.Tracker then DQA.Tracker:Refresh() end
end

-- Drops reminders whose objective counted up or is done, or that are older than TIMEOUT.
function LR:Prune()
  if #self.active == 0 then return end
  local area = DQA.DungeonChecklist.area
  local open = {}
  if area then
    for _, x in ipairs(OpenLoot(area)) do open[x.q.qid .. ":" .. x.o.loot[1]] = x.o.plain or "" end
  end
  local now, keep = Now(), {}
  for _, a in ipairs(self.active) do
    if open[a.qid .. ":" .. a.itemID] == a.text and now - a.at < self.TIMEOUT then keep[#keep + 1] = a end
  end
  if #keep ~= #self.active then
    self.active = keep
    if DQA.Tracker then DQA.Tracker:Refresh() end
  end
end

-- Tracker lines, newest last.
function LR:Lines()
  local K, DC, out = DQA.UIKit, DQA.DungeonChecklist, {}
  for _, a in ipairs(self.active) do
    out[#out + 1] = K.Paint("warning", "Loot " .. a.npcName .. " - " .. (DC:ItemName(a.itemID) or "the quest item"))
  end
  return out
end

-- Called by DungeonChecklist:Update when the instance changes: reminders end, the combat log is watched
-- only inside a dungeon.
function LR:OnArea(area)
  self:Clear()
  local f = self.frame
  if not f then return end
  -- pcall: a client that refuses the event (addon restrictions) must not break entering a dungeon;
  -- the target / mouseover / nameplate fallback still works
  if area then pcall(f.RegisterEvent, f, "COMBAT_LOG_EVENT_UNFILTERED")
  elseif f.UnregisterEvent then pcall(f.UnregisterEvent, f, "COMBAT_LOG_EVENT_UNFILTERED") end
end

function LR:OnCombatLog()
  if not CombatLogGetCurrentEventInfo then return end
  local ok, _, sub, _, _, _, _, _, destGUID, destName = pcall(CombatLogGetCurrentEventInfo)
  if not ok or DQA.Utils.Readable(sub) ~= "UNIT_DIED" then return end
  self:OnDeath(destGUID, destName)
end

-- A unit seen dead (fallback when the combat log is not available).
function LR:CheckUnit(unit)
  if not unit or not DQA.DungeonChecklist.area or not DQA.settings.lootReminder then return end
  if not (UnitExists and UnitExists(unit) and UnitIsDead and UnitIsDead(unit)) then return end
  if UnitIsPlayer and UnitIsPlayer(unit) then return end
  self:OnDeath(UnitGUID(unit), UnitName(unit))
end

function LR:OnTarget() self:CheckUnit("target") end
function LR:OnMouseover() self:CheckUnit("mouseover") end
function LR:OnUnitHealth(_, unit)
  if type(unit) ~= "string" then return end
  if unit == "target" or unit == "mouseover" or unit:find("^nameplate%d+$") then self:CheckUnit(unit) end
end

function LR:OnInitialize()
  if CreateFrame then
    self.frame = CreateFrame("Frame")
    self.frame:SetScript("OnEvent", function() DQA:SafeCall("loot reminder", LR.OnCombatLog, LR) end)
  end
  DQA:RegisterEvent("PLAYER_TARGET_CHANGED", self, "OnTarget")
  DQA:RegisterEvent("UPDATE_MOUSEOVER_UNIT", self, "OnMouseover")
  DQA:RegisterEvent("UNIT_HEALTH", self, "OnUnitHealth")
  DQA:RegisterEvent("QUEST_LOG_UPDATE", self, "Prune")
end
