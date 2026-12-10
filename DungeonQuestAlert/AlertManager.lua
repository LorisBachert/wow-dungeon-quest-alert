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
--   (icon) Dungeon quest nearby                              [x]
--   The Defias Brotherhood (level 22)
--   from Gryan Stoutmantle - about 15 m (north)
--   The Deadmines
--   [pin] [map] [Plan route] [Show] [Mark all]
------------------------------------------------------------------------

local POPUP_WIDTH = 400
local BODY_TOP, BODY_BOTTOM = 40, 40

local function DifficultyColor(level)
  if level and GetQuestDifficultyColor then
    local c = GetQuestDifficultyColor(level)
    if c then return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end
  end
  return "|cffffffff"
end

-- Dungeon area of the newest entry (its first quest), or nil.
function Alert:FirstDungeon()
  local e = self.entries[1]
  local q = e and e.quests and DQA.Database:GetQuest(e.quests[1])
  return q and q.d
end

function Alert:CreatePopup()
  if self.popup then return self.popup end
  local UIKit = DQA.UIKit
  local f = CreateFrame("Frame", "DungeonQuestAlertPopup", UIParent, "BackdropTemplate")
  f:SetFrameStrata("DIALOG")
  f:SetSize(POPUP_WIDTH, 140)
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
  -- The usage hint lives in the frame tooltip instead of a text line.
  -- The popup stays until the player closes it (close button or right-click); it never fades on its own.
  UIKit.SetTooltip(f, "Dungeon quest alert",
    { "Drag to move. Right-click or the close button closes it.", "It stays open until you close it." }, "ANCHOR_BOTTOM")

  local icon = f:CreateTexture(nil, "ARTWORK")
  icon:SetSize(24, 24)
  icon:SetPoint("TOPLEFT", 14, -12)
  icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
  f.icon = icon

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetTextColor(1, 0.65, 0.1)
  title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
  f.title = title

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  close:SetScript("OnClick", function() Alert:HidePopup() end)
  f.close = close

  local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  body:SetJustifyH("LEFT")
  body:SetJustifyV("TOP")
  body:SetPoint("TOPLEFT", 18, -BODY_TOP)
  body:SetWidth(POPUP_WIDTH - 36)
  body:SetSpacing(2)
  f.body = body

  local pin = UIKit.IconButton(f, UIKit.ICON.pin, 22, function()
    local e = Alert.entries[1]
    if e then DQA.Utils.SetWaypoint(e.position, DQA.Database:GetGiverName(e.kind, e.id)) end
  end, "Map pin", "Place a map pin on the quest giver at the top of this popup.", "Pin")
  pin:SetPoint("BOTTOMLEFT", 16, 12)
  f.pin = pin

  local map = UIKit.IconButton(f, UIKit.ICON.map, 22, function()
    local e = Alert.entries[1]
    if e then DQA.Utils.ShowOnMap(e.position, DQA.Database:GetGiverName(e.kind, e.id)) end
  end, "Show on map", "Open the world map on the quest giver at the top of this popup (it is marked with the map pin).", "Map")
  map:SetPoint("LEFT", pin, "RIGHT", 4, 0)
  f.map = map

  local route = UIKit.Button(f, "Plan route", 100, 22, function()
    -- already on the open route: show it instead of replacing it
    if Alert:OnRoute() then
      Alert:HidePopup()
      DQA.MainWindow:Show("route")
      return
    end
    local area = Alert:FirstDungeon()
    if not area then return end
    Alert:HidePopup()
    DQA.Route:Open(area, false, true)
  end, function() return Alert:OnRoute() and "Show route" or "Plan route" end,
  function()
    if Alert:OnRoute() then return "This quest giver is already on your route. Opens the Route tab." end
    return "Plan a step-by-step route that collects all quests for this dungeon and ends at its entrance; " ..
      "it opens in the Route tab."
  end)
  route:SetPoint("LEFT", map, "RIGHT", 8, 0)
  f.route = route

  local overview = UIKit.Button(f, "Show", 90, 22, function()
    local area = Alert:FirstDungeon()
    Alert:HidePopup()
    DQA.MainWindow:Show("dungeons", area)
  end, "Show", "Open Dungeon Quests on the Dungeons tab with this dungeon selected.")
  overview:SetPoint("LEFT", route, "RIGHT", 6, 0)
  f.overview = overview

  -- Only a slot: the clickable Mark all is Marker's secure button laid over it (out of combat). The slot
  -- shows through, disabled, when marking is not possible (combat, raid without lead).
  local mark = UIKit.Button(f, "Mark all", 90, 22, function()
    local why = DQA.Marker:Blocked()
    if why then DQA:Print(why) end
  end, "Mark all", function()
    return DQA.Marker:Blocked() or "Put a raid target icon over every nearby quest giver with a dungeon quest."
  end)
  mark:SetPoint("LEFT", overview, "RIGHT", 6, 0)
  f.mark = mark

  f:Hide()
  self.popup = f
  self:RestorePosition()
  DQA.Marker:Attach(f)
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

-- One entry: quest lines, then one "from <giver> - <distance>" line and the dungeon name(s).
local function EntryLines(entry, lines)
  local DB, QT, UIKit = DQA.Database, DQA.QuestTracker, DQA.UIKit
  local dungeons, seen = {}, {}
  for _, questID in ipairs(entry.quests) do
    local q = DB:GetQuest(questID)
    local line = DifficultyColor(q and q.l) .. DB:GetQuestName(questID) .. "|r"
    if q and q.l then line = line .. " " .. UIKit.Paint("muted", "(level " .. q.l .. ")") end
    local st = QT:GetStatus(questID)
    if st ~= QT.STATUS.AVAILABLE then line = line .. " " .. UIKit.Paint("blocked", "- " .. QT.STATUS_TEXT[st]) end
    table.insert(lines, line)
    if q and not seen[q.d] then
      seen[q.d] = true
      table.insert(dungeons, DB:GetDungeonName(q.d))
    end
  end
  local stepNo = DQA.Route and DQA.Route:PickupStep(entry.quests)
  local from = UIKit.Paint("muted", "from ") .. DB:GetGiverName(entry.kind, entry.id)
  local icon = DQA.Marker and DQA.Marker:IconFor(entry.kind, entry.id)
  if icon then from = from .. " " .. UIKit.Tex(DQA.Marker.Icon(icon), 14) end
  if entry.distanceText then from = from .. UIKit.Paint("muted", UIKit.DOT .. entry.distanceText) end
  table.insert(lines, from)
  table.insert(lines, UIKit.Paint("completed", table.concat(dungeons, ", ")))
  if stepNo then
    local cur = DQA.Route:CurrentIndex()
    local text = "On your route" .. UIKit.DOT .. "step " .. stepNo .. " of " .. #DQA.Route.route.steps
    if cur == stepNo then text = "On your route" .. UIKit.DOT .. "your current step" end
    table.insert(lines, UIKit.Paint("accepted", text))
  end
end

-- Is the top giver's quest a pick-up still ahead on the open route?
function Alert:OnRoute()
  local e = self.entries[1]
  return e ~= nil and DQA.Route ~= nil and DQA.Route:PickupStep(e.quests) ~= nil
end

function Alert:RefreshPopup()
  local f = self:CreatePopup()
  local lines = {}
  for i, e in ipairs(self.entries) do
    if i > 1 then table.insert(lines, " ") end
    EntryLines(e, lines)
  end
  f.body:SetText(table.concat(lines, "\n"))
  local title = #self.entries > 1 and "Dungeon quests nearby" or "Dungeon quest nearby"
  if #self.entries == 1 and self:OnRoute() then title = "Dungeon quest on your route" end
  f.title:SetText(title)
  f.route:SetText(self:OnRoute() and "Show route" or "Plan route")
  f:SetHeight(BODY_TOP + f.body:GetStringHeight() + BODY_BOTTOM + 6)
  f.pin:SetEnabled(self.entries[1] ~= nil and self.entries[1].position ~= nil)
  f.map:SetEnabled(self.entries[1] ~= nil and self.entries[1].position ~= nil)
  f.route:SetEnabled(self:FirstDungeon() ~= nil or self:OnRoute())
  f.mark:SetEnabled(DQA.Marker:Blocked() == nil)
  DQA.Marker:Sync()
end

function Alert:ShowEntry(entry)
  for i = #self.entries, 1, -1 do
    if self.entries[i].key == entry.key then table.remove(self.entries, i) end
  end
  table.insert(self.entries, 1, entry)
  while #self.entries > self.MAX_ENTRIES do table.remove(self.entries) end
  self:RefreshPopup()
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
  local entry = { kind = "npc", id = 234, quests = { 166 }, distanceText = "about 25 m (north-east)",
                  source = "test", key = "test" }
  self:ShowEntry(entry)
  DQA.SoundManager:Play(true)
  DQA:Print("Test alert. " .. ChatLine(entry))
end

-- Quests picked up (or done) since the alert are dropped from the popup; a giver with none left is removed and
-- the popup closes when no giver is left. Runs on every quest-log change.
function Alert:PruneTaken()
  if not (self.popup and self.popup:IsShown()) or #self.entries == 0 then return end
  local QT = DQA.QuestTracker
  local gone = { [QT.STATUS.ACCEPTED] = true, [QT.STATUS.COMPLETED] = true }
  local changed = false
  for i = #self.entries, 1, -1 do
    local e = self.entries[i]
    local keep = {}
    for _, qid in ipairs(e.quests) do
      if not gone[QT:GetStatus(qid)] then keep[#keep + 1] = qid end
    end
    if #keep ~= #e.quests then
      changed = true
      e.quests = keep
      if #keep == 0 then table.remove(self.entries, i) end
    end
  end
  if not changed then return end
  if #self.entries == 0 then self:HidePopup() else self:RefreshPopup() end
end

function Alert:OnInitialize()
  self:CreatePopup()
  DQA.QuestTracker:OnChange(function() Alert:PruneTaken() end)
  -- the "on your route" line and the Plan route / Show route button follow the open route
  if DQA.Route and DQA.Route.OnChange then
    DQA.Route:OnChange(function()
      if Alert.popup and Alert.popup:IsShown() and Alert.entries[1] then Alert:RefreshPopup() end
    end)
  end
end
