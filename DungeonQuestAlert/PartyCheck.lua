--[[
  PartyCheck: on request, asks the group for their status on one dungeon's quests.

  Hidden addon messages (prefix DQAP, protocol 1):
    request  1|R|<area>|<nonce>
    reply    1|S|<area>|<nonce>|<part>/<parts>|<level>|<qid><code>,<qid><code>,...
  Codes: A can pick up, Q in log, R ready to turn in, C completed, P missing prerequisite, L level too low,
  F faction, class, race or profession, X exclusive quest done, I ignored / not offered. Members without the addon (no reply
  within PartyCheck.TIMEOUT seconds) get partial info from the game for quests in the player's own log:
  q has it, n not in their log.

  Incoming messages are untrusted: strictly parsed, accepted only from current group members, only for the
  latest request of that dungeon and only for that dungeon's quests. Nothing is sent unless the player asks
  (or another member's addon asks this one, at most once per sender per TIMEOUT seconds).
]]

local _, ns = ...
local DQA = ns
local PC = DQA:RegisterModule("PartyCheck", {})

PC.PREFIX = "DQAP"
PC.TIMEOUT = 2
PC.MAX_LEN = 250
PC.ERROR_TEXT = {
  ["not in a group"] = "Join a party first.",
  ["no addon messages"] = "Addon messages are not available.",
  pending = "Still waiting for your party's answers - try again in a moment.",
  ["no dungeon"] = "Pick a dungeon first.",
}
PC.results = {}       -- [area] = { area, nonce, pending, players = { [name] = { unit, codes, level, addon } } }
PC.lastRequest = {}   -- [sender .. ":" .. area] = time of the last answered request

PC.CODES = {
  AVAILABLE = "A", ACCEPTED = "Q", READY = "R", COMPLETED = "C", PREREQ = "P", LEVEL = "L",
  FACTION = "F", CLASS = "F", RACE = "F", PROFESSION = "F", EXCLUSIVE = "X", IGNORED = "I", NOT_OFFERED = "I",
}
-- code -> { palette colour, text }; q / n are the partial codes for members without the addon
PC.CODE_TEXT = {
  A = { "available", "can pick up" },
  Q = { "accepted", "in log" },
  R = { "ready", "ready to turn in" },
  C = { "completed", "completed" },
  P = { "blocked", "missing a prerequisite" },
  L = { "blocked", "level too low" },
  F = { "blocked", "not available to them" },
  X = { "completed", "took another quest" },
  I = { "muted", "ignored" },
  q = { "accepted", "has it" },
  n = { "blocked", "not in their log" },
}
local REPLY_CODES = { A = true, Q = true, R = true, C = true, P = true, L = true, F = true, X = true, I = true }

local nonceCounter = 0

-- Splits on "|" keeping empty fields (plain find, no patterns).
local function Split(s)
  local out, start = {}, 1
  while true do
    local i = string.find(s, "|", start, true)
    if not i then out[#out + 1] = string.sub(s, start) return out end
    out[#out + 1] = string.sub(s, start, i - 1)
    start = i + 1
  end
end

local function StripRealm(name)
  return name and (string.match(name, "^([^%-]+)") or name)
end

local function DungeonSet(area)
  local set = {}
  for _, qid in ipairs(DQA.Database:GetDungeonQuests(area)) do set[qid] = true end
  return set
end

local function MyCode(qid)
  local QT = DQA.QuestTracker
  local st = QT:GetStatus(qid)
  if st == QT.STATUS.ACCEPTED and QT:IsReadyForTurnIn(qid) then return "R" end
  return PC.CODES[st] or "I"
end

PC.MyCode = MyCode

------------------------------------------------------------------------
-- Protocol

-- Reply messages for this character's status on the dungeon's quests, each at most MAX_LEN bytes.
function PC:EncodeReply(area, nonce, level)
  local items = {}
  for _, qid in ipairs(DQA.Database:GetDungeonQuests(area)) do items[#items + 1] = qid .. MyCode(qid) end
  local function header(i, n) return "1|S|" .. area .. "|" .. nonce .. "|" .. i .. "/" .. n .. "|" .. (level or 0) .. "|" end
  local room = self.MAX_LEN - #header(99, 99)
  local chunks, cur = {}, {}
  local len = 0
  for _, it in ipairs(items) do
    local add = #it + (#cur > 0 and 1 or 0)
    if #cur > 0 and len + add > room then
      chunks[#chunks + 1] = cur
      cur, len, add = {}, 0, #it
    end
    cur[#cur + 1] = it
    len = len + add
  end
  chunks[#chunks + 1] = cur
  local msgs = {}
  for i, c in ipairs(chunks) do msgs[i] = header(i, #chunks) .. table.concat(c, ",") end
  return msgs
end

-- Parsed message or nil for anything malformed.
function PC:Decode(msg)
  if type(msg) ~= "string" or #msg == 0 or #msg > 255 then return nil end
  local f = Split(msg)
  if f[1] ~= "1" then return nil end
  local area = string.match(f[3] or "", "^%d+$") and tonumber(f[3])
  local nonce = f[4]
  if not area or not nonce or not string.match(nonce, "^%w+$") or #nonce > 16 then return nil end
  local quests = DungeonSet(area)
  if not next(quests) then return nil end
  if f[2] == "R" and #f == 4 then
    return { kind = "R", area = area, nonce = nonce }
  end
  if f[2] ~= "S" or #f ~= 7 then return nil end
  local part, parts = string.match(f[5], "^(%d+)/(%d+)$")
  part, parts = tonumber(part), tonumber(parts)
  if not part or part < 1 or part > parts or parts > 50 then return nil end
  local level = string.match(f[6], "^%d+$") and tonumber(f[6])
  if not level or level > 200 then return nil end
  local codes = {}
  if f[7] ~= "" then
    local items, start = f[7], 1
    while start <= #items + 1 do
      local i = string.find(items, ",", start, true) or (#items + 1)
      local q, c = string.match(string.sub(items, start, i - 1), "^(%d+)(%a)$")
      q = tonumber(q)
      if not q or not quests[q] or not REPLY_CODES[c] then return nil end
      codes[q] = c
      start = i + 1
    end
  end
  return { kind = "S", area = area, nonce = nonce, part = part, parts = parts, level = level, codes = codes }
end

------------------------------------------------------------------------
-- Group and transport

-- Group members other than the player: { { name, unit } }.
function PC:Members()
  local out = {}
  if not (IsInGroup and IsInGroup()) then return out end
  local raid = IsInRaid and IsInRaid()
  local n = GetNumGroupMembers and GetNumGroupMembers() or 0
  local me = UnitName and UnitName("player")
  for i = 1, raid and n or (n - 1) do
    local unit = (raid and "raid" or "party") .. i
    local name = DQA.Utils.Readable(UnitName(unit))
    if name and name ~= me then out[#out + 1] = { name = name, unit = unit } end
  end
  return out
end

local function IsMember(name)
  for _, m in ipairs(PC:Members()) do if m.name == name then return m end end
end

local function CanSend()
  return (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
end

local function Send(msg)
  local channel = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
  if C_ChatInfo and C_ChatInfo.SendAddonMessage then
    C_ChatInfo.SendAddonMessage(PC.PREFIX, msg, channel)
  elseif SendAddonMessage then
    SendAddonMessage(PC.PREFIX, msg, channel)
  end
end

PC.listeners = {}

-- fn() is called whenever a result changes (request sent, reply merged, timeout).
function PC:OnChange(fn)
  self.listeners[#self.listeners + 1] = fn
end

local function Changed()
  for _, fn in ipairs(PC.listeners) do DQA:SafeCall("PartyCheck listener", fn) end
end

------------------------------------------------------------------------
-- Requests

-- nil when a check for area can start, else "no addon messages" / "pending" (a check for this dungeon is
-- still waiting for answers) / "not in a group" / "no dungeon".
function PC:CheckBlocked(area)
  if not area then return "no dungeon" end
  if not CanSend() then return "no addon messages" end
  if self.results[area] and self.results[area].pending then return "pending" end
  if #self:Members() == 0 then return "not in a group" end
  return nil
end

-- Asks the group; returns true or false plus the CheckBlocked reason.
function PC:Request(area)
  local why = self:CheckBlocked(area)
  if why then return false, why end
  local members = self:Members()
  nonceCounter = nonceCounter + 1
  local nonce = string.format("%x%x", math.floor((GetTime and GetTime() or 0) * 10) % 1048576, nonceCounter)
  local players = {}
  for _, m in ipairs(members) do players[m.name] = { unit = m.unit, codes = {}, addon = false } end
  self.results[area] = { area = area, nonce = nonce, pending = true, players = players }
  Send("1|R|" .. area .. "|" .. nonce)
  if C_Timer and C_Timer.After then
    C_Timer.After(self.TIMEOUT, function() PC:Finish(area, nonce) end)
  end
  Changed()
  return true
end

local function UnitHasQuest(unit, qid)
  if C_QuestLog and C_QuestLog.IsUnitOnQuest then return C_QuestLog.IsUnitOnQuest(unit, qid) and true or false end
  if IsUnitOnQuest and GetQuestLogIndexByID then
    local idx = GetQuestLogIndexByID(qid)
    if idx and idx > 0 then return IsUnitOnQuest(idx, unit) and true or false end
  end
  return nil
end

-- Timeout: members without a reply get the partial info the game has (quests in the player's log).
function PC:Finish(area, nonce)
  local res = self.results[area]
  if not res or res.nonce ~= nonce then return end
  res.pending = false
  local QT = DQA.QuestTracker
  for _, p in pairs(res.players) do
    if not p.addon then
      p.codes = {}
      for _, qid in ipairs(DQA.Database:GetDungeonQuests(area)) do
        if QT:IsOnQuest(qid) then
          local has = UnitHasQuest(p.unit, qid)
          if has ~= nil then p.codes[qid] = has and "q" or "n" end
        end
      end
    end
  end
  Changed()
end

function PC:OnAddonMessage(_, prefix, msg, _, sender)
  local U = DQA.Utils
  prefix, msg, sender = U.Readable(prefix), U.Readable(msg), U.Readable(sender)
  if prefix ~= self.PREFIX or not msg then return end
  local name = StripRealm(sender)
  if not name or name == (UnitName and UnitName("player")) or not IsMember(name) then return end
  local d = self:Decode(msg)
  if not d then return end
  if d.kind == "R" then
    local now = GetTime and GetTime() or 0
    local key = name .. ":" .. d.area
    local last = self.lastRequest[key]
    if last and now - last < self.TIMEOUT then return end
    self.lastRequest[key] = now
    for _, m in ipairs(self:EncodeReply(d.area, d.nonce, UnitLevel and UnitLevel("player"))) do Send(m) end
    return
  end
  local res = self.results[d.area]
  if not res or res.nonce ~= d.nonce then return end
  local p = res.players[name]
  if not p then return end
  if not p.addon then p.codes = {} end
  p.addon, p.level = true, d.level
  for q, c in pairs(d.codes) do p.codes[q] = c end
  Changed()
end

-- Share / missing-prerequisite hints for the last result of a dungeon.
function PC:Hints(area)
  local res, out = self.results[area], {}
  if not res then return out end
  local DB, QT = DQA.Database, DQA.QuestTracker
  local names = {}
  for name in pairs(res.players) do names[#names + 1] = name end
  table.sort(names)
  for _, qid in ipairs(DB:GetDungeonQuests(area)) do
    local mine = QT:IsOnQuest(qid)
    for _, name in ipairs(names) do
      local c = res.players[name].codes[qid]
      if c == "A" and mine then
        out[#out + 1] = name .. " can pick up " .. DB:GetQuestName(qid) .. " - you have it: share it"
      elseif c == "P" then
        out[#out + 1] = name .. " is missing a prerequisite for " .. DB:GetQuestName(qid)
      end
    end
  end
  return out
end

-- Automatic check on entering a dungeon (3.7.0, settings.autoPartyCheck): once per group make-up and dungeon,
-- again when the group changes inside. Silent: the hints show in the tracker.
PC.autoDone = {}   -- [area] = sorted member names checked last

function PC:AutoCheck(area)
  if not (area and DQA.settings.autoPartyCheck) then return end
  local names = {}
  for _, m in ipairs(self:Members()) do names[#names + 1] = m.name end
  if #names == 0 then return end
  table.sort(names)
  local sig = table.concat(names, ",")
  if self.autoDone[area] == sig then return end
  if self:Request(area) then self.autoDone[area] = sig end
end

-- Group changed: new members inside the dungeon get checked (after a moment: names may not be known yet).
function PC:OnRosterUpdate()
  local DC = DQA.DungeonChecklist
  if not (DC and DC.area) then return end
  if C_Timer and C_Timer.After then
    C_Timer.After(2, function()
      if DC.area then DQA:SafeCall("party auto check", PC.AutoCheck, PC, DC.area) end
    end)
  else
    self:AutoCheck(DC.area)
  end
end

function PC:OnInitialize()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(self.PREFIX)
  elseif RegisterAddonMessagePrefix then
    RegisterAddonMessagePrefix(self.PREFIX)
  end
  DQA:RegisterEvent("CHAT_MSG_ADDON", self, "OnAddonMessage")
  DQA:RegisterEvent("GROUP_ROSTER_UPDATE", self, "OnRosterUpdate")
end
