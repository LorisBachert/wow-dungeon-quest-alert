--[[
  DungeonQuestAlert - AlertManager.lua
  Per-giver cooldowns, the alert popup and the chat message.
]]

local _, ns = ...
local DQA = ns
local Alert = DQA:RegisterModule("AlertManager", {})

Alert.lastAlert = {}    -- giver key -> GetTime() of the last alert (this session)
Alert.entries = {}      -- entries shown in the popup, newest first
Alert.MAX_ENTRIES = 3
Alert.FADE_TIME = 1.0

local LABEL = "|cffffd100"

------------------------------------------------------------------------
-- Cooldowns
------------------------------------------------------------------------

function Alert:IsOnCooldown(key)
  local last = self.lastAlert[key]
  if not last then return false end
  local minutes = DQA.settings.repeatMinutes or 0
  if minutes <= 0 then return true end      -- once per session
  return GetTime() - last < minutes * 60
end

function Alert:MarkSeen(key)
  self.lastAlert[key] = GetTime()
end

function Alert:ResetCooldowns()
  wipe(self.lastAlert)
end

------------------------------------------------------------------------
-- Popup
------------------------------------------------------------------------

local function DifficultyColor(level)
  if level and GetQuestDifficultyColor then
    local c = GetQuestDifficultyColor(level)
    if c then return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end
  end
  return "|cffffffff"
end

function Alert:CreatePopup()
  if self.popup then return self.popup end
  local f = CreateFrame("Frame", "DungeonQuestAlertPopup", UIParent, "BackdropTemplate")
  f:SetFrameStrata("DIALOG")
  f:SetSize(440, 140)
  f:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 16, edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
  })
  f:SetBackdropColor(0.03, 0.02, 0, 0.9)
  f:SetBackdropBorderColor(1, 0.6, 0, 1)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    DQA.settings.popupPoint = { point = point, relPoint = relPoint, x = x, y = y }
  end)
  f:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then Alert:HidePopup() end
  end)
  -- Keep the popup while the mouse is over it.
  f:SetScript("OnUpdate", function(self, elapsed)
    if self:IsMouseOver() then
      Alert.remaining = math.max(Alert.remaining or 0, Alert.FADE_TIME + 0.5)
      self:SetAlpha(1)
      return
    end
    Alert.remaining = (Alert.remaining or 0) - elapsed
    if Alert.remaining <= 0 then
      Alert:HidePopup()
    elseif Alert.remaining < Alert.FADE_TIME then
      self:SetAlpha(Alert.remaining / Alert.FADE_TIME)
    end
  end)

  local icon = f:CreateTexture(nil, "ARTWORK")
  icon:SetSize(32, 32)
  icon:SetPoint("TOPLEFT", 14, -12)
  icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
  f.icon = icon

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
  title:SetTextColor(1, 0.55, 0)
  title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
  f.title = title

  local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  body:SetJustifyH("LEFT")
  body:SetJustifyV("TOP")
  body:SetPoint("TOPLEFT", 18, -52)
  body:SetWidth(404)
  body:SetSpacing(2)
  f.body = body

  local pin = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  pin:SetSize(120, 20)
  pin:SetPoint("BOTTOMLEFT", 14, 10)
  pin:SetText("Set Map Pin")
  pin:SetScript("OnClick", function()
    local e = Alert.entries[1]
    if e then DQA.Utils.SetWaypoint(e.position, DQA.Database:GetGiverName(e.kind, e.id)) end
  end)
  f.pin = pin

  local overview = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  overview:SetSize(120, 20)
  overview:SetPoint("LEFT", pin, "RIGHT", 6, 0)
  overview:SetText("Dungeon Overview")
  overview:SetScript("OnClick", function() DQA.Overview:Show() end)

  local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("BOTTOMRIGHT", -14, 14)
  hint:SetText("Drag to move, right-click to close")

  f:Hide()
  self.popup = f
  self:RestorePosition()
  return f
end

function Alert:RestorePosition()
  local f = self.popup
  if not f then return end
  f:ClearAllPoints()
  local p = DQA.settings.popupPoint
  if p and p.point then
    f:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
  else
    f:SetPoint("TOP", UIParent, "TOP", 0, -140)
  end
end

function Alert:ResetPosition()
  DQA.settings.popupPoint = nil
  self:RestorePosition()
end

function Alert:HidePopup()
  wipe(self.entries)
  if self.popup then self.popup:Hide() end
end

local function EntryLines(entry, lines)
  local DB, QT = DQA.Database, DQA.QuestTracker
  local dungeons, seen = {}, {}
  for i, questID in ipairs(entry.quests) do
    local q = DB:GetQuest(questID)
    local prefix = i == 1 and (#entry.quests > 1 and LABEL .. "Quests:|r " or LABEL .. "Quest:|r ") or "      "
    local line = prefix .. DifficultyColor(q and q.l) .. DB:GetQuestName(questID) .. "|r"
    if q and q.l then line = line .. " |cff999999(level " .. q.l .. ")|r" end
    local st = QT:GetStatus(questID)
    if st ~= QT.STATUS.AVAILABLE then line = line .. " |cffff6060- " .. QT.STATUS_TEXT[st] .. "|r" end
    table.insert(lines, line)
    if q and not seen[q.d] then
      seen[q.d] = true
      table.insert(dungeons, DB:GetDungeonName(q.d))
    end
  end
  table.insert(lines, LABEL .. "Quest Giver:|r " .. DB:GetGiverName(entry.kind, entry.id))
  table.insert(lines, LABEL .. "Dungeon:|r " .. table.concat(dungeons, ", "))
  if entry.distanceText then table.insert(lines, LABEL .. "Distance:|r " .. entry.distanceText) end
end

function Alert:RefreshPopup()
  local f = self:CreatePopup()
  local lines = {}
  for i, e in ipairs(self.entries) do
    if i > 1 then table.insert(lines, " ") end
    EntryLines(e, lines)
  end
  f.body:SetText(table.concat(lines, "\n"))
  f.title:SetText(#self.entries > 1 and "DUNGEON QUESTS DETECTED!" or "DUNGEON QUEST DETECTED!")
  f:SetHeight(52 + f.body:GetStringHeight() + 44)
  f.pin:SetEnabled(self.entries[1] ~= nil and self.entries[1].position ~= nil)
end

function Alert:ShowEntry(entry)
  for i = #self.entries, 1, -1 do
    if self.entries[i].key == entry.key then table.remove(self.entries, i) end
  end
  table.insert(self.entries, 1, entry)
  while #self.entries > self.MAX_ENTRIES do table.remove(self.entries) end
  self:RefreshPopup()
  self.remaining = DQA.settings.popupDuration or 8
  self.popup:SetAlpha(1)
  self.popup:Show()
end

local function ChatLine(entry)
  local DB = DQA.Database
  local names = {}
  for _, questID in ipairs(entry.quests) do
    table.insert(names, "|cffffff00[" .. DB:GetQuestName(questID) .. "]|r")
  end
  local q = DB:GetQuest(entry.quests[1])
  local text = "Quest Available Nearby: " .. table.concat(names, ", ") .. " from |cff00ff00" ..
    DB:GetGiverName(entry.kind, entry.id) .. "|r" .. (q and (" (" .. DB:GetDungeonName(q.d) .. ")") or "")
  if entry.distanceText then text = text .. " - " .. entry.distanceText end
  return text
end

------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------

-- entry = { kind, id, quests = { questIDs }, distanceText, position (giver entry), source }
function Alert:Trigger(entry)
  local s = DQA.settings
  if not s.enabled or not entry or #entry.quests == 0 then return false end
  entry.key = DQA.Database.GiverKey(entry.kind, entry.id)
  if self:IsOnCooldown(entry.key) then
    DQA:Debug("Alert for " .. DQA.Database:GetGiverName(entry.kind, entry.id) .. " suppressed (repeat interval).")
    return false
  end
  self:MarkSeen(entry.key)
  if s.popup then self:ShowEntry(entry) end
  if s.sound then DQA.SoundManager:Play() end
  if s.chat then DQA:Print(ChatLine(entry)) end
  DQA:Debug("Alert source: " .. tostring(entry.source))
  return true
end

function Alert:ShowTest()
  -- A real quest from the database so names are shown in the client language.
  local entry = { kind = "npc", id = 234, quests = { 166 }, distanceText = "about 25 yards (north-east)",
                  source = "test", key = "test" }
  self:ShowEntry(entry)
  DQA.SoundManager:Play(true)
  DQA:Print("Test alert. " .. ChatLine(entry))
end

function Alert:OnInitialize()
  self:CreatePopup()
end
