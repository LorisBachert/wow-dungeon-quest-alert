-- Minimal WoW client API mock for offline tests of DungeonQuestAlert.
-- Only what the addon uses is modelled; the state lives in the global table MOCK.

MOCK = {
  time = 1000, chat = {}, sounds = {}, timers = {}, tickers = {}, events = {}, eventFrames = {},
  completed = {}, onQuest = {}, questComplete = {}, secretGUID = false, combat = false,
  player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.10, y = 0.10 },
  units = {}, waypoint = nil, bind = "Goldshire", hearthCD = 0, taxiNodes = {}, locale = "enUS", titles = {},
}

-- Map sizes in yards for the mocked maps (continent 0 = Eastern Kingdoms, 1 = Kalimdor)
local MAPS = {
  [1436] = { name = "Westfall", continent = 0, w = 3500, h = 2333, ox = 0, oy = 0 },
  [1453] = { name = "Stormwind City", continent = 0, w = 1344, h = 896, ox = 5000, oy = 5000 },
  [1454] = { name = "Orgrimmar", continent = 1, w = 1402, h = 935, ox = 0, oy = 0 },
  [1429] = { name = "Elwynn Forest", continent = 0, w = 3500, h = 2333, ox = 0, oy = -4000 },
  [1433] = { name = "Redridge Mountains", continent = 0, w = 2300, h = 1550, ox = 0, oy = -8000 },
  [1437] = { name = "Wetlands", continent = 0, w = 4100, h = 2750, ox = 0, oy = -11000 },
  [1455] = { name = "Ironforge", continent = 0, w = 790, h = 530, ox = 5000, oy = -5000 },
  [1411] = { name = "Durotar", continent = 1, w = 5000, h = 3400, ox = -3000, oy = -3000 },
  [1413] = { name = "The Barrens", continent = 1, w = 7000, h = 5000, ox = -10000, oy = -3000 },
  [1439] = { name = "Darkshore", continent = 1, w = 6500, h = 4350, ox = 5000, oy = 5000 },
  -- real Classic Era bounds (tools/map_bounds.py: ox = maxX, h = maxX - minX, oy = maxY, w = maxY - minY)
  [1441] = { name = "Thousand Needles", continent = 1, w = 4400, h = 2933.33, ox = -3966.67, oy = -433.33 },
  [1445] = { name = "Dustwallow Marsh", continent = 1, w = 5250, h = 3500, ox = -2033.33, oy = -975 },
  [1446] = { name = "Tanaris", continent = 1, w = 6900, h = 4600, ox = -5875, oy = -218.75 },
}
-- Continent maps (mapType 2) and the parent of every zone map
local CONTINENT_MAPS = { [1414] = "Kalimdor", [1415] = "Eastern Kingdoms" }
local function ParentMap(m) return m.continent == 1 and 1414 or 1415 end

-- Lua 5.1 compatibility helpers used by WoW code
math.atan2 = math.atan2 or math.atan
bit = {   -- arithmetic, so the mock runs on Lua 5.1 too (non-negative integers)
  band = function(a, b) local r, p = 0, 1; while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + p end; a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2 end; return r end,
  lshift = function(a, n) return a * 2 ^ n end,
}
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
function strsplit(sep, s)
  local out = {}
  for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
  return table.unpack(out)
end
issecretvalue = function(v) return MOCK.secretGUID and type(v) == "string" and v:find("^Creature") ~= nil end

-- Frames: every method exists; a few return useful values.
local FrameMT = {}
FrameMT.__index = function(t, k)
  local m = rawget(FrameMT, k)
  if m then return m end
  if type(k) == "string" and (k:sub(1, 1) == "_" or k:match("^%l")) then return nil end  -- fields
  return function() return nil end
end
function FrameMT.Show(self) self._shown = true; local s = self._scripts.OnShow if s then s(self) end end
function FrameMT.Hide(self)
  local was = self._shown
  self._shown = false
  local s = self._scripts.OnHide
  if was and s then s(self) end
end
function FrameMT.SetShown(self, v) if v then self:Show() else self:Hide() end end
function FrameMT.IsShown(self) return self._shown == true end
function FrameMT.IsVisible(self) return self._shown == true end
function FrameMT.SetScript(self, name, f) self._scripts[name] = f end
function FrameMT.GetScript(self, name) return self._scripts[name] end
function FrameMT.HookScript(self, name, f)
  local old = self._scripts[name]
  self._scripts[name] = function(...) if old then old(...) end f(...) end
end
function FrameMT.RegisterEvent(self, ev) MOCK.eventFrames[self] = true; self._events[ev] = true end
function FrameMT.UnregisterEvent(self, ev) self._events[ev] = nil end
function FrameMT.SetText(self, t) self._text = t end
function FrameMT.GetText(self) return self._text end
-- 14 per line of text, so frames sized from their text grow with it
function FrameMT.GetStringHeight(self)
  local _, breaks = tostring(self._text or ""):gsub("\n", "")
  return 14 * (breaks + 1)
end
function FrameMT.GetFont(self) return self._font or "Fonts\\TEMPLATE.TTF", self._fontSize or 12, self._fontFlags end
function FrameMT.SetFont(self, file, size, flags)
  self._font, self._fontSize, self._fontFlags = file, size, flags
  return true
end
function FrameMT.GetWidth(self) return 200 end
function FrameMT.SetHeight(self, h) self._height = h end
function FrameMT.GetHeight(self) return self._height or 20 end
function FrameMT.SetChecked(self, v) self._checked = v end
function FrameMT.GetChecked(self) return self._checked end
function FrameMT.IsMouseOver() return false end
function FrameMT.GetPoint() return "TOP", nil, "TOP", 0, -140 end
function FrameMT.SetEnabled(self, v)
  local was = self._enabled ~= false
  self._enabled = v and true or false
  local s = self._scripts[self._enabled and "OnEnable" or "OnDisable"]
  if s and was ~= self._enabled then s(self) end
end
function FrameMT.Enable(self) self:SetEnabled(true) end
function FrameMT.Disable(self) self:SetEnabled(false) end
function FrameMT.SetDesaturated(self, v) self._desaturated = v and true or false end
function FrameMT.IsEnabled(self) return self._enabled ~= false end
function FrameMT.GetCenter(self) return self._cx or 0, self._cy or 0 end
function FrameMT.SetVerticalScroll(self, v) self._scroll = v end
function FrameMT.SetAttribute(self, k, v) self._attrs = self._attrs or {}; self._attrs[k] = v end
function FrameMT.GetAttribute(self, k) return self._attrs and self._attrs[k] end
function FrameMT.GetLeft(self) return self._left or 100 end
function FrameMT.GetBottom(self) return self._bottom or 100 end
function FrameMT.GetEffectiveScale() return 1 end
local function NewFrame()
  local f = setmetatable({ _scripts = {}, _events = {}, _shown = true }, FrameMT)
  return f
end
function FrameMT.CreateFontString() return NewFrame() end
function FrameMT.CreateTexture() return NewFrame() end
function CreateFrame(kind, name, parent, template)
  local f = NewFrame()
  template = template or ""
  if template:find("BasicFrameTemplate") then f.TitleText = NewFrame() end
  if template:find("CheckButton") then f.Text = NewFrame() end
  if kind ~= "Frame" or name then f._shown = true end
  if name then _G[name] = f end
  return f
end
UIParent = NewFrame()
GameTooltip = NewFrame()
Minimap = NewFrame()
GameTooltip_Hide = function() end
UISpecialFrames = {}
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(MOCK.chat, msg) end }

-- Misc API
function GetTime() return MOCK.time end
function IsResting() return MOCK.resting == true end
function UnitIsDeadOrGhost() return MOCK.dead == true end
function GetCursorPosition() return MOCK.cursorX or 0, MOCK.cursorY or 0 end
function IsShiftKeyDown() return MOCK.shift == true end
function GetLocale() return MOCK.locale end
SOUNDKIT = { RAID_WARNING = 8959 }
function PlaySound(kit, channel) table.insert(MOCK.sounds, { kit = kit, channel = channel }) end
C_AddOns = { GetAddOnMetadata = function() return "2.0.0" end }
C_Timer = {
  After = function(_, f) table.insert(MOCK.timers, f) end,
  NewTicker = function(interval, f)
    local t = { f = f, Cancel = function(self) self.cancelled = true end }
    table.insert(MOCK.tickers, t)
    return t
  end,
}
function GetQuestDifficultyColor() return { r = 1, g = 1, b = 0 } end
Enum = { UIMapType = { Zone = 3 } }
Settings = nil

-- Units
function UnitFactionGroup() return MOCK.player.faction end
function UnitClass() return "Warrior", "WARRIOR", MOCK.player.classID end
function UnitRace() return "Human", "Human", MOCK.player.raceID or 1 end
-- MOCK.skills = { "Blacksmithing", ... } (skill line names); nil = skills not loaded yet
function GetNumSkillLines() return MOCK.skills and #MOCK.skills or 0 end
function GetSkillLineInfo(i) return MOCK.skills and MOCK.skills[i], false end
local SPELL_NAMES = { [2018] = "Blacksmithing", [2259] = "Alchemy", [2575] = "Mining" }
function GetSpellInfo(id) return SPELL_NAMES[id] end
function UnitLevel() return MOCK.player.level end
function UnitAffectingCombat() return MOCK.combat end
function UnitOnTaxi() return MOCK.onTaxi == true end
function UnitExists(u) return MOCK.units[u] ~= nil end
function UnitGUID(u) return MOCK.units[u] and MOCK.units[u].guid end
function UnitName(u) return MOCK.units[u] and MOCK.units[u].name end
function UnitIsDead(u) return MOCK.units[u] and MOCK.units[u].dead or false end
-- Combat log: MOCK.cleu = { timestamp, subevent, hideCaster, srcGUID, srcName, srcFlags, srcRaidFlags,
--   destGUID, destName, destFlags, destRaidFlags }
function CombatLogGetCurrentEventInfo() return (table.unpack or unpack)(MOCK.cleu or {}) end
function UnitIsPlayer(u) return MOCK.units[u] and MOCK.units[u].isPlayer or false end

-- Maps
local Vec = {}
Vec.__index = Vec
function Vec:GetXY() return self.x, self.y end
function CreateVector2D(x, y) return setmetatable({ x = x, y = y }, Vec) end
UiMapPoint = { CreateFromCoordinates = function(mapID, x, y) return { mapID = mapID, x = x, y = y } end }
C_SuperTrack = { SetSuperTrackedUserWaypoint = function() end }
C_Map = {
  GetBestMapForUnit = function() return MOCK.player.mapID end,
  GetPlayerMapPosition = function(mapID)
    if not MOCK.player.mapID or mapID ~= MOCK.player.mapID then return nil end
    return CreateVector2D(MOCK.player.x, MOCK.player.y)
  end,
  GetWorldPosFromMapPos = function(mapID, v)
    local m = MAPS[mapID]
    if not m then return nil end
    -- world x points north, y points west
    return m.continent, CreateVector2D(m.ox - v.y * m.h, m.oy - v.x * m.w)
  end,
  GetMapInfo = function(mapID)
    local m = MAPS[mapID]
    if CONTINENT_MAPS[mapID] then return { mapID = mapID, name = CONTINENT_MAPS[mapID], mapType = 2, parentMapID = 946 } end
    return m and { mapID = mapID, name = m.name, mapType = 3, parentMapID = ParentMap(m) }
  end,
  GetMapChildrenInfo = function()
    local out = {}
    for id, m in pairs(MAPS) do out[#out + 1] = { mapID = id, name = m.name, mapType = 3 } end
    return out
  end,
  GetAreaInfo = function(area)
    local names = { [40] = "Westfall", [1519] = "Stormwind City", [1637] = "Orgrimmar", [1581] = "The Deadmines",
      [12] = "Elwynn Forest", [87] = "Goldshire", [131] = "Kharanos", [44] = "Redridge Mountains",
      [11] = "Wetlands", [1537] = "Ironforge", [148] = "Darkshore",
      [1477] = "The Temple of Atal'Hakkar" }
    return names[area]
  end,
  CanSetUserWaypointOnMap = function() return true end,
  SetUserWaypoint = function(p) MOCK.waypoint = p end,
  ClearUserWaypoint = function() MOCK.waypoint = nil end,
}

-- Travel
function GetBindLocation() return MOCK.bind end
function GetItemCooldown() return MOCK.hearthCD or 0, 3600, 1 end
-- Item names: MOCK.itemNames = { [itemID] = "localized name" }; missing = not cached yet (nil)
function GetItemInfo(id) return MOCK.itemNames and MOCK.itemNames[id] end
C_Item = C_Item or {}
C_Item.GetItemNameByID = function(id) return MOCK.itemNames and MOCK.itemNames[id] end
C_Item.RequestLoadItemDataByID = function(id) MOCK.itemRequests = (MOCK.itemRequests or 0) + 1 end
function GetItemCount(id)
  if id == 6948 then return MOCK.hearthCount or 1 end
  return (MOCK.items and MOCK.items[id]) or 0
end
-- MOCK.spells = { [spellID] = true } (known spells)
function IsPlayerSpell(id) return MOCK.spells ~= nil and MOCK.spells[id] == true end
-- C_TaxiMap only answers for the map it is given: nodes carry the mapID (continent map) they belong to.
C_TaxiMap = { GetAllTaxiNodes = function(mapID)
  local out = {}
  for _, n in ipairs(MOCK.taxiNodes or {}) do if n.map == mapID then out[#out + 1] = n end end
  return out
end }
-- Legacy taxi API: MOCK.legacyNodes = { { name = "...", type = "CURRENT"|"REACHABLE"|"DISTANT"|"NONE" } }
function NumTaxiNodes() return #(MOCK.legacyNodes or {}) end
function TaxiNodeGetType(i) return MOCK.legacyNodes[i].type end
function TaxiNodeName(i) return MOCK.legacyNodes[i].name end
Enum.FlightPathState = { Current = 0, Reachable = 1, Unreachable = 2 }

-- Quests
C_QuestLog = {
  IsQuestFlaggedCompleted = function(id) return MOCK.completed[id] == true end,
  IsOnQuest = function(id) return MOCK.onQuest[id] == true end,
  IsComplete = function(id) return MOCK.questComplete[id] == true end,
  GetTitleForQuestID = function(id) return MOCK.titles[id] end,
  RequestLoadQuestByID = function() end,
  GetLogIndexForQuestID = function() return nil end,
  GetNumQuestLogEntries = function() return MOCK.logCount or 0, MOCK.logCount or 0 end,
  -- MOCK.logEntries = { { title, isHeader }, ... } (with zone headers); else MOCK.logCount quests, no headers
  GetInfo = function(i)
    if MOCK.logEntries then
      local e = MOCK.logEntries[i]
      return e and { title = e[1], isHeader = e[2] == true }
    end
    if i <= (MOCK.logCount or 0) then return { title = "Quest " .. i, isHeader = false } end
  end,
  -- MOCK.objectives[qid] = { { text, finished, numFulfilled, numRequired }, ... }; MOCK.noModernObjectives hides it
  GetQuestObjectives = function(id) return MOCK.objectives and MOCK.objectives[id] end,
}
-- Legacy quest log leaderboard (fallback): the log index is the quest ID itself in the mock
function GetQuestLogIndexByID(id) return MOCK.onQuest[id] and id or 0 end
-- no mocked objectives: one unknown objective (a quest is never ready by default)
function GetNumQuestLeaderBoards(index) local o = MOCK.objectives and MOCK.objectives[index]; return o and #o or 1 end
function GetQuestLogLeaderBoard(i, index)
  local o = MOCK.objectives and MOCK.objectives[index] and MOCK.objectives[index][i]
  if not o then return nil end
  return o.text, "monster", o.finished
end
-- Instances: MOCK.instance = { type = "party", id = 36 } or nil (outside)
function IsInInstance()
  if MOCK.instance then return true, MOCK.instance.type end
  return false, "none"
end
function GetInstanceInfo()
  local i = MOCK.instance
  if not i then return "World", "none", 0, "", 0, 0, false, 0 end
  return i.name or "Instance", i.type, 1, "Normal", 5, 0, false, i.id
end
C_GossipInfo = { GetAvailableQuests = function() return MOCK.gossipQuests or {} end }
function GetNumAvailableQuests() return 0 end
function GetAvailableQuestInfo() return nil end
function GetQuestID() return MOCK.detailQuestID end

-- Test helpers
function MOCK.Fire(event, ...)
  for f in pairs(MOCK.eventFrames) do
    if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
  end
end
function MOCK.RunTimers()
  local list = MOCK.timers
  MOCK.timers = {}
  for _, f in ipairs(list) do f() end
end
function MOCK.Tick()
  for _, t in ipairs(MOCK.tickers) do if not t.cancelled then t.f() end end
end
function MOCK.Reset()
  MOCK.chat, MOCK.sounds = {}, {}
end

-- Group and addon messages: MOCK.party = { "Sam", "Alex" } (party1..n), MOCK.sent = { { prefix, msg, channel } },
-- MOCK.unitQuests = { Sam = { [qid] = true } } for C_QuestLog.IsUnitOnQuest
MOCK.party, MOCK.sent, MOCK.unitQuests, MOCK.prefixes = {}, {}, {}, {}
C_ChatInfo = {
  RegisterAddonMessagePrefix = function(p) MOCK.prefixes[p] = true; return true end,
  SendAddonMessage = function(prefix, msg, channel)
    table.insert(MOCK.sent, { prefix = prefix, msg = msg, channel = channel })
    return true
  end,
}
function IsInGroup() return #MOCK.party > 0 end
function IsInRaid() return MOCK.inRaid == true end
function UnitIsGroupLeader() return MOCK.isLeader == true end
function UnitIsGroupAssistant() return false end
-- Raid target icons: MOCK.raidTargets[unit] = index; SetRaidTarget toggles like the client
MOCK.raidTargets, MOCK.raidCalls = {}, 0
function SetRaidTarget(u, i)
  MOCK.raidCalls = MOCK.raidCalls + 1
  if MOCK.raidTargets[u] == i then MOCK.raidTargets[u] = nil else MOCK.raidTargets[u] = i end
end
function GetRaidTargetIndex(u) return MOCK.raidTargets[u] end
-- CVars: MOCK.cvars[name] = string value
MOCK.cvars = { nameplateShowFriends = "0", nameplateShowFriendlyNPCs = "0" }
function GetCVar(n) return MOCK.cvars[n] end
function SetCVar(n, v) MOCK.cvars[n] = tostring(v) end
function InCombatLockdown() return MOCK.combat == true end
function GetNumGroupMembers() return #MOCK.party > 0 and (#MOCK.party + 1) or 0 end
local baseUnitName = UnitName
function UnitName(u)
  local i = type(u) == "string" and tonumber(u:match("^party(%d)$"))
  if i then return MOCK.party[i] end
  if u == "player" then return "Me" end
  return baseUnitName(u)
end
C_QuestLog.IsUnitOnQuest = function(unit, qid)
  local name = UnitName(unit)
  return name and MOCK.unitQuests[name] and MOCK.unitQuests[name][qid] == true or false
end
