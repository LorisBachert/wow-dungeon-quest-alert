--[[
  DungeonQuestAlert - RouteUI.lua
  Interim small route tracker (replaced by UI/Tracker.lua): shown while a route is active, only the current
  step. Click opens the Route tab; [x] ends the route. It has no OnHide handler on purpose: hiding the whole UI
  (Alt-Z) must not end the route. RouteUI:Open plans a route (DQA.Route) and shows the Route tab.
]]

local _, ns = ...
local DQA = ns
local RouteUI = DQA:RegisterModule("RouteUI", {})

local MINI_WIDTH = 260

-- View over DQA.Route (the controller). Route state and methods that only read it fall through to Route.
local Route = DQA.Route
local ROUTE_STATE = { route = true, area = true, turnIn = true, lastStep = true }
setmetatable(RouteUI, { __index = Route, __newindex = function(t, k, v)
  if ROUTE_STATE[k] then Route[k] = v else rawset(t, k, v) end
end })
RouteUI.CHECK, RouteUI.CURRENT, RouteUI.STEP_ICON = Route.CHECK, Route.CURRENT, Route.STEP_ICON
local function StepIcon(kind) return Route:StepIcon(kind) end

function RouteUI:CreateMini()
  if self.mini then return self.mini end
  local K = DQA.UIKit
  local m = K.TrackerFrame("DungeonQuestAlertRouteMini", MINI_WIDTH, "routeMiniPos", { "TOP", "TOP", 0, -180 })
  -- a drag ends with a click on some clients: ignore the click that ends a drag
  m:SetScript("OnClick", function(self)
    if self.dragging then self.dragging = nil return end
    DQA.MainWindow:Show("route")
  end)

  local close = m.close
  close:SetScript("OnClick", function() RouteUI:End() end)
  K.SetTooltip(close, "Close route", "Stop following this route.")

  local pin = K.PinButton(m, 16)
  pin:SetPoint("RIGHT", close, "LEFT", -2, 0)
  m.pin = pin

  local text = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("TOPLEFT", 8, -7)
  text:SetPoint("RIGHT", pin, "LEFT", -4, 0)
  text:SetJustifyH("LEFT")
  m.text = text

  local progress = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  progress:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -3)
  progress:SetJustifyH("LEFT")
  progress:SetTextColor(K.RGB("muted"))
  m.progress = progress

  K.SetTooltip(m, function()
    return RouteUI.route and RouteUI:Title(RouteUI.route) or "Route"
  end, "Click to open the route in Dungeon Quests. Drag to move.")
  m:Hide()
  self.mini = m
  return m
end

function RouteUI:RefreshMini(route, current)
  local m = self.mini
  local DB = DQA.Database
  local step = current and route.steps[current]
  if step then
    m.text:SetText(StepIcon(step.kind) .. " " .. (step.text or ""))
  else
    m.text:SetText(DB:GetDungeonName(route.area))
  end
  m.progress:SetText(Route:ProgressText(route, current))
  m.pin.entry, m.pin.label = step and step.pos or nil, step and step.text or nil
  m.pin:SetShown(step and step.pos and step.pos.mapID and true or false)
  local h = (m.text:GetStringHeight() or 14) + (m.progress:GetStringHeight() or 12) + 20
  m:SetHeight(math.max(44, h))
end

-- Route changed: show / update the tracker; route nil (ended): hide it.
function RouteUI:OnRouteChange(route)
  if not route then
    if self.mini then self.mini:Hide() end
    return
  end
  local m = self:CreateMini()
  m:Show()
  self:RefreshMini(route, DQA.Planner:CurrentIndex(route))
end

-- Plans a route and shows it in the Route tab (a player action). turnIn: a turn-in route.
function RouteUI:Open(area, turnIn)
  if not area then return end
  if Route:Open(area, turnIn) then DQA.MainWindow:Show("route") end
end

function RouteUI:End() Route:End() end
function RouteUI:Refresh() Route:Refresh() end
function RouteUI:Replan(area, turnIn) return Route:Replan(area, turnIn) end
function RouteUI:Recalculate() Route:Recalculate() end
function RouteUI:PinCurrent(quiet) return Route:PinCurrent(quiet) end
function RouteUI:Navigate(step) return Route:Navigate(step) end

function RouteUI:OnInitialize()
  Route:OnChange(function(route) RouteUI:OnRouteChange(route) end)
end
