--[[
  DungeonQuestAlert - Overview.lua
  Dungeon Overview window:
    left  - all dungeons with state (Completed / Ready / Open), level range and quest progress
    right - the selected dungeon's quests: in your log, still needed (where to get them),
            locked (why), completed
  "Ready" = dungeon in your level range, not completed, and every quest you can currently
  obtain for it is already in your quest log. Ready dungeons are highlighted.
]]

local _, ns = ...
local DQA = ns
local Overview = DQA:RegisterModule("Overview", {})

local ROW_HEIGHT = 26
local LIST_WIDTH = 300
local WIDTH, HEIGHT = 820, 600

local ICONS = {
  COMPLETED = "Interface\\RaidFrame\\ReadyCheck-Ready",
  READY     = "Interface\\GossipFrame\\ActiveQuestIcon",
  OPEN      = "Interface\\GossipFrame\\AvailableQuestIcon",
  NONE      = "Interface\\RaidFrame\\ReadyCheck-NotReady",
}

local COLORS = {
  ready     = { 0.25, 1.0, 0.35 },
  completed = { 0.55, 0.55, 0.55 },
  open      = { 1.0, 0.82, 0.0 },
  outRange  = { 0.75, 0.75, 0.75 },
}

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function Panel(parent)
  local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  p:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  p:SetBackdropColor(0.04, 0.04, 0.05, 0.85)
  p:SetBackdropBorderColor(0.5, 0.45, 0.35, 0.9)
  return p
end

local function CreateScroll(parent)
  local ok, scroll = pcall(CreateFrame, "ScrollFrame", nil, parent, "ScrollFrameTemplate")
  if not ok then scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate") end
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(1, 1)
  scroll:SetScrollChild(content)
  return scroll, content
end

local function LevelRangeText(range)
  return range and ("Level " .. range[1] .. "-" .. range[2]) or ""
end

------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------

function Overview:Create()
  if self.frame then return self.frame end
  local f = CreateFrame("Frame", "DungeonQuestAlertOverview", UIParent, "BasicFrameTemplateWithInset")
  f:SetSize(WIDTH, HEIGHT)
  f:SetPoint("CENTER")
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetScript("OnShow", function() Overview:Refresh() end)
  f:Hide()
  tinsert(UISpecialFrames, "DungeonQuestAlertOverview")
  if f.TitleText then f.TitleText:SetText("DungeonQuestAlert - Dungeon Overview") end

  -- Header: summary line and filters
  local summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  summary:SetPoint("TOPLEFT", 16, -34)
  f.summary = summary

  local function filter(label, key, anchorX)
    local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb:SetPoint("TOPRIGHT", anchorX, -30)
    local t = cb.Text or cb.text
    if t then
      t:ClearAllPoints()
      t:SetPoint("RIGHT", cb, "LEFT", -2, 0)
      t:SetText(label)
      t:SetFontObject("GameFontHighlightSmall")
    end
    cb:SetScript("OnClick", function(self)
      DQA.settings[key] = self:GetChecked() and true or false
      Overview:Refresh()
    end)
    return cb
  end
  f.showCompleted = filter("Show completed", "ovShowCompleted", -16)
  f.onlyRange = filter("Only my level range", "ovOnlyRange", -150)

  -- Left: dungeon list
  local left = Panel(f)
  left:SetPoint("TOPLEFT", 12, -58)
  left:SetPoint("BOTTOMLEFT", 12, 44)
  left:SetWidth(LIST_WIDTH)
  local listScroll, list = CreateScroll(left)
  listScroll:SetPoint("TOPLEFT", 6, -6)
  listScroll:SetPoint("BOTTOMRIGHT", -26, 6)
  list:SetWidth(LIST_WIDTH - 32)
  f.list = list
  f.rows = {}

  -- Legend
  local legend = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  legend:SetPoint("BOTTOMLEFT", 16, 18)
  legend:SetText(string.format("|T%s:14|t |cff40ff59Ready|r - in level range, all obtainable quests in your log    " ..
    "|T%s:14|t |cffffd100Open|r - quests still to collect    |T%s:14|t |cff8c8c8cCompleted|r",
    ICONS.READY, ICONS.OPEN, ICONS.COMPLETED))

  -- Right: details
  local right = Panel(f)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
  right:SetPoint("BOTTOMRIGHT", -12, 44)
  local detailScroll, detail = CreateScroll(right)
  detailScroll:SetPoint("TOPLEFT", 10, -8)
  detailScroll:SetPoint("BOTTOMRIGHT", -28, 8)
  detail:SetWidth(WIDTH - LIST_WIDTH - 80)
  f.detail = detail
  f.detailScroll = detailScroll

  local routeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  routeBtn:SetSize(120, 24)
  routeBtn:SetPoint("BOTTOMRIGHT", -14, 12)
  routeBtn:SetText("Route")
  routeBtn:SetScript("OnClick", function()
    if Overview.selected then DQA.RouteUI:Open(Overview.selected) end
  end)
  f.routeBtn = routeBtn
  f.lines = {}

  self.frame = f
  DQA.QuestTracker:OnChange(function()
    if Overview.frame and Overview.frame:IsShown() then Overview:Refresh() end
  end)
  return f
end

------------------------------------------------------------------------
-- Dungeon list rows
------------------------------------------------------------------------

local function CreateRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:SetHeight(ROW_HEIGHT)
  row:RegisterForClicks("LeftButtonUp")

  local bg = row:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(1, 1, 1, 0)
  row.bg = bg

  local glow = row:CreateTexture(nil, "BORDER")
  glow:SetPoint("TOPLEFT")
  glow:SetPoint("BOTTOMLEFT")
  glow:SetWidth(3)
  glow:SetColorTexture(0.25, 1, 0.35, 1)
  row.glow = glow

  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.08)

  local icon = row:CreateTexture(nil, "ARTWORK")
  icon:SetSize(16, 16)
  icon:SetPoint("LEFT", 8, 1)
  row.icon = icon

  local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  name:SetPoint("LEFT", icon, "RIGHT", 6, 2)
  name:SetPoint("RIGHT", -70, 2)
  name:SetJustifyH("LEFT")
  name:SetWordWrap(false)
  row.name = name

  local info = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  info:SetPoint("RIGHT", -6, 2)
  info:SetJustifyH("RIGHT")
  row.info = info

  local barBg = row:CreateTexture(nil, "ARTWORK")
  barBg:SetPoint("BOTTOMLEFT", 30, 3)
  barBg:SetPoint("BOTTOMRIGHT", -6, 3)
  barBg:SetHeight(3)
  barBg:SetColorTexture(1, 1, 1, 0.1)
  row.barBg = barBg

  local bar = row:CreateTexture(nil, "OVERLAY")
  bar:SetPoint("BOTTOMLEFT", barBg, "BOTTOMLEFT")
  bar:SetHeight(3)
  row.bar = bar

  local selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
  selected:SetAllPoints()
  selected:SetColorTexture(1, 0.82, 0, 0.12)
  row.selected = selected

  row:SetScript("OnClick", function(self)
    Overview.selected = self.area
    Overview:Refresh()
  end)
  row:SetScript("OnEnter", function(self)
    local s = self.summary
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(DQA.Database:GetDungeonName(self.area))
    GameTooltip:AddLine(LevelRangeText(s.range), 1, 1, 1)
    GameTooltip:AddDoubleLine("Completed", s.completed .. " / " .. s.total, 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("In quest log", s.accepted, 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Still to pick up", s.available, 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Locked", s.locked, 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  return row
end

local function UpdateRow(row, area, s, isSelected)
  local QS = DQA.QuestTracker.DUNGEON_STATE
  row.area, row.summary = area, s
  row.icon:SetTexture(ICONS[s.state])
  row.icon:SetDesaturated(s.state == QS.NONE)
  row.name:SetText(DQA.Database:GetDungeonName(area))
  local range = s.range and (s.range[1] .. "-" .. s.range[2]) or ""
  row.info:SetText(string.format("%s  |cffcccccc%d/%d|r", range, s.completed, s.total))

  local c
  if s.state == QS.READY then
    c = COLORS.ready
    row.bg:SetColorTexture(0.1, 0.6, 0.15, 0.28)
  elseif s.state == QS.COMPLETED or s.state == QS.NONE then
    c = COLORS.completed
    row.bg:SetColorTexture(1, 1, 1, 0)
  elseif s.inRange then
    c = COLORS.open
    row.bg:SetColorTexture(1, 0.82, 0, 0.06)
  else
    c = COLORS.outRange
    row.bg:SetColorTexture(1, 1, 1, 0)
  end
  row.name:SetTextColor(c[1], c[2], c[3])
  row.glow:SetShown(s.state == QS.READY)
  row.selected:SetShown(isSelected)

  local frac = s.total > 0 and (s.completed / s.total) or 0
  local w = row.barBg:GetWidth()
  if not w or w <= 0 then w = LIST_WIDTH - 70 end
  row.bar:SetWidth(math.max(0.01, w * frac))
  row.bar:SetColorTexture(c[1], c[2], c[3], 0.9)
  row.bar:SetShown(frac > 0)
end

------------------------------------------------------------------------
-- Detail pane
------------------------------------------------------------------------

-- A detail line is either a header or a quest entry with an optional map pin button.
local function GetLine(f, i)
  local line = f.lines[i]
  if line then return line end
  line = CreateFrame("Frame", nil, f.detail)
  line:SetWidth(f.detail:GetWidth())
  line.title = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  line.title:SetPoint("TOPLEFT", 4, -2)
  line.title:SetPoint("RIGHT", -96, 0)
  line.title:SetJustifyH("LEFT")
  line.sub = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  line.sub:SetPoint("TOPLEFT", line.title, "BOTTOMLEFT", 0, -2)
  line.sub:SetPoint("RIGHT", -96, 0)
  line.sub:SetJustifyH("LEFT")
  line.pin = CreateFrame("Button", nil, line, "UIPanelButtonTemplate")
  line.pin:SetSize(86, 20)
  line.pin:SetPoint("RIGHT", -4, 0)
  line.pin:SetText("Map Pin")
  line.pin:SetScript("OnClick", function(self)
    DQA.Utils.SetWaypoint(self.entry, self.label)
  end)
  f.lines[i] = line
  return line
end

local STATUS_COLOR = {
  ACCEPTED = "|cff40c0ff", AVAILABLE = "|cff40ff59", COMPLETED = "|cff8c8c8c", EXCLUSIVE = "|cff8c8c8c",
}

function Overview:RenderDetail(area, s)
  local f = self.frame
  local DB, QT = DQA.Database, DQA.QuestTracker
  local S = QT.STATUS
  local pos = DQA.NPCScanner:GetPlayerWorldPosition()
  local n, y = 0, 0

  local function add(height, title, sub, entry, label)
    n = n + 1
    local line = GetLine(f, n)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -y)
    line:SetHeight(height)
    line.title:SetText(title)
    line.sub:SetText(sub or "")
    line.sub:SetShown(sub ~= nil)
    line.pin.entry, line.pin.label = entry, label
    line.pin:SetShown(entry ~= nil)
    line:Show()
    y = y + height
  end

  local function header(text, color)
    add(26, (color or "|cffffd100") .. text .. "|r")
    local line = f.lines[n]
    line.title:SetFontObject("GameFontNormalLarge")
  end

  local function questLine(questID, sub, entry, label)
    local q = DB:GetQuest(questID)
    local st = QT:GetStatus(questID)
    local color = STATUS_COLOR[st] or "|cffff7070"
    add(36, color .. DB:GetQuestName(questID) .. "|r |cff999999(level " .. tostring(q.l or "?") .. ")|r", sub, entry, label)
    f.lines[n].title:SetFontObject("GameFontNormal")
  end

  -- Title block
  local stateText = {
    COMPLETED = "|cff8c8c8cCompleted - all quests done|r",
    READY = "|cff40ff59Ready - all obtainable quests are in your quest log|r",
    OPEN = "|cffffd100Open - quests still to collect|r",
    NONE = "|cff8c8c8cNo quests for your character|r",
  }
  add(30, "|cffffffff" .. DB:GetDungeonName(area) .. "|r")
  f.lines[n].title:SetFontObject("GameFontNormalHuge")
  add(36, LevelRangeText(s.range) .. (s.inRange and "  |cff40ff59(your level range)|r" or ""),
    stateText[s.state] .. string.format("   |cffcccccc%d completed, %d in log, %d to pick up, %d locked|r",
      s.completed, s.accepted, s.available, s.locked))
  f.lines[n].title:SetFontObject("GameFontHighlight")

  local groups = { accepted = {}, available = {}, locked = {}, completed = {} }
  for _, questID in ipairs(s.quests) do
    local st = QT:GetStatus(questID)
    if st == S.ACCEPTED then table.insert(groups.accepted, questID)
    elseif st == S.AVAILABLE then table.insert(groups.available, questID)
    elseif st == S.COMPLETED or st == S.EXCLUSIVE then table.insert(groups.completed, questID)
    else table.insert(groups.locked, questID) end
  end

  local function pickup(questID)
    local info = DB:GetPickupInfo(questID, pos)
    if not info then return "Quest giver unknown" end
    local giver = DB:GetGiverName(info.kind, info.id)
    local text = "From |cffffffff" .. giver .. "|r in " .. info.zoneText
    if info.distance then
      local e = info.entry
      text = text .. " - " .. DQA.Utils.FormatDistance(info.distance,
        DQA.Utils.Direction(pos.x, pos.y, e.x, e.y))
    end
    return text, info.entry, giver
  end

  if #groups.accepted > 0 then
    header("In your quest log (" .. #groups.accepted .. ")", "|cff40c0ff")
    for _, questID in ipairs(groups.accepted) do
      local sub = QT:IsReadyForTurnIn(questID) and "|cff40ff59Objectives complete - ready to turn in|r" or "In progress"
      questLine(questID, sub)
    end
  end
  if #groups.available > 0 then
    header("Still needed - pick up before you go (" .. #groups.available .. ")", "|cff40ff59")
    for _, questID in ipairs(groups.available) do
      local sub, entry, label = pickup(questID)
      questLine(questID, sub, entry, label)
    end
  end
  if #groups.locked > 0 then
    header("Not available yet (" .. #groups.locked .. ")", "|cffff7070")
    for _, questID in ipairs(groups.locked) do
      local reason = QT.STATUS_TEXT[QT:GetStatus(questID)]
      local q = DB:GetQuest(questID)
      if QT:GetStatus(questID) == S.LEVEL and q.m then reason = reason .. " (requires level " .. q.m .. ")" end
      local sub, entry, label = pickup(questID)
      questLine(questID, reason .. " - " .. sub, entry, label)
    end
  end
  if #groups.completed > 0 then
    header("Completed (" .. #groups.completed .. ")", "|cff8c8c8c")
    for _, questID in ipairs(groups.completed) do questLine(questID, nil) end
  end

  for i = n + 1, #f.lines do f.lines[i]:Hide() end
  f.detail:SetHeight(math.max(y, 1))
end

------------------------------------------------------------------------
-- Refresh
------------------------------------------------------------------------

function Overview:Refresh()
  local f = self.frame
  if not f then return end
  local s = DQA.settings
  local QT, QS = DQA.QuestTracker, DQA.QuestTracker.DUNGEON_STATE
  f.showCompleted:SetChecked(s.ovShowCompleted)
  f.onlyRange:SetChecked(s.ovOnlyRange)

  local shown, counts = {}, { READY = 0, OPEN = 0, COMPLETED = 0 }
  local summaries = {}
  for _, area in ipairs(DQA.Database.dungeonOrder) do
    local sum = QT:GetDungeonSummary(area)
    summaries[area] = sum
    if counts[sum.state] then counts[sum.state] = counts[sum.state] + 1 end
    local visible = sum.state ~= QS.NONE
    if sum.state == QS.COMPLETED and not s.ovShowCompleted then visible = false end
    if s.ovOnlyRange and not sum.inRange then visible = false end
    if visible then table.insert(shown, area) end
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

  f.summary:SetText(string.format("Level %d   |cff40ff59%d ready|r   |cffffd100%d open|r   |cff8c8c8c%d completed|r",
    QT.level or 0, counts.READY, counts.OPEN, counts.COMPLETED))

  if not self.selected or not tContains(shown, self.selected) then
    self.selected = shown[1]
    for _, area in ipairs(shown) do
      if summaries[area].inRange and summaries[area].state ~= QS.COMPLETED then self.selected = area break end
    end
  end

  for i, area in ipairs(shown) do
    local row = f.rows[i] or CreateRow(f.list)
    f.rows[i] = row
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    row:SetPoint("RIGHT", f.list, "RIGHT")
    UpdateRow(row, area, summaries[area], area == self.selected)
    row:Show()
  end
  for i = #shown + 1, #f.rows do f.rows[i]:Hide() end
  f.list:SetHeight(math.max(#shown * ROW_HEIGHT, 1))

  if self.selected then
    self:RenderDetail(self.selected, summaries[self.selected])
  else
    for _, line in ipairs(f.lines) do line:Hide() end
  end
end

function Overview:Show()
  self:Create():Show()
end

function Overview:Toggle()
  local f = self:Create()
  f:SetShown(not f:IsShown())
end
