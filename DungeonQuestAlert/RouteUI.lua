--[[
  DungeonQuestAlert - RouteUI.lua
  Route window: the planned quest/travel route for one dungeon.
  The order is only recomputed by Recalculate (or by toggling the other-dungeons checkbox);
  progress (done / current step) updates live through Planner:RefreshActive.
]]

local _, ns = ...
local DQA = ns
local RouteUI = DQA:RegisterModule("RouteUI", {})

local WIDTH, HEIGHT = 520, 560
-- Inline textures: the check mark / triangle glyphs are missing from WoW's default fonts.
local CHECK = "|TInterface\\Buttons\\UI-CheckBox-Check:14|t"
local CURRENT = "|TInterface\\ChatFrame\\ChatFrameExpandArrow:14|t"
RouteUI.CHECK, RouteUI.CURRENT = CHECK, CURRENT
local KIND_LABEL = {
  pickup = "Pick up", objective = "Objective", handin = "Hand in", run = "Run to", enter = "Enter",
  walk = "Walk", fly = "Fly", boat = "Boat", zeppelin = "Zeppelin", tram = "Tram", hearth = "Hearth",
}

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

function RouteUI:Create()
  if self.frame then return self.frame end
  local f = CreateFrame("Frame", "DungeonQuestAlertRoute", UIParent, "BasicFrameTemplateWithInset")
  f:SetSize(WIDTH, HEIGHT)
  f:SetPoint("CENTER", 120, 0)
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetScript("OnHide", function()
    if DQA.Planner.active == RouteUI.route then DQA.Planner.active = nil end
    RouteUI.route = nil
  end)
  f:Hide()
  tinsert(UISpecialFrames, "DungeonQuestAlertRoute")

  local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
  cb:SetSize(22, 22)
  cb:SetPoint("TOPLEFT", 12, -28)
  local t = cb.Text or cb.text
  if t then t:SetText("Add quests for other dungeons") end
  cb:SetScript("OnClick", function(self)
    DQA.settings.routeOthers = self:GetChecked() and true or false
    RouteUI:Recalculate()
  end)
  f.others = cb

  local summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  summary:SetPoint("TOPLEFT", 16, -54)
  f.summary = summary

  local panel = Panel(f)
  panel:SetPoint("TOPLEFT", 12, -74)
  panel:SetPoint("BOTTOMRIGHT", -12, 44)
  local scroll, list = CreateScroll(panel)
  scroll:SetPoint("TOPLEFT", 8, -8)
  scroll:SetPoint("BOTTOMRIGHT", -28, 8)
  list:SetWidth(WIDTH - 80)
  f.list, f.scroll, f.lines = list, scroll, {}

  local btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  btn:SetSize(120, 24)
  btn:SetPoint("BOTTOMLEFT", 14, 12)
  btn:SetText("Recalculate")
  btn:SetScript("OnClick", function() RouteUI:Recalculate() end)
  f.recalc = btn

  self.frame = f
  return f
end

local function GetLine(f, i)
  local line = f.lines[i]
  if line then return line end
  line = CreateFrame("Frame", nil, f.list)
  line:SetWidth(f.list:GetWidth())
  line.title = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  line.title:SetPoint("TOPLEFT", 4, -2)
  line.title:SetPoint("RIGHT", -64, 0)
  line.title:SetJustifyH("LEFT")
  line.title:SetWordWrap(false)
  line.sub = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  line.sub:SetPoint("TOPLEFT", line.title, "BOTTOMLEFT", 14, -2)
  line.sub:SetPoint("RIGHT", -64, 0)
  line.sub:SetJustifyH("LEFT")
  line.sub:SetWordWrap(false)
  line.pin = CreateFrame("Button", nil, line, "UIPanelButtonTemplate")
  line.pin:SetSize(54, 20)
  line.pin:SetPoint("RIGHT", -2, 0)
  line.pin:SetText("Pin")
  line.pin:SetScript("OnClick", function(self) DQA.Utils.SetWaypoint(self.entry, self.label) end)
  f.lines[i] = line
  return line
end

function RouteUI:Refresh()
  local f, route = self.frame, self.route
  if not f or not route then return end
  local DB = DQA.Database
  if f.TitleText then f.TitleText:SetText("Route: " .. DB:GetDungeonName(route.area)) end
  f.others:SetChecked(DQA.settings.routeOthers and true or false)

  local quests = 0
  for _, s in ipairs(route.steps) do if s.kind == "pickup" then quests = quests + 1 end end
  local text = string.format("~%d stops \194\183 %d quests", #route.steps, quests)
  local extras = {}
  for area, n in pairs(route.extra or {}) do extras[#extras + 1] = { area = area, n = n } end
  table.sort(extras, function(a, b) return a.area < b.area end)
  for _, e in ipairs(extras) do text = text .. string.format(" (+%d %s)", e.n, DB:GetDungeonName(e.area)) end
  f.summary:SetText(text)

  local current = DQA.Planner:CurrentIndex(route)
  local n, y = 0, 0
  local function add(height, title, sub, pos, label)
    n = n + 1
    local line = GetLine(f, n)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -y)
    line:SetHeight(height)
    line.title:SetText(title)
    line.sub:SetText(sub or "")
    line.sub:SetShown(sub ~= nil and sub ~= "")
    line.pin.entry, line.pin.label = pos, label
    line.pin:SetShown(pos ~= nil and pos.mapID ~= nil)
    line:Show()
    y = y + height
  end
  local function header(label, color)
    add(24, (color or "|cffffd100") .. label .. "|r")
  end

  for i, s in ipairs(route.steps) do
    local mark = s.done and CHECK or (i == current and CURRENT or " ")
    local color = s.done and "|cff8c8c8c" or (i == current and "|cff40ff59" or "|cffffffff")
    local tag = ""
    if s.owner and s.owner ~= route.area then tag = "  |cff40c0ff[" .. DB:GetDungeonName(s.owner) .. "]|r" end
    add(34, string.format("%s%s %d  %s  %s|r%s", color, mark, i, KIND_LABEL[s.kind] or s.kind, s.text or "", tag),
      s.sub, s.pos, s.text)
  end
  if #route.blocked > 0 then
    header("Blocked", "|cffff7070")
    for _, b in ipairs(route.blocked) do add(34, DB:GetQuestName(b.qid), b.reason) end
  end
  if #route.noPos > 0 then
    header("No known position", "|cffff7070")
    for _, q in ipairs(route.noPos) do add(24, DB:GetQuestName(q)) end
  end
  if #route.unreachable > 0 then
    header("Unreachable", "|cffff7070")
    for _, q in ipairs(route.unreachable) do add(24, DB:GetQuestName(q)) end
  end
  if #route.warnings > 0 then
    header("Warnings", "|cffffd100")
    for _, w in ipairs(route.warnings) do add(24, w) end
  end
  for i = n + 1, #f.lines do f.lines[i]:Hide() end
  f.list:SetHeight(math.max(y, 1))
end

-- Plans and shows the route; returns false (after telling the player) when there is no start position.
function RouteUI:Replan(area)
  local route = DQA.Planner:Plan(area, { includeOthers = DQA.settings.routeOthers and true or false })
  if route.noStart then
    DQA:Print(route.warnings[1])
    return false
  end
  self.area = area
  self.route = route
  DQA.Planner.active = route
  DQA.Planner:UpdateProgress(route, DQA.NPCScanner:GetPlayerWorldPosition())
  return true
end

function RouteUI:Recalculate()
  if not self.area then return end
  if self:Replan(self.area) then self:Refresh() end
end

function RouteUI:Open(area)
  if not area then return end
  local f = self:Create()
  if not self:Replan(area) then return end
  f:Show()
  self:Refresh()
end
