--[[
  DungeonQuestAlert - UI/LootPopup.lua
  The loot reminder popup (3.11.0): shown while LootReminder has active reminders.

    (skull) Loot the boss                                    [x]
    Loot Edwin VanCleef - Head of VanCleef
      for Red Silk Bandanas
    Loot Edwin VanCleef - it starts The Unsent Letter

  It closes by itself when every reminder has ended (objective counted up, TIMEOUT, leaving the dungeon).
  The close button or a right-click dismisses the reminders (LootReminder:Dismiss; a corpse never fires
  twice). Draggable, position in settings.lootPopupPos. Not secure: it may show in combat.
]]

local _, ns = ...
local DQA = ns
local LP = DQA:RegisterModule("LootPopup", {})

local WIDTH = 360
local BODY_TOP, BODY_BOTTOM = 40, 16
LP.ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"

function LP:Create()
  if self.frame then return self.frame end
  local UIKit = DQA.UIKit
  local f = CreateFrame("Frame", "DungeonQuestAlertLootPopup", UIParent, "BackdropTemplate")
  f:SetFrameStrata("DIALOG")
  f:SetSize(WIDTH, 90)
  f:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 16, edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
  })
  f:SetBackdropColor(0.06, 0.01, 0, 0.92)
  f:SetBackdropBorderColor(1, 0.3, 0.1, 1)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    DQA.settings.lootPopupPos = { point = point, relPoint = relPoint, x = x, y = y }
  end)
  f:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then LP:Dismiss() end
  end)
  UIKit.SetTooltip(f, "Loot reminder",
    { "A boss died that drops an item for one of your quests: loot it before you move on.",
      "It closes when the objective counts up, after 2 minutes or when you leave the dungeon.",
      "Drag to move. Right-click or the close button closes it." }, "ANCHOR_BOTTOM")

  local icon = f:CreateTexture(nil, "ARTWORK")
  icon:SetSize(22, 22)
  icon:SetPoint("TOPLEFT", 14, -12)
  icon:SetTexture(self.ICON)
  f.icon = icon

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetTextColor(1, 0.35, 0.15)
  title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
  f.title = title

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  close:SetScript("OnClick", function() LP:Dismiss() end)
  f.close = close

  local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  body:SetJustifyH("LEFT")
  body:SetJustifyV("TOP")
  body:SetPoint("TOPLEFT", 18, -BODY_TOP)
  body:SetWidth(WIDTH - 36)
  body:SetSpacing(2)
  f.body = body

  f:Hide()
  self.frame = f
  self:RestorePosition()
  return f
end

function LP:RestorePosition()
  local f = self.frame
  if not f then return end
  f:ClearAllPoints()
  local p = DQA.settings.lootPopupPos
  if type(p) == "table" and p.point then
    f:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
  else
    f:SetPoint("TOP", UIParent, "TOP", 0, -260)
  end
end

function LP:ResetPosition()
  DQA.settings.lootPopupPos = nil
  self:RestorePosition()
end

-- Body lines: per reminder the action line, then the quest it is for (not for quest-starting drops).
function LP:Lines()
  local LR, K, DB = DQA.LootReminder, DQA.UIKit, DQA.Database
  local out = {}
  for _, a in ipairs(LR and LR.active or {}) do
    out[#out + 1] = K.Paint("warning", LR:Text(a))
    if not a.start and a.qid then out[#out + 1] = "   " .. K.Paint("muted", "for " .. DB:GetQuestName(a.qid)) end
  end
  return out
end

-- Shows the popup with the active reminders, hides it when there are none.
function LP:Refresh()
  local LR = DQA.LootReminder
  local n = LR and #LR.active or 0
  if n == 0 then
    if self.frame then self.frame:Hide() end
    return
  end
  local f = self:Create()
  f.title:SetText(n > 1 and "Loot the bosses" or "Loot the boss")
  f.body:SetText(table.concat(self:Lines(), "\n"))
  f:SetHeight(BODY_TOP + f.body:GetStringHeight() + BODY_BOTTOM + 6)
  f:Show()
end

function LP:Dismiss()
  if DQA.LootReminder then DQA.LootReminder:Dismiss() end
  if self.frame then self.frame:Hide() end
end

function LP:IsShown()
  return self.frame ~= nil and self.frame:IsShown()
end
