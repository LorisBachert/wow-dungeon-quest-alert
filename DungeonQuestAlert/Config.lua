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
  radiusMeters     = 500,     -- detection radius outside cities (shown in meters; yards internally)
  cityRadiusMeters = 50,      -- detection radius in cities and inns (rested areas)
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
  routeAutoPin    = true,     -- route window: move the map pin to the current step
  checklist       = true,
  routeTurnIn     = true,     -- open the turn-in route when leaving a dungeon with ready quests     -- quest checklist inside dungeons (DungeonChecklist)
  routeTomTom     = true,     -- route: TomTom waypoint on the current step, if TomTom is loaded
  -- routeMiniPos (2.x, no default): old mini route tracker position, migrated to trackerPos
  -- trackerPos / mainPos (no default): saved positions { point, relPoint, x, y }
  mainTab         = "now",    -- main window: tab shown when it opens (the last one used)
  introSeen       = false,    -- main window: first-run intro shown and dismissed
  minimap         = { hide = false, angle = 215 },   -- minimap button (angle in degrees)
}

Config.RADII     = { 20, 50, 100, 200, 300, 500, 1000 }   -- meters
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
    if type(v) == "table" then
      -- table defaults are copied (never shared) and missing keys are filled in
      if type(s[k]) ~= "table" then s[k] = {} end
      for k2, v2 in pairs(v) do
        if s[k][k2] == nil then s[k][k2] = v2 end
      end
    elseif s[k] == nil then
      s[k] = v
    end
  end
  -- 2.4.0: radii are in meters. The old yard value ("radius") is dropped, not reinterpreted.
  s.radius = nil
  -- 3.0.0: one tracker replaces the mini route tracker; keep its position
  if type(s.trackerPos) ~= "table" and type(s.routeMiniPos) == "table" then s.trackerPos = s.routeMiniPos end
  if not self:IsValidRadius(s.radiusMeters) then s.radiusMeters = self.DEFAULTS.radiusMeters end
  if not self:IsValidRadius(s.cityRadiusMeters) then s.cityRadiusMeters = self.DEFAULTS.cityRadiusMeters end
  -- Positions learned by v1 (zone names) are not compatible with world coordinates.
  if db.version and db.version:sub(1, 1) == "1" then db.learned = nil end
  EnsureTable(db, "learned")
  EnsureTable(db, "names")
  db.version = DQA.version

  if type(DungeonQuestAlertCharDB) ~= "table" then DungeonQuestAlertCharDB = {} end
  local c = DungeonQuestAlertCharDB
  EnsureTable(c, "ignored")
  EnsureTable(c, "hiddenDungeons")   -- dungeon area -> true: no alerts, not listed, not added to routes
  EnsureTable(c, "notOffered")
  EnsureTable(c, "flights")   -- [continent] = { [taxiNodeID] = true }
  c.completed = nil   -- v1 data; completion now comes from the server

  DQA.savedDB, DQA.settings, DQA.charDB = db, s, c
end

function Config:IsValidRadius(n)
  return tContains(self.RADII, n)
end

-- In a city: a rested area (capital cities and inns), where many quest givers stand close together.
function Config:InCity()
  return (IsResting and IsResting()) and true or false
end

-- The detection radius for where the player is now, in yards (the game's world unit).
function Config:RadiusYards()
  local s = DQA.settings
  local m = self:InCity() and (s.cityRadiusMeters or self.DEFAULTS.cityRadiusMeters)
    or (s.radiusMeters or self.DEFAULTS.radiusMeters)
  return DQA.Utils.MetersToYards(m)
end

function Config:Set(key, value)
  DQA.settings[key] = value
  if key == "enabled" then
    if not value then DQA.AlertManager:HidePopup() end
    DQA.NPCScanner:ResetRangeState()
  elseif key == "popup" and not value then
    DQA.AlertManager:HidePopup()
  elseif key == "radiusMeters" or key == "cityRadiusMeters" then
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
  if not m or m <= 0 then return "Once per session" end
  return m == 1 and "1 minute" or (m .. " minutes")
end

------------------------------------------------------------------------
-- Options window ("Dungeon Quests - Options"), two columns:
--   General                              Detection
--   [x] Enable addon                     Detection radius:  [500 m]
--   [x] Show minimap button              Repeat interval:   [5 minutes]
--   [x] Show popup                       [x] Detect on target / mouseover
--   [x] Play sound                       Faction filter:    [My faction only]
--   [x] Sound even when muted            [x] Hide quests missing prerequisites
--   [x] Chat message                     [x] Hide quests above my level
--   Popup                                [ ] Alert for quests already accepted
--   Popup duration:  [8 seconds]         Advanced
--   Alert sound:     [Raid Warning]      [ ] Debug mode
--   [Test Alert] [Reset popup position]  Route
--                                        [x] Auto-pin next step
--                                        [x] Use TomTom arrow (disabled without TomTom)
--                                        [x] Plan turn-in route after a dungeon
--                                        [x] Show quest checklist in dungeons
--                                        [Dungeon Overview] [Close]
------------------------------------------------------------------------

local WIN_W, WIN_H = 600, 514
local COL_W = 262
Config.checkButtons, Config.cycleButtons = {}, {}
local checks, cycles = {}, {}

-- A layout column: x offset and running y.
local function Column(parent, x, y)
  return { parent = parent, x = x, y = y }
end

local function Section(col, text)
  local K = DQA.UIKit
  if col.started then col.y = col.y - 8 end
  col.started = true
  local fs = col.parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("TOPLEFT", col.x, col.y)
  fs:SetText(text)
  local line = K.Divider(col.parent)
  line:SetPoint("TOPLEFT", col.x, col.y - 16)
  line:SetWidth(COL_W)
  col.y = col.y - 22
end

-- get/set (optional) replace the plain settings[key] boolean.
local function Check(col, label, key, tip, get, set)
  local K = DQA.UIKit
  local cb = K.CheckButton(col.parent, label, function(self)
    local v = self:GetChecked() and true or false
    if set then set(v); Config:Refresh() else Config:Set(key, v) end
  end, label, tip)
  cb:SetPoint("TOPLEFT", col.x - 2, col.y)
  Config.checkButtons[key] = cb
  local entry = { button = cb, key = key, get = get, tip = tip }
  table.insert(checks, entry)
  col.y = col.y - 24
  return entry
end

-- "Label:" + value button. Left-click: next value, right-click: previous value.
local function Cycle(col, label, key, getText, onCycle, tip)
  local K = DQA.UIKit
  local fs = col.parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:SetPoint("TOPLEFT", col.x, col.y - 5)
  fs:SetText(label .. ":")
  local b = K.Button(col.parent, "", 144, 22, nil, label,
    tip .. "\n\nLeft-click: next value\nRight-click: previous value")
  b:SetPoint("TOPLEFT", col.x + COL_W - 144, col.y)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(_, button) onCycle(button == "RightButton" and -1 or 1) end)
  Config.cycleButtons[key] = b
  table.insert(cycles, { button = b, getText = getText })
  col.y = col.y - 26
end

function Config:CreateWindow()
  if self.window then return self.window end
  local K = DQA.UIKit
  local f = K.Window("DungeonQuestAlertConfigFrame", "Dungeon Quests - Options", WIN_W, WIN_H, "DIALOG")
  f:ClearAllPoints()
  f:SetPoint("CENTER", 0, 30)
  f:SetScript("OnShow", function() Config:Refresh() end)

  local sub = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  sub:SetPoint("TOP", 0, -30)
  sub:SetText("Version " .. DQA.version .. K.DOT .. "distances are approximate")

  local left, right = Column(f, 20, -50), Column(f, 20 + COL_W + 28, -50)
  local MB = function() return DQA.MinimapButton end

  Section(left, "General")
  Check(left, "Enable addon", "enabled", "Turns all detection and alerts on or off.")
  Check(left, "Show minimap button", "minimap", "Show the DungeonQuestAlert button at the edge of the minimap. " ..
    "Also: /dqa minimap.",
    function() return not (DQA.settings.minimap and DQA.settings.minimap.hide) end,
    function(v) MB():SetVisible(v) end)
  Check(left, "Show popup", "popup", "Show an on-screen popup when a dungeon quest giver is nearby.")
  Check(left, "Play sound", "sound", "Play an alert sound. Works independently of the popup.")
  Check(left, "Sound even when muted", "soundMaster",
    "Play the alert sound on the Master channel, so you hear it even with sound effects muted.")
  Check(left, "Chat message", "chat", "Also print the alert in the chat window.")

  Section(left, "Popup")
  Cycle(left, "Popup duration", "popupDuration", function() return DQA.settings.popupDuration .. " seconds" end,
    function(st) Config:Set("popupDuration", CycleList(Config.DURATIONS, DQA.settings.popupDuration, st)) end,
    "How long the popup stays on screen before fading out.")
  Cycle(left, "Alert sound", "soundKey", function() return DQA.SoundManager:GetSound(DQA.settings.soundKey).label end,
    function(st)
      Config:Set("soundKey", DQA.SoundManager:Cycle(DQA.settings.soundKey, st))
      DQA.SoundManager:Play(true)
    end,
    "Sound played with an alert. The selected sound is played as a preview.")
  local test = K.Button(f, "Test Alert", 100, 22, function() DQA.AlertManager:ShowTest() end,
    "Test Alert", "Show a test popup and play the alert sound.")
  test:SetPoint("TOPLEFT", left.x, left.y - 2)
  local reset = K.Button(f, "Reset popup position", 168, 22, function()
    DQA.AlertManager:ResetPosition()
    DQA:Print("Popup position reset.")
  end, "Reset popup position", "Move the popup back to its default place at the top of the screen.")
  reset:SetPoint("LEFT", test, "RIGHT", 8, 0)
  left.y = left.y - 28

  Section(right, "Detection")
  Cycle(right, "Detection radius", "radiusMeters", function() return DQA.settings.radiusMeters .. " m" end,
    function(st) Config:Set("radiusMeters", CycleList(Config.RADII, DQA.settings.radiusMeters, st)) end,
    "Distance at which a quest giver triggers an alert, outside cities.")
  Cycle(right, "Radius in cities", "cityRadiusMeters", function() return DQA.settings.cityRadiusMeters .. " m" end,
    function(st) Config:Set("cityRadiusMeters", CycleList(Config.RADII, DQA.settings.cityRadiusMeters, st)) end,
    "Detection radius in cities and inns (rested areas), where many quest givers stand close together.")
  Cycle(right, "Repeat interval", "repeatMinutes", function() return IntervalText(DQA.settings.repeatMinutes) end,
    function(st) Config:Set("repeatMinutes", CycleList(Config.INTERVALS, DQA.settings.repeatMinutes, st)) end,
    "Minimum time before the same quest giver can alert again.")
  Check(right, "Detect on target / mouseover", "detectTarget",
    "Alert when you target or mouse over a known quest giver. Works inside instances too.")
  Cycle(right, "Faction filter", "factionFilter", function()
      return DQA.settings.factionFilter == "all" and "All factions" or "My faction only"
    end,
    function(st) Config:Set("factionFilter", CycleList(Config.FACTIONS, DQA.settings.factionFilter, st)) end,
    "Show only quests available to your faction, or quests of both factions.")
  Check(right, "Hide quests missing prerequisites", "hidePrereq",
    "Do not alert for follow-up quests whose prerequisite quest is not completed.")
  Check(right, "Hide quests above my level", "levelFilter",
    "Do not alert for quests whose minimum level is higher than yours.")
  Check(right, "Alert for quests already accepted", "alertAccepted",
    "By default, quests in your log do not trigger alerts.")

  Section(right, "Advanced")
  Check(right, "Debug mode", "debug", "Print diagnostic messages to the chat window.")

  Section(right, "Route")
  Check(right, "Auto-pin next step", "routeAutoPin",
    "Whenever the current route step changes, move the map pin to it (if it has a position).")
  local tomtom = Check(right, "Use TomTom arrow", "routeTomTom",
    "Put a TomTom waypoint on the current route step. Needs the TomTom addon.", nil, function(v)
      DQA.settings.routeTomTom = v
      local RouteUI = DQA.RouteUI
      if not v then
        DQA.Utils.TomTom.Clear()
      elseif RouteUI and RouteUI.route then
        local i = DQA.Planner:CurrentIndex(RouteUI.route)
        RouteUI:Navigate(i and RouteUI.route.steps[i])
      end
    end)
  tomtom.enabled = function() return DQA.Utils.TomTom.Available() end
  Check(right, "Plan turn-in route after a dungeon", "routeTurnIn",
    "When you leave a dungeon with quests ready to turn in, open a route to their quest givers. " ..
    "Also: the Turn in button in the Dungeon Overview and /dqa turnin <dungeon>.")
  Check(right, "Show quest checklist in dungeons", "checklist",
    "Inside a dungeon, show a small list of the quests you carry for it with their objectives. " ..
    "Also: /dqa checklist.", nil, function(v)
      DQA.settings.checklist = v
      DQA.DungeonChecklist:Update()
    end)
  tomtom.disabledTip = "TomTom is not loaded. Install and enable the TomTom addon to use its arrow."

  local close = K.Button(f, "Close", 90, 24, function() f:Hide() end, "Close", "Close the options window.")
  close:SetPoint("BOTTOMRIGHT", -16, 14)
  -- The options window is DIALOG strata: close it so the Overview is not hidden behind it.
  local overview = K.Button(f, "Dungeon Overview", 140, 24, function() f:Hide(); DQA.MainWindow:Show("dungeons") end,
    "Dungeon Overview", "Open the list of all dungeons and their quests.")
  overview:SetPoint("RIGHT", close, "LEFT", -8, 0)

  f.overviewButton = overview
  self.window = f
  return f
end

function Config:Refresh()
  if not self.window or not self.window:IsShown() then return end
  local s = DQA.settings
  for _, c in ipairs(checks) do
    local v
    if c.get then v = c.get() else v = s[c.key] end
    c.button:SetChecked(v and true or false)
    if c.enabled then
      local on = c.enabled() and true or false
      c.button:SetEnabled(on)
      c.button.tooltipText = on and c.tip or c.disabledTip
      if c.button.Text then c.button.Text:SetFontObject(on and "GameFontHighlight" or "GameFontDisable") end
    end
  end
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
    "Slash command: /dqa (/dqa help lists all commands). Minimap button: left-click for the Dungeon Overview, " ..
    "right-click for the options.")
  local K = DQA.UIKit
  local opt = K.Button(panel, "Open Options", 160, 24, function() Config:ToggleWindow() end,
    "Open Options", "Open the DungeonQuestAlert options window.")
  opt:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
  local ov = K.Button(panel, "Dungeon Overview", 160, 24, function() DQA.MainWindow:Show() end,
    "Dungeon Overview", "Open the list of all dungeons and their quests.")
  ov:SetPoint("LEFT", opt, "RIGHT", 8, 0)
  local category = Settings.RegisterCanvasLayoutCategory(panel, "DungeonQuestAlert")
  Settings.RegisterAddOnCategory(category)
  self.settingsPanel, self.settingsOptionsButton = panel, opt
end

function Config:OnInitialize()
  DQA:SafeCall("settings panel", self.RegisterSettingsPanel, self)
end

-- Addon compartment (the addon button next to the minimap); referenced in the TOC.
function DungeonQuestAlert_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then
    Config:ToggleWindow()
  else
    DQA.MainWindow:Toggle()
  end
end
