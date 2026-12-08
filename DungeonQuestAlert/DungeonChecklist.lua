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
    result.quests[#result.quests + 1] = { qid = qid, title = DB:GetQuestName(qid), ready = ready,
      objectives = Objectives(qid) }
  end
  result.allReady = allReady
  return result
end

------------------------------------------------------------------------
-- Frame
------------------------------------------------------------------------

local WIDTH, MAX_LINES = 260, 12

function DC:Create()
  if self.frame then return self.frame end
  local K = DQA.UIKit
  local f = K.TrackerFrame("DungeonQuestAlertChecklist", WIDTH, "checklistPos", { "TOPRIGHT", "TOPRIGHT", -220, -220 })
  f:SetScript("OnClick", function(self) self.dragging = nil end)
  K.SetTooltip(f, "Dungeon quest checklist", "The quests you carry for this dungeon and their objectives. " ..
    "Drag to move. Turn it off in the options.")
  f.close:SetScript("OnClick", function()
    DC.closed = true
    f:Hide()
  end)
  K.SetTooltip(f.close, "Close checklist", "Hide the checklist until you enter a dungeon again " ..
    "(/dqa checklist shows it again).")

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 8, -7)
  title:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
  title:SetJustifyH("LEFT")
  title:SetTextColor(K.RGB("header"))
  f.title = title

  local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
  body:SetWidth(WIDTH - 16)
  body:SetJustifyH("LEFT")
  f.body = body

  self.frame = f
  return f
end

-- Text lines for the collected quests (at most MAX_LINES, then "+N more").
function DC:Lines(c)
  local K, CHECK = DQA.UIKit, DQA.RouteUI.CHECK
  local lines = {}
  for _, q in ipairs(c.quests) do
    lines[#lines + 1] = q.ready and (K.Paint("ready", q.title) .. K.Paint("ready", " - ready"))
      or K.Paint("accepted", q.title)
    for _, o in ipairs(q.objectives) do
      lines[#lines + 1] = "    " .. (o.done and (CHECK .. " " .. K.Paint("completed", o.text)) or o.text)
    end
  end
  if #lines > MAX_LINES then
    local more = #lines - (MAX_LINES - 1)
    for i = #lines, MAX_LINES, -1 do lines[i] = nil end
    lines[#lines + 1] = K.Paint("muted", "+" .. more .. " more")
  end
  if c.allReady then lines[#lines + 1] = K.Paint("ready", "All done - leave the dungeon to turn in") end
  return lines
end

-- Shows, refreshes or hides the checklist for where the player is now.
function DC:Update()
  local area = self:CurrentArea()
  if area ~= self.area then
    -- left a dungeon: offer its turn-in route (once there is a map position); entering one cancels that
    self.leftArea = (area == nil) and self.area or nil
    -- entering a dungeon (e.g. the next wing) ends a turn-in route that was opened automatically
    local UI = DQA.RouteUI
    if area and UI and UI.route and UI.route.auto then UI:End() end
    self.area, self.closed = area, nil   -- a new dungeon (or outside): a closed checklist may show again
  end
  if self.leftArea then self:TryTurnIn() end
  local c = (DQA.settings.checklist and area and not self.closed) and self:Collect(area) or nil
  if not c or #c.quests == 0 then
    if self.frame then self.frame:Hide() end
    return
  end
  local f = self:Create()
  f.title:SetText(DQA.Database:GetDungeonName(area) .. " quests")
  f.body:SetText(table.concat(self:Lines(c), "\n"))
  f:SetHeight(math.max(44, (f.title:GetStringHeight() or 14) + (f.body:GetStringHeight() or 14) + 22))
  f:Show()
end

DC.LEAVE_DISTANCE = 200   -- yards from the dungeon entrance before the turn-in route opens

-- After leaving a dungeon: open its turn-in route when the option is on, the dungeon is not hidden, at
-- least one of its quests is ready and no route for another dungeon is open. Waits (retried by the
-- events and NPCScanner:Tick) while there is no map position, while dead or a ghost (corpse run) and
-- while the player is still near the entrance (walking between wings); gives up when nothing is ready.
-- The route is marked auto: entering a dungeon ends it again.
function DC:TryTurnIn()
  local area = self.leftArea
  local S, QT, UI = DQA.settings, DQA.QuestTracker, DQA.RouteUI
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
  DQA.QuestTracker:OnChange(function() DC:Update() end)
end
