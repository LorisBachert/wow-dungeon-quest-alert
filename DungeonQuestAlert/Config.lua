--[[
  DungeonQuestAlert - Config.lua
  Default settings, SavedVariables and the options window.
  DungeonQuestAlertDB     (account):   settings, learned giver positions, seen NPC names
  DungeonQuestAlertCharDB (character): ignored quests, dialog observations
]]

local _, ns = ...
local DQA = ns
local Config = DQA:RegisterModule("Config", {})

Config.DEFAULTS = {
  enabled       = true,
  popup         = true,
  sound         = true,
  soundMaster   = true,      -- play on the Master channel (audible with effects muted)
  chat          = true,
  detectTarget  = true,
  radius        = 40,        -- yards
  repeatMinutes = 5,         -- 0 = once per session
  factionFilter = "mine",    -- "mine" | "all"
  hidePrereq    = true,
  levelFilter   = true,
  alertAccepted = false,
  soundKey      = "RaidWarning",
  popupDuration = 8,
  scanInterval  = 1,
  debug         = false,
  ovShowCompleted = true,    -- Dungeon Overview filters
  ovOnlyRange     = false,
  routeOthers     = false,
}

Config.RADII     = { 10, 20, 30, 40, 50, 100 }
Config.INTERVALS = { 1, 2, 5, 10, 15, 30, 60, 0 }
Config.DURATIONS = { 5, 8, 10, 15, 20 }
Config.FACTIONS  = { "mine", "all" }

------------------------------------------------------------------------
-- Saved variables
------------------------------------------------------------------------

local function EnsureTable(t, key)
  if type(t[key]) ~= "table" then t[key] = {} end
  return t[key]
end

function Config:InitSavedVariables()
  if type(DungeonQuestAlertDB) ~= "table" then DungeonQuestAlertDB = {} end
  local db = DungeonQuestAlertDB
  local s = EnsureTable(db, "settings")
  for k, v in pairs(self.DEFAULTS) do
    if s[k] == nil then s[k] = v end
  end
  if not self:IsValidRadius(s.radius) then s.radius = self.DEFAULTS.radius end
  -- Positions learned by v1 (zone names) are not compatible with world coordinates.
  if db.version and db.version:sub(1, 1) == "1" then db.learned = nil end
  EnsureTable(db, "learned")
  EnsureTable(db, "names")
  db.version = DQA.version

  if type(DungeonQuestAlertCharDB) ~= "table" then DungeonQuestAlertCharDB = {} end
  local c = DungeonQuestAlertCharDB
  EnsureTable(c, "ignored")
  EnsureTable(c, "notOffered")
  EnsureTable(c, "flights")   -- [continent] = { [taxiNodeID] = true }
  c.completed = nil   -- v1 data; completion now comes from the server

  DQA.savedDB, DQA.settings, DQA.charDB = db, s, c
end

function Config:IsValidRadius(n)
  return tContains(self.RADII, n)
end

function Config:Set(key, value)
  DQA.settings[key] = value
  if key == "enabled" then
    if not value then DQA.AlertManager:HidePopup() end
    DQA.NPCScanner:ResetRangeState()
  elseif key == "popup" and not value then
    DQA.AlertManager:HidePopup()
  elseif key == "radius" then
    DQA.NPCScanner:ResetRangeState()
  elseif key == "scanInterval" then
    DQA.NPCScanner:RestartTimer()
  elseif key == "factionFilter" or key == "hidePrereq" or key == "levelFilter" or key == "alertAccepted" then
    DQA.QuestTracker:Changed()
    DQA.NPCScanner:ResetRangeState()
  end
  self:Refresh()
end

local function CycleList(list, current, step)
  local index = 1
  for i, v in ipairs(list) do
    if v == current then index = i end
  end
  return list[(index - 1 + step) % #list + 1]
end

local function IntervalText(m)
  if not m or m <= 0 then return "once per session" end
  return m == 1 and "1 minute" or (m .. " minutes")
end

------------------------------------------------------------------------
-- Options window
------------------------------------------------------------------------

local checks, cycles = {}, {}

local function AddTooltip(frame, title, text)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", GameTooltip_Hide)
end

local function CreateCheck(parent, label, key, y, tooltip)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(26, 26)
  cb:SetPoint("TOPLEFT", 20, y)
  local text = cb.Text or cb.text
  if not text then
    text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
  end
  text:SetFontObject("GameFontHighlight")
  text:SetText(label)
  cb:SetScript("OnClick", function(self) Config:Set(key, self:GetChecked() and true or false) end)
  AddTooltip(cb, label, tooltip)
  table.insert(checks, { button = cb, key = key })
end

local function CreateCycle(parent, y, getText, onCycle, tooltip)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(340, 24)
  b:SetPoint("TOP", 0, y)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(_, button) onCycle(button == "RightButton" and -1 or 1) end)
  AddTooltip(b, "Click to change", tooltip .. "\nLeft-click: next value. Right-click: previous value.")
  table.insert(cycles, { button = b, getText = getText })
end

local function CreateButton(parent, text, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 24)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

function Config:CreateWindow()
  if self.window then return self.window end
  local f = CreateFrame("Frame", "DungeonQuestAlertConfigFrame", UIParent, "BasicFrameTemplateWithInset")
  f:SetSize(400, 590)
  f:SetPoint("CENTER", 0, 30)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetScript("OnShow", function() Config:Refresh() end)
  f:Hide()
  tinsert(UISpecialFrames, "DungeonQuestAlertConfigFrame")
  if f.TitleText then f.TitleText:SetText("DungeonQuestAlert Options") end

  local sub = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  sub:SetPoint("TOP", 0, -32)
  sub:SetText("Version " .. DQA.version .. " - distances in yards (approximate)")

  local y, step = -48, 25
  local function check(label, key, tip) CreateCheck(f, label, key, y, tip); y = y - step end
  check("Enable addon", "enabled", "Turns all detection and alerts on or off.")
  check("Show popup", "popup", "Show an on-screen popup when a dungeon quest giver is nearby.")
  check("Play sound", "sound", "Play an alert sound. Works independently of the popup.")
  check("Play sound even when sound effects are muted", "soundMaster", "Uses the Master volume channel.")
  check("Show chat message", "chat", "Also print the alert in the chat window.")
  check("Detect quest givers on target / mouseover", "detectTarget",
    "Alert when you target or mouse over a known quest giver. Works inside instances too.")
  check("Hide quests with missing prerequisites", "hidePrereq",
    "Do not alert for follow-up quests whose prerequisite quest is not completed.")
  check("Hide quests above my level", "levelFilter", "Do not alert for quests whose minimum level is higher than yours.")
  check("Also alert for quests already accepted", "alertAccepted", "By default, quests in your log do not trigger alerts.")
  check("Debug mode", "debug", "Print diagnostic messages to the chat window.")

  y = y - 14
  local function cycle(getText, onCycle, tip) CreateCycle(f, y, getText, onCycle, tip); y = y - 30 end
  cycle(function() return "Detection radius: " .. DQA.settings.radius .. " yards" end,
    function(st) Config:Set("radius", CycleList(Config.RADII, DQA.settings.radius, st)) end,
    "Distance at which a quest giver triggers an alert.")
  cycle(function() return "Repeat interval: " .. IntervalText(DQA.settings.repeatMinutes) end,
    function(st) Config:Set("repeatMinutes", CycleList(Config.INTERVALS, DQA.settings.repeatMinutes, st)) end,
    "Minimum time before the same quest giver can alert again.")
  cycle(function()
      return DQA.settings.factionFilter == "all" and "Faction filter: all factions" or "Faction filter: my faction only"
    end,
    function(st) Config:Set("factionFilter", CycleList(Config.FACTIONS, DQA.settings.factionFilter, st)) end,
    "Show only quests available to your faction, or quests of both factions.")
  cycle(function() return "Alert sound: " .. DQA.SoundManager:GetSound(DQA.settings.soundKey).label end,
    function(st)
      Config:Set("soundKey", DQA.SoundManager:Cycle(DQA.settings.soundKey, st))
      DQA.SoundManager:Play(true)
    end,
    "Sound played with an alert. The selected sound is played as a preview.")
  cycle(function() return "Popup duration: " .. DQA.settings.popupDuration .. " seconds" end,
    function(st) Config:Set("popupDuration", CycleList(Config.DURATIONS, DQA.settings.popupDuration, st)) end,
    "How long the popup stays on screen before fading out.")

  local test = CreateButton(f, "Test Alert", 110, function() DQA.AlertManager:ShowTest() end)
  test:SetPoint("BOTTOMLEFT", 16, 14)
  local reset = CreateButton(f, "Reset Popup", 110, function()
    DQA.AlertManager:ResetPosition()
    DQA:Print("Popup position reset.")
  end)
  reset:SetPoint("BOTTOM", 0, 14)
  local overview = CreateButton(f, "Dungeons", 110, function() DQA.Overview:Show() end)
  overview:SetPoint("BOTTOMRIGHT", -16, 14)

  self.window = f
  return f
end

function Config:Refresh()
  if not self.window or not self.window:IsShown() then return end
  local s = DQA.settings
  for _, c in ipairs(checks) do c.button:SetChecked(s[c.key] and true or false) end
  for _, c in ipairs(cycles) do c.button:SetText(c.getText()) end
end

function Config:ToggleWindow()
  local f = self:CreateWindow()
  f:SetShown(not f:IsShown())
end

------------------------------------------------------------------------
-- Entry in the game's AddOns settings panel
------------------------------------------------------------------------

function Config:RegisterSettingsPanel()
  if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
  local panel = CreateFrame("Frame")
  local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("DungeonQuestAlert")
  local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
  desc:SetWidth(560)
  desc:SetJustifyH("LEFT")
  desc:SetText("Alerts you when you get close to a quest giver offering a dungeon quest you have not accepted yet.\n" ..
    "Slash command: /dqa")
  local opt = CreateButton(panel, "Open Options", 160, function() Config:ToggleWindow() end)
  opt:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
  local ov = CreateButton(panel, "Dungeon Overview", 160, function() DQA.Overview:Show() end)
  ov:SetPoint("LEFT", opt, "RIGHT", 8, 0)
  local category = Settings.RegisterCanvasLayoutCategory(panel, "DungeonQuestAlert")
  Settings.RegisterAddOnCategory(category)
end

function Config:OnInitialize()
  DQA:SafeCall("settings panel", self.RegisterSettingsPanel, self)
end

-- Addon compartment (the addon button next to the minimap); referenced in the TOC.
function DungeonQuestAlert_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then
    Config:ToggleWindow()
  else
    DQA.Overview:Toggle()
  end
end
