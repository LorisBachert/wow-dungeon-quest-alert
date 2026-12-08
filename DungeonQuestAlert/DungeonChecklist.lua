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
  whose objectives are inside this instance (ins). Independent of the route (RouteUI / Planner).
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

-- Objectives of a quest in the log: { { text, done } }. Modern API, else the legacy leaderboard, else {}.
local function Objectives(qid)
  local out = {}
  if C_QuestLog and C_QuestLog.GetQuestObjectives then
    local list = C_QuestLog.GetQuestObjectives(qid)
    if type(list) == "table" and #list > 0 then
      for _, o in ipairs(list) do
        if o.text and o.text ~= "" then out[#out + 1] = { text = o.text, done = o.finished and true or false } end
      end
      return out
    end
  end
  if GetQuestLogIndexByID and GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
    local index = GetQuestLogIndexByID(qid)
    if index and index > 0 then
      for i = 1, GetNumQuestLeaderBoards(index) or 0 do
        local text, _, finished = GetQuestLogLeaderBoard(i, index)
        if text and text ~= "" then out[#out + 1] = { text = text, done = finished and true or false } end
      end
    end
  end
  return out
end

-- Rows for the checklist: { quests = { { qid, title, ready, objectives } }, allReady }.
function DC:Collect(area)
  local QT, DB, D = DQA.QuestTracker, DQA.Database, DQA.Data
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
  local result, allReady = { quests = {} }, #ids > 0
  for _, qid in ipairs(ids) do
    local ready = QT:IsReadyForTurnIn(qid)
    if not ready then allReady = false end
    result.quests[#result.quests + 1] = { qid = qid, title = DB:GetQuestName(qid), ready = ready,
      objectives = Objectives(qid) }
  end
  result.allReady = allReady
  return result
end
