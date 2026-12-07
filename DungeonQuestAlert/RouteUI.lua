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
  f:SetScript("OnHide", function()
    if DQA.Planner.active == RouteUI.route then DQA.Planner.active = nil end
    RouteUI.route = nil
  end)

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

function RouteUI:Refresh()
  local f, route = self.frame, self.route
  if not f or not route then return end
  local DB, K, S = DQA.Database, DQA.UIKit, DQA.settings
  if f.TitleText then f.TitleText:SetText("Route: " .. DB:GetDungeonName(route.area)) end
  f.others:SetChecked(S.routeOthers and true or false)
  f.autoPin:SetChecked(S.routeAutoPin and true or false)
  LayoutTop(f, route.warnings or {})

  local total, done = #route.steps, 0
  for _, s in ipairs(route.steps) do if s.done then done = done + 1 end end
  local current = DQA.Planner:CurrentIndex(route)
  local finite = route.seconds and route.seconds < 24 * 3600

  -- Progress line and bar
  if current then
    local text = string.format("Step %d of %d", current, total)
    local left = self:RemainingSeconds(route)
    if finite and left > 0 then text = text .. string.format(K.DOT .. "~%d min left", math.ceil(left / 60)) end
    f.progress:SetText(text)
  elseif total > 0 then
    f.progress:SetText(K.Paint("ready", "All " .. total .. " steps done"))
  else
    f.progress:SetText(K.Paint("muted", "Nothing to do for this dungeon"))
  end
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

  -- Current step changed (or a new route): scroll it into view and, if enabled, pin it.
  local step = current and route.steps[current] or nil
  if step ~= self.lastStep then
    self.lastStep = step
    if currentTop then K.ScrollTo(f.scroll, currentTop - 40) end
    if S.routeAutoPin and step and step.pos and step.pos.mapID then
      DQA.Utils.SetWaypoint(step.pos, step.text, true)
    elseif S.routeAutoPin and C_Map and C_Map.ClearUserWaypoint then
      -- the new current step has no position: don't leave the pin on a step that is done
      C_Map.ClearUserWaypoint()
    end
  end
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

function RouteUI:Open(area)
  if not area then return end
  local f = self:Create()
  if not self:Replan(area) then return end
  f:Show()
  self:Refresh()
end
