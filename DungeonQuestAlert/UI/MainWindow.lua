--[[
  DungeonQuestAlert - UI/MainWindow.lua
  The one window: "Dungeon Quests" with tabs Now, Dungeons, Route, Party, Options.

    +- Dungeon Quests ------------------------------------- ? x +
    | [Now] [Dungeons] [Route] [Party] [Options]                |
    |-----------------------------------------------------------|
    |  page content                                             |
    +-----------------------------------------------------------+

  Pages register with MainWindow:AddPage(key, title, page). A page has Build(parent) (called once, the first
  time it is shown), Refresh() and optionally OnShow(arg). Only the visible page is refreshed.
  The active tab is saved in settings.mainTab and shown when the window opens. Closing the window never ends
  a route. On the first open an intro overlay explains the addon ("?" shows it again).
]]

local _, ns = ...
local DQA = ns
local MW = DQA:RegisterModule("MainWindow", {})

MW.WIDTH, MW.HEIGHT = 1040, 720
MW.TABS = {
  { "now", "Now", "What to do next: ready turn-ins, your route, the best dungeon for you, your group." },
  { "dungeons", "Dungeons", "All dungeons and their quests: what to pick up, what is in your log." },
  { "route", "Route", "The route you are following, step by step, grouped by place." },
  { "party", "Party", "Compare a dungeon's quests with your group." },
  { "options", "Options", "Alerts, route, tracker and minimap settings." },
}
MW.pages = {}

local VALID = {}
for _, t in ipairs(MW.TABS) do VALID[t[1]] = true end

function MW:AddPage(key, title, page)
  self.pages[key] = page
  page.pageTitle = title
end

local INTRO = {
  "Dungeon Quests helps you collect, run and turn in dungeon quests.",
  "",
  "1. Alerts tell you when a quest giver for a dungeon quest is near.",
  "2. Pick a dungeon and plan a route: it collects all of its quests, including quest chains, "
    .. "and ends at the dungeon entrance.",
  "3. After the run, a turn-in route takes you back to the quest givers.",
  "",
  "Before you go in, check your party: who still needs which quest.",
  "The Now tab always shows what to do next.",
}

local function CreateIntro(f)
  local K = DQA.UIKit
  local o = K.Panel(f)
  o:SetPoint("TOPLEFT", 120, -90)
  o:SetPoint("BOTTOMRIGHT", -120, 90)
  o:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
  local title = o:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOP", 0, -18)
  title:SetText("How it works")
  local text = o:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("TOPLEFT", 24, -52)
  text:SetPoint("RIGHT", -24, 0)
  text:SetJustifyH("LEFT")
  text:SetText(table.concat(INTRO, "\n"))
  o.text = text
  o.gotIt = K.Button(o, "Got it", 110, 24, function()
    DQA.settings.introSeen = true
    o:Hide()
  end, "Got it", "Close this introduction. The ? button in the title bar shows it again.")
  o.gotIt:SetPoint("BOTTOM", 0, 18)
  o:Hide()
  return o
end

function MW:Create()
  if self.frame then return self.frame end
  local K, S = DQA.UIKit, DQA.settings
  local f = K.Window("DungeonQuestAlertMain", "Dungeon Quests", self.WIDTH, self.HEIGHT)
  local p = S.mainPos
  if type(p) == "table" and p.point then
    f:ClearAllPoints()
    f:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
  end
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    if point then DQA.settings.mainPos = { point = point, relPoint = relPoint, x = x, y = y } end
  end)
  f:SetScript("OnShow", function() MW:Refresh() end)

  local help = K.Button(f, "?", 22, 18, function() MW:ShowIntro() end, "How it works",
    "Show the short introduction to the addon again.")
  help:SetPoint("TOPRIGHT", -28, -3)   -- left of the template's close button; in-game check
  f.help = help

  self.tabs = K.Tabs(f, self.TABS, function(key) MW:Select(key) end)

  local content = CreateFrame("Frame", nil, f)
  content:SetPoint("TOPLEFT", 10, -58)
  content:SetPoint("BOTTOMRIGHT", -10, 10)
  f.content = content

  self.intro = CreateIntro(f)
  self.frame = f
  return f
end

function MW:ShowIntro()
  self:Create()
  self.intro:Show()
end

-- Shows a tab (default: the saved one). arg is passed to the page's OnShow (e.g. a dungeon area).
function MW:Select(key, arg)
  local f = self:Create()
  if not VALID[key] then key = "now" end
  self.current = key
  DQA.settings.mainTab = key
  DQA.UIKit.SelectTab(self.tabs, key)
  for k, page in pairs(self.pages) do
    if page.frame and k ~= key then page.frame:Hide() end
  end
  local page = self.pages[key]
  if page then
    if not page.frame then
      page.frame = CreateFrame("Frame", nil, f.content)
      page.frame:SetAllPoints(f.content)
      page:Build(page.frame)
    end
    page.frame:Show()
    if page.OnShow then page:OnShow(arg) end
    if f:IsShown() then page:Refresh() end
  end
end

function MW:Show(key, arg)
  local f = self:Create()
  self:Select(key or DQA.settings.mainTab or "now", arg)
  if f:IsShown() then self:Refresh() else f:Show() end
  if not DQA.settings.introSeen then self.intro:Show() end
end

function MW:Hide()
  if self.frame then self.frame:Hide() end
end

function MW:IsShown()
  return self.frame ~= nil and self.frame:IsShown()
end

function MW:Toggle()
  if self:IsShown() then self:Hide() else self:Show() end
end

-- Redraws the visible page. key: only when that page is the visible one.
function MW:Refresh(key)
  if not self:IsShown() then return end
  if key and key ~= self.current then return end
  local page = self.pages[self.current]
  if page and page.frame then page:Refresh() end
end
