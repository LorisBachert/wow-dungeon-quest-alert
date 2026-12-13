--[[
  DungeonQuestAlert - QuestTracker.lua
  Quest status by quest ID, using the server's quest state:
    C_QuestLog.IsQuestFlaggedCompleted(questID)  -> completed (account/character history from the server)
    C_QuestLog.IsOnQuest(questID)                -> accepted
  plus faction, class, level, prerequisites, mutually exclusive quests and what quest givers
  actually offered when the player talked to them.
]]

local _, ns = ...
local DQA = ns
local QT = DQA:RegisterModule("QuestTracker", {})

local S = {
  AVAILABLE = "AVAILABLE", ACCEPTED = "ACCEPTED", COMPLETED = "COMPLETED", NOT_OFFERED = "NOT_OFFERED",
  PREREQ = "PREREQ", LEVEL = "LEVEL", FACTION = "FACTION", CLASS = "CLASS", RACE = "RACE",
  PROFESSION = "PROFESSION", EXCLUSIVE = "EXCLUSIVE", IGNORED = "IGNORED",
}
QT.STATUS = S

QT.STATUS_TEXT = {
  AVAILABLE = "Quest Available",
  ACCEPTED = "Quest Already Accepted",
  COMPLETED = "Quest Already Completed",
  NOT_OFFERED = "Not Offered by the Quest Giver",
  PREREQ = "Prerequisites Missing",
  LEVEL = "Level Too Low",
  FACTION = "Not Available for Your Faction",
  CLASS = "Not Available for Your Class",
  RACE = "Not Available for Your Race",
  PROFESSION = "Requires a Profession You Don't Have",
  EXCLUSIVE = "Replaced by Another Quest",
  IGNORED = "Ignored",
}

QT.listeners = {}
local cache = {}

function QT:OnChange(func)
  table.insert(self.listeners, func)
end

function QT:Changed()
  wipe(cache)
  for _, f in ipairs(self.listeners) do DQA:SafeCall("status listener", f) end
end

-- Coalesce bursts of quest events into one refresh.
function QT:ScheduleChanged()
  if self.pending then return end
  self.pending = true
  C_Timer.After(0.3, function()
    QT.pending = false
    QT:Changed()
  end)
end

------------------------------------------------------------------------
-- Player info
------------------------------------------------------------------------

function QT:RefreshPlayer()
  self.faction = UnitFactionGroup("player")
  local _, _, classID = UnitClass("player")
  self.classID = classID
  local _, _, raceID = UnitRace("player")
  self.raceID = DQA.Utils.Readable(raceID)
  self.level = UnitLevel("player")
  self.skills = self:ReadSkills()
end

-- The quest never exists for this character (faction, class, race or missing profession).
function QT:IsUnavailable(st)
  return st == S.FACTION or st == S.CLASS or st == S.RACE or st == S.PROFESSION
end

-- Race masks cover the eight classic races (bits 1-8); an unknown race is never filtered.
function QT.RaceAllowed(mask, raceID)
  if not mask or mask == 0 or not raceID or raceID < 1 or raceID > 8 then return true end
  return bit.band(mask, bit.lshift(1, raceID - 1)) ~= 0
end

-- Profession skill line -> spell whose (localized) name equals the skill line's name.
QT.SKILL_SPELL = {
  [129] = 3273, [164] = 2018, [165] = 2108, [171] = 2259, [182] = 2366, [185] = 2550,
  [186] = 2575, [197] = 3908, [202] = 4036, [333] = 7411, [356] = 7620, [393] = 8613,
}

-- Names of the player's skill lines, or nil while they can't be read (then nothing is filtered).
function QT:ReadSkills()
  if not (GetNumSkillLines and GetSkillLineInfo) then return nil end
  local n = DQA.Utils.Readable(GetNumSkillLines()) or 0
  if n == 0 then return nil end
  local names = {}
  for i = 1, n do
    local name, header = GetSkillLineInfo(i)
    name = DQA.Utils.Readable(name)
    if name and not header then names[name] = true end
  end
  return names
end

-- Does the player have the profession? Unknown skill lines or unreadable skills count as yes.
function QT:HasSkill(skill)
  if not skill or not self.skills then return true end
  local spell = self.SKILL_SPELL[skill]
  local name = spell and GetSpellInfo and DQA.Utils.Readable((GetSpellInfo(spell)))
  if not name then return true end
  return self.skills[name] == true
end

function QT:OnSkillsChanged()
  self.skills = self:ReadSkills()
  self:Changed()
end

------------------------------------------------------------------------
-- Quest state helpers
------------------------------------------------------------------------

function QT:IsCompleted(questID)
  return C_QuestLog.IsQuestFlaggedCompleted(questID) == true
end

function QT:IsOnQuest(questID)
  if C_QuestLog.IsOnQuest then return C_QuestLog.IsOnQuest(questID) == true end
  return C_QuestLog.GetLogIndexForQuestID(questID) ~= nil
end

-- Objectives done, ready to turn in. A quest in the log without any objective (deliver a letter, talk to
-- someone: Seed of Life) is ready as soon as it is in the log: Classic never flags such a quest complete.
function QT:IsReadyForTurnIn(questID)
  if C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID) == true then return true end
  if not self:IsOnQuest(questID) then return false end
  local index = GetQuestLogIndexByID and GetQuestLogIndexByID(questID)
  if index and index > 0 then
    if not C_QuestLog.IsComplete and GetQuestLogTitle then
      local isComplete = select(7, GetQuestLogTitle(index))
      if isComplete == 1 or isComplete == true then return true end
    end
    if GetNumQuestLeaderBoards then return (GetNumQuestLeaderBoards(index) or 0) == 0 end
  end
  if C_QuestLog.GetQuestObjectives then
    local list = C_QuestLog.GetQuestObjectives(questID)
    return type(list) == "table" and #list == 0
  end
  return false
end

local function CharDB() return DQA.charDB end

function QT:GetStatus(questID)
  local cached = cache[questID]
  if cached then return cached end
  local q = DQA.Database:GetQuest(questID)
  local status
  if not q then
    status = S.IGNORED
  elseif (q.f == "A" and self.faction ~= "Alliance") or (q.f == "H" and self.faction ~= "Horde") then
    status = S.FACTION
  elseif q.c and q.c > 0 and self.classID and bit.band(q.c, bit.lshift(1, self.classID - 1)) == 0 then
    status = S.CLASS
  elseif not QT.RaceAllowed(q.r, self.raceID) then
    status = S.RACE
  elseif q.sk and not self:HasSkill(q.sk) and not self:IsCompleted(questID) and not self:IsOnQuest(questID) then
    status = S.PROFESSION
  elseif self:IsCompleted(questID) then
    status = S.COMPLETED
  elseif self:IsOnQuest(questID) then
    status = S.ACCEPTED
  elseif CharDB() and CharDB().ignored[questID] then
    status = S.IGNORED
  else
    if q.x then
      for _, other in ipairs(q.x) do
        if self:IsCompleted(other) or self:IsOnQuest(other) then status = S.EXCLUSIVE break end
      end
    end
    if not status and CharDB() and CharDB().notOffered[questID] == self.level then
      status = S.NOT_OFFERED
    end
    if not status and q.p and #q.p > 0 then
      local any = false
      for _, pre in ipairs(q.p) do
        if self:IsCompleted(pre) then any = true break end
      end
      if not any then status = S.PREREQ end
    end
    if not status and q.m and (self.level or 0) < q.m then
      status = S.LEVEL
    end
    status = status or S.AVAILABLE
  end
  cache[questID] = status
  return status
end

-- Should this quest trigger an alert with the current settings?
function QT:IsAlertable(questID)
  local s = DQA.settings
  local st = self:GetStatus(questID)
  if st == S.AVAILABLE then return true end
  if st == S.FACTION then return s.factionFilter == "all" end
  if st == S.ACCEPTED then return s.alertAccepted end
  if st == S.PREREQ then return not s.hidePrereq end
  if st == S.LEVEL then return not s.levelFilter end
  return false
end

function QT:GetAlertableQuests(kind, id)
  local result = {}
  for _, questID in ipairs(DQA.Database:GetQuestsForGiver(kind, id) or {}) do
    local q = DQA.Database:GetQuest(questID)
    if self:IsAlertable(questID) and not (q and q.d and self:IsDungeonHidden(q.d)) then
      table.insert(result, questID)
    end
  end
  return result
end

-- Hidden dungeons (per character): no alerts, not listed in the Dungeons tab, never added to a route.
function QT:IsDungeonHidden(area)
  local c = CharDB()
  return (c and c.hiddenDungeons and c.hiddenDungeons[area]) and true or false
end

function QT:SetDungeonHidden(area, hidden)
  local c = CharDB()
  if not c then return end
  c.hiddenDungeons = c.hiddenDungeons or {}
  c.hiddenDungeons[area] = hidden and true or nil
  self:Changed()
end

function QT:HiddenDungeonCount()
  local c, n = CharDB(), 0
  for _ in pairs(c and c.hiddenDungeons or {}) do n = n + 1 end
  return n
end

-- Ignored quests (per character): no alerts, own section in the Dungeons tab, left out of routes.
function QT:IsIgnored(questID)
  local c = CharDB()
  return (c and c.ignored and c.ignored[questID]) and true or false
end

function QT:SetIgnored(questID, ignored)
  local c = CharDB()
  if not c then return end
  c.ignored = c.ignored or {}
  c.ignored[questID] = ignored and true or nil
  self:Changed()
end

------------------------------------------------------------------------
-- Dungeon summary (used by the Dungeons tab, Now tab and minimap tooltip)
------------------------------------------------------------------------

QT.DUNGEON_STATE = { COMPLETED = "COMPLETED", READY = "READY", OPEN = "OPEN", NONE = "NONE" }

-- Returns a summary table for a dungeon area ID.
function QT:GetDungeonSummary(area)
  local sum = { total = 0, completed = 0, accepted = 0, turnIn = 0, available = 0, locked = 0, ignored = 0,
    quests = {} }
  for _, questID in ipairs(DQA.Database:GetDungeonQuests(area)) do
    local st = self:GetStatus(questID)
    if not self:IsUnavailable(st) then
      sum.total = sum.total + 1
      table.insert(sum.quests, questID)
      if st == S.COMPLETED or st == S.EXCLUSIVE then
        sum.completed = sum.completed + 1
      elseif st == S.ACCEPTED then
        sum.accepted = sum.accepted + 1
        if self:IsReadyForTurnIn(questID) then sum.turnIn = sum.turnIn + 1 end
      elseif st == S.AVAILABLE then
        sum.available = sum.available + 1
      elseif st == S.IGNORED then
        sum.ignored = sum.ignored + 1
      else
        sum.locked = sum.locked + 1
      end
    end
  end
  local range = DQA.Database.LEVEL_RANGES[area]
  local level = self.level or 0
  sum.inRange = range ~= nil and level >= range[1] and level <= range[2]
  sum.range = range
  local D = self.DUNGEON_STATE
  if sum.total == 0 then
    sum.state = D.NONE
  elseif sum.completed == sum.total then
    sum.state = D.COMPLETED
  elseif sum.inRange and sum.available == 0 and sum.accepted > 0 then
    -- Every quest that can currently be obtained is in the quest log: ready to go.
    sum.state = D.READY
  else
    sum.state = D.OPEN
  end
  return sum
end

------------------------------------------------------------------------
-- Dialog observations: which quests did the giver actually offer?
------------------------------------------------------------------------

function QT:ObserveOffer(kind, id, offered, complete)
  local db = CharDB()
  local quests = DQA.Database:GetQuestsForGiver(kind, id)
  if not db or not quests then return end
  local changed = false
  for _, questID in ipairs(quests) do
    if offered[questID] then
      if db.notOffered[questID] then db.notOffered[questID] = nil; changed = true end
    elseif complete and self:GetStatus(questID) == S.AVAILABLE then
      db.notOffered[questID] = self.level
      changed = true
      DQA:Debug(DQA.Database:GetGiverName(kind, id) .. " does not offer \"" .. DQA.Database:GetQuestName(questID) .. "\" right now.")
    end
  end
  if changed then self:Changed() end
end

function QT:OnGossipShow()
  local kind, id = DQA.Utils.UnitID("npc")
  if not kind or not DQA.Database:IsGiver(kind, id) then return end
  local offered = {}
  for _, info in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
    if info.questID then offered[info.questID] = true end
  end
  self:ObserveOffer(kind, id, offered, true)
end

function QT:OnQuestGreeting()
  local kind, id = DQA.Utils.UnitID("npc")
  if not kind or not DQA.Database:IsGiver(kind, id) then return end
  local offered = {}
  for i = 1, GetNumAvailableQuests() do
    local questID = select(5, GetAvailableQuestInfo(i))
    if questID then offered[questID] = true end
  end
  self:ObserveOffer(kind, id, offered, true)
end

function QT:OnQuestDetail()
  local kind, id = DQA.Utils.UnitID("npc")
  local questID = GetQuestID()
  if not kind or not questID or questID == 0 then return end
  -- A detail page shows one quest; it does not prove other quests are unavailable.
  self:ObserveOffer(kind, id, { [questID] = true }, false)
end

function QT:ResetObservations()
  wipe(CharDB().notOffered)
  self:Changed()
end

------------------------------------------------------------------------
-- Slash command output
------------------------------------------------------------------------

function QT:PrintQuest(questID)
  local q = DQA.Database:GetQuest(questID)
  if not q then
    DQA:Print("Quest " .. tostring(questID) .. " is not a dungeon quest in the database.")
    return
  end
  local giver = q.g and q.g[1] and DQA.Database:GetGiverName("npc", q.g[1])
    or q.o and q.o[1] and DQA.Database:GetGiverName("object", q.o[1]) or "?"
  DQA:Print(string.format("%s (%d) - %s, level %s, from %s: %s", DQA.Database:GetQuestName(questID), questID,
    DQA.Database:GetDungeonName(q.d), tostring(q.l or "?"), giver, self.STATUS_TEXT[self:GetStatus(questID)]))
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

function QT:OnInitialize()
  for _, ev in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_LOG_UPDATE" }) do
    DQA:RegisterEvent(ev, self, "ScheduleChanged")
  end
  DQA:RegisterEvent("QUEST_DATA_LOAD_RESULT", self, "ScheduleChanged")   -- localized titles arrived
  DQA:RegisterEvent("GOSSIP_SHOW", self, "OnGossipShow")
  DQA:RegisterEvent("QUEST_GREETING", self, "OnQuestGreeting")
  DQA:RegisterEvent("QUEST_DETAIL", self, "OnQuestDetail")
  DQA:RegisterEvent("PLAYER_LEVEL_UP", self, "OnLevelUp")
  DQA:RegisterEvent("SKILL_LINES_CHANGED", self, "OnSkillsChanged")   -- profession learned / unlearned
end

function QT:OnLogin()
  self:RefreshPlayer()
  self:Changed()
end

function QT:OnLevelUp(_, newLevel)
  self:RefreshPlayer()
  self.level = newLevel or self.level
  self:Changed()
end
