--[[
  DungeonQuestAlert - Core.lua
  Namespace, event dispatching, initialization and slash commands.
  Target client: World of Warcraft: Forever (modern Mainline API, TOC interface 16001).
]]

local addonName, ns = ...
local DQA = ns
_G.DungeonQuestAlert = ns   -- global handle, useful for /dump and other addons

DQA.name = addonName
DQA.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")) or "2.0.0"
DQA.modules = {}

function DQA:RegisterModule(name, module)
  self[name] = module
  module.moduleName = name
  table.insert(self.modules, module)
  return module
end

------------------------------------------------------------------------
-- Output and error handling
------------------------------------------------------------------------

function DQA:Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffff9933DungeonQuestAlert:|r " .. tostring(msg))
end

function DQA:Debug(msg)
  if self.settings and self.settings.debug then
    DEFAULT_CHAT_FRAME:AddMessage("|cff999999[DQA debug]|r " .. tostring(msg))
  end
end

local reportedErrors = {}

-- Run a function protected; an error is reported once instead of breaking the caller.
function DQA:SafeCall(where, func, ...)
  local ok, err = pcall(func, ...)
  if not ok then
    local key = tostring(where) .. tostring(err)
    if not reportedErrors[key] then
      reportedErrors[key] = true
      self:Print("|cffff4040Internal error in " .. tostring(where) .. ":|r " .. tostring(err))
    end
  end
  return ok
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local handlers = {}   -- event -> list of { obj, method }

function DQA:RegisterEvent(event, obj, method)
  if not handlers[event] then
    handlers[event] = {}
    eventFrame:RegisterEvent(event)
  end
  table.insert(handlers[event], { obj = obj, method = method })
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local h = list[i]
    DQA:SafeCall(event, h.obj[h.method], h.obj, event, ...)
  end
end)

------------------------------------------------------------------------
-- Initialization
------------------------------------------------------------------------

function DQA:OnAddonLoaded(_, loadedName)
  if loadedName ~= addonName or self.initialized then return end
  self.initialized = true
  -- Saved variables first: every module reads DQA.settings.
  self:SafeCall("Config.InitSavedVariables", self.Config.InitSavedVariables, self.Config)
  for _, m in ipairs(self.modules) do
    if m.OnInitialize then self:SafeCall(m.moduleName .. ".OnInitialize", m.OnInitialize, m) end
  end
end

function DQA:OnPlayerLogin()
  for _, m in ipairs(self.modules) do
    if m.OnLogin then self:SafeCall(m.moduleName .. ".OnLogin", m.OnLogin, m) end
  end
  local quests, givers = self.Database:GetCounts()
  self:Print(string.format("v%s loaded - %d dungeon quests from %d quest givers. Type |cffffff00/dqa|r to open the Dungeon Quests window.",
    self.version, quests, givers))
end

DQA:RegisterEvent("ADDON_LOADED", DQA, "OnAddonLoaded")
DQA:RegisterEvent("PLAYER_LOGIN", DQA, "OnPlayerLogin")

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------

local function OnOff(v)
  return v and "|cff40ff40on|r" or "|cffff4040off|r"
end

local function ParseToggle(arg, current)
  if arg == "on" or arg == "1" or arg == "true" then return true end
  if arg == "off" or arg == "0" or arg == "false" then return false end
  return not current
end

local HELP = {
  "/dqa - open or close the Dungeon Quests window",
  "/dqa options - open the Options tab",
  "/dqa dungeons - open the Dungeons tab",
  "/dqa minimap [on|off] - show or hide the minimap button",
  "/dqa on | off - enable or disable the addon",
  "/dqa popup [on|off] - toggle the popup",
  "/dqa sound [on|off] - toggle the alert sound",
  "/dqa radius <20|50|100|200|300|500|1000> - detection radius in meters outside cities",
  "/dqa cityradius <20|50|100|200|300|500|1000> - detection radius in meters in cities and inns",
  "/dqa interval <minutes> - repeat interval per quest giver (0 = once per session)",
  "/dqa faction mine | all - faction filter",
  "/dqa route <dungeon>[, <dungeon>...] - plan a quest and travel route to a dungeon (more names: also collect their quests)",
  "/dqa turnin <dungeon> - plan a route to turn in the dungeon's finished quests",
  "/dqa party [dungeon] - ask your party which quests of the dungeon they have",
  "/dqa checklist - show the quest checklist again (inside a dungeon)",
  "/dqa loot - check the loot reminder (inside a dungeon)",
  "/dqa hide <dungeon> | unhide <dungeon> - hide a dungeon (no alerts, not listed, not on routes)",
  "/dqa test - show a test alert",
  "/dqa near - list nearby quest givers with eligible quests",
  "/dqa list - list the dungeon quests of the quest givers in your zone",
  "/dqa quest <questID> - show the status of a quest",
  "/dqa ignore <questID> | unignore <questID> - never / again alert for a quest",
  "/dqa reset - reset alert cooldowns and dialog observations",
  "/dqa forget - forget learned quest giver positions",
  "/dqa debug [on|off] - toggle debug messages",
  "/dqa status - show the current settings and position",
}

local function ShowStatus()
  local s = DQA.settings
  local interval = (s.repeatMinutes or 0) > 0 and (s.repeatMinutes .. " min") or "once per session"
  DQA:Print("Addon " .. OnOff(s.enabled) .. ", popup " .. OnOff(s.popup) .. ", sound " .. OnOff(s.sound) ..
    ", chat " .. OnOff(s.chat) .. ", target/mouseover " .. OnOff(s.detectTarget) .. ", debug " .. OnOff(s.debug))
  DQA:Print("Radius " .. s.radiusMeters .. " m, in cities " .. s.cityRadiusMeters .. " m (now: " ..
    (DQA.Config:InCity() and "city" or "outside") .. "), repeat interval " .. interval .. ", faction filter: " ..
    (s.factionFilter == "all" and "all factions" or "my faction"))
  local pos = DQA.NPCScanner:GetPlayerWorldPosition()
  if pos then
    DQA:Print(string.format("Position: map %d (%.1f, %.1f), continent %d", pos.mapID, pos.mapX * 100, pos.mapY * 100, pos.continent))
  else
    DQA:Print("Position: not available here (instance or restricted area)")
  end
  local resolved, total = DQA.Database:GetZoneResolution()
  DQA:Print(string.format("Zone maps resolved: %d of %d", resolved, total))
end

-- Finds a dungeon by localized or English name: exact match first, then a unique partial match.
-- Punctuation is ignored ("dire maul east" finds "Dire Maul: East").
local function Plain(s) return (s:lower():gsub("[%p]", ""):gsub("%s+", " ")) end
local function FindDungeon(name)
  name = Plain(name or "")
  if name == "" then return nil end
  local partial, count, names = nil, 0, {}
  for _, area in ipairs(DQA.Database.dungeonOrder) do
    local a, b = Plain(DQA.Database:GetDungeonName(area)), Plain(DQA.Data.dungeons[area] or "")
    if a == name or b == name then return area end
    if a:find(name, 1, true) or b:find(name, 1, true) then
      partial, count = area, count + 1
      names[#names + 1] = DQA.Database:GetDungeonName(area)
    end
  end
  if count == 1 then return partial end
  return nil, names
end

local function HandleSlash(msg)
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  rest = rest or ""
  local arg = rest:lower()
  local Config, s = DQA.Config, DQA.settings

  if cmd == "" then
    DQA.MainWindow:Toggle()
  elseif cmd == "config" or cmd == "options" then
    DQA.MainWindow:Show("options")
  elseif cmd == "dungeons" or cmd == "overview" or cmd == "ui" then
    DQA.MainWindow:Show("dungeons")
  elseif cmd == "help" or cmd == "?" then
    DQA:Print("Commands:")
    for _, line in ipairs(HELP) do DEFAULT_CHAT_FRAME:AddMessage("  |cffffff00" .. line .. "|r") end
  elseif cmd == "on" or cmd == "enable" then
    Config:Set("enabled", true); DQA:Print("Addon " .. OnOff(true))
  elseif cmd == "off" or cmd == "disable" then
    Config:Set("enabled", false); DQA:Print("Addon " .. OnOff(false))
  elseif cmd == "popup" or cmd == "sound" or cmd == "chat" or cmd == "debug" then
    Config:Set(cmd, ParseToggle(arg, s[cmd]))
    DQA:Print(cmd:gsub("^%l", string.upper) .. " " .. OnOff(s[cmd]))
  elseif cmd == "radius" or cmd == "cityradius" then
    local n = tonumber(rest)
    local key = cmd == "radius" and "radiusMeters" or "cityRadiusMeters"
    if n and Config:IsValidRadius(n) then
      Config:Set(key, n)
      DQA:Print((cmd == "radius" and "Detection radius" or "Detection radius in cities") .. " set to " .. n .. " m.")
    else
      DQA:Print("Valid radius values: " .. table.concat(Config.RADII, ", ") .. " (meters).")
    end
  elseif cmd == "interval" then
    local n = tonumber(rest)
    if n and n >= 0 and n <= 1440 then
      Config:Set("repeatMinutes", n)
      DQA:Print(n == 0 and "Each quest giver alerts only once per session." or ("Repeat interval set to " .. n .. " minutes."))
    else
      DQA:Print("Usage: /dqa interval <minutes> (0 = once per session)")
    end
  elseif cmd == "faction" then
    if arg == "all" or arg == "mine" then
      Config:Set("factionFilter", arg)
      DQA:Print("Faction filter: " .. (arg == "all" and "all factions" or "my faction only"))
    else
      DQA:Print("Usage: /dqa faction mine | all")
    end
  elseif cmd == "minimap" then
    local MB = DQA.MinimapButton
    MB:SetVisible(ParseToggle(arg, MB:IsVisible()))
    Config:Refresh()
    DQA:Print("Minimap button " .. OnOff(MB:IsVisible()))
  elseif cmd == "party" then
    local area, matches
    if arg == "" then area = DQA.PartyPage:DefaultArea() else area, matches = FindDungeon(arg) end
    if area then
      DQA.PartyPage:Show(area)
      local ok, err = DQA.PartyCheck:Request(area)
      if not ok then DQA:Print(DQA.PartyCheck.ERROR_TEXT[err] or err) end
    elseif matches and #matches > 1 then
      DQA:Print("Ambiguous dungeon name: " .. table.concat(matches, ", "))
    else
      DQA:Print("Usage: /dqa party <dungeon name>")
    end
  elseif cmd == "turnin" then
    local area, matches = FindDungeon(arg)
    if area then
      if DQA.DungeonChecklist:ReadyCount(area) > 0 then
        DQA.Route:Open(area, true, true)
      else
        DQA:Print("No quests of " .. DQA.Database:GetDungeonName(area) .. " are ready to turn in.")
      end
    elseif matches and #matches > 1 then
      DQA:Print("Ambiguous dungeon name: " .. table.concat(matches, ", "))
    else
      DQA:Print("Usage: /dqa turnin <dungeon name>")
    end
  elseif cmd == "checklist" then
    DQA.DungeonChecklist:Reopen()
  elseif cmd == "loot" then
    DQA.LootReminder:Diagnose()
  elseif cmd == "hide" or cmd == "unhide" then
    local area, matches = FindDungeon(arg)
    if area then
      DQA.QuestTracker:SetDungeonHidden(area, cmd == "hide")
      DQA:Print(DQA.Database:GetDungeonName(area) .. (cmd == "hide" and " is now hidden." or " is shown again."))
    elseif matches and #matches > 1 then
      DQA:Print("Ambiguous dungeon name: " .. table.concat(matches, ", "))
    else
      DQA:Print("Usage: /dqa " .. cmd .. " <dungeon name>")
    end
  elseif cmd == "route" then
    if arg == "" then
      DQA:Print("Usage: /dqa route <dungeon name>[, <dungeon name>...]")
    else
      -- "a, b, c": route to a that also collects the quests of b and c
      local areas, seen = {}, {}
      for part in (arg .. ","):gmatch("([^,]*),") do
        part = part:match("^%s*(.-)%s*$")
        if part ~= "" then
          local area, matches = FindDungeon(part)
          if not area then
            if matches and #matches > 1 then
              DQA:Print("Ambiguous dungeon name: " .. table.concat(matches, ", "))
            else
              DQA:Print("Unknown dungeon: " .. part)
            end
            return
          end
          if not seen[area] then
            seen[area] = true
            areas[#areas + 1] = area
          end
        end
      end
      local first = table.remove(areas, 1)
      if not first then
        DQA:Print("Usage: /dqa route <dungeon name>[, <dungeon name>...]")
      elseif #areas > DQA.Route.MAX_WITH then
        DQA:Print("A route can include at most " .. DQA.Route.MAX_WITH .. " more dungeons.")
      else
        DQA.Route:Open(first, false, true, #areas > 0 and { with = areas } or nil)
      end
    end
  elseif cmd == "test" then
    DQA.AlertManager:ShowTest()
  elseif cmd == "near" then
    DQA.NPCScanner:PrintNearby()
  elseif cmd == "list" then
    DQA.NPCScanner:PrintZoneQuests()
  elseif cmd == "quest" then
    DQA.QuestTracker:PrintQuest(tonumber(rest))
  elseif cmd == "ignore" or cmd == "unignore" then
    local id = tonumber(rest)
    if not id or not DQA.Database:GetQuest(id) then
      DQA:Print("Usage: /dqa " .. cmd .. " <questID> (IDs are shown by /dqa list)")
    else
      DQA.Route:SetIgnored(id, cmd == "ignore")
      DQA:Print((cmd == "ignore" and "Ignoring " or "No longer ignoring ") .. DQA.Database:GetQuestName(id) .. " (" .. id .. ")")
    end
  elseif cmd == "reset" then
    DQA.AlertManager:ResetCooldowns()
    DQA.QuestTracker:ResetObservations()
    DQA.NPCScanner:ResetRangeState()
    DQA:Print("Alert cooldowns and dialog observations have been reset.")
  elseif cmd == "forget" then
    DQA.Database:ForgetLearned()
    DQA:Print("Learned quest giver positions have been cleared.")
  elseif cmd == "status" then
    ShowStatus()
  else
    HandleSlash("help")
  end
end

SLASH_DUNGEONQUESTALERT1 = "/dqa"
SLASH_DUNGEONQUESTALERT2 = "/dungeonquestalert"
SlashCmdList.DUNGEONQUESTALERT = function(msg)
  DQA:SafeCall("slash command", HandleSlash, msg)
end
