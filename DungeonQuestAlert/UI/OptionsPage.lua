--[[
  DungeonQuestAlert - UI/OptionsPage.lua
  Options tab, two columns:
    Alerts                                Quests
    [x] Enable addon                      Faction filter:    [My faction only]
    [x] Show popup                        [x] Hide quests missing prerequisites
    [x] Play sound                        [x] Hide quests above my level
    [x] Sound even when muted             [ ] Alert for quests already accepted
    [x] Chat message                      Route
    [x] Detect on target / mouseover      [x] Auto-pin next step
    Detection radius:  [500 m]            [x] Use TomTom arrow (greyed out without TomTom)
    Radius in cities:  [50 m]             [x] Plan turn-in route after a dungeon
    Repeat interval:   [5 minutes]        [ ] Add other dungeons to new routes
    Alert sound:       [Raid Warning]     Tracker
                                          [x] Show quest checklist in dungeons
                                          [x] Remind me to loot quest items
                                          Tracker font:      [Default]
                                          Tracker text size: [13 pt]
    Minimap button                        [Reset tracker position]
    [x] Show minimap button               Advanced
    Dungeons                              [ ] Debug mode
    [x] Warn at dungeon entrances
    [x] Check party on entering a dungeon
                                          [Test Alert] [Reset popup position]
  Settings go through Config:Set; Config.checkButtons / Config.cycleButtons index the controls by setting key.
]]

local _, ns = ...
local DQA = ns
local OP = DQA:RegisterModule("OptionsPage", {})

local COL_W = 460
local checks, cycles = {}, {}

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
  local K, Config = DQA.UIKit, DQA.Config
  local cb = K.CheckButton(col.parent, label, function(self)
    local v = self:GetChecked() and true or false
    if set then set(v); OP:Refresh() else Config:Set(key, v) end
  end, label, tip)
  cb:SetPoint("TOPLEFT", col.x - 2, col.y)
  Config.checkButtons[key] = cb
  local entry = { button = cb, key = key, get = get, tip = tip }
  checks[#checks + 1] = entry
  col.y = col.y - 24
  return entry
end

-- "Label:" + value button. Left-click: next value, right-click: previous value.
local function Cycle(col, label, key, getText, onCycle, tip)
  local K = DQA.UIKit
  local fs = col.parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:SetPoint("TOPLEFT", col.x, col.y - 5)
  fs:SetText(label .. ":")
  local b = K.Button(col.parent, "", 150, 22, nil, label,
    tip .. "\n\nLeft-click: next value\nRight-click: previous value")
  b:SetPoint("TOPLEFT", col.x + COL_W - 150, col.y)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(_, button) onCycle(button == "RightButton" and -1 or 1) end)
  DQA.Config.cycleButtons[key] = b
  cycles[#cycles + 1] = { button = b, getText = getText }
  col.y = col.y - 26
end

local function Buttons(col, a, b)
  a:SetPoint("TOPLEFT", col.x, col.y - 2)
  if b then b:SetPoint("LEFT", a, "RIGHT", 8, 0) end
  col.y = col.y - 30
end

function OP:Build(parent)
  local K, Config = DQA.UIKit, DQA.Config
  local S = function() return DQA.settings end
  self.frame = parent
  checks, cycles = {}, {}
  Config.checkButtons, Config.cycleButtons = {}, {}
  local left, right = Column(parent, 14, -8), Column(parent, 14 + COL_W + 46, -8)

  Section(left, "Alerts")
  Check(left, "Enable addon", "enabled", "Turns all detection and alerts on or off.")
  Check(left, "Show popup", "popup", "Show an on-screen popup when a dungeon quest giver is nearby.")
  Check(left, "Play sound", "sound", "Play an alert sound. Works independently of the popup.")
  Check(left, "Sound even when muted", "soundMaster",
    "Play the alert sound on the Master channel, so you hear it even with sound effects muted.")
  Check(left, "Chat message", "chat", "Also print the alert in the chat window.")
  Check(left, "Detect on target / mouseover", "detectTarget",
    "Alert when you target or mouse over a known quest giver. Works inside instances too.")
  Cycle(left, "Detection radius", "radiusMeters", function() return S().radiusMeters .. " m" end,
    function(st) Config:Set("radiusMeters", CycleList(Config.RADII, S().radiusMeters, st)) end,
    "Distance at which a quest giver triggers an alert, outside cities.")
  Cycle(left, "Radius in cities", "cityRadiusMeters", function() return S().cityRadiusMeters .. " m" end,
    function(st) Config:Set("cityRadiusMeters", CycleList(Config.RADII, S().cityRadiusMeters, st)) end,
    "Detection radius in cities and inns (rested areas), where many quest givers stand close together.")
  Cycle(left, "Repeat interval", "repeatMinutes", function() return IntervalText(S().repeatMinutes) end,
    function(st) Config:Set("repeatMinutes", CycleList(Config.INTERVALS, S().repeatMinutes, st)) end,
    "Minimum time before the same quest giver can alert again.")
  Cycle(left, "Alert sound", "soundKey", function() return DQA.SoundManager:GetSound(S().soundKey).label end,
    function(st)
      Config:Set("soundKey", DQA.SoundManager:Cycle(S().soundKey, st))
      DQA.SoundManager:Play(true)
    end,
    "Sound played with an alert. The selected sound is played as a preview.")

  Section(left, "Minimap button")
  Check(left, "Show minimap button", "minimap", "Show the DungeonQuestAlert button at the edge of the minimap. " ..
    "Also: /dqa minimap.",
    function() return not (S().minimap and S().minimap.hide) end,
    function(v) DQA.MinimapButton:SetVisible(v) end)

  Section(left, "Dungeons")
  Check(left, "Warn at dungeon entrances", "entranceWarning",
    "Near a dungeon entrance, tell you which of its quests you have not picked up yet and where their " ..
    "givers are, before you go in.")
  Check(left, "Check party on entering a dungeon", "autoPartyCheck",
    "In a group, ask the other players with the addon which of this dungeon's quests they have when you " ..
    "enter, and show who can still get a quest (\"share it\") in the tracker. Also: /dqa party.")

  Section(right, "Quests")
  Cycle(right, "Faction filter", "factionFilter", function()
      return S().factionFilter == "all" and "All factions" or "My faction only"
    end,
    function(st) Config:Set("factionFilter", CycleList(Config.FACTIONS, S().factionFilter, st)) end,
    "Show only quests available to your faction, or quests of both factions.")
  Check(right, "Hide quests missing prerequisites", "hidePrereq",
    "Do not alert for follow-up quests whose prerequisite quest is not completed.")
  Check(right, "Hide quests above my level", "levelFilter",
    "Do not alert for quests whose minimum level is higher than yours.")
  Check(right, "Alert for quests already accepted", "alertAccepted",
    "By default, quests in your log do not trigger alerts.")

  Section(right, "Route")
  Check(right, "Auto-pin next step", "routeAutoPin",
    "Whenever the current route step changes, move the map pin to it (if it has a position).")
  local tomtom = Check(right, "Use TomTom arrow", "routeTomTom",
    "Put a TomTom waypoint on the current route step. Needs the TomTom addon.", nil, function(v)
      S().routeTomTom = v
      local R = DQA.Route
      if not v then
        DQA.Utils.TomTom.Clear()
      elseif R and R.route then
        local i = DQA.Planner:CurrentIndex(R.route)
        R:Navigate(i and R.route.steps[i])
      end
    end)
  tomtom.enabled = function() return DQA.Utils.TomTom.Available() end
  tomtom.disabledTip = "TomTom is not loaded. Install and enable the TomTom addon to use its arrow."
  Check(right, "Plan turn-in route after a dungeon", "routeTurnIn",
    "When you leave a dungeon with quests ready to turn in, start a route to their quest givers (shown in " ..
    "the tracker). Also: the Turn in button in the Dungeons tab and /dqa turnin <dungeon>.")
  Check(right, "Popup when a dungeon is done", "donePopup",
    "When the last quest of a dungeon is ready, show where the turn-in route starts and whether walking out " ..
    "or leaving the group (ported to the graveyard) is faster.")
  Check(right, "Add other dungeons to new routes", "routeOthers",
    "New routes also collect the quests of other dungeons in your level range whose stops lie on the way. " ..
    "The same as the checkbox on the Route tab.")
  Check(right, "Suggest the Hearthstone", "routeShortcuts",
    "When your Hearthstone (first step only) would be clearly faster than the route, the step shows an " ..
    "optional hint.")
  local ports = Check(right, "Mages: travel by teleport", "routeTeleports",
    "Mages with a Rune of Teleportation in the bags travel by their known teleports whenever that is the " ..
    "fastest way: the route is planned around them and they show as route steps.")
  ports.enabled = function() return DQA.Travel:IsMage() end
  ports.disabledTip = "Only for mages."
  Check(right, "Leave out quests not worth the effort", "routeSkipNotWorth",
    "Routes leave out dungeon quests marked \"not worth it\" in the Dungeons tab (long, tedious, small " ..
    "reward, e.g. Deviate Hides). Quests already in your log stay.", nil, function(v)
      S().routeSkipNotWorth = v
      if DQA.Route.route then DQA.Route:Recalculate() end
    end)
  Check(right, "Group route steps by region", "routeGrouped",
    "On the Route tab, group the steps into foldable regions (stages). Off: one flat list of all steps. " ..
    "The same as the checkbox on the Route tab.", nil, function(v)
      S().routeGrouped = v
      DQA.MainWindow:Refresh("route")
    end)

  Section(right, "Tracker")
  Check(right, "Show quest checklist in dungeons", "checklist",
    "Inside a dungeon, the tracker lists the quests you carry for it with their objectives. " ..
    "Also: /dqa checklist.", nil, function(v)
      S().checklist = v
      DQA.DungeonChecklist:Update()
    end)
  Check(right, "Show quest tips in the checklist", "checklistTips",
    "Under each open quest, a short tip on what to do and where (for example \"Click the underwater stone " ..
    "to summon Baron Aquanis\").", nil, function(v)
      S().checklistTips = v
      DQA.DungeonChecklist:Update()
    end)
  Check(right, "Remind me to loot quest items", "lootReminder",
    "Inside a dungeon, when a boss dies that drops an item for one of your open quest objectives, play the " ..
    "alert sound and show \"Loot <boss> - <item>\" in a popup. Bosses only, not items that " ..
    "many monsters drop.", nil, function(v)
      S().lootReminder = v
      if not v then DQA.LootReminder:Clear() end
    end)
  Cycle(right, "Tracker font", "trackerFont", function() return DQA.Tracker.FontInfo(S().trackerFont).label end,
    function(st)
      local keys = {}
      for i, f in ipairs(DQA.Tracker.FONTS) do keys[i] = f.key end
      Config:Set("trackerFont", CycleList(keys, DQA.Tracker.FontInfo(S().trackerFont).key, st))
    end,
    "Font of the tracker text. Default is the game's font, which also shows non-Latin characters " ..
    "(the others are Latin only).")
  Cycle(right, "Tracker text size", "trackerFontSize", function() return (DQA.Tracker:FontSizes()) .. " pt" end,
    function(st)
      Config:Set("trackerFontSize", CycleList(DQA.Tracker.FONT_SIZES, (DQA.Tracker:FontSizes()), st))
    end,
    "Size of the tracker's lines. The title is 2 points larger.")
  local resetTracker = K.Button(parent, "Reset tracker position", 170, 22, function()
    DQA.Tracker:ResetPosition()
    DQA:Print("Tracker position reset.")
  end, "Reset tracker position", "Move the tracker back to its default place at the top of the screen.")
  Buttons(right, resetTracker)
  parent.resetTracker = resetTracker

  Section(right, "Advanced")
  Check(right, "Debug mode", "debug", "Print diagnostic messages to the chat window.")
  local test = K.Button(parent, "Test Alert", 100, 22, function() DQA.AlertManager:ShowTest() end,
    "Test Alert", "Show a test popup and play the alert sound.")
  local resetPopup = K.Button(parent, "Reset popup position", 168, 22, function()
    DQA.AlertManager:ResetPosition()
    if DQA.LootPopup then DQA.LootPopup:ResetPosition() end
    if DQA.DonePopup then DQA.DonePopup:ResetPosition() end
    DQA:Print("Popup positions reset.")
  end, "Reset popup position", "Move the quest alert, loot reminder and dungeon done popups back to their default places " ..
    "at the top of the screen.")
  Buttons(right, test, resetPopup)
  parent.testAlert, parent.resetPopup = test, resetPopup

  local version = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  version:SetPoint("BOTTOMRIGHT", -6, 4)
  version:SetText("Version " .. tostring(DQA.version) .. DQA.UIKit.DOT .. "distances are approximate")
end

function OP:Refresh()
  if not self.frame then return end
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

function OP:IsShown()
  return DQA.MainWindow:IsShown() and DQA.MainWindow.current == "options"
end

function OP:OnInitialize()
  DQA.MainWindow:AddPage("options", "Options", self)
end
