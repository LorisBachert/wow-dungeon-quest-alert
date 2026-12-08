--[[
  DungeonQuestAlert - MinimapButton.lua
  Round minimap button without libraries (the usual 32x32 tracking-border layout).
    Left-click        - toggle the Dungeon Quests window (last tab)
    Shift-left-click  - reopen the last route (if any), else the Dungeon Overview
    Right-click       - toggle the options
    Left-drag         - move it around the minimap rim
  Saved in DungeonQuestAlertDB.settings.minimap = { hide = false, angle = 215 } (degrees,
  0 = right of the minimap centre, counter-clockwise).
]]

local _, ns = ...
local DQA = ns
local MB = DQA:RegisterModule("MinimapButton", {})

-- All four are standard minimap button textures of the Classic UI. The icon is the gossip "!"
-- (available quest): Classic UI art, the same as the TOC IconTexture.
MB.ICON       = "Interface\\GossipFrame\\AvailableQuestIcon"
MB.BORDER     = "Interface\\Minimap\\MiniMap-TrackingBorder"
MB.BACKGROUND = "Interface\\Minimap\\UI-Minimap-Background"
MB.HIGHLIGHT  = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"

local function Saved()
  local s = DQA.settings
  if type(s.minimap) ~= "table" then s.minimap = { hide = false, angle = 215 } end
  return s.minimap
end

function MB:Create()
  if self.button then return self.button end
  if not Minimap then return nil end
  local b = CreateFrame("Button", "DungeonQuestAlertMinimapButton", Minimap)
  b:SetSize(32, 32)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetHighlightTexture(MB.HIGHLIGHT)

  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20)
  bg:SetTexture(MB.BACKGROUND)
  bg:SetPoint("TOPLEFT", 7, -5)

  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(17, 17)
  icon:SetTexture(MB.ICON)
  icon:SetTexCoord(0, 1, 0, 1)   -- UI art, not an item icon: no border to trim
  icon:SetPoint("TOPLEFT", 7, -6)
  b.icon = icon

  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture(MB.BORDER)
  border:SetPoint("TOPLEFT")

  b:SetScript("OnClick", function(_, button) MB:OnClick(button) end)
  b:SetScript("OnDragStart", function(self)
    self:LockHighlight()
    self:SetScript("OnUpdate", function() MB:OnDragUpdate() end)
  end)
  b:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    self:UnlockHighlight()
    MB:UpdatePosition()
  end)
  b:SetScript("OnEnter", function(self) MB:ShowTooltip(self) end)
  b:SetScript("OnLeave", GameTooltip_Hide)

  self.button = b
  self:UpdatePosition()
  self:UpdateVisibility()
  return b
end

------------------------------------------------------------------------
-- Position
------------------------------------------------------------------------

-- Offset of the button centre from the minimap centre for an angle in degrees.
-- Round minimap: on the circle. Square minimap (GetMinimapShape() == "SQUARE", set by minimap
-- addons): the point on the diagonal radius, clamped to the square's edge (LibDBIcon-style).
function MB:Offset(degrees)
  local angle = math.rad(degrees or 215)
  local radius = ((Minimap.GetWidth and Minimap:GetWidth()) or 140) / 2 + 10
  local x, y = math.cos(angle), math.sin(angle)
  local shape = GetMinimapShape and GetMinimapShape()
  if shape == "SQUARE" then
    local diag = math.sqrt(2) * radius
    x = math.max(-radius, math.min(radius, x * diag))
    y = math.max(-radius, math.min(radius, y * diag))
    return x, y
  end
  return x * radius, y * radius
end

function MB:UpdatePosition()
  local b = self.button
  if not b then return end
  local x, y = self:Offset(Saved().angle)
  b:ClearAllPoints()
  b:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- Drag update: angle from the minimap centre to the cursor.
function MB:OnDragUpdate()
  local mx, my = Minimap:GetCenter()
  if not mx or not my then return end
  local scale = (Minimap.GetEffectiveScale and Minimap:GetEffectiveScale()) or 1
  local cx, cy = GetCursorPosition()
  cx, cy = cx / scale, cy / scale
  Saved().angle = math.deg(math.atan2(cy - my, cx - mx)) % 360
  self:UpdatePosition()
end

------------------------------------------------------------------------
-- Visibility
------------------------------------------------------------------------

function MB:UpdateVisibility()
  if self.button then self.button:SetShown(not Saved().hide) end
end

function MB:SetVisible(show)
  Saved().hide = not show
  self:Create()
  self:UpdateVisibility()
end

function MB:IsVisible()
  return not Saved().hide
end

------------------------------------------------------------------------
-- Clicks and tooltip
------------------------------------------------------------------------

function MB:OnClick(button)
  if button == "RightButton" then
    DQA.Config:ToggleWindow()
  elseif IsShiftKeyDown and IsShiftKeyDown() then
    local area = DQA.RouteUI and DQA.RouteUI.area
    if area then DQA.RouteUI:Open(area, DQA.RouteUI.turnIn) else DQA.MainWindow:Show("dungeons") end
  else
    DQA.MainWindow:Toggle()
  end
end

-- "2 dungeons ready - 3 open in your level range"
function MB:SummaryText()
  local QT = DQA.QuestTracker
  local QS = QT.DUNGEON_STATE
  local ready, open = 0, 0
  for _, area in ipairs(DQA.Database.dungeonOrder or {}) do
    local s = QT:GetDungeonSummary(area)
    if QT:IsDungeonHidden(area) then
      -- hidden dungeons are not counted
    elseif s.state == QS.READY then
      ready = ready + 1
    elseif s.state == QS.OPEN and s.inRange then
      open = open + 1
    end
  end
  return string.format("%d %s ready" .. DQA.UIKit.DOT .. "%d open in your level range",
    ready, ready == 1 and "dungeon" or "dungeons", open)
end

function MB:ShowTooltip(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
  GameTooltip:SetText("Dungeon Quests")
  GameTooltip:AddLine(self:SummaryText(), 1, 1, 1)
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Left-click: Dungeon Quests", 0.6, 0.85, 1)
  if DQA.RouteUI and DQA.RouteUI.area then
    GameTooltip:AddLine("Shift-left-click: last route (" .. DQA.Database:GetDungeonName(DQA.RouteUI.area) .. ")", 0.6, 0.85, 1)
  else
    GameTooltip:AddLine("Shift-left-click: last route", 0.6, 0.85, 1)
  end
  GameTooltip:AddLine("Right-click: Options", 0.6, 0.85, 1)
  GameTooltip:AddLine("Drag: move this button", 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

function MB:OnInitialize()
  self:Create()
end
