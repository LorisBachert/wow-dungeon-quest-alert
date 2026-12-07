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
DQA.settings.radius = 20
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
  and DQA.AlertManager.popup.body._text:find("about 15 yards", 1, true), DQA.AlertManager.popup.body._text)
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
fresh(); DQA.Config:Set("radius", 40)
nearGryan(); MOCK.Tick()
check("7 Gryan and Scout Riell both alert", alerts() == 2, alerts())
check("7 one sound for simultaneous alerts", #MOCK.sounds == 1, #MOCK.sounds)
check("7 popup lists both givers", #DQA.AlertManager.entries == 2)

-- 8. Leaving the radius and coming back ---------------------------------------
fresh(); DQA.Config:Set("radius", 20)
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

-- 9. Prerequisites ------------------------------------------------------------
MOCK.completed[155] = nil
fresh(); DQA.Config:Set("radius", 40)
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
MOCK.player.faction = "Alliance"; DQA.QuestTracker:RefreshPlayer()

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
for _, id in ipairs({ 166, 167, 168, 214, 2040, 2041 }) do MOCK.onQuest[id] = nil; MOCK.completed[id] = true end
DQA.QuestTracker:Changed()
s = DQA.QuestTracker:GetDungeonSummary(1581)
check("17 Deadmines COMPLETED when all quests are done", s.state == QS.COMPLETED, s.state)
MOCK.player.level = 20; DQA.QuestTracker:RefreshPlayer()
DQA.Overview:Show()
check("17 overview window renders", DQA.Overview.frame:IsShown() and not chatHas("Internal error"))
check("17 overview summary line", DQA.Overview.frame.summary._text:find("ready", 1, true) ~= nil)
DQA.Overview.selected = 1581; DQA.Overview:Refresh()
check("17 overview detail renders the selected dungeon", DQA.Overview.frame.lines[1].title._text:find("The Deadmines", 1, true))
for _, id in ipairs({ 166, 167, 168, 214, 2040, 2041 }) do MOCK.completed[id] = nil end

-- 18. Slash commands -----------------------------------------------------------------
fresh()
for _, cmd in ipairs({ "", "help", "status", "near", "list", "quest 166", "ignore 166", "unignore 166",
                       "radius 30", "radius 7", "interval 10", "faction all", "faction mine", "popup off",
                       "popup on", "sound", "sound", "chat on", "debug on", "debug off", "test", "reset",
                       "forget", "dungeons", "off", "on", "bogus" }) do
  SlashCmdList.DUNGEONQUESTALERT(cmd)
end
check("18 all slash commands run without errors", not chatHas("Internal error"))
check("18 radius command validated", DQA.settings.radius == 30)
check("18 ignore/unignore round trip", DQA.QuestTracker:GetStatus(166) ~= "IGNORED")

-- 19. Options window ------------------------------------------------------------------
DQA.Config:CreateWindow():Hide()
DQA.Config:ToggleWindow()
check("19 options window opens", DQA.Config.window:IsShown() and not chatHas("Internal error"))
DungeonQuestAlert_OnAddonCompartmentClick("DungeonQuestAlert", "LeftButton")
check("19 addon compartment toggles the overview", not chatHas("Internal error"))

print(string.format("\n%d passed, %d failed", results.pass, results.fail))
return results.fail
