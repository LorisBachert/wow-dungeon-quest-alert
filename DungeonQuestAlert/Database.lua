--[[
  DungeonQuestAlert - Database.lua
  Indexes over the generated quest data (Data/QuestData.lua), zone map resolution,
  world positions of quest givers, learned positions and client-localized names.

  Everything is keyed by numeric IDs (quest ID, NPC ID, object ID, area ID, uiMap ID).
  English names in the data file are fallbacks only.
]]

local _, ns = ...
local DQA = ns
local DB = DQA:RegisterModule("Database", {})

-- Recommended level range per dungeon (area ID; a dungeon with wings per wing area, Data.wings).
DB.LEVEL_RANGES = {
  [2437] = { 13, 18 }, [718] = { 17, 24 }, [1581] = { 17, 26 }, [209] = { 22, 30 },
  [719] = { 24, 32 }, [717] = { 24, 32 }, [721] = { 29, 38 }, [491] = { 29, 38 },
  [722] = { 37, 46 }, [1337] = { 41, 51 }, [1176] = { 44, 54 },
  [2100] = { 46, 55 }, [1477] = { 50, 56 }, [1584] = { 52, 60 }, [2057] = { 58, 60 },
  -- wings (3.14.0, ForeverDungeonJournal's ranges)
  [907961] = { 30, 38 }, [907962] = { 33, 41 }, [907963] = { 36, 44 }, [907964] = { 38, 46 },   -- Scarlet Monastery
  [915831] = { 55, 60 }, [915832] = { 58, 60 },                                                 -- Blackrock Spire
  [925571] = { 54, 60 }, [925572] = { 56, 60 }, [925573] = { 56, 60 },                          -- Dire Maul
  [920171] = { 58, 60 }, [920172] = { 58, 60 },                                                 -- Stratholme
  -- Forever-only dungeons (Forever group finder ranges)
  [16919] = { 13, 20 }, [16611] = { 15, 22 }, [16732] = { 26, 33 }, [16544] = { 28, 35 },
  [16550] = { 35, 40 }, [16842] = { 40, 45 }, [16620] = { 48, 53 }, [16554] = { 55, 60 }, [16667] = { 58, 60 },
}

DB.byGiver = {}      -- "npc:<id>" / "object:<id>" -> { questID, ... }
DB.byDungeon = {}    -- dungeon area ID -> { questID, ... } (sorted by level)
DB.dungeonOrder = {} -- dungeon area IDs sorted by level range
DB.zoneMap = {}      -- zone area ID -> uiMapID (resolved at login)
DB.byContinent = {}  -- continent ID -> { giver position entries }

local Data

local function GiverKey(kind, id) return kind .. ":" .. id end
DB.GiverKey = GiverKey

------------------------------------------------------------------------
-- Indexes
------------------------------------------------------------------------

function DB:OnInitialize()
  Data = ns.Data
  for questID, q in pairs(Data.quests) do
    if q.g then
      for _, npcID in ipairs(q.g) do
        local key = GiverKey("npc", npcID)
        self.byGiver[key] = self.byGiver[key] or {}
        table.insert(self.byGiver[key], questID)
      end
    end
    if q.o then
      for _, objID in ipairs(q.o) do
        local key = GiverKey("object", objID)
        self.byGiver[key] = self.byGiver[key] or {}
        table.insert(self.byGiver[key], questID)
      end
    end
    self.byDungeon[q.d] = self.byDungeon[q.d] or {}
    table.insert(self.byDungeon[q.d], questID)
  end
  for area, list in pairs(self.byDungeon) do
    table.sort(list, function(a, b)
      local qa, qb = Data.quests[a], Data.quests[b]
      if (qa.l or 0) ~= (qb.l or 0) then return (qa.l or 0) < (qb.l or 0) end
      return a < b
    end)
    table.insert(self.dungeonOrder, area)
  end
  table.sort(self.dungeonOrder, function(a, b)
    local ra, rb = self.LEVEL_RANGES[a] or { 99 }, self.LEVEL_RANGES[b] or { 99 }
    if ra[1] ~= rb[1] then return ra[1] < rb[1] end
    return a < b
  end)
end

function DB:OnLogin()
  self:ResolveZones()
  self:BuildPositions()
end

function DB:GetCounts()
  local quests, givers = 0, 0
  for _ in pairs(Data.quests) do quests = quests + 1 end
  for _ in pairs(self.byGiver) do givers = givers + 1 end
  return quests, givers
end

function DB:GetQuest(questID) return questID and Data.quests[questID] end
function DB:GetQuestsForGiver(kind, id) return self.byGiver[GiverKey(kind, id)] end
function DB:IsGiver(kind, id) return kind ~= nil and self.byGiver[GiverKey(kind, id)] ~= nil end
function DB:GetDungeonQuests(area) return self.byDungeon[area] or {} end

-- Hand-maintained notes (Data/QuestNotes.lua): { w = "out"|"both"|nil, tip, skip }.
function DB:GetNote(questID) return questID and ns.QuestNotes and ns.QuestNotes[questID] end
-- Where the quest's objectives are done: "in" (default), "out" (outside the instance) or "both".
function DB:Where(questID)
  local n = self:GetNote(questID)
  return (n and n.w) or "in"
end
-- Why the quest is not worth the effort (nil: it is).
function DB:NotWorth(questID)
  local n = self:GetNote(questID)
  return n and n.skip
end
-- Quests that must be in the quest log for this quest to start (QuestNotes `log`), or nil.
function DB:NeedsInLog(questID)
  local n = self:GetNote(questID)
  return n and n.log
end
DB.WHERE_TEXT = { out = "outside the dungeon", both = "inside or outside" }
-- Short tags after a quest title: "· outside the dungeon", "· not worth it".
function DB:NoteTags(questID)
  local K, out = DQA.UIKit, ""
  local w = self.WHERE_TEXT[self:Where(questID)]
  if w then out = out .. K.Paint("muted", K.DOT .. w) end
  if self:NotWorth(questID) then out = out .. K.Paint("blocked", K.DOT .. "not worth it") end
  return out
end
-- Tooltip text: the tip, where, and why it is not worth it (nil when there is no note).
function DB:NoteTooltip(questID)
  local n = self:GetNote(questID)
  if not n then return nil end
  local t = {}
  if n.tip then t[#t + 1] = n.tip end
  if self.WHERE_TEXT[n.w or ""] then t[#t + 1] = "Done " .. self.WHERE_TEXT[n.w] .. "." end
  if n.skip then t[#t + 1] = "Not worth it: " .. n.skip end
  return #t > 0 and table.concat(t, "\n") or nil
end

------------------------------------------------------------------------
-- Localized names (client language), with English fallbacks
------------------------------------------------------------------------

DB.requested = {}   -- quest IDs whose title was requested (tests reset entries)
local requested = DB.requested

-- Client-localized quest title, or nil. Unknown titles are requested once (answered by QUEST_DATA_LOAD_RESULT).
function DB:GetCachedQuestTitle(questID)
  local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID)
  if title and title ~= "" then return title end
  if not requested[questID] and C_QuestLog.RequestLoadQuestByID then
    requested[questID] = true
    C_QuestLog.RequestLoadQuestByID(questID)
  end
  return nil
end

function DB:GetQuestName(questID)
  local title = self:GetCachedQuestTitle(questID)
  if title then return title end
  local q, s = Data.quests[questID], Data.steps and Data.steps[questID]
  return (q and q.n) or (s and s.n) or ("Quest " .. tostring(questID))
end

-- C_Map wrappers: nil when the API is missing.
local function AreaInfo(area)
  return C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(area)
end

local function MapInfo(mapID)
  return C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
end

-- Dungeons whose client area name is the zone's sub-zone, not the dungeon: area 1477 is "The Temple of
-- Atal'Hakkar", the instance is "Sunken Temple". For these: the instance name seen inside (GetInstanceInfo, in the
-- client's locale), else the data name on English clients, else the area name.
DB.INSTANCE_NAMED = { [1477] = true }

function DB:RememberDungeonName(area, name)
  if area and self.INSTANCE_NAMED[area] and name and name ~= "" then
    self:RememberGiverName("dungeon", area, name)
  end
end

------------------------------------------------------------------------
-- Wings (3.14.0): a dungeon with wings is one dungeon per wing (Data.wings: wing area -> { base, wing })
------------------------------------------------------------------------

-- The dungeon area of a wing (Scarlet Monastery 796 for 907962), else the area itself.
function DB:BaseArea(area)
  local w = Data.wings and Data.wings[area]
  return w and w[1] or area
end

-- Wing areas of a dungeon area, sorted (nil when it has none).
DB.wingCache = {}
function DB:WingsOf(base)
  local list = self.wingCache[base]
  if list == nil then
    list = {}
    for area, w in pairs(Data.wings or {}) do
      if w[1] == base then list[#list + 1] = area end
    end
    table.sort(list)
    if #list == 0 then list = false end
    self.wingCache[base] = list
  end
  return list or nil
end

-- English wing name ("East") of a wing area, else nil.
function DB:WingName(area)
  local w = Data.wings and Data.wings[area]
  return w and w[2] or nil
end

-- Wing areas a quest has objectives in when there are several (the first is its own), else nil.
function DB:QuestWings(qid)
  return Data.questWings and Data.questWings[qid] or nil
end

function DB:GetDungeonName(area)
  local wing = Data.wings and Data.wings[area]
  if wing then
    local loc = GetLocale()
    if (loc == "enUS" or loc == "enGB") and Data.dungeons[area] then return Data.dungeons[area] end
    local base = AreaInfo(wing[1])
    if not base or base == "" then base = wing[3] end
    return base .. ": " .. wing[2]
  end
  if self.INSTANCE_NAMED[area] then
    local loc = GetLocale()
    local names = DQA.savedDB and DQA.savedDB.names
    local seen = names and names[loc] and names[loc][GiverKey("dungeon", area)]
    if seen then return seen end
    if (loc == "enUS" or loc == "enGB") and Data.dungeons[area] then return Data.dungeons[area] end
  end
  local name = AreaInfo(area)
  if name and name ~= "" then return name end
  return Data.dungeons[area] or ("Area " .. tostring(area))
end

function DB:GetZoneName(area)
  local name = AreaInfo(area)
  if name and name ~= "" then return name end
  local z = Data.zones[area]
  return z and z[1] or ("Area " .. tostring(area))
end

-- NPC names have no ID lookup API; the localized name is remembered when the NPC is seen.
function DB:GetGiverName(kind, id)
  local names = DQA.savedDB and DQA.savedDB.names
  local seen = names and names[GetLocale()] and names[GetLocale()][GiverKey(kind, id)]
  if seen then return seen end
  local rec = (kind == "npc" and Data.npcs[id]) or (kind == "object" and Data.objects[id])
  return rec and rec.n or ("#" .. tostring(id))
end

function DB:RememberGiverName(kind, id, name)
  name = DQA.Utils.Readable(name)
  if not name or not DQA.savedDB then return end
  local loc = GetLocale()
  DQA.savedDB.names[loc] = DQA.savedDB.names[loc] or {}
  DQA.savedDB.names[loc][GiverKey(kind, id)] = name
end

------------------------------------------------------------------------
-- Zone resolution: area ID -> uiMapID
------------------------------------------------------------------------

local function MapName(mapID)
  if not mapID or mapID == 0 then return nil end
  local info = MapInfo(mapID)
  return info and info.name
end

function DB:ResolveZones()
  -- Index of all zone maps by their (client-localized) name.
  local byName = {}
  for _, root in ipairs({ 947, 946 }) do
    local ok, children = pcall(C_Map and C_Map.GetMapChildrenInfo, root, nil, true)
    if ok and children then
      for _, info in ipairs(children) do
        if info.mapType == Enum.UIMapType.Zone and info.name and not byName[info.name] then
          byName[info.name] = info.mapID
        end
      end
    end
  end
  self.zoneMap = {}
  for area, z in pairs(Data.zones) do
    local areaName = AreaInfo(area)
    local classic, modern = z[2], z[3]
    local mapID
    if areaName and MapName(classic) == areaName then
      mapID = classic
    elseif areaName and MapName(modern) == areaName then
      mapID = modern
    elseif areaName and byName[areaName] then
      mapID = byName[areaName]
    elseif MapName(classic) then
      mapID = classic
    elseif MapName(modern) then
      mapID = modern
    end
    self.zoneMap[area] = mapID
    if not mapID then DQA:Debug("No map found for zone " .. tostring(areaName or z[1])) end
  end
  -- Extra zones used only by the travel data (Elwynn, Forever-only zones): { name, uiMapID }
  local extra = DQA.TravelData and DQA.TravelData.zones
  for area, z in pairs(extra or {}) do
    if not self.zoneMap[area] then
      self.zoneMap[area] = MapName(z[2]) and z[2] or nil
      if not self.zoneMap[area] then DQA:Debug("No map found for travel zone " .. tostring(z[1])) end
    end
  end
end

-- Zone area ID of a uiMapID (reverse of zoneMap), or nil. Prefers quest-data zones over travel-only zones.
function DB:AreaForMap(mapID)
  if not mapID then return nil end
  local best
  for area, m in pairs(self.zoneMap or {}) do
    if m == mapID then
      if Data.zones[area] then return area end
      best = best or area
    end
  end
  return best
end

function DB:GetZoneResolution()
  local total, resolved = 0, 0
  for area in pairs(Data.zones) do
    total = total + 1
    if self.zoneMap[area] then resolved = resolved + 1 end
  end
  return resolved, total
end

------------------------------------------------------------------------
-- Giver positions in world coordinates (yards)
------------------------------------------------------------------------

local function WorldPos(mapID, x, y)
  if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
  local continent, pos = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(x, y))
  if not continent or not pos then return nil end
  local wx, wy = pos:GetXY()
  return continent, wx, wy
end
DB.WorldPos = WorldPos

-- Position from a zone area ID and map percentages (0-100): Pos = { continent, x, y, mapID, mapX, mapY, area }
function DB:ResolvePoint(area, xPct, yPct)
  local mapID = self.zoneMap[area]
  if not mapID or not xPct or not yPct then return nil end
  local mx, my = xPct / 100, yPct / 100
  local continent, wx, wy = WorldPos(mapID, mx, my)
  if not continent then return nil end
  return { continent = continent, x = wx, y = wy, mapID = mapID, mapX = mx, mapY = my, area = area }
end

-- Entry: { kind, id, continent, x, y, mapID, mapX, mapY, learned }
function DB:BuildPositions()
  self.byContinent = {}
  local learned = DQA.savedDB and DQA.savedDB.learned or {}
  local function add(e)
    self.byContinent[e.continent] = self.byContinent[e.continent] or {}
    table.insert(self.byContinent[e.continent], e)
  end
  local function addSpawns(kind, id, spawns)
    local l = learned[GiverKey(kind, id)]
    if l and l.continent then
      add({ kind = kind, id = id, continent = l.continent, x = l.x, y = l.y,
            mapID = l.mapID, mapX = l.mapX, mapY = l.mapY, learned = true })
      return
    end
    for _, s in ipairs(spawns or {}) do
      local mapID = self.zoneMap[s[1]]
      if mapID then
        local mx, my = s[2] / 100, s[3] / 100
        local continent, wx, wy = WorldPos(mapID, mx, my)
        if continent then
          add({ kind = kind, id = id, continent = continent, x = wx, y = wy,
                mapID = mapID, mapX = mx, mapY = my })
        end
      end
    end
  end
  for id, rec in pairs(Data.npcs) do addSpawns("npc", id, rec.s) end
  for id, rec in pairs(Data.objects) do addSpawns("object", id, rec.s) end
  -- Learned givers whose static data had no usable position (e.g. inside Blackrock Mountain).
  for key, l in pairs(learned) do
    local kind, id = key:match("^(%a+):(%d+)$")
    id = tonumber(id)
    if kind and id and l.continent and self.byGiver[key] then
      local found = false
      for _, e in ipairs(self.byContinent[l.continent] or {}) do
        if e.kind == kind and e.id == id then found = true break end
      end
      if not found then
        add({ kind = kind, id = id, continent = l.continent, x = l.x, y = l.y,
              mapID = l.mapID, mapX = l.mapX, mapY = l.mapY, learned = true })
      end
    end
  end
end

function DB:GetGiversOnContinent(continent)
  return self.byContinent[continent] or {}
end

-- Nearest known spawn of a giver to a world position (or the first spawn if pos is nil).
function DB:GetNearestSpawn(kind, id, pos)
  local best, bestDist
  for _, list in pairs(self.byContinent) do
    for _, e in ipairs(list) do
      if e.kind == kind and e.id == id then
        local d = (pos and e.continent == pos.continent) and DQA.Utils.Distance(pos.x, pos.y, e.x, e.y) or math.huge
        if not best or d < bestDist then best, bestDist = e, d end
      end
    end
  end
  return best, bestDist ~= math.huge and bestDist or nil
end

-- Store the exact position of a giver (the player is standing next to it).
function DB:Learn(kind, id, pos)
  if not DQA.savedDB or not pos or not self:IsGiver(kind, id) then return end
  local key = GiverKey(kind, id)
  local old = DQA.savedDB.learned[key]
  if old and old.continent == pos.continent and DQA.Utils.Distance(old.x, old.y, pos.x, pos.y) < 3 then return end
  DQA.savedDB.learned[key] = { continent = pos.continent, x = pos.x, y = pos.y,
                               mapID = pos.mapID, mapX = pos.mapX, mapY = pos.mapY }
  self:BuildPositions()
  DQA:Debug("Learned position of " .. self:GetGiverName(kind, id))
end

function DB:ForgetLearned()
  if DQA.savedDB then DQA.savedDB.learned = {} end
  self:BuildPositions()
end

-- Where to pick up a quest: nearest giver entry and its zone text.
function DB:GetPickupInfo(questID, pos)
  local q = Data.quests[questID] or (Data.steps and Data.steps[questID])
  if not q then return nil end
  local best, bestDist, bestKind, bestID
  for _, kindList in ipairs({ { "npc", q.g }, { "object", q.o } }) do
    for _, id in ipairs(kindList[2] or {}) do
      local e, d = self:GetNearestSpawn(kindList[1], id, pos)
      local better = not bestKind
        or (e and not best)
        or (e and best and d and (not bestDist or d < bestDist))
      if better then
        best, bestDist, bestKind, bestID = e, d, kindList[1], id
      end
    end
  end
  if not bestKind then return nil end
  local zoneText
  if best and best.mapID then
    local info = MapInfo(best.mapID)
    zoneText = info and info.name
  end
  return { kind = bestKind, id = bestID, entry = best, distance = bestDist,
           zoneText = zoneText or "inside the dungeon / Blackrock Mountain" }
end
