--[[
  DungeonQuestAlert - UI/DungeonsPage.lua
  Dungeons tab of the main window: all dungeons (left) and the selected dungeon's quests (right).

    Level 20 - 2 ready - 5 open - 3 completed   [ ] Show hidden (1)  [ ] Only my level range  [x] Show completed  [?]
    +- dungeons ---------------+ +- details ------------------------------------------------+
    | (icon) The Deadmines 17-26| | The Deadmines             [Plan route] [Turn in] [...]  |
    |   [=====-------]          | | Level 17-26 (your level range) - Open                   |
    | (icon) Wailing Caverns ...| | 2 to pick up - 1 in your log - 3 completed               |
    |                           | |----------------------------------------------------------|
    |                           | | To pick up (2)                                           |
    |                           | |   Quest name (level 22)                             [pin]|
    |                           | |   Giver - Zone - 110 m north-east                        |
    |                           | | In your quest log (1)  /  Not available yet (n)          |
    |                           | | [+] Completed (3)            (collapsed by default)      |
    +---------------------------+ +----------------------------------------------------------+

  "..." opens a small menu: Hide / Unhide (this character), Add to route / Remove from route (plans this
  dungeon's quests into the open route, DQA.Route:AddDungeon) and Check party.
  "Ready" = dungeon in your level range, not completed, and every quest you can currently
  obtain for it is already in your quest log. Ready dungeons are highlighted.

  Hidden dungeons (per character, QuestTracker:SetDungeonHidden; right-click a row or the menu):
  not listed unless "Show hidden" is on (then greyed with "(hidden)"), not counted in the summary,
  no alerts, never added to a route as an "other dungeon".
]]

local _, ns = ...
local DQA = ns
local Overview = DQA:RegisterModule("DungeonsPage", {})

local ROW_HEIGHT = 30
local LIST_WIDTH = 320
local WIDTH = DQA.MainWindow.WIDTH - 20   -- page width inside the main window
local DETAIL_TOP = 74      -- height of the fixed detail header block

local ICONS = {
  COMPLETED = "Interface\\RaidFrame\\ReadyCheck-Ready",
  READY     = "Interface\\GossipFrame\\ActiveQuestIcon",
  OPEN      = "Interface\\GossipFrame\\AvailableQuestIcon",
  NONE      = "Interface\\RaidFrame\\ReadyCheck-NotReady",
}
Overview.ICONS = ICONS

-- Collapsed detail sections, remembered for the session (all dungeons).
Overview.collapsed = { completed = true }
-- Quest chains shown under a dungeon quest (questID -> true), per session; closed by default.
Overview.chainOpen = {}

-- Chain step state (Chains:Lineage) -> colour, text
local CHAIN_STATE = {
  done = { "completed", "done" },
  ready = { "ready", "ready to turn in" },
  active = { "accepted", "in your quest log" },
  next = { "available", "pick up next" },
  level = { "blocked", "requires level %s" },
  later = { "muted", "after the quest before" },
  unknown = { "muted", "earlier quests are not in the addon's data" },
}

local STATE_TEXT = {
  COMPLETED = { "completed", "Completed" },
  READY     = { "ready", "Ready" },
  OPEN      = { "header", "Open" },
  NONE      = { "completed", "No quests" },
}

local function LevelRangeText(range)
  return range and ("Level " .. range[1] .. "-" .. range[2]) or ""
end

local function UIKit() return DQA.UIKit end

------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------

local function LegendLines()
  local K = UIKit()
  return {
    K.Tex(ICONS.READY, 14) .. " " .. K.Paint("ready", "Ready") .. " - in your level range, every quest you can get is in your log",
    K.Tex(ICONS.OPEN, 14) .. " " .. K.Paint("header", "Open") .. " - quests still to collect",
    K.Tex(ICONS.COMPLETED, 14) .. " " .. K.Paint("completed", "Completed") .. " - all quests done",
    " ",
    "Quest colours:",
    K.Paint("available", "To pick up") .. K.DOT .. K.Paint("accepted", "In your quest log") .. K.DOT ..
      K.Paint("ready", "Ready to turn in"),
    K.Paint("blocked", "Not available yet") .. K.DOT .. K.Paint("completed", "Completed"),
    " ",
    "The bar under a dungeon shows completed / total quests.",
    "Click a section header to show or hide it.",
    "Right-click a dungeon to hide it (no alerts, not on routes).",
  }
end

-- Builds the page into the main window's content frame (MainWindow sets self.frame = parent first).
function Overview:Build(parent)
  local K = UIKit()
  local f = parent

  -- Header: summary line, filters and the legend button
  local summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  summary:SetPoint("TOPLEFT", 6, -6)
  f.summary = summary

  local help = K.Button(f, "?", 24, 22, nil, "Legend", LegendLines())
  help:SetPoint("TOPRIGHT", -2, 0)
  f.help = help

  local function filter(label, key, tip)
    local cb = K.CheckButton(f, label, function(self)
      DQA.settings[key] = self:GetChecked() and true or false
      Overview:Refresh()
    end, label, tip, "GameFontHighlightSmall")
    cb:SetSize(22, 22)
    local t = cb.Text or cb.text
    if t then
      t:ClearAllPoints()
      t:SetPoint("RIGHT", cb, "LEFT", -2, 0)
    end
    return cb
  end
  f.showCompleted = filter("Show completed", "ovShowCompleted", "Also list dungeons whose quests are all done.")
  f.showCompleted:SetPoint("RIGHT", help, "LEFT", -10, 0)
  f.onlyRange = filter("Only my level range", "ovOnlyRange", "List only dungeons that match your level.")
  f.onlyRange:SetPoint("RIGHT", f.showCompleted, "LEFT", -100, 0)
  f.showHidden = filter("Show hidden", "ovShowHidden",
    "Also list the dungeons you have hidden (greyed out). Right-click one to show it again.")
  f.showHidden:SetPoint("RIGHT", f.onlyRange, "LEFT", -118, 0)

  -- Left: dungeon list
  local left = K.Panel(f)
  left:SetPoint("TOPLEFT", 0, -28)
  left:SetPoint("BOTTOMLEFT", 0, 0)
  left:SetWidth(LIST_WIDTH)
  local listScroll, list = K.CreateScroll(left)
  listScroll:SetPoint("TOPLEFT", 6, -6)
  listScroll:SetPoint("BOTTOMRIGHT", -26, 6)
  list:SetWidth(LIST_WIDTH - 32)
  f.list, f.listScroll = list, listScroll
  f.rows = {}

  -- Right: detail header block (fixed) and the scrolling quest sections
  local right = K.Panel(f)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
  right:SetPoint("BOTTOMRIGHT", 0, 0)
  f.right = right

  local name = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  name:SetPoint("TOPLEFT", 14, -12)
  name:SetPoint("RIGHT", -262, 0)
  name:SetJustifyH("LEFT")
  name:SetWordWrap(false)
  f.detailName = name

  local info = right:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  info:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -6)
  info:SetPoint("RIGHT", -14, 0)
  info:SetJustifyH("LEFT")
  f.detailInfo = info

  local counts = right:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  counts:SetPoint("TOPLEFT", info, "BOTTOMLEFT", 0, -4)
  counts:SetPoint("RIGHT", -14, 0)
  counts:SetJustifyH("LEFT")
  f.detailCounts = counts

  local more = K.Button(right, "...", 30, 26, function() Overview:ToggleMenu() end, "More",
    "Hide this dungeon, add it to your route or check your party.")
  more:SetPoint("TOPRIGHT", -12, -10)
  f.moreBtn = more

  local turnInBtn = K.Button(right, "Turn in", 80, 26, function()
    if Overview.selected then DQA.Route:Open(Overview.selected, true, true) end
  end, "Turn in")
  turnInBtn:SetPoint("RIGHT", more, "LEFT", -6, 0)
  f.turnInBtn = turnInBtn

  local routeBtn = K.Button(right, "Plan route", 120, 26, function()
    if Overview.selected then DQA.Route:Open(Overview.selected, false, true) end
  end, "Plan route")
  routeBtn:SetPoint("RIGHT", turnInBtn, "LEFT", -6, 0)
  f.routeBtn = routeBtn

  -- "..." menu: Hide / Unhide, Add to route / Remove from route, Check party
  local menu = K.Panel(right)
  menu:SetSize(150, 92)
  menu:SetPoint("TOPRIGHT", more, "BOTTOMRIGHT", 0, -2)
  menu:SetFrameLevel((right:GetFrameLevel() or 1) + 10)
  local hideBtn = K.Button(menu, "Hide", 134, 24, function()
    menu:Hide()
    local area = Overview.selected
    if area then DQA.QuestTracker:SetDungeonHidden(area, not DQA.QuestTracker:IsDungeonHidden(area)) end
  end, "Hide dungeon", function()
    local area = Overview.selected
    if not area then return "Select a dungeon first." end
    if DQA.QuestTracker:IsDungeonHidden(area) then
      return "Show this dungeon again: list it, alert for its quests and allow it on routes."
    end
    return "Hide this dungeon for this character: it is no longer listed, its quest givers no longer " ..
      "alert, and routes never add it. \"Show hidden\" lists it again."
  end)
  hideBtn:SetPoint("TOP", 0, -8)
  f.hideBtn = hideBtn
  local addBtn = K.Button(menu, "Add to route", 134, 24, function()
    menu:Hide()
    local area, R = Overview.selected, DQA.Route
    if not area then return end
    if R:Includes(area) and R.area ~= area then R:RemoveDungeon(area) else R:AddDungeon(area) end
    DQA.MainWindow:Refresh("dungeons")
  end, function() return Overview:RouteMenuText() end, function() return Overview:RouteMenuTip() end)
  addBtn:SetPoint("TOP", hideBtn, "BOTTOM", 0, -2)
  f.addBtn = addBtn
  local partyBtn = K.Button(menu, "Check party", 134, 24, function()
    menu:Hide()
    if Overview.selected then DQA.MainWindow:Show("party", Overview.selected) end
  end, "Check party", "Open the Party tab for this dungeon: which of its quests your group members have.")
  partyBtn:SetPoint("TOP", addBtn, "BOTTOM", 0, -2)
  f.partyBtn = partyBtn
  menu:Hide()
  f.menu = menu

  local divider = K.Divider(right)
  divider:SetPoint("TOPLEFT", 10, -DETAIL_TOP + 4)
  divider:SetPoint("TOPRIGHT", -10, -DETAIL_TOP + 4)

  local detailScroll, detail = K.CreateScroll(right)
  detailScroll:SetPoint("TOPLEFT", 8, -DETAIL_TOP)
  detailScroll:SetPoint("BOTTOMRIGHT", -28, 8)
  detail:SetWidth(WIDTH - LIST_WIDTH - 80)
  f.detail = detail
  f.detailScroll = detailScroll
  f.detailList = K.NewList(detail, { subIndent = 14 })
  f.lines = f.detailList.lines

  return f
end

function Overview:ToggleMenu()
  local m = self.frame and self.frame.menu
  if m then
    self:UpdateRouteMenu()
    m:SetShown(not m:IsShown())
  end
end

-- "Add to route" / "Remove from route" for the selected dungeon.
function Overview:RouteMenuText()
  local R, area = DQA.Route, self.selected
  return (area and R:Includes(area) and R.area ~= area) and "Remove from route" or "Add to route"
end

function Overview:RouteMenuTip()
  local R, area = DQA.Route, self.selected
  if not area then return "Select a dungeon first." end
  if R:Includes(area) and R.area ~= area then
    return "Take this dungeon's quests out of your route. The route is planned again from where you are."
  end
  return R:AddBlocked(area) or ("Plan this dungeon's quests (with their quest chains) into your route to " ..
    DQA.Database:GetDungeonName(R.area) .. ". The route still ends at that entrance and is planned again from " ..
    "where you are.")
end

function Overview:UpdateRouteMenu()
  local b = self.frame and self.frame.addBtn
  if not b then return end
  local R, area = DQA.Route, self.selected
  b:SetText(self:RouteMenuText())
  b:SetEnabled(area ~= nil and (not R:AddBlocked(area) or (R:Includes(area) and R.area ~= area)))
end

------------------------------------------------------------------------
-- Dungeon list rows
------------------------------------------------------------------------

local function RowTooltip(self)
  local s, K = self.summary, UIKit()
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(DQA.Database:GetDungeonName(self.area))
  GameTooltip:AddLine(LevelRangeText(s.range) .. (s.inRange and "  (your level range)" or ""), 1, 1, 1)
  local st = STATE_TEXT[s.state]
  if st then GameTooltip:AddLine(st[2], K.RGB(st[1])) end
  GameTooltip:AddDoubleLine("Completed", s.completed .. " / " .. s.total, 0.8, 0.8, 0.8, 1, 1, 1)
  GameTooltip:AddDoubleLine("In your quest log", s.accepted, 0.8, 0.8, 0.8, 1, 1, 1)
  if (s.turnIn or 0) > 0 then GameTooltip:AddDoubleLine("Ready to turn in", s.turnIn, 0.8, 0.8, 0.8, 1, 1, 1) end
  GameTooltip:AddDoubleLine("To pick up", s.available, 0.8, 0.8, 0.8, 1, 1, 1)
  GameTooltip:AddDoubleLine("Not available yet", s.locked, 0.8, 0.8, 0.8, 1, 1, 1)
  GameTooltip:AddLine("Click to show the quests.", 0.6, 0.6, 0.6)
  if DQA.QuestTracker:IsDungeonHidden(self.area) then
    GameTooltip:AddLine("Hidden: no alerts, not added to routes. Right-click to show it again.", 0.6, 0.6, 0.6, true)
  else
    GameTooltip:AddLine("Right-click to hide this dungeon.", 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

local function CreateRow(parent)
  local K = UIKit()
  local row = CreateFrame("Button", nil, parent)
  row:SetHeight(ROW_HEIGHT)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

  local bg = row:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(1, 1, 1, 0)
  row.bg = bg

  local glow = row:CreateTexture(nil, "BORDER")
  glow:SetPoint("TOPLEFT")
  glow:SetPoint("BOTTOMLEFT")
  glow:SetWidth(3)
  glow:SetColorTexture(K.RGB("ready"))
  row.glow = glow

  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.08)

  local selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
  selected:SetAllPoints()
  selected:SetColorTexture(1, 0.82, 0, 0.16)
  row.selected = selected

  local icon = row:CreateTexture(nil, "ARTWORK")
  icon:SetSize(16, 16)
  icon:SetPoint("LEFT", 8, 2)
  row.icon = icon

  local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  name:SetPoint("LEFT", icon, "RIGHT", 6, 1)
  name:SetPoint("RIGHT", -48, 1)
  name:SetJustifyH("LEFT")
  name:SetWordWrap(false)
  row.name = name

  local info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  info:SetPoint("RIGHT", -6, 2)
  info:SetJustifyH("RIGHT")
  row.info = info

  local bar = K.ProgressBar(row, 4)
  bar:SetPoint("BOTTOMLEFT", 30, 3)
  bar:SetPoint("BOTTOMRIGHT", -6, 3)
  row.bar = bar

  row:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      local QT = DQA.QuestTracker
      QT:SetDungeonHidden(self.area, not QT:IsDungeonHidden(self.area))   -- refreshes through OnChange
      if self:IsMouseOver() then RowTooltip(self) end
      return
    end
    Overview.selected, Overview.requested = self.area, nil
    Overview:Refresh()
  end)
  row:SetScript("OnEnter", RowTooltip)
  row:SetScript("OnLeave", GameTooltip_Hide)
  return row
end

local function UpdateRow(row, area, s, isSelected)
  local K = UIKit()
  local QS = DQA.QuestTracker.DUNGEON_STATE
  local hidden = DQA.QuestTracker:IsDungeonHidden(area)
  row.area, row.summary = area, s
  row.icon:SetTexture(ICONS[s.state])
  row.icon:SetDesaturated(s.state == QS.NONE or hidden)
  row.name:SetText(DQA.Database:GetDungeonName(area) .. (hidden and "  (hidden)" or ""))
  row.info:SetText(s.range and (s.range[1] .. "-" .. s.range[2]) or "")

  local color, barColor = "muted", "available"
  if s.state == QS.READY then
    color, barColor = "ready", "ready"
    row.bg:SetColorTexture(0.1, 0.6, 0.15, 0.25)
  elseif s.state == QS.COMPLETED or s.state == QS.NONE then
    color, barColor = "completed", "completed"
    row.bg:SetColorTexture(1, 1, 1, 0)
  elseif s.inRange then
    color = "text"
    row.bg:SetColorTexture(1, 1, 1, 0.05)   -- subtle highlight: your level range
  else
    row.bg:SetColorTexture(1, 1, 1, 0)
  end
  if hidden then
    color = "completed"
    row.bg:SetColorTexture(1, 1, 1, 0)
  end
  row.name:SetTextColor(K.RGB(color))
  row.glow:SetShown(s.state == QS.READY and not hidden)
  row.selected:SetShown(isSelected)
  K.SetProgress(row.bar, s.completed, s.total, barColor)
end

------------------------------------------------------------------------
-- Detail pane
------------------------------------------------------------------------

-- Plan Route is useless when there is nothing left to collect.
function Overview:UpdateRouteButton(s)
  local b = self.frame.routeBtn
  local QS = DQA.QuestTracker.DUNGEON_STATE
  local reason
  if not s then
    reason = "Select a dungeon first."
  elseif s.state == QS.COMPLETED then
    reason = "All quests of this dungeon are done - there is nothing to collect."
  elseif s.state == QS.NONE then
    reason = "There are no quests for your character in this dungeon."
  end
  b:SetEnabled(reason == nil)
  b.tooltipText = reason or "Plan a step-by-step route that collects this dungeon's quests " ..
    "(including quest chains and travel) and ends at the dungeon entrance."
end

-- "Giver - Zone - 110 m north-east", the giver position and the giver name.
local function PickupText(questID, pos)
  local DB, K = DQA.Database, UIKit()
  local info = DB:GetPickupInfo(questID, pos)
  if not info then return "Quest giver unknown" end
  local giver = DB:GetGiverName(info.kind, info.id)
  local text = "|cffffffff" .. giver .. "|r" .. K.DOT .. info.zoneText
  if info.distance and pos and info.entry then
    local e = info.entry
    text = text .. K.DOT .. K.ShortDistance(info.distance, DQA.Utils.Direction(pos.x, pos.y, e.x, e.y))
  end
  return text, info.entry, giver
end

function Overview:RenderDetail(area, s)
  local f, K = self.frame, UIKit()
  local DB, QT = DQA.Database, DQA.QuestTracker
  local S = QT.STATUS
  local list = f.detailList
  local pos = DQA.NPCScanner:GetPlayerWorldPosition()
  f.hideBtn:SetText(QT:IsDungeonHidden(area) and "Unhide" or "Hide")
  f.hideBtn:SetEnabled(true)
  self:UpdateRouteMenu()
  local ready = DQA.DungeonChecklist:ReadyCount(area)
  f.turnInBtn:SetEnabled(ready > 0)
  f.turnInBtn.tooltipText = ready > 0
    and ("Plan a route to turn in the " .. ready .. " ready quest" .. (ready == 1 and "" or "s") ..
      " of this dungeon (and ready quests of other dungeons that cost at most 3 minutes extra).")
    or "No quests of this dungeon are ready to turn in."
  list:Begin()

  -- Header block
  f.detailName:SetText(DB:GetDungeonName(area))
  local st = STATE_TEXT[s.state] or STATE_TEXT.NONE
  f.detailInfo:SetText(LevelRangeText(s.range) .. (s.inRange and K.Paint("ready", " (your level range)") or "") ..
    K.DOT .. K.Paint(st[1], st[2]))
  if s.total > 0 then
    local parts = {}
    if s.available > 0 then parts[#parts + 1] = K.Paint("available", s.available .. " to pick up") end
    if s.accepted > 0 then parts[#parts + 1] = K.Paint("accepted", s.accepted .. " in your log") end
    if (s.turnIn or 0) > 0 then parts[#parts + 1] = K.Paint("ready", s.turnIn .. " ready to turn in") end
    if s.locked > 0 then parts[#parts + 1] = K.Paint("blocked", s.locked .. " not available yet") end
    if (s.ignored or 0) > 0 then parts[#parts + 1] = K.Paint("muted", s.ignored .. " ignored") end
    parts[#parts + 1] = K.Paint("completed", s.completed .. " / " .. s.total .. " completed")
    f.detailCounts:SetText(table.concat(parts, K.DOT))
  else
    f.detailCounts:SetText("")
  end
  self:UpdateRouteButton(s)

  local function questTitle(questID, color, suffix)
    local q = DB:GetQuest(questID)
    return K.Paint(color, DB:GetQuestName(questID)) .. " " .. K.Paint("muted", "(level " .. tostring(q and q.l or "?") .. ")") ..
      DB:NoteTags(questID) .. (suffix or "")
  end

  -- Quest chains: a dungeon quest with earlier steps gets a +/- and lists them when open.
  local Data = DQA.Data
  local chainCtx = { quests = Data.quests, steps = Data.steps,
    faction = QT.faction == "Horde" and "H" or "A", classID = QT.classID, raceID = QT.raceID,
    hasSkill = function(sk) return QT:HasSkill(sk) end, level = QT.level or 0,
    isDone = function(q) return QT:IsCompleted(q) end, isActive = function(q) return QT:IsOnQuest(q) end,
    isReady = function(q) return QT:IsReadyForTurnIn(q) end,
    needsInLog = function(q) return DB:NeedsInLog(q) end }
  local function addChainSteps(chain)
    for i = 1, #chain - 1 do
      local e = chain[i]
      local st = CHAIN_STATE[e.state] or CHAIN_STATE.later
      local text = st[2]
      if e.state == "level" then
        local r = (Data.steps and Data.steps[e.qid]) or Data.quests[e.qid]
        text = text:format(tostring(r and r.m or "?"))
      end
      local title = K.Paint("muted", i .. ".") .. " " .. K.Paint(st[1], DB:GetQuestName(e.qid))
      if e.state == "done" or e.state == "unknown" then
        list:Add(22, title .. " " .. K.Paint(st[1], "- " .. text), { indent = 30 })
      elseif e.state == "active" or e.state == "ready" then
        list:Add(34, title, { sub = K.Paint(st[1], text), indent = 30 })
      else
        local sub, entry, label = PickupText(e.qid, pos)
        list:Add(34, title, { sub = K.Paint(st[1], text) .. K.DOT .. sub, pin = entry, pinLabel = label, indent = 30 })
      end
    end
  end
  -- Adds a dungeon quest line (opts as for list:Add); with a chain: +/- prefix, click toggles, steps below.
  local function addQuest(height, questID, title, opts)
    local note = DB:NoteTooltip(questID)
    if note then
      opts.tooltipTitle = opts.tooltipTitle or DB:GetQuestName(questID)
      opts.tooltipText = opts.tooltipText and (note .. "\n" .. opts.tooltipText) or note
    end
    local chain = DQA.Chains:Lineage(questID, chainCtx)
    if #chain < 2 then
      list:Add(height, title, opts)
      return
    end
    local open = Overview.chainOpen[questID] and true or false
    local done = 0
    for i = 1, #chain - 1 do
      if chain[i].state == "done" then done = done + 1 end
    end
    opts.onClick = function()
      Overview.chainOpen[questID] = not Overview.chainOpen[questID] or nil
      Overview:Refresh()
    end
    local tip = open and "Click to hide the quest chain." or "Click to show the quest chain."
    opts.tooltipTitle = opts.tooltipTitle or DB:GetQuestName(questID)
    opts.tooltipText = opts.tooltipText and (tip .. "\n" .. opts.tooltipText) or tip
    list:Add(height, K.Tex(open and K.ICON.minus or K.ICON.plus, 14) .. " " .. title .. " " ..
      K.Paint("muted", K.DOT .. "chain: " .. done .. " / " .. (#chain - 1) .. " done"), opts)
    if open then addChainSteps(chain) end
  end

  if #s.quests == 0 then
    list:Add(30, K.Paint("muted", "No quests for your character in this dungeon."), { font = "GameFontHighlight" })
    list:Finish()
    return
  end

  local groups = { accepted = {}, available = {}, locked = {}, completed = {}, ignored = {} }
  for _, questID in ipairs(s.quests) do
    local qs = QT:GetStatus(questID)
    if qs == S.ACCEPTED then table.insert(groups.accepted, questID)
    elseif qs == S.AVAILABLE then table.insert(groups.available, questID)
    elseif qs == S.COMPLETED or qs == S.EXCLUSIVE then table.insert(groups.completed, questID)
    elseif qs == S.IGNORED then table.insert(groups.ignored, questID)
    else table.insert(groups.locked, questID) end
  end

  -- Right-click a quest to pick up / not available yet: ignore it (no alerts, left out of routes).
  local IGNORE_TIP = "Right-click to ignore this quest: no alerts, and routes leave it out."
  local function ignore(questID)
    return function() DQA.Route:SetIgnored(questID, true) end   -- refreshes through QuestTracker:OnChange
  end


  local function section(key, label, ids, render)
    if #ids == 0 then return end
    local collapsed = Overview.collapsed[key] and true or false
    list:Space(list.n > 0 and 4 or 0)
    list:Header(label .. " (" .. #ids .. ")", { collapsed = collapsed, onToggle = function()
      Overview.collapsed[key] = not Overview.collapsed[key] or nil
      Overview:Refresh()
    end })
    if collapsed then return end
    for _, questID in ipairs(ids) do render(questID) end
  end

  section("available", "To pick up", groups.available, function(questID)
    local sub, entry, label = PickupText(questID, pos)
    addQuest(34, questID, questTitle(questID, "available"), { sub = sub, pin = entry, pinLabel = label, indent = 8,
      onRightClick = ignore(questID), tooltipTitle = DB:GetQuestName(questID), tooltipText = IGNORE_TIP })
  end)
  section("accepted", "In your quest log", groups.accepted, function(questID)
    if QT:IsReadyForTurnIn(questID) then
      addQuest(22, questID, questTitle(questID, "ready", " " .. K.Paint("ready", "- ready to turn in")), { indent = 8 })
    else
      addQuest(22, questID, questTitle(questID, "accepted"), { indent = 8 })
    end
  end)
  section("locked", "Not available yet", groups.locked, function(questID)
    local reason = QT.STATUS_TEXT[QT:GetStatus(questID)]
    local q = DB:GetQuest(questID)
    if QT:GetStatus(questID) == S.LEVEL and q.m then reason = reason .. " (requires level " .. q.m .. ")" end
    local sub, entry, label = PickupText(questID, pos)
    addQuest(34, questID, questTitle(questID, "blocked"), { sub = K.Paint("blocked", reason) .. K.DOT .. sub,
      pin = entry, pinLabel = label, indent = 8,
      onRightClick = ignore(questID), tooltipTitle = DB:GetQuestName(questID), tooltipText = IGNORE_TIP })
  end)
  section("ignored", "Ignored", groups.ignored, function(questID)
    local unignore = function() DQA.Route:SetIgnored(questID, false) end
    list:Add(22, questTitle(questID, "completed"), { indent = 8, onClick = unignore, onRightClick = unignore,
      tooltipTitle = DB:GetQuestName(questID),
      tooltipText = "Ignored: no alerts, and routes leave it out. Click to stop ignoring it." })
  end)
  section("completed", "Completed", groups.completed, function(questID)
    addQuest(22, questID, questTitle(questID, "completed"), { indent = 8 })
  end)
  list:Finish()
end

------------------------------------------------------------------------
-- Refresh
------------------------------------------------------------------------

function Overview:Refresh()
  local f = self.frame
  if not f then return end
  local K = UIKit()
  local s = DQA.settings
  local QT, QS = DQA.QuestTracker, DQA.QuestTracker.DUNGEON_STATE
  f.showCompleted:SetChecked(s.ovShowCompleted)
  f.onlyRange:SetChecked(s.ovOnlyRange)
  f.showHidden:SetChecked(s.ovShowHidden)
  local hiddenCount = QT:HiddenDungeonCount()
  local ht = f.showHidden.Text or f.showHidden.text
  if ht then ht:SetText(hiddenCount > 0 and ("Show hidden (" .. hiddenCount .. ")") or "Show hidden") end

  local shown, counts = {}, { READY = 0, OPEN = 0, COMPLETED = 0 }
  local summaries = {}
  for _, area in ipairs(DQA.Database.dungeonOrder) do
    local sum = QT:GetDungeonSummary(area)
    summaries[area] = sum
    local hidden = QT:IsDungeonHidden(area)
    if counts[sum.state] and not hidden then counts[sum.state] = counts[sum.state] + 1 end
    local visible = sum.state ~= QS.NONE
    if hidden and not s.ovShowHidden then visible = false end
    if sum.state == QS.COMPLETED and not s.ovShowCompleted then visible = false end
    if s.ovOnlyRange and not sum.inRange then visible = false end
    -- A dungeon opened explicitly (Show(area)) stays listed even when a filter would hide it.
    if visible or area == self.requested then table.insert(shown, area) end
  end
  -- Ready dungeons first, then by level.
  table.sort(shown, function(a, b)
    local ra = summaries[a].state == QS.READY and 0 or 1
    local rb = summaries[b].state == QS.READY and 0 or 1
    if ra ~= rb then return ra < rb end
    local la, lb = summaries[a].range or { 99 }, summaries[b].range or { 99 }
    if la[1] ~= lb[1] then return la[1] < lb[1] end
    return a < b
  end)

  f.summary:SetText(string.format("Level %d" .. K.DOT .. "%s" .. K.DOT .. "%s" .. K.DOT .. "%s",
    QT.level or 0, K.Paint("ready", counts.READY .. " ready"), K.Paint("header", counts.OPEN .. " open"),
    K.Paint("completed", counts.COMPLETED .. " completed")))

  -- Keep the last selection; otherwise the first in-range Ready/Open dungeon, else the first listed.
  if not self.selected or not tContains(shown, self.selected) then
    self.selected = shown[1]
    for _, area in ipairs(shown) do
      local st = summaries[area].state
      if summaries[area].inRange and (st == QS.READY or st == QS.OPEN) then self.selected = area break end
    end
  end

  local selectedIndex
  for i, area in ipairs(shown) do
    local row = f.rows[i] or CreateRow(f.list)
    f.rows[i] = row
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    row:SetPoint("RIGHT", f.list, "RIGHT")
    UpdateRow(row, area, summaries[area], area == self.selected)
    row:Show()
    if area == self.selected then selectedIndex = i end
  end
  for i = #shown + 1, #f.rows do f.rows[i]:Hide() end
  f.list:SetHeight(math.max(#shown * ROW_HEIGHT, 1))

  if self.scrollToSelected and selectedIndex then
    self.scrollToSelected = nil
    K.ScrollTo(f.listScroll, (selectedIndex - 3) * ROW_HEIGHT)
  end

  if self.selected then
    self:RenderDetail(self.selected, summaries[self.selected])
  else
    f.detailName:SetText("")
    f.detailInfo:SetText("")
    f.detailCounts:SetText("")
    self:UpdateRouteButton(nil)
    f.hideBtn:SetText("Hide")
    f.hideBtn:SetEnabled(false)
    self:UpdateRouteMenu()
    f.turnInBtn:SetEnabled(false)
    f.turnInBtn.tooltipText = "Select a dungeon first."
    f.detailList:Begin()
    f.detailList:Add(30, K.Paint("muted", "No dungeon matches the filters."), { font = "GameFontHighlight" })
    f.detailList:Finish()
  end
end

-- Main window tab hook: arg (optional) selects that dungeon.
function Overview:OnShow(area)
  if area then
    self.selected, self.requested = area, area
    self.scrollToSelected = true
  end
  if self.frame and self.frame.menu then self.frame.menu:Hide() end
end

-- Opens the main window on this tab; area (optional) selects that dungeon.
function Overview:Show(area)
  DQA.MainWindow:Show("dungeons", area)
end

function Overview:IsShown()
  return DQA.MainWindow:IsShown() and DQA.MainWindow.current == "dungeons"
end

function Overview:OnInitialize()
  DQA.QuestTracker:OnChange(function() DQA.MainWindow:Refresh("dungeons") end)
end

DQA.MainWindow:AddPage("dungeons", "Dungeons", Overview)
