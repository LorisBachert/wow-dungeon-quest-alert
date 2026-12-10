-- Scenario tests for DungeonQuestAlert (run via tests/run_tests.py).
-- Expects wow_mock.lua and the addon files to be loaded; DQA = the addon namespace.

local results = { pass = 0, fail = 0 }
local function check(name, cond, detail)
  if cond then
    results.pass = results.pass + 1
    print("PASS  " .. name)
  else
    results.fail = results.fail + 1
    print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or ""))
  end
end

local function alerts()
  local n = 0
  for _, line in ipairs(MOCK.chat) do
    if line:find("Quest Available Nearby", 1, true) then n = n + 1 end
  end
  return n
end
local function chatHas(text)
  for _, line in ipairs(MOCK.chat) do if line:find(text, 1, true) then return true end end
  return false
end
local function popupShown() return DQA.AlertManager.popup:IsShown() end

local GRYAN = { x = 0.563, y = 0.475 }
local function moveTo(x, y) MOCK.player.mapID = 1436; MOCK.player.x = x; MOCK.player.y = y end
local function nearGryan() moveTo(GRYAN.x, GRYAN.y + 0.006) end      -- ~14 yards south of Gryan
local function far() moveTo(0.10, 0.10) end
local function fresh()
  DQA.AlertManager:ResetCooldowns()
  DQA.AlertManager:HidePopup()
  DQA.NPCScanner:ResetRangeState()
  DQA.QuestTracker:Changed()
  MOCK.time = MOCK.time + 10   -- let the 2-second sound throttle expire between scenarios
  MOCK.Reset()
end

-- Start-up ---------------------------------------------------------------
MOCK.Fire("ADDON_LOADED", "DungeonQuestAlert")
MOCK.Fire("PLAYER_LOGIN")
MOCK.Fire("LOADING_SCREEN_DISABLED")
MOCK.RunTimers()
check("loads and prints welcome", chatHas("dungeon quests from"))
check("scanner resumes after loading screen", DQA.NPCScanner.paused == false)
local resolved, total = DQA.Database:GetZoneResolution()
check("Westfall resolved to a map", DQA.Database.zoneMap[40] == 1436, tostring(DQA.Database.zoneMap[40]))
check("database has quests", (DQA.Database:GetCounts()) > 150)

MOCK.completed[155] = true    -- prerequisite of "The Defias Brotherhood" (166) and "Red Silk Bandanas" (214)
DQA.settings.radiusMeters = 20
fresh()

-- 1. Approaching a quest giver ---------------------------------------------
far(); MOCK.Tick()
check("1 no alert while far away", alerts() == 0)
nearGryan(); MOCK.Tick()
check("1 alert when approaching Gryan", alerts() == 1, table.concat(MOCK.chat, " || "))
check("1 popup shown", popupShown())
check("1 sound played", #MOCK.sounds == 1)
check("1 popup names quest, giver, dungeon, distance",
  DQA.AlertManager.popup.body._text:find("The Defias Brotherhood", 1, true)
  and DQA.AlertManager.popup.body._text:find("Gryan Stoutmantle", 1, true)
  and DQA.AlertManager.popup.body._text:find("The Deadmines", 1, true)
  and DQA.AlertManager.popup.body._text:find("about 15 m", 1, true), DQA.AlertManager.popup.body._text)
MOCK.Tick(); MOCK.Tick(); MOCK.Tick()
check("1 no repeat while staying near the giver", alerts() == 1)

-- 2. Quest already accepted --------------------------------------------------
fresh(); MOCK.onQuest[166] = true; DQA.QuestTracker:Changed()
far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
check("2 no alert for an accepted quest", alerts() == 0)
MOCK.onQuest[166] = nil

-- 3. Quest already completed -------------------------------------------------
fresh(); MOCK.completed[166] = true; DQA.QuestTracker:Changed()
far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
check("3 no alert for a completed quest", alerts() == 0)
MOCK.completed[166] = nil

-- 4. Zone change -------------------------------------------------------------
fresh(); DQA.QuestTracker:Changed()
nearGryan(); MOCK.Tick()
MOCK.Fire("ZONE_CHANGED_NEW_AREA"); MOCK.Tick()
check("4 zone change within the repeat interval: single alert", alerts() == 1, alerts())
MOCK.time = MOCK.time + 301
MOCK.Fire("ZONE_CHANGED_NEW_AREA"); MOCK.Tick()
check("4 after the repeat interval the giver alerts again", alerts() == 2, alerts())
MOCK.Fire("LOADING_SCREEN_ENABLED"); MOCK.Tick()
check("4 no scanning during loading screens", DQA.NPCScanner.paused == true and alerts() == 2)
MOCK.Fire("LOADING_SCREEN_DISABLED"); MOCK.RunTimers()

-- 5. Sound disabled ------------------------------------------------------------
fresh(); DQA.Config:Set("sound", false)
nearGryan(); MOCK.Tick()
check("5 sound off: popup but no sound", popupShown() and #MOCK.sounds == 0)
DQA.Config:Set("sound", true)

-- 6. Popup disabled ------------------------------------------------------------
fresh(); DQA.Config:Set("popup", false)
nearGryan(); MOCK.Tick()
check("6 popup off: sound but no popup", not popupShown() and #MOCK.sounds == 1)
DQA.Config:Set("popup", true)

-- 7. Several quest givers -------------------------------------------------------
fresh(); DQA.Config:Set("radiusMeters", 50)
nearGryan(); MOCK.Tick()
check("7 Gryan and Scout Riell both alert", alerts() == 2, alerts())
check("7 one sound for simultaneous alerts", #MOCK.sounds == 1, #MOCK.sounds)
check("7 popup lists both givers", #DQA.AlertManager.entries == 2)
check("7 popup title is plural for several entries", DQA.AlertManager.popup.title._text == "Dungeon quests nearby",
  DQA.AlertManager.popup.title._text)

-- 8. Leaving the radius and coming back ---------------------------------------
fresh(); DQA.Config:Set("radiusMeters", 20)
nearGryan(); MOCK.Tick()
far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
check("8 re-entering within the repeat interval: no new alert", alerts() == 1)
MOCK.time = MOCK.time + 301
far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
check("8 re-entering after the repeat interval alerts again", alerts() == 2)
DQA.Config:Set("repeatMinutes", 0)
MOCK.time = MOCK.time + 3600
far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
check("8 interval 0 = once per session", alerts() == 2)
DQA.Config:Set("repeatMinutes", 5)

-- 8b. Meters display and the city radius --------------------------------------------
check("8b defaults: 500 m outside, 50 m in cities", DQA.Config.DEFAULTS.radiusMeters == 500
  and DQA.Config.DEFAULTS.cityRadiusMeters == 50 and DQA.Config.DEFAULTS.radius == nil)
check("8b distance texts in meters", DQA.Utils.FormatDistance(100) == "about 90 m"
  and DQA.UIKit.ShortDistance(100) == "90 m" and DQA.Utils.FormatDistance(2) == "very close",
  DQA.Utils.FormatDistance(100) .. " / " .. tostring(DQA.UIKit.ShortDistance(100)))
fresh(); DQA.settings.radiusMeters = 20; DQA.settings.cityRadiusMeters = 10   -- Gryan is ~14 yd = 13 m away
MOCK.resting = true
far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
check("8b in a city (rested area) the city radius applies", alerts() == 0, alerts())
MOCK.resting = false
MOCK.Tick()
check("8b outside cities the normal radius applies", alerts() == 1, alerts())
check("8b radius in yards follows the rested state", math.abs(DQA.Config:RadiusYards() - 20 / 0.9144) < 1e-6)
DQA.settings.cityRadiusMeters = 50

-- 9. Prerequisites ------------------------------------------------------------
MOCK.completed[155] = nil
fresh(); DQA.Config:Set("radiusMeters", 50)
nearGryan(); MOCK.Tick()
check("9 no alert when the prerequisite is missing", alerts() == 0)
check("9 status says prerequisites missing", DQA.QuestTracker:GetStatus(214) == "PREREQ")
fresh(); DQA.Config:Set("hidePrereq", false)
far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
check("9 option shows quests with missing prerequisites", alerts() == 2)
DQA.Config:Set("hidePrereq", true)
MOCK.completed[155] = true

-- 10. Faction ------------------------------------------------------------------
MOCK.player.faction = "Horde"; DQA.QuestTracker:RefreshPlayer()
fresh(); far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
check("10 Horde character gets no Alliance alerts", alerts() == 0)
check("10 status is faction", DQA.QuestTracker:GetStatus(166) == "FACTION")
-- race mask: Compendium of the Fallen (1049) is Horde without Undead
MOCK.player.raceID = 5; DQA.QuestTracker:RefreshPlayer(); DQA.QuestTracker:Changed()
check("10 Undead: Compendium of the Fallen is race-filtered", DQA.QuestTracker:GetStatus(1049) == "RACE")
local listed = false
for _, q in ipairs(DQA.QuestTracker:GetDungeonSummary(796).quests) do listed = listed or q == 1049 end
check("10 race-filtered quests are not counted", not listed)
MOCK.player.raceID = 2; DQA.QuestTracker:RefreshPlayer(); DQA.QuestTracker:Changed()
check("10 Orc: Compendium of the Fallen is not race-filtered", DQA.QuestTracker:GetStatus(1049) ~= "RACE")
MOCK.player.raceID = nil
MOCK.player.faction = "Alliance"; DQA.QuestTracker:RefreshPlayer()
-- profession: Sweet Serenity (5305) needs Blacksmithing
MOCK.player.level = 60
MOCK.skills = { "Alchemy" }; DQA.QuestTracker:RefreshPlayer(); DQA.QuestTracker:Changed()
check("10 no Blacksmithing: profession-filtered", DQA.QuestTracker:GetStatus(5305) == "PROFESSION")
check("10 unavailable helper covers profession", DQA.QuestTracker:IsUnavailable("PROFESSION"))
MOCK.skills = { "Alchemy", "Blacksmithing" }; DQA.QuestTracker:OnSkillsChanged()
check("10 Blacksmith: available", DQA.QuestTracker:GetStatus(5305) == "AVAILABLE")
MOCK.skills = nil; DQA.QuestTracker:OnSkillsChanged()
check("10 skills not loaded: not filtered", DQA.QuestTracker:GetStatus(5305) ~= "PROFESSION")
MOCK.player.level = 20; DQA.QuestTracker:RefreshPlayer(); DQA.QuestTracker:Changed()

-- 11. Target by NPC ID with a non-English name ----------------------------------
fresh(); far()
MOCK.locale = "deDE"
MOCK.units.target = { guid = "Creature-0-1-0-1-234-00001", name = "Gryan Starkmantel" }
MOCK.Fire("PLAYER_TARGET_CHANGED")
check("11 target recognised by NPC ID", alerts() == 1, alerts())
check("11 localized name remembered and shown", DQA.Database:GetGiverName("npc", 234) == "Gryan Starkmantel"
  and DQA.AlertManager.popup.body._text:find("Gryan Starkmantel", 1, true))
MOCK.titles[166] = "Die Bruderschaft der Defias"
DQA.QuestTracker:Changed()
check("11 quest title comes from the client", DQA.Database:GetQuestName(166) == "Die Bruderschaft der Defias")
MOCK.locale = "enUS"; MOCK.titles[166] = nil

-- 12. Secret values (Midnight restrictions) ----------------------------------------
fresh(); MOCK.secretGUID = true
MOCK.Fire("PLAYER_TARGET_CHANGED")
check("12 secret GUID is ignored without error", alerts() == 0 and not chatHas("Internal error"))
MOCK.secretGUID = false
MOCK.units.target = nil

-- 13. No map position (instance) -----------------------------------------------
fresh(); MOCK.player.mapID = nil; MOCK.Tick()
check("13 no position: no alert, no error", alerts() == 0 and not chatHas("Internal error"))
far()

-- 14. Combat --------------------------------------------------------------------
fresh(); MOCK.combat = true; nearGryan(); MOCK.Tick()
check("14 no proximity alerts in combat", alerts() == 0)
MOCK.combat = false; MOCK.Tick()
check("14 alert after combat ends", alerts() >= 1)

-- 15. Dialog: learning position and "not offered" ----------------------------------
fresh()
moveTo(0.570, 0.480)
MOCK.units.npc = { guid = "Creature-0-1-0-1-234-00001", name = "Gryan Stoutmantle" }
MOCK.gossipQuests = {}
MOCK.Fire("GOSSIP_SHOW")
local l = DQA.savedDB.learned["npc:234"]
check("15 position learned while talking", l ~= nil and math.abs(l.mapX - 0.570) < 1e-6)
check("15 quest not offered by giver is suppressed", DQA.QuestTracker:GetStatus(166) == "NOT_OFFERED")
MOCK.gossipQuests = { { questID = 166 } }
MOCK.Fire("GOSSIP_SHOW")
check("15 offered again clears the observation", DQA.QuestTracker:GetStatus(166) == "AVAILABLE")
MOCK.units.npc = nil
DQA.Database:ForgetLearned()

-- 16. Map pin --------------------------------------------------------------------
fresh(); far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
DQA.AlertManager.popup.pin._scripts.OnClick()
check("16 map pin placed on Westfall", MOCK.waypoint and MOCK.waypoint.mapID == 1436)
check("16a pin icon in full colour when the giver has a position", DQA.AlertManager.popup.pin:IsEnabled()
  and not DQA.AlertManager.popup.pin.icon._desaturated)
DQA.AlertManager:HidePopup(); DQA.AlertManager:ShowTest()   -- the test entry has no position
check("16b popup title", DQA.AlertManager.popup.title._text == "Dungeon quest nearby", DQA.AlertManager.popup.title._text)
check("16b2 pin icon greyed out when disabled (no position)", not DQA.AlertManager.popup.pin:IsEnabled()
  and DQA.AlertManager.popup.pin.icon._desaturated == true)
do
  local UI = DQA.Route
  local ok, err = pcall(function()
    local b = DQA.AlertManager.popup.route
    b._scripts.OnClick(b)
  end)
  check("16c popup Plan Route opens the route for the entry's dungeon",
    ok and DQA.RoutePage:IsShown() and UI.route and UI.route.area == 1581 and not chatHas("Internal error"), err)
  DQA.Route:End(); DQA.MainWindow:Hide()
  ok, err = pcall(function()
    DQA.AlertManager:ShowTest()
    DQA.MainWindow:Hide()
    DQA.DungeonsPage.selected = nil
    local b = DQA.AlertManager.popup.overview
    b._scripts.OnClick(b)
  end)
  check("16d (D2) popup Show button opens the Dungeons tab on the entry's dungeon",
    ok and DQA.DungeonsPage:IsShown() and DQA.DungeonsPage.selected == 1581, err)
  DQA.MainWindow:Hide()
  DQA.AlertManager:HidePopup()
end

-- 17. Dungeon overview states ---------------------------------------------------------
local QS = DQA.QuestTracker.DUNGEON_STATE
MOCK.player.level = 20; DQA.QuestTracker:RefreshPlayer()
for _, id in ipairs({ 166, 167, 168, 214 }) do MOCK.onQuest[id] = true end
DQA.QuestTracker:Changed()
local s = DQA.QuestTracker:GetDungeonSummary(1581)
check("17 Deadmines READY when all obtainable quests are in the log", s.state == QS.READY, s.state)
MOCK.onQuest[168] = nil; DQA.QuestTracker:Changed()
s = DQA.QuestTracker:GetDungeonSummary(1581)
check("17 Deadmines OPEN when a quest is still to pick up", s.state == QS.OPEN and s.available == 1)
MOCK.player.level = 40; DQA.QuestTracker:RefreshPlayer(); MOCK.onQuest[168] = true; DQA.QuestTracker:Changed()
s = DQA.QuestTracker:GetDungeonSummary(1581)
check("17 not READY outside the level range", s.state == QS.OPEN and not s.inRange)
-- 92753 Destruction in Deadmines: Forever-only (tools/forever_extras.py)
for _, id in ipairs({ 166, 167, 168, 214, 2040, 2041, 92753 }) do MOCK.onQuest[id] = nil; MOCK.completed[id] = true end
DQA.QuestTracker:Changed()
s = DQA.QuestTracker:GetDungeonSummary(1581)
check("17 Deadmines COMPLETED when all quests are done", s.state == QS.COMPLETED, s.state)
MOCK.player.level = 20; DQA.QuestTracker:RefreshPlayer()
DQA.DungeonsPage:Show()
check("17 overview window renders", DQA.DungeonsPage:IsShown() and not chatHas("Internal error"))
check("17 overview summary line", DQA.DungeonsPage.frame.summary._text:find("ready", 1, true) ~= nil)
DQA.DungeonsPage.selected = 1581; DQA.DungeonsPage:Refresh()
local detailName = DQA.DungeonsPage.frame.detailName or {}
check("17 overview detail renders the selected dungeon", (detailName._text or ""):find("The Deadmines", 1, true), detailName._text)
local function ovLine(text)
  for _, l in ipairs(DQA.DungeonsPage.frame.lines) do
    if l._shown ~= false and l.title._text and l.title._text:find(text, 1, true) then return l end
  end
end
check("17 Plan Route disabled for a completed dungeon", not DQA.DungeonsPage.frame.routeBtn:IsEnabled())
check("17 Completed section collapsed by default", ovLine("Completed (6)") ~= nil and ovLine("The Defias Brotherhood") == nil,
  (function() local t = {} for _, l in ipairs(DQA.DungeonsPage.frame.lines) do if l._shown ~= false then t[#t + 1] = l.title._text end end
  return table.concat(t, " // ") end)())
do
  local h = ovLine("Completed (6)")
  if h then h._scripts.OnClick(h) end
  check("17 clicking the Completed header expands it", ovLine("The Defias Brotherhood") ~= nil)
  h = ovLine("Completed (6)")
  if h then h._scripts.OnClick(h) end
  check("17 collapse state is remembered", ovLine("The Defias Brotherhood") == nil)
end
for _, id in ipairs({ 166, 167, 168, 214, 2040, 2041 }) do MOCK.completed[id] = nil end
DQA.QuestTracker:Changed()
do
  local OV = DQA.DungeonsPage
  DQA.MainWindow:Hide(); OV.selected = nil
  OV:Show()
  local sel = OV.selected
  local ss = sel and DQA.QuestTracker:GetDungeonSummary(sel)
  check("17 auto-select picks an in-range Ready/Open dungeon",
    ss and ss.inRange and (ss.state == QS.READY or ss.state == QS.OPEN), tostring(sel))
  check("17 Plan Route enabled for an open dungeon", OV.frame.routeBtn:IsEnabled())
  OV.selected = 1581; OV:Refresh(); DQA.MainWindow:Hide(); OV:Show()
  check("17 reopening keeps the last selected dungeon", OV.selected == 1581, tostring(OV.selected))
  DQA.MainWindow:Hide(); OV:Show(717)
  check("17 Show(area) selects that dungeon", OV.selected == 717, tostring(OV.selected))
  OV:Show(2437)   -- Ragefire Chasm: Horde only, nothing for this Alliance character
  check("17 empty state for a dungeon without quests for the character", OV.selected == 2437
    and ovLine("No quests for your character in this dungeon.") ~= nil and not OV.frame.routeBtn:IsEnabled())
  DQA.MainWindow:Hide()
end

-- 18. Slash commands -----------------------------------------------------------------
fresh()
for _, cmd in ipairs({ "", "help", "status", "near", "list", "quest 166", "ignore 166", "unignore 166",
                       "radius 300", "radius 7", "cityradius 100", "cityradius 3", "interval 10", "faction all", "faction mine", "popup off",
                       "popup on", "sound", "sound", "chat on", "debug on", "debug off", "test", "reset",
                       "forget", "dungeons", "off", "on", "bogus" }) do
  SlashCmdList.DUNGEONQUESTALERT(cmd)
end
check("18 all slash commands run without errors", not chatHas("Internal error"))
check("18 radius commands validated (meters)", DQA.settings.radiusMeters == 300 and DQA.settings.cityRadiusMeters == 100,
  tostring(DQA.settings.radiusMeters) .. "/" .. tostring(DQA.settings.cityRadiusMeters))
check("18 ignore/unignore round trip", DQA.QuestTracker:GetStatus(166) ~= "IGNORED")

-- 19. Options window ------------------------------------------------------------------
local saveIntro19 = DQA.settings.introSeen
DQA.settings.introSeen = true
DQA.MainWindow:Hide()
SlashCmdList.DUNGEONQUESTALERT("options")
check("19 /dqa options opens the Options tab", DQA.OptionsPage:IsShown() and not chatHas("Internal error"))
DQA.MainWindow:Hide()
SlashCmdList.DUNGEONQUESTALERT("")
check("19 /dqa toggles the main window (last tab)", DQA.MainWindow:IsShown() and DQA.OptionsPage:IsShown())
SlashCmdList.DUNGEONQUESTALERT("")
check("19 /dqa again closes it", not DQA.MainWindow:IsShown())
DungeonQuestAlert_OnAddonCompartmentClick("DungeonQuestAlert", "RightButton")
check("19 addon compartment right-click opens the Options tab", DQA.OptionsPage:IsShown() and not chatHas("Internal error"))
do
  local cb = DQA.Config.cycleButtons and DQA.Config.cycleButtons.radiusMeters
  DQA.Config:Set("radiusMeters", 100)
  if cb then cb._scripts.OnClick(cb, "RightButton") end
  check("19 cycle right-click goes to the previous value", DQA.settings.radiusMeters == 50, DQA.settings.radiusMeters)
  if cb then cb._scripts.OnClick(cb, "LeftButton") end
  check("19 cycle left-click goes to the next value", DQA.settings.radiusMeters == 100, DQA.settings.radiusMeters)
  check("19 radius buttons show meters", cb and cb._text == "100 m"
    and DQA.Config.cycleButtons.cityRadiusMeters ~= nil, cb and cb._text)
end

do
  local registered
  Settings = { RegisterCanvasLayoutCategory = function(panel, name) return { panel = panel, name = name } end,
               RegisterAddOnCategory = function(cat) registered = cat end }
  local ok = pcall(DQA.Config.RegisterSettingsPanel, DQA.Config)
  DQA.MainWindow:Hide()
  local b = DQA.Config.settingsOptionsButton
  if b then b._scripts.OnClick(b) end
  check("19 (O4) Game Menu AddOns entry registers and its Options button opens the Options tab", ok and registered
    and registered.name == "DungeonQuestAlert" and DQA.OptionsPage:IsShown())
  DQA.MainWindow:Show("dungeons"); DQA.MainWindow:Hide()
  local m = DQA.Config.settingsMainButton
  if m then m._scripts.OnClick(m) end
  check("19 (O4b) its Open Dungeon Quests button opens the main window", m ~= nil and DQA.MainWindow:IsShown()
    and DQA.MainWindow.current == "dungeons")
  DQA.MainWindow:Hide()
  Settings = nil
end

DQA.settings.introSeen = saveIntro19

-- 20. Minimap button ---------------------------------------------------------------------
do
  local MB, OV, Config = DQA.MinimapButton, DQA.DungeonsPage, DQA.Config
  local b = MB and MB.button
  local mm = DQA.settings.minimap
  check("20 minimap settings default", type(mm) == "table" and mm.hide == false and mm.angle == 215
    and mm ~= Config.DEFAULTS.minimap, tostring(mm))
  check("20 minimap button exists", b ~= nil and b:IsShown())
  local function click(button)
    local ok, err = pcall(function() b._scripts.OnClick(b, button) end)
    return ok, err
  end
  if b then
    DQA.MainWindow:Hide()
    click("LeftButton")
    check("20 left-click opens the overview", OV:IsShown())
    click("LeftButton")
    check("20 left-click again closes the overview", not OV:IsShown())
    DQA.MainWindow:Hide()
    click("RightButton")
    check("20 right-click opens the Options tab", DQA.OptionsPage:IsShown())
    click("RightButton")
    check("20 right-click again closes the window", not DQA.MainWindow:IsShown())

    MOCK.shift = true
    local ok, err = click("LeftButton")
    check("20 shift-left-click opens the Route tab", ok and DQA.RoutePage:IsShown(), err)
    DQA.MainWindow:Hide()
    MOCK.shift = false

    local ok2 = pcall(function() b._scripts.OnEnter(b) end)
    check("20 tooltip renders", ok2 and (MB:SummaryText() or ""):find("ready", 1, true) ~= nil, MB.SummaryText and MB:SummaryText())

    local opt = Config.checkButtons and Config.checkButtons.minimap
    DQA.MainWindow:Show("options")
    if opt then opt:SetChecked(false); opt._scripts.OnClick(opt) end
    check("20 option hides the button", DQA.settings.minimap.hide == true and not b:IsShown())
    SlashCmdList.DUNGEONQUESTALERT("minimap")
    check("20 /dqa minimap toggles it back", DQA.settings.minimap.hide == false and b:IsShown())
    SlashCmdList.DUNGEONQUESTALERT("minimap off")
    check("20 /dqa minimap off hides it", DQA.settings.minimap.hide == true and not b:IsShown())
    SlashCmdList.DUNGEONQUESTALERT("minimap on")
    check("20 /dqa minimap on shows it", DQA.settings.minimap.hide == false and b:IsShown())
    DQA.MainWindow:Hide()

    Minimap._cx, Minimap._cy = 500, 400
    MOCK.cursorX, MOCK.cursorY = 500, 500   -- straight above the minimap centre
    pcall(function()
      b._scripts.OnDragStart(b)
      MB:OnDragUpdate()
      b._scripts.OnDragStop(b)
    end)
    check("20 drag saves the angle (90)", math.abs((DQA.settings.minimap.angle or -1) - 90) < 0.01, DQA.settings.minimap.angle)
    MOCK.cursorX, MOCK.cursorY = 400, 400   -- left of the centre
    pcall(function() MB:OnDragUpdate() end)
    check("20 drag saves the angle (180)", math.abs((DQA.settings.minimap.angle or -1) - 180) < 0.01, DQA.settings.minimap.angle)
    Minimap._cx, Minimap._cy = nil, nil
    MOCK.cursorX, MOCK.cursorY = nil, nil

    -- round vs square minimap (radius = mocked width 200 / 2 + 10 = 110)
    local rx, ry = MB:Offset(45)
    check("20 round minimap: button on the circle", math.abs(rx - 110 * math.cos(math.rad(45))) < 1e-6
      and math.abs(ry - rx) < 1e-6, tostring(rx))
    GetMinimapShape = function() return "SQUARE" end
    local sx, sy = MB:Offset(45)
    local ex, ey = MB:Offset(0)
    check("20 square minimap: corner at 45 degrees, edge at 0 degrees", math.abs(sx - 110) < 1e-6 and math.abs(sy - 110) < 1e-6
      and math.abs(ex - 110) < 1e-6 and math.abs(ey) < 1e-6, sx .. "," .. sy .. " / " .. ex .. "," .. ey)
    GetMinimapShape = nil
  end
  check("20 no internal errors", not chatHas("Internal error"))
  -- missing keys are migrated
  DungeonQuestAlertDB.settings.minimap = { hide = true }
  Config:InitSavedVariables()
  check("20 minimap settings migration fills missing keys", DQA.settings.minimap.hide == true and DQA.settings.minimap.angle == 215)
  DQA.settings.minimap.hide = false
  check("20 slash help lists /dqa minimap", (function()
    MOCK.Reset(); SlashCmdList.DUNGEONQUESTALERT("help"); return chatHas("/dqa minimap")
  end)())
end

-- 21. Forever quests that pfQuest lacks (tools/forever_extras.py) and Seed of Life ---------------
do
  local D = DQA.Data
  local rr, ww = D.quests[93404], D.steps[93594]
  check("21 Rot and Regret: Maraudon, after Word of the Woods, from Woodwyrd in Shen'dralas",
    rr and rr.d == 2100 and rr.p and rr.p[1] == 93594 and D.npcs[254674] and D.npcs[254674].s[1][1] == 16651
    and D.zones[16651] and D.zones[16651][2] == 2652)
  check("21 the chain before Word of the Woods is in the data, from Strange Pylons", ww and ww.p and ww.p[1] == 93341
    and D.steps[93341] and D.steps[93341].op and D.steps[92914] and D.steps[92914].o[1] == 577959
    and D.objects[577959].s[1][1] == 16651)
  check("21 Seed of Life: giver inside Maraudon, turned in to Remulos", D.quests[7066] and D.quests[7066].d == 2100
    and #D.npcs[12238].s == 0 and D.steps[7066].e[1] == 11832)
  check("21 Destruction in Deadmines and Past Due", D.quests[92753] and D.quests[92753].d == 1581
    and D.steps[92753].ins == 1581 and D.quests[96800] and D.quests[96800].d == 796 and D.steps[96800].ins == 796)
  MOCK.completed[93594] = nil
  check("21 Rot and Regret needs its prerequisite", DQA.QuestTracker:GetStatus(93404) == "PREREQ",
    DQA.QuestTracker:GetStatus(93404))

  -- Dungeons tab: the quest chain opens under the dungeon quest
  local QT, OV = DQA.QuestTracker, DQA.DungeonsPage
  local saveLevel = MOCK.player.level
  MOCK.player.level = 45; QT:RefreshPlayer()
  MOCK.completed[92914] = true; MOCK.onQuest[96010] = true
  QT:Changed()
  OV.chainOpen = {}
  OV:Show(2100)
  local line = ovLine("Rot and Regret")
  check("21 chain quest shows its progress and is closed", line and line.title._text:find("chain: 1 / 7 done", 1, true)
    and ovLine("Strange Pylons") == nil, line and line.title._text)
  if line and line.onClick then line.onClick(line, "LeftButton") end
  local s1, s2, s3 = ovLine("Strange Pylons"), ovLine("Fragments of the Pylons"), ovLine("Powering the Pylons")
  check("21 click opens the chain with each step's state", s1 and s1.title._text:find("1.", 1, true)
    and s1.title._text:find("done", 1, true) and s2 and s2.sub._text:find("in your quest log", 1, true)
    and s3 and s3.sub._text:find("after the quest before", 1, true) and ovLine("Word of the Woods") ~= nil)
  line = ovLine("Rot and Regret")
  if line and line.onClick then line.onClick(line, "LeftButton") end
  check("21 click again closes it", ovLine("Strange Pylons") == nil)
  check("21 a quest without a chain has no toggle", (ovLine("Twisted Evils") or {}).onClick == nil)
  MOCK.completed[92914] = nil; MOCK.onQuest[96010] = nil
  MOCK.player.level = saveLevel; QT:RefreshPlayer(); QT:Changed()
end

-- 22. Hidden dungeons (per character: no alerts, not in the Overview, not added to routes) ----------
do
  local QT, OV = DQA.QuestTracker, DQA.DungeonsPage
  local DM = 1581   -- The Deadmines (Gryan Stoutmantle, Scout Riell)
  MOCK.completed[155] = true
  DQA.settings.radiusMeters = 20
  fresh(); far(); MOCK.Tick()
  QT:SetDungeonHidden(DM, true)
  check("22 hidden flag saved per character", DQA.charDB.hiddenDungeons[DM] == true and QT:IsDungeonHidden(DM))
  nearGryan(); MOCK.Tick()
  check("22 no alert for a hidden dungeon's quest giver", alerts() == 0, alerts())
  local function listed()
    for _, row in ipairs(OV.frame.rows) do if row._shown ~= false and row.area == DM then return row end end
  end
  OV.requested = nil
  OV:Show()
  DQA.settings.ovShowHidden = false; DQA.settings.ovOnlyRange = false; DQA.settings.ovShowCompleted = true
  OV:Refresh()
  check("22 hidden dungeon not listed in the Overview", listed() == nil)
  check("22 'Show hidden' checkbox counts hidden dungeons", OV.frame.showHidden ~= nil
    and OV.frame.showHidden.Text._text == "Show hidden (1)", OV.frame.showHidden and OV.frame.showHidden.Text._text)
  DQA.settings.ovShowHidden = true
  OV:Refresh()
  local row = listed()
  check("22 'Show hidden' lists it, marked as hidden", row ~= nil and row.name._text:find("(hidden)", 1, true) ~= nil,
    row and row.name._text)
  if row then row._scripts.OnClick(row, "RightButton") end
  check("22 right-click unhides", not QT:IsDungeonHidden(DM) and DQA.charDB.hiddenDungeons[DM] == nil)
  row = listed()
  if row then row._scripts.OnClick(row, "RightButton") end
  check("22 right-click hides", QT:IsDungeonHidden(DM))
  OV.selected = DM; OV:Refresh()
  local hb = OV.frame.hideBtn
  check("22 detail header button says Unhide for a hidden dungeon", hb ~= nil and hb:GetText() == "Unhide",
    hb and hb:GetText())
  if hb then hb._scripts.OnClick(hb) end
  check("22 detail header button unhides", not QT:IsDungeonHidden(DM) and hb ~= nil and hb:GetText() == "Hide")
  SlashCmdList.DUNGEONQUESTALERT("hide deadmines")
  check("22 /dqa hide <dungeon>", QT:IsDungeonHidden(DM))
  SlashCmdList.DUNGEONQUESTALERT("unhide deadmines")
  check("22 /dqa unhide <dungeon>", not QT:IsDungeonHidden(DM) and not chatHas("Internal error"))
  DQA.settings.ovShowHidden = false
  DQA.MainWindow:Hide()
  fresh()
end

-- 23. The alert popup stays until closed; Mark all is a secure macro button -----------------
do
  local A, M = DQA.AlertManager, DQA.Marker
  local GRYAN_UNIT = { guid = "Creature-0-1-0-0-234-0001", name = "Gryan Stoutmantle" }
  fresh(); far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
  check("23 popup shown", popupShown())
  check("23 popup has no fade timer", A.popup._scripts.OnUpdate == nil)
  MOCK.time = MOCK.time + 600
  MOCK.Tick()
  check("23 popup still shown after 10 minutes", popupShown())
  check("23 no popup duration option", DQA.settings.popupDuration == nil and DQA.Config.DEFAULTS.popupDuration == nil)

  -- Mark all is a secure macro button laid over the popup's slot; the addon never calls SetRaidTarget
  local B = M.button
  local function click()
    B._scripts.PreClick(B, "LeftButton", true)
    B._scripts.PreClick(B, "LeftButton", false)
    B._scripts.PostClick(B, "LeftButton", false)
    return B:GetAttribute("macrotext")
  end
  MOCK.units, MOCK.raidTargets, MOCK.raidCalls = {}, {}, 0
  check("23 secure Mark all button over the popup", B ~= nil and B:IsShown() and A.popup.mark:IsEnabled() ~= false
    and B:GetAttribute("type") == "macro")
  MOCK.Reset()
  local text = click()
  check("23 macro targets Gryan and sets the star", text ==
    "/cleartarget\n/targetexact Gryan Stoutmantle\n/tm 1\n/cleartarget", tostring(text))
  check("23 click message names the giver and icon", chatHas("Gryan Stoutmantle (star)"), table.concat(MOCK.chat, " | "))
  check("23 addon never calls SetRaidTarget", MOCK.raidCalls == 0)
  check("23 popup shows the giver's raid icon", A.popup.body._text:find("UI-RaidTargetingIcon_1", 1, true) ~= nil)

  -- not seen marked: the next click tries again with the same icon
  MOCK.Reset()
  check("23 second click keeps the icon", click():find("/tm 1", 1, true) ~= nil)
  -- seen with its icon (nameplate, GUID unreadable: by name): left out, /tm would toggle it off
  MOCK.units = { nameplate2 = { guid = nil, name = "Gryan Stoutmantle" } }
  MOCK.raidTargets = { nameplate2 = 1 }
  MOCK.Reset()
  check("23 already marked giver left out", click() == "" and chatHas("already marked"), table.concat(MOCK.chat, " | "))
  MOCK.units, MOCK.raidTargets = {}, {}

  -- combat: overlay hidden before the lockdown, slot disabled; back afterwards
  MOCK.Fire("PLAYER_REGEN_DISABLED")
  check("23 combat: secure button hidden, slot disabled", not B:IsShown() and A.popup.mark:IsEnabled() == false)
  MOCK.Fire("PLAYER_REGEN_ENABLED")
  check("23 after combat: secure button back", B:IsShown() and A.popup.mark:IsEnabled() ~= false)

  -- popup closed: overlay hidden; nothing nearby: message
  A:HidePopup()
  check("23 popup hidden: secure button hidden", not B:IsShown())
  far(); MOCK.Reset()
  check("23 nothing nearby: empty macro", click() == "" and chatHas("No quest givers nearby to mark"))

  -- raid without lead / assist: slot disabled with the reason, no overlay
  MOCK.inRaid = true
  fresh(); far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
  check("23 raid without lead: Mark all disabled", popupShown() and A.popup.mark:IsEnabled() == false
    and M:Blocked() ~= nil and not B:IsShown())
  MOCK.isLeader = true
  A:RefreshPopup()
  check("23 raid leader: enabled", A.popup.mark:IsEnabled() ~= false and B:IsShown())
  MOCK.inRaid, MOCK.isLeader = nil, nil

  -- zone change drops the icons
  MOCK.Fire("ZONE_CHANGED_NEW_AREA")
  check("23 zone change clears icons", M:IconFor("npc", 234) == nil)
  M:Clear()
  fresh()
end

-- 24. Popup closes on pick-up; old Mark all nameplate settings restored at login ----------------
do
  local A, M = DQA.AlertManager, DQA.Marker
  fresh(); far(); MOCK.Tick(); nearGryan(); MOCK.Tick()
  check("24 popup shown for Gryan", popupShown() and A.entries[1] and A.entries[1].id == 234)
  local qs = {}
  for _, q in ipairs(A.entries[1] and A.entries[1].quests or {}) do qs[#qs + 1] = q end
  -- pick up all but the last: the popup stays with the rest
  for i = 1, #qs - 1 do MOCK.onQuest[qs[i]] = true end
  DQA.QuestTracker:Changed()
  check("24 picked-up quests leave the popup", popupShown() and #A.entries[1].quests == 1, #qs)
  MOCK.onQuest[qs[#qs]] = true
  DQA.QuestTracker:Changed()
  check("24 popup closes when every quest is picked up", not popupShown())
  for _, q in ipairs(qs) do MOCK.onQuest[q] = nil end

  -- the friendly nameplate settings an older version left on are put back at login
  DQA.settings.markerCVars = { nameplateShowFriends = "0" }
  MOCK.cvars.nameplateShowFriends = "1"
  M:OnLogin()
  check("24 old nameplate settings restored at login", MOCK.cvars.nameplateShowFriends == "0"
    and DQA.settings.markerCVars == nil)
  MOCK.cvars.nameplateShowFriends, MOCK.cvars.nameplateShowFriendlyNPCs = "0", "0"
  fresh()
end

print(string.format("\n%d passed, %d failed", results.pass, results.fail))
return results.fail
