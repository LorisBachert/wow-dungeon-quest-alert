--[[
  DungeonQuestAlert - Config.lua
  Default settings, SavedVariables, Set and the game settings panel entry (the controls are in UI/OptionsPage.lua).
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
  scanInterval  = 1,
  debug         = false,
  ovShowCompleted = true,    -- Dungeons tab filters
  ovOnlyRange     = false,
  routeOthers     = true,     -- route: add fitting quests of other dungeons (3.9.1: default on)
  routeGrouped    = true,     -- Route tab: steps grouped by region (stages), else one flat list
  routeAutoPin    = true,     -- route: move the map pin to the current step
  checklist       = true,     -- tracker: quest checklist inside dungeons (DungeonChecklist)
  lootReminder    = true,     -- sound + popup (LootPopup) when a boss dies that drops an open quest item (LootReminder)
  autoPartyCheck  = true,     -- party quest check on entering a dungeon in a group, hints in the tracker (3.7.0)
  entranceWarning = true,     -- near a dungeon entrance: warn about its quests not picked up yet (3.7.0)
  donePopup       = true,     -- "Dungeon done" popup: where the turn-in route starts, walk out or leave the group (3.12.0)
  routeTurnIn     = true,     -- start the turn-in route when leaving a dungeon with ready quests
  routeTomTom     = true,     -- route: TomTom waypoint on the current step, if TomTom is loaded
  routeShortcuts  = true,     -- route: optional Hearthstone hints on steps (never required)
  routeTeleports  = true,
  routeSkipNotWorth = false,
  checklistTips   = true,     -- tracker checklist: a "what to do" tip under each open quest (QuestNotes)  -- route: leave out quests marked not worth the effort (Data/QuestNotes.lua)     -- route: mages travel by their known teleports (real route steps)
  trackerFont     = "default", -- tracker font (Tracker.FONTS key; "default" = the game's localized font)
  trackerFontSize = 13,       -- tracker body text size (Tracker.FONT_SIZES); the title is 2 points larger
  -- routeMiniPos (2.x, no default): old mini route tracker position, migrated to trackerPos
  -- trackerPos / mainPos / lootPopupPos / donePopupPos (no default): saved positions { point, relPoint, x, y }
  mainTab         = "now",    -- main window: tab shown when it opens (the last one used)
  introSeen       = false,    -- main window: first-run intro shown and dismissed
  minimap         = { hide = false, angle = 215 },   -- minimap button (angle in degrees)
}

Config.RADII     = { 20, 50, 100, 200, 300, 500, 1000 }   -- meters
Config.INTERVALS = { 1, 2, 5, 10, 15, 30, 60, 0 }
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
  s.popupDuration = nil   -- the alert popup stays until closed; its old duration setting is dropped
  -- 3.0.0: one tracker replaces the mini route tracker; keep its position
  if type(s.trackerPos) ~= "table" and type(s.routeMiniPos) == "table" then s.trackerPos = s.routeMiniPos end
  -- 3.9.1: "other dungeons" is on by default; turned on once for saved settings too (old default was off)
  if not s.routeOthers391 then
    s.routeOthers, s.routeOthers391 = true, true
  end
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
  -- 3.14.0: dungeons with wings became one dungeon per wing: a hidden dungeon hides all its wings
  for wing, w in pairs(DQA.Data and DQA.Data.wings or {}) do
    if c.hiddenDungeons[w[1]] then c.hiddenDungeons[wing] = true end
  end
  for _, w in pairs(DQA.Data and DQA.Data.wings or {}) do c.hiddenDungeons[w[1]] = nil end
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
  elseif key == "trackerFont" or key == "trackerFontSize" then
    DQA.Tracker:ApplyFont()
  end
  self:Refresh()
end

Config.checkButtons, Config.cycleButtons = {}, {}   -- filled by the Options tab (UI/OptionsPage.lua)

-- Redraws the Options tab when it is visible.
function Config:Refresh()
  if DQA.MainWindow then DQA.MainWindow:Refresh("options") end
end

-- Opens the Options tab, or closes the window when the Options tab is already showing.
function Config:ToggleOptions()
  local MW = DQA.MainWindow
  if MW:IsShown() and MW.current == "options" then MW:Hide() else MW:Show("options") end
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
    "Slash command: /dqa (/dqa help lists all commands). Minimap button: left-click for the Dungeon Quests " ..
    "window, right-click for the options.")
  local K = DQA.UIKit
  local main = K.Button(panel, "Open Dungeon Quests", 170, 24, function() DQA.MainWindow:Show() end,
    "Open Dungeon Quests", "Open the Dungeon Quests window.")
  main:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
  local opt = K.Button(panel, "Options", 120, 24, function() DQA.MainWindow:Show("options") end,
    "Options", "Open the Options tab of the Dungeon Quests window.")
  opt:SetPoint("LEFT", main, "RIGHT", 8, 0)
  local category = Settings.RegisterCanvasLayoutCategory(panel, "DungeonQuestAlert")
  Settings.RegisterAddOnCategory(category)
  self.settingsPanel, self.settingsOptionsButton, self.settingsMainButton = panel, opt, main
end

function Config:OnInitialize()
  DQA:SafeCall("settings panel", self.RegisterSettingsPanel, self)
end

-- Addon compartment (the addon button next to the minimap); referenced in the TOC.
function DungeonQuestAlert_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then
    Config:ToggleOptions()
  else
    DQA.MainWindow:Toggle()
  end
end
