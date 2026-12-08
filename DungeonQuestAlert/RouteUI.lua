--[[
  DungeonQuestAlert - RouteUI.lua
  Route window: the planned quest/travel route for one dungeon.

    Route: The Deadmines                                          [x]
    [x] Include quests for other dungeons on the way
    (!) Your quest log will be full (22/20)          <- warnings banner, only when there are any
    Step 3 of 35 - about 21 min left
    [=======-------------------------------]
    35 stops - 9 quests - 25 min (+2 The Stockade)
    +---------------------------------------------------------+
    | (check) 1  Walk to Gryan Stoutmantle   (done: grey)      |
    | > (icon) 2  Pick up The Defias Brotherhood        [pin]  |  <- current step: band, scrolled into view
    |          Gryan Stoutmantle, Westfall                     |
    | ...                                                      |
    | [+] Notes (3)        Blocked / No known position / Unreachable (collapsed)
    +---------------------------------------------------------+
    [x] Auto-pin next step              [Pin current step] [Recalculate]

  Mini tracker (RouteUI.mode = "mini", collapse button [-] in the title bar; click it to expand):

    +--------------------------------------------------+
    | (icon) Pick up The Defias Brotherhood   [pin][x] |
    |        Step 3 of 35 - about 21 min left             |
    +--------------------------------------------------+

  Both views read RouteUI.route. The route ends (RouteUI:End) only via the full window's
  Escape / close button or the mini tracker's [x]; switching views keeps it.
  RouteUI:Navigate moves the map pin (routeAutoPin) and the TomTom waypoint (routeTomTom).

  The order is only recomputed by Recalculate (or by toggling the other-dungeons checkbox);
  progress (done / current step) updates live through Planner:RefreshActive.
  Time left = sum of the `cost` of the steps not done yet that carry the travel time from the previous
  stop (pickup / objective / handin / enter; their cost already includes the travel legs before them),
  so it equals route.seconds before any progress; done legs are subtracted from the next timed step.
]]

local _, ns = ...
local DQA = ns
local RouteUI = DQA:RegisterModule("RouteUI", {})

local WIDTH, HEIGHT = 540, 600
local MINI_WIDTH = 260
-- Inline textures: the check mark / triangle glyphs are missing from WoW's default fonts.
local CHECK = "|TInterface\\Buttons\\UI-CheckBox-Check:14|t"
local CURRENT = "|TInterface\\ChatFrame\\ChatFrameExpandArrow:14|t"
RouteUI.CHECK, RouteUI.CURRENT = CHECK, CURRENT

-- Step kind -> icon. Textures that are not part of the Classic Era UI art are "in-game check".
local STEP_ICON = {
  pickup    = { "Interface\\GossipFrame\\AvailableQuestIcon" },           -- gossip "!" (Classic UI art)
  handin    = { "Interface\\GossipFrame\\ActiveQuestIcon" },              -- gossip "?" (Classic UI art)
  objective = { "Interface\\Icons\\INV_Sword_04", true },                 -- vanilla sword icon; in-game check
  run       = { "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" },   -- skull (Classic UI art)
  enter     = { "Interface\\Icons\\Spell_Arcane_PortalIronForge", true }, -- vanilla portal icon; in-game check
  walk      = { "Interface\\Icons\\Ability_Rogue_Sprint", true },         -- vanilla Sprint icon; in-game check
  fly       = { "Interface\\TaxiFrame\\UI-Taxi-Icon-Green" },             -- flight master map node (Classic UI art)
  boat      = { "Interface\\Icons\\INV_Misc_Spyglass_02", true },         -- vanilla spyglass icon; in-game check
  zeppelin  = { "Interface\\Icons\\INV_Misc_Spyglass_02", true },         -- same as boat; in-game check
  tram      = { "Interface\\Icons\\INV_Misc_Gear_01", true },             -- vanilla gear icon; in-game check
  hearth    = { "Interface\\Icons\\INV_Misc_Rune_01", true },             -- Hearthstone item icon; in-game check
}
RouteUI.STEP_ICON = STEP_ICON

-- Steps whose cost is the travel time from the previous stop (legs included).
local TIMED = { pickup = true, objective = true, handin = true, enter = true }

local function StepIcon(kind)
  local K, t = DQA.UIKit, STEP_ICON[kind]
  if not t then return "" end
  if t[2] then return K.IconTex(t[1], 14) end
  return K.Tex(t[1], 14)
end

function RouteUI:Create()
  if self.frame then return self.frame end
  local K = DQA.UIKit
  local f = K.Window("DungeonQuestAlertRoute", "Route", WIDTH, HEIGHT)
  f:ClearAllPoints()
  f:SetPoint("CENTER", 120, 0)
  -- Escape / X ends the route; hiding it to switch to the mini tracker does not, and neither does
  -- hiding the whole UI (Alt-Z, cinematics): then OnHide fires but the window itself stays shown.
  f:SetScript("OnHide", function(self)
    if RouteUI.switching or self:IsShown() then return end
    RouteUI:End()
  end)

  local collapse = K.IconButton(f, K.ICON.minus, 16, function() RouteUI:Collapse() end, "Collapse",
    "Shrink the route to a small tracker that shows only the next step.", "-")
  collapse:SetPoint("TOPRIGHT", -26, -3)   -- left of the template's close button; in-game check
  f.collapse = collapse

  local cb = K.CheckButton(f, "Include quests for other dungeons on the way", function(self)
    DQA.settings.routeOthers = self:GetChecked() and true or false
    RouteUI:Recalculate()
  end, "Include quests for other dungeons on the way",
    "Adds the quests of other dungeons in your level range, but only when every stop of their quest " ..
    "chains lies in a zone this route visits anyway (zones you only fly over do not count). Re-plans the route.")
  cb:SetPoint("TOPLEFT", 12, -28)
  f.others = cb

  -- Warnings banner
  local warning = CreateFrame("Frame", nil, f)
  warning:SetPoint("LEFT", 14, 0)
  warning:SetPoint("RIGHT", -14, 0)
  local wbg = warning:CreateTexture(nil, "BACKGROUND")
  wbg:SetAllPoints()
  wbg:SetColorTexture(1, 0.75, 0, 0.14)
  warning.text = warning:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  warning.text:SetPoint("TOPLEFT", 6, -4)
  warning.text:SetPoint("RIGHT", -6, 0)
  warning.text:SetJustifyH("LEFT")
  warning.text:SetTextColor(K.RGB("warning"))
  warning:Hide()
  f.warning = warning

  local progress = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  progress:SetJustifyH("LEFT")
  f.progress = progress

  local bar = K.ProgressBar(f, 8)
  bar:SetPoint("LEFT", 16, 0)
  bar:SetPoint("RIGHT", -16, 0)
  f.progressBar = bar

  local summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  summary:SetJustifyH("LEFT")
  summary:SetTextColor(K.RGB("muted"))
  f.summary = summary

  local panel = K.Panel(f)
  panel:SetPoint("BOTTOMRIGHT", -12, 42)
  f.panel = panel
  local scroll, list = K.CreateScroll(panel)
  scroll:SetPoint("TOPLEFT", 8, -8)
  scroll:SetPoint("BOTTOMRIGHT", -28, 8)
  list:SetWidth(WIDTH - 80)
  f.list, f.scroll = list, scroll
  f.stepList = K.NewList(list, { subIndent = 36 })
  f.lines = f.stepList.lines

  local auto = K.CheckButton(f, "Auto-pin next step", function(self)
    DQA.settings.routeAutoPin = self:GetChecked() and true or false
    if DQA.settings.routeAutoPin then RouteUI:PinCurrent(true) end
  end, "Auto-pin next step", "Whenever the current step changes, move the map pin to it (if it has a position).")
  auto:SetPoint("BOTTOMLEFT", 12, 10)
  f.autoPin = auto

  local recalc = K.Button(f, "Recalculate", 110, 24, function() RouteUI:Recalculate() end, "Recalculate",
    "Plan the route again from where you are now. The order of the steps only changes when you press this.")
  recalc:SetPoint("BOTTOMRIGHT", -14, 12)
  f.recalc = recalc

  local pinCurrent = K.Button(f, "Pin current step", 130, 24, function() RouteUI:PinCurrent(false) end,
    "Pin current step", "Place a map pin on the current step and track it.")
  pinCurrent:SetPoint("RIGHT", recalc, "LEFT", -6, 0)
  f.pinCurrent = pinCurrent

  self.frame = f
  return f
end

-- Mini tracker: only the current step. Click expands to the full window; [x] ends the route.
-- It has no OnHide handler on purpose: hiding the whole UI (Alt-Z) must not end the route.
function RouteUI:CreateMini()
  if self.mini then return self.mini end
  local K = DQA.UIKit
  local m = CreateFrame("Button", "DungeonQuestAlertRouteMini", UIParent, "BackdropTemplate")
  m:SetSize(MINI_WIDTH, 44)
  m:SetFrameStrata("MEDIUM")
  m:SetClampedToScreen(true)
  m:SetMovable(true)
  m:EnableMouse(true)
  if m.SetBackdrop then
    m:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    m:SetBackdropColor(0.04, 0.04, 0.05, 0.85)
    m:SetBackdropBorderColor(0.5, 0.45, 0.35, 0.9)
  end
  local p = DQA.settings and DQA.settings.routeMiniPos
  m:ClearAllPoints()
  if type(p) == "table" and p.point then
    m:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
  else
    m:SetPoint("TOP", UIParent, "TOP", 0, -180)
  end
  m:RegisterForDrag("LeftButton")
  m:RegisterForClicks("LeftButtonUp")
  m:SetScript("OnDragStart", function(self) self.dragging = true; self:StartMoving() end)
  m:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    if point then DQA.settings.routeMiniPos = { point = point, relPoint = relPoint, x = x, y = y } end
  end)
  -- a drag ends with a click on some clients: ignore the click that ends a drag
  m:SetScript("OnClick", function(self)
    if self.dragging then self.dragging = nil return end
    RouteUI:Expand()
  end)
  m:SetScript("OnMouseDown", function(self) self.dragging = nil end)

  local close = CreateFrame("Button", nil, m, "UIPanelCloseButton")
  close:SetSize(20, 20)
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function() RouteUI:End() end)
  K.SetTooltip(close, "Close route", "Stop following this route.")
  m.close = close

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
    local area = RouteUI.route and RouteUI.route.area
    return area and ("Route: " .. DQA.Database:GetDungeonName(area)) or "Route"
  end, "Click to expand the route. Drag to move.")
  m:Hide()
  self.mini = m
  return m
end

-- Progress text shared by both views: "Step X of N · ~M min left" / all done / nothing to do.
function RouteUI:ProgressText(route, current)
  local K = DQA.UIKit
  local total = #route.steps
  if current then
    local text = string.format("Step %d of %d", current, total)
    local left = self:RemainingSeconds(route)
    if route.seconds and route.seconds < 24 * 3600 and left > 0 then
      text = text .. string.format(K.DOT .. "~%d min left", math.ceil(left / 60))
    end
    return text
  elseif total > 0 then
    return K.Paint("ready", "All " .. total .. " steps done")
  end
  return K.Paint("muted", "Nothing to do for this dungeon")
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
  m.progress:SetText(self:ProgressText(route, current))
  m.pin.entry, m.pin.label = step and step.pos or nil, step and step.text or nil
  m.pin:SetShown(step and step.pos and step.pos.mapID and true or false)
  local h = (m.text:GetStringHeight() or 14) + (m.progress:GetStringHeight() or 12) + 20
  m:SetHeight(math.max(44, h))
end

-- Lays out the header block (banner, progress, summary) and anchors the step panel below it.
local function LayoutTop(f, warnings)
  local y = -54
  if #warnings > 0 then
    local K = DQA.UIKit
    local lines = {}
    for _, w in ipairs(warnings) do lines[#lines + 1] = K.Tex(K.ICON.warning, 14) .. " " .. w end
    f.warning.text:SetText(table.concat(lines, "\n"))
    -- long warnings may wrap: use the rendered text height when it is larger
    local h = math.max(8 + 16 * #warnings, (f.warning.text:GetStringHeight() or 0) + 10)
    f.warning:ClearAllPoints()
    f.warning:SetPoint("TOPLEFT", 14, y)
    f.warning:SetPoint("RIGHT", -14, 0)
    f.warning:SetHeight(h)
    f.warning:Show()
    y = y - h - 6
  else
    f.warning.text:SetText("")
    f.warning:Hide()
  end
  f.progress:ClearAllPoints()
  f.progress:SetPoint("TOPLEFT", 16, y)
  f.progressBar:ClearAllPoints()
  f.progressBar:SetPoint("TOPLEFT", 16, y - 18)
  f.progressBar:SetPoint("RIGHT", -16, 0)
  f.summary:ClearAllPoints()
  f.summary:SetPoint("TOPLEFT", 16, y - 32)
  f.panel:ClearAllPoints()
  f.panel:SetPoint("TOPLEFT", 12, y - 48)
  f.panel:SetPoint("BOTTOMRIGHT", -12, 42)
end

-- Seconds left: see the file header.
-- A timed step's cost includes the travel legs right before it, so legs already done
-- (arrived) are subtracted from the next timed step: the estimate drops on every arrival.
function RouteUI:RemainingSeconds(route)
  local sum, doneLegs = 0, 0
  for _, s in ipairs(route.steps) do
    if TIMED[s.kind] then
      if not s.done and s.cost then sum = sum + math.max(0, s.cost - doneLegs) end
      doneLegs = 0
    elseif s.done and s.cost and s.kind ~= "run" then
      doneLegs = doneLegs + s.cost
    end
  end
  return sum
end

-- Map pin on the current step. quiet: no chat output (auto-pin).
function RouteUI:PinCurrent(quiet)
  local route = self.route
  local i = route and DQA.Planner:CurrentIndex(route)
  local s = i and route.steps[i]
  if s and s.pos and s.pos.mapID then
    return DQA.Utils.SetWaypoint(s.pos, s.text, quiet)
  end
  if not quiet then DQA:Print("The current step has no map position.") end
  return false
end

-- Full window contents; returns the list y of the current step's line (for scrolling).
function RouteUI:RefreshFull(route, current)
  local f = self.frame
  local DB, K, S = DQA.Database, DQA.UIKit, DQA.settings
  if f.TitleText then f.TitleText:SetText("Route: " .. DB:GetDungeonName(route.area)) end
  f.others:SetChecked(S.routeOthers and true or false)
  f.autoPin:SetChecked(S.routeAutoPin and true or false)
  LayoutTop(f, route.warnings or {})

  local total, done = #route.steps, 0
  for _, s in ipairs(route.steps) do if s.done then done = done + 1 end end
  local finite = route.seconds and route.seconds < 24 * 3600

  -- Progress line and bar
  f.progress:SetText(self:ProgressText(route, current))
  K.SetProgress(f.progressBar, done, total, current and "accepted" or "ready")

  -- Summary line
  local quests = 0
  for _, s in ipairs(route.steps) do if s.kind == "pickup" then quests = quests + 1 end end
  local text = string.format("~%d stops \194\183 %d quests", total, quests)
  if finite then text = text .. string.format(" \194\183 ~%d min", math.ceil(route.seconds / 60)) end
  local extras = {}
  for area, n in pairs(route.extra or {}) do extras[#extras + 1] = { area = area, n = n } end
  table.sort(extras, function(a, b) return a.area < b.area end)
  for _, e in ipairs(extras) do text = text .. string.format(" (+%d %s)", e.n, DB:GetDungeonName(e.area)) end
  f.summary:SetText(text)

  -- Steps
  local list = f.stepList
  list:Begin()
  local currentTop
  for i, s in ipairs(route.steps) do
    local mark, color
    if s.done then
      mark, color = CHECK, K.Hex("completed")
    elseif i == current then
      mark, color = CURRENT .. StepIcon(s.kind), "|cffffffff"
    else
      mark, color = StepIcon(s.kind), "|cffe6e6e6"
    end
    local tag = ""
    if s.owner and s.owner ~= route.area then tag = "  " .. K.Paint("muted", "[" .. DB:GetDungeonName(s.owner) .. "]") end
    local sub = s.sub
    if s.done and sub and sub ~= "" then sub = K.Paint("completed", sub) end
    local line = list:Add(34, string.format("%s %s%d  %s|r%s", mark, color, i, s.text or "", tag), {
      sub = sub, pin = (not s.done) and s.pos or nil, pinLabel = s.text, band = i == current,
    })
    if i == current then currentTop = line.top end
  end

  -- Notes: blocked / no position / unreachable (collapsed by default)
  local notes = #route.blocked + #route.noPos + #route.unreachable
  if notes > 0 then
    list:Space(6)
    list:Header("Notes (" .. notes .. ")", { collapsed = not self.notesOpen, onToggle = function()
      RouteUI.notesOpen = not RouteUI.notesOpen
      RouteUI:Refresh()
    end })
    if self.notesOpen then
      if #route.blocked > 0 then
        list:Header("Blocked", { color = "blocked", indent = 12, height = 22 })
        for _, b in ipairs(route.blocked) do
          list:Add(34, DB:GetQuestName(b.qid), { sub = b.reason, indent = 20 })
        end
      end
      if #route.noPos > 0 then
        list:Header("No known position", { color = "blocked", indent = 12, height = 22 })
        for _, q in ipairs(route.noPos) do list:Add(22, DB:GetQuestName(q), { indent = 20 }) end
      end
      if #route.unreachable > 0 then
        list:Header("Unreachable", { color = "blocked", indent = 12, height = 22 })
        for _, q in ipairs(route.unreachable) do list:Add(22, DB:GetQuestName(q), { indent = 20 }) end
      end
    end
  end
  list:Finish()
  return currentTop
end

-- Moves the map pin (settings.routeAutoPin) and our TomTom waypoint (settings.routeTomTom) to a step.
-- A step without a position clears them, so no pin is left on a step that is done.
function RouteUI:Navigate(step)
  local S = DQA.settings
  local pos = step and step.pos
  local has = pos and pos.mapID and true or false
  if S.routeAutoPin then
    if has then
      DQA.Utils.SetWaypoint(pos, step.text, true)
    elseif C_Map and C_Map.ClearUserWaypoint then
      C_Map.ClearUserWaypoint()
    end
  end
  if S.routeTomTom and has then
    DQA.Utils.TomTom.Set(pos, step.text)
  else
    DQA.Utils.TomTom.Clear()
  end
end

-- Updates whichever view is shown. The "current step changed" handling runs once, for either view.
function RouteUI:Refresh()
  local route = self.route
  if not route then return end
  local current = DQA.Planner:CurrentIndex(route)
  local full = self.frame and self.frame:IsShown()
  local currentTop
  if full then currentTop = self:RefreshFull(route, current) end
  if self.mini and self.mini:IsShown() then self:RefreshMini(route, current) end

  local step = current and route.steps[current] or nil
  local changed = step ~= self.lastStep
  if (changed or self.scrollPending) and full then
    self.scrollPending = nil
    if currentTop then DQA.UIKit.ScrollTo(self.frame.scroll, currentTop - 40) end
  end
  if changed then
    self.lastStep = step
    self:Navigate(step)
  end
end

-- Ends the route: progress ticking stops, our TomTom waypoint is removed, both views close.
function RouteUI:End()
  if DQA.Planner.active == self.route then DQA.Planner.active = nil end
  self.route, self.lastStep = nil, nil
  DQA.Utils.TomTom.Clear()
  if self.mini then self.mini:Hide() end
  if self.frame and self.frame:IsShown() then self.frame:Hide() end
end

function RouteUI:Collapse()
  if not self.route then return end
  local m = self:CreateMini()
  self.mode = "mini"
  if self.frame then
    self.switching = true
    self.frame:Hide()
    self.switching = nil
  end
  m:Show()
  self:Refresh()
end

function RouteUI:Expand()
  if not self.route then return end
  local f = self:Create()
  self.mode = "full"
  if self.mini then self.mini:Hide() end
  self.scrollPending = true
  f:Show()
  self:Refresh()
end

-- Plans and shows the route; returns false (after telling the player) when there is no start position.
function RouteUI:Replan(area)
  local route = DQA.Planner:Plan(area, { includeOthers = DQA.settings.routeOthers and true or false })
  if route.noStart then
    DQA:Print(route.warnings[1])
    return false
  end
  self.area = area
  self.route = route
  DQA.Planner.active = route
  DQA.Planner:UpdateProgress(route, DQA.NPCScanner:GetPlayerWorldPosition())
  return true
end

function RouteUI:Recalculate()
  if not self.area then return end
  if self:Replan(self.area) then self:Refresh() end
end

-- Opens the view used last this session (RouteUI.mode), never both.
function RouteUI:Open(area)
  if not area then return end
  local f = self:Create()
  if not self:Replan(area) then return end
  self.lastStep = nil   -- a new route: pin / TomTom / scroll to its current step
  if self.mode == "mini" then
    self.switching = true
    f:Hide()
    self.switching = nil
    self:CreateMini():Show()
  else
    if self.mini then self.mini:Hide() end
    f:Show()
  end
  self:Refresh()
end
