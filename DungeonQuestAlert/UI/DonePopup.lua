--[[
  DungeonQuestAlert - UI/DonePopup.lua
  The "Dungeon done" popup (3.12.0): shown once per visit when the last checklist quest of the current
  dungeon turns ready (DungeonChecklist:Update, settings.donePopup).

    Dungeon done - The Deadmines                              [x]
    Turn-in starts: Turn in Red Silk Bandanas to Scout Riell
      Westfall
    Walk out: 9 min    Leave group: 5 min (faster)   (shown with a leading tilde)
    [Show on map]

  The advice comes from DungeonChecklist:ExitAdvice (walk out = end boss to the door + travel from the
  entrance; leave group = removal delay + travel from the graveyard). Closes with the close button, a
  right-click or on leaving the instance. Draggable, position in settings.donePopupPos.
]]

local _, ns = ...
local DQA = ns
local DP = DQA:RegisterModule("DonePopup", {})

local WIDTH = 380
local BODY_TOP, BODY_BOTTOM = 40, 44

-- "~N min" (rounded up, at least 1).
function DP.Format(seconds)
  return "~" .. math.max(1, math.ceil((seconds or 0) / 60)) .. " min"
end

function DP:Create()
  if self.frame then return self.frame end
  local UIKit = DQA.UIKit
  local f = CreateFrame("Frame", "DungeonQuestAlertDonePopup", UIParent, "BackdropTemplate")
  f:SetFrameStrata("DIALOG")
  f:SetSize(WIDTH, 120)
  f:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 16, edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
  })
  f:SetBackdropColor(0.01, 0.05, 0.02, 0.92)
  f:SetBackdropBorderColor(0.3, 1, 0.4, 1)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    DQA.settings.donePopupPos = { point = point, relPoint = relPoint, x = x, y = y }
  end)
  f:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then DP:Hide() end
  end)
  UIKit.SetTooltip(f, "Dungeon done", function() return DP:TooltipLines() end, "ANCHOR_BOTTOM")

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetPoint("RIGHT", -32, 0)
  title:SetJustifyH("LEFT")
  f.title = title

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  close:SetScript("OnClick", function() DP:Hide() end)
  f.close = close

  local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  body:SetJustifyH("LEFT")
  body:SetJustifyV("TOP")
  body:SetPoint("TOPLEFT", 18, -BODY_TOP)
  body:SetWidth(WIDTH - 36)
  body:SetSpacing(2)
  f.body = body

  local map = UIKit.Button(f, "Show on map", 110, 22, function()
    local s = DP.advice and DP.advice.first
    if s and s.pos then DQA.Utils.ShowOnMap(s.pos, s.text) end
  end, "Show on map", function()
    local s = DP.advice and DP.advice.first
    return (s and s.pos) and "Open the world map on the first stop of the turn-in route."
      or "This stop has no map position."
  end)
  map:SetPoint("BOTTOMLEFT", 14, 12)
  f.map = map

  f:Hide()
  self.frame = f
  self:RestorePosition()
  return f
end

function DP:RestorePosition()
  local f = self.frame
  if not f then return end
  f:ClearAllPoints()
  local p = DQA.settings.donePopupPos
  if type(p) == "table" and p.point then
    f:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
  else
    f:SetPoint("TOP", UIParent, "TOP", 0, -360)
  end
end

function DP:ResetPosition()
  DQA.settings.donePopupPos = nil
  self:RestorePosition()
end

-- { title, first stop, zone, comparison } (comparison left out when nothing is known).
function DP:Lines()
  local a, K, DB = self.advice, DQA.UIKit, DQA.Database
  if not a then return {} end
  local s = a.first
  local out = { "Dungeon done - " .. DB:GetDungeonName(self.area),
    "Turn-in starts: " .. (s.text or "") }
  local zone = s.sub or (s.pos and s.pos.area and DB:GetZoneName(s.pos.area)) or ""
  out[3] = "   " .. K.Paint("muted", zone)
  local walk = a.walk and ("Walk out: " .. self.Format(a.walk))
  local leave = a.leave and ("Leave group: " .. self.Format(a.leave))
  if a.best == "walk" then walk = K.Paint("ready", walk .. " (faster)")
  elseif a.best == "leave" then leave = K.Paint("ready", leave .. " (faster)") end
  if walk and leave then out[4] = walk .. "    " .. leave
  elseif walk or leave then out[4] = walk or leave end
  return out
end

-- Tooltip: what the numbers contain.
function DP:TooltipLines()
  local a = self.advice or {}
  local t = { "Walk out: end boss to the door (a fixed estimate per dungeon) + travel from the entrance." }
  if a.leave then
    t[#t + 1] = "Leave group: about " .. (DQA.TravelData.LEAVE_DELAY or 60) .. " s until you are removed from the " ..
      "instance + travel from the graveyard" .. (a.graveyardZone and (" in " .. a.graveyardZone) or "") .. "."
  else
    t[#t + 1] = "Leave group: only compared in a group, for dungeons with a known graveyard."
  end
  t[#t + 1] = "Travel time only; both are estimates. The turn-in route starts when you are outside."
  t[#t + 1] = "Drag to move. Right-click or the close button closes it."
  return t
end

function DP:Show(area, advice)
  self.area, self.advice = area, advice
  local f = self:Create()
  local lines = self:Lines()
  f.title:SetText(lines[1] or "Dungeon done")
  table.remove(lines, 1)
  f.body:SetText(table.concat(lines, "\n"))
  if advice.first and advice.first.pos then f.map:Enable() else f.map:Disable() end
  f:SetHeight(BODY_TOP + f.body:GetStringHeight() + BODY_BOTTOM)
  f:Show()
end

function DP:Hide()
  if self.frame then self.frame:Hide() end
end

function DP:IsShown()
  return self.frame ~= nil and self.frame:IsShown()
end
