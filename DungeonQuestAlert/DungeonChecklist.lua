--[[
  DungeonQuestAlert - DungeonChecklist.lua
  Inside a dungeon: a small checklist of the quests you carry for it, with live objective progress.

    +--------------------------------------------+
    | The Deadmines quests                    [x] |
    | The Defias Brotherhood                      |
    |    Edwin VanCleef slain: 0/1                |
    | Red Silk Bandanas - ready                   |
    |    (check) Red Silk Bandana: 10/10          |
    +--------------------------------------------+

  Listed: quests in the log whose dungeon is this one (Data.quests[q].d) and quests or chain steps
  whose objectives are inside this instance (ins). Independent of the route (DQA.Route / Planner). Shown by UI/Tracker.lua.
]]

local _, ns = ...
local DQA = ns
local DC = DQA:RegisterModule("DungeonChecklist", {})

-- Dungeon area of the instance the player is in, or nil (outside, unknown instance, API missing).
function DC:CurrentArea()
  if not (IsInInstance and GetInstanceInfo) then return nil end
  local inside, kind = IsInInstance()
  if not inside or (kind ~= "party" and kind ~= "raid") then return nil end
  local id = select(8, GetInstanceInfo())
  local map = DQA.TravelData and DQA.TravelData.instances
  return id and map and map[id] or nil
end

-- Objective text for matching: nil when unreadable (secret value); the display keeps the original.
local function Plain(text)
  local v = DQA.Utils.Readable(text)
  return type(v) == "string" and v or nil
end

-- Objectives of a quest in the log: { { text, done } }. Modern API, else the legacy leaderboard, else {}.
local function Objectives(qid)
  local out = {}
  if C_QuestLog and C_QuestLog.GetQuestObjectives then
    local list = C_QuestLog.GetQuestObjectives(qid)
    if type(list) == "table" and #list > 0 then
      for _, o in ipairs(list) do
        if o.text and o.text ~= "" then
          out[#out + 1] = { text = o.text, plain = Plain(o.text), type = o.type, done = o.finished and true or false }
        end
      end
      return out
    end
  end
  if GetQuestLogIndexByID and GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
    local index = GetQuestLogIndexByID(qid)
    if index and index > 0 then
      for i = 1, GetNumQuestLeaderBoards(index) or 0 do
        local text, kind, finished = GetQuestLogLeaderBoard(i, index)
        if text and text ~= "" then
          out[#out + 1] = { text = text, plain = Plain(text), type = kind, done = finished and true or false }
        end
      end
    end
  end
  return out
end

-- Quest item name: client-localized when cached (else requested, GET_ITEM_INFO_RECEIVED refreshes),
-- else the English name from Data.items.
DC.requested = {}   -- [itemID] = true: item data already requested this session

function DC:ItemName(itemID)
  local name = GetItemInfo and DQA.Utils.Readable(GetItemInfo(itemID))
  if type(name) == "string" and name ~= "" then return name end
  if not self.requested[itemID] and C_Item and C_Item.RequestLoadItemDataByID then
    self.requested[itemID] = true   -- once per session: an item unknown to the server must not loop
    pcall(C_Item.RequestLoadItemDataByID, itemID)
  end
  local items = DQA.Data.items
  return items and items[itemID]
end

-- The loot table entry { itemID, { npcID... }, total } of a quest objective: the item whose name is in the
-- objective text (localized, else English), else the quest's only entry when it has one item objective.
function DC:LootFor(qid, text, itemObjectives)
  local step = DQA.Data.steps[qid]
  local lt = step and step.lt
  if not lt then return nil end
  for _, e in ipairs(text and lt or {}) do
    local loc = self:ItemName(e[1])
    local en = DQA.Data.items and DQA.Data.items[e[1]]
    if (loc and text:find(loc, 1, true)) or (en and text:find(en, 1, true)) then return e end
  end
  if #lt == 1 and itemObjectives == 1 then return lt[1] end
  return nil
end

DC.DROPPER_NAMES = 2   -- names shown in a "drops from" line; the rest as "and N more"

-- "A, B and N more" for a loot table entry.
function DC:DropperText(entry)
  local DB, names = DQA.Database, {}
  for i = 1, math.min(#entry[2], self.DROPPER_NAMES) do names[#names + 1] = DB:GetGiverName("npc", entry[2][i]) end
  if #names == 0 then return nil end
  local text = table.concat(names, ", ")
  local more = (entry[3] or #entry[2]) - #names
  if more > 0 then text = text .. " and " .. more .. " more" end
  return text
end

-- Adds loot (loot table entry) and droppers (text) to a quest's objectives.
local function AddLoot(qid, objectives)
  local items = 0
  for _, o in ipairs(objectives) do if o.type == "item" then items = items + 1 end end
  if items == 0 and #objectives == 1 then items = 1 end   -- no type (legacy API): a lone objective
  for _, o in ipairs(objectives) do
    if o.type == "item" or o.type == nil then
      o.loot = DC:LootFor(qid, o.plain, items)
      o.droppers = o.loot and DC:DropperText(o.loot) or nil
    end
  end
end

-- Quests in the log that belong to a dungeon: its own quests (d) and quests / chain steps whose
-- objectives are inside it (ins). Sorted quest IDs.
function DC:QuestIds(area)
  local QT, D = DQA.QuestTracker, DQA.Data
  local seen, ids = {}, {}
  local function add(qid)
    if not seen[qid] and QT:IsOnQuest(qid) then seen[qid] = true; ids[#ids + 1] = qid end
  end
  for qid, q in pairs(D.quests or {}) do
    if q.d == area or q.ins == area then add(qid) end
  end
  for qid, q in pairs(D.steps or {}) do
    if q.ins == area then add(qid) end
  end
  table.sort(ids)
  return ids
end

-- Number of those quests that are ready to turn in.
function DC:ReadyCount(area)
  local n = 0
  for _, qid in ipairs(self:QuestIds(area)) do
    if DQA.QuestTracker:IsReadyForTurnIn(qid) then n = n + 1 end
  end
  return n
end

-- Rows for the checklist: { quests = { { qid, title, ready, objectives } }, allReady }.
function DC:Collect(area)
  local QT, DB = DQA.QuestTracker, DQA.Database
  local ids = self:QuestIds(area)
  local result, allReady = { quests = {} }, #ids > 0
  for _, qid in ipairs(ids) do
    local ready = QT:IsReadyForTurnIn(qid)
    if not ready then allReady = false end
    local objectives = Objectives(qid)
    AddLoot(qid, objectives)
    result.quests[#result.quests + 1] = { qid = qid, title = DB:GetQuestName(qid), ready = ready,
      objectives = objectives }
  end
  result.allReady = allReady
  return result
end

-- Tracks the current instance (leave detection) and refreshes the tracker's checklist.
function DC:Update()
  local area = self:CurrentArea()
  if area ~= self.area then
    -- left a dungeon: offer its turn-in route (once there is a map position); entering one cancels that
    self.leftArea = (area == nil) and self.area or nil
    -- entering a dungeon (e.g. the next wing) ends a turn-in route that was opened automatically
    local R = DQA.Route
    if area and R and R.route and R.route.auto then R:End() end
    self.area, self.closed = area, nil   -- a new dungeon (or outside): a closed checklist may show again
    if DQA.LootReminder then DQA.LootReminder:OnArea(area) end
  end
  if self.leftArea then self:TryTurnIn() end
  if DQA.Tracker then DQA.Tracker:Refresh() end
end

function DC:OnItemInfo(_, itemID)
  local items = DQA.Data.items
  if self.area and items and items[itemID] and DQA.Tracker then DQA.Tracker:Refresh() end
end

DC.LEAVE_DISTANCE = 200   -- yards from the dungeon entrance before the turn-in route opens

-- After leaving a dungeon: open its turn-in route when the option is on, the dungeon is not hidden, at
-- least one of its quests is ready and no route for another dungeon is open. Waits (retried by the
-- events and NPCScanner:Tick) while there is no map position, while dead or a ghost (corpse run) and
-- while the player is still near the entrance (walking between wings); gives up when nothing is ready.
-- The route is marked auto: entering a dungeon ends it again.
function DC:TryTurnIn()
  local area = self.leftArea
  local S, QT, UI = DQA.settings, DQA.QuestTracker, DQA.Route
  if not S.routeTurnIn or QT:IsDungeonHidden(area) then self.leftArea = nil return end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
  local pos = DQA.NPCScanner:GetPlayerWorldPosition()
  if not pos then return end
  local e = DQA.TravelData.entrances and DQA.TravelData.entrances[area]
  local ep = e and DQA.Database:ResolvePoint(e[1], e[2], e[3])
  if ep and ep.continent == pos.continent
    and DQA.Utils.Distance(pos.x, pos.y, ep.x, ep.y) < self.LEAVE_DISTANCE then return end
  self.leftArea = nil
  if self:ReadyCount(area) == 0 then return end
  if UI.route and UI.route.area ~= area then return end
  if DQA.Route:Open(area, true) then
    DQA.Route.route.auto = true
    DQA.Route:Save()
    DQA:Print("Turn-in route for " .. DQA.Database:GetDungeonName(area) .. " started - see the tracker.")
  end
end

-- /dqa checklist: show it again after closing it.
function DC:Reopen()
  if not self:CurrentArea() then
    DQA:Print("The quest checklist is shown inside dungeons.")
    return
  end
  self.closed = nil
  self:Update()
end

function DC:OnInitialize()
  DQA:RegisterEvent("PLAYER_ENTERING_WORLD", self, "Update")
  DQA:RegisterEvent("ZONE_CHANGED_NEW_AREA", self, "Update")
  DQA:RegisterEvent("QUEST_LOG_UPDATE", self, "Update")
  -- quest item names arrive later on a cold cache: refresh the "drops from" lines (inside a dungeon only)
  DQA:RegisterEvent("GET_ITEM_INFO_RECEIVED", self, "OnItemInfo")
  DQA.QuestTracker:OnChange(function() DC:Update() end)
end
