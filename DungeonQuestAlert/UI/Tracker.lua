--[[
  DungeonQuestAlert - UI/Tracker.lua
  The one on-screen tracker: frameless outlined text like WoW's quest tracker. A faint backdrop, dragging and
  the close button appear on mouse-over only.

    The Deadmines - 1 of 3 ready          (checklist: inside a dungeon)
    The Defias Brotherhood - ready
    Red Silk Bandanas
        Red Silk Bandana: 4/10

    The Deadmines - step 3 of 9           (route)
    (icon) Pick up Red Silk Bandanas
        Sentinel Hill, Westfall - 120 m north

  Modes, first that applies: checklist (inside a dungeon with quests of it in the log, settings.checklist on,
  not closed for this instance), route (a route is active), else hidden.
  Click: checklist -> Dungeons tab on that dungeon; route -> Route tab. Close: checklist -> hidden until the
  next instance entry (/dqa checklist shows it again), falling through to the route; route -> ends the route.
  It is a child of UIParent with no OnHide handler: Alt-Z and cinematics hide it without side effects.
]]

local _, ns = ...
local DQA = ns
local T = DQA:RegisterModule("Tracker", {})

T.WIDTH, T.MAX_LINES = 240, 8
T.DEFAULT_POS = { point = "TOP", relPoint = "TOP", x = 0, y = -180 }

local function Outline(fs)
  if not (fs.GetFont and fs.SetFont) then return end
  local font, size = fs:GetFont()
  if font then pcall(fs.SetFont, fs, font, size, "OUTLINE") end
end

-- Inside a dungeon with something to show -> its checklist data, else nil.
function T:Checklist()
  local DC, S = DQA.DungeonChecklist, DQA.settings
  local area = DC.area
  if not (S.checklist and area and not DC.closed) then return nil end
  local c = DC:Collect(area)
  if #c.quests == 0 then return nil end
  return area, c
end

function T:Mode()
  if self:Checklist() then return "checklist" end
  if DQA.Route.route then return "route" end
  return nil
end

-- Body lines capped at MAX_LINES ("+N more" as the last one).
local function Cap(lines, max)
  if #lines > max then
    local more = #lines - (max - 1)
    for i = #lines, max, -1 do lines[i] = nil end
    lines[#lines + 1] = DQA.UIKit.Paint("muted", "+" .. more .. " more")
  end
  return lines
end

-- title, { body lines } for the current mode (nil when hidden).
function T:Lines()
  local K, DB, Route = DQA.UIKit, DQA.Database, DQA.Route
  local area, c = self:Checklist()
  if area then
    local ready = 0
    for _, q in ipairs(c.quests) do if q.ready then ready = ready + 1 end end
    local lines = {}
    for _, q in ipairs(c.quests) do
      lines[#lines + 1] = q.ready and K.Paint("ready", q.title .. " - ready") or K.Paint("accepted", q.title)
      for _, o in ipairs(q.objectives) do
        lines[#lines + 1] = "    " .. (o.done and (Route.CHECK .. " " .. K.Paint("completed", o.text)) or o.text)
      end
    end
    Cap(lines, self.MAX_LINES)
    if c.allReady then lines[#lines + 1] = K.Paint("ready", "All done - leave the dungeon to turn in") end
    return DB:GetDungeonName(area) .. " - " .. ready .. " of " .. #c.quests .. " ready", lines
  end
  local route = Route.route
  if not route then return nil end
  local current = DQA.Planner:CurrentIndex(route)
  local step = current and route.steps[current]
  if not step then
    return "Route complete",
      { K.Paint("ready", #route.steps > 0 and ("All " .. #route.steps .. " steps done") or "Nothing to do") }
  end
  local lines = { Route:StepIcon(step.kind) .. " " .. (step.text or "") }
  local where = step.sub or ""
  local pos = DQA.NPCScanner:GetPlayerWorldPosition()
  if pos and step.pos and step.pos.continent == pos.continent then
    local d = DQA.Utils.Distance(pos.x, pos.y, step.pos.x, step.pos.y)
    local dist = K.ShortDistance(d, DQA.Utils.Direction(pos.x, pos.y, step.pos.x, step.pos.y))
    where = where ~= "" and (where .. K.DOT .. dist) or dist
  end
  if where ~= "" then lines[#lines + 1] = "    " .. K.Paint("muted", where) end
  local head = route.turnIn and "Turn in - " or (DB:GetDungeonName(route.area) .. " - step ")
  return head .. current .. " of " .. #route.steps, Cap(lines, self.MAX_LINES)
end

local function SetHover(f, on)
  if f.SetBackdropColor then
    f:SetBackdropColor(0.04, 0.04, 0.05, on and 0.75 or 0)
    f:SetBackdropBorderColor(0.5, 0.45, 0.35, on and 0.9 or 0)
  end
  f.close:SetShown(on)
end

function T:Create()
  if self.frame then return self.frame end
  local K = DQA.UIKit
  local f = CreateFrame("Button", "DungeonQuestAlertTracker", UIParent, "BackdropTemplate")
  f:SetSize(self.WIDTH, 40)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  end
  local p = DQA.settings.trackerPos
  if type(p) ~= "table" or not p.point then p = self.DEFAULT_POS end
  f:ClearAllPoints()
  f:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)

  f:RegisterForDrag("LeftButton")
  f:RegisterForClicks("LeftButtonUp")
  f:SetScript("OnDragStart", function(self) self.dragging = true; self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    if point then DQA.settings.trackerPos = { point = point, relPoint = relPoint, x = x, y = y } end
  end)
  f:SetScript("OnMouseDown", function(self) self.dragging = nil end)
  -- a drag ends with a click on some clients: ignore the click that ends a drag
  f:SetScript("OnClick", function(self)
    if self.dragging then self.dragging = nil return end
    T:OnClick()
  end)

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetSize(20, 20)
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function() T:Close() end)
  K.SetTooltip(close, function() return T:Mode() == "checklist" and "Close checklist" or "End route" end,
    function()
      if T:Mode() == "checklist" then
        return "Hide the checklist until you enter a dungeon again (/dqa checklist shows it again)."
      end
      return "Stop following this route."
    end)
  close:HookScript("OnLeave", function() if not f:IsMouseOver() then SetHover(f, false) end end)
  f.close = close

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 6, -6)
  title:SetPoint("RIGHT", -20, 0)
  title:SetJustifyH("LEFT")
  title:SetTextColor(K.RGB("header"))
  Outline(title)
  f.title = title
  local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
  body:SetWidth(self.WIDTH - 12)
  body:SetJustifyH("LEFT")
  Outline(body)
  f.body = body

  f:SetScript("OnEnter", function(self)
    SetHover(self, true)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Dungeon Quests")
    GameTooltip:AddLine(T:Mode() == "checklist" and "Click to show this dungeon's quests."
      or "Click to open the route.", 1, 1, 1)
    GameTooltip:AddLine("Drag to move.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function(self)
    GameTooltip_Hide()
    if not (self.IsMouseOver and self:IsMouseOver()) then SetHover(self, false) end
  end)
  SetHover(f, false)
  f:Hide()
  self.frame = f
  return f
end

function T:OnClick()
  local mode = self:Mode()
  if mode == "checklist" then
    DQA.MainWindow:Show("dungeons", DQA.DungeonChecklist.area)
  elseif mode == "route" then
    DQA.MainWindow:Show("route")
  end
end

function T:Close()
  local mode = self:Mode()
  if mode == "checklist" then
    DQA.DungeonChecklist.closed = true
    self:Refresh()
  elseif mode == "route" then
    DQA.Route:End()
  end
end

function T:Refresh()
  local title, lines = self:Lines()
  if not title then
    if self.frame then self.frame:Hide() end
    return
  end
  local f = self:Create()
  f.title:SetText(title)
  f.body:SetText(table.concat(lines, "\n"))
  f:SetHeight(math.max(30, (f.title:GetStringHeight() or 14) + (f.body:GetStringHeight() or 12) + 16))
  f:Show()
end

-- Resets the saved position (Options).
function T:ResetPosition()
  DQA.settings.trackerPos = nil
  if self.frame then
    local p = self.DEFAULT_POS
    self.frame:ClearAllPoints()
    self.frame:SetPoint(p.point, UIParent, p.relPoint, p.x, p.y)
  end
end

function T:OnInitialize()
  DQA.Route:OnChange(function() T:Refresh() end)
  DQA.QuestTracker:OnChange(function() T:Refresh() end)
end
