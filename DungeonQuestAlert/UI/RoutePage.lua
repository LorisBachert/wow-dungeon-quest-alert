--[[
  DungeonQuestAlert - UI/RoutePage.lua
  Route tab of the main window: the active route (DQA.Route), steps grouped into stages by place.

    Route: The Deadmines                   [Collapse all] [Recalculate] [End]
    Stage 2 of 3 - Step 3 of 9 - about 14 min travel left
    [=======-------------------------------]
    about 9 stops - 3 quests - about 25 min travel (+2 The Stockade)
    (!) warnings banner, only when there are any
    +---------------------------------------------------------+
    | [+] Stormwind City - 1 pick-up, fly to Sentinel Hill    |  <- stage folded by a click
    | [-] Westfall                                            |  <- open (the default)
    |     > (icon) 3  Pick up Red Silk Bandanas   [map] [pin] |
    |       (icon) 4  Turn in The Defias Brotherhood          |
    | [-] To the dungeon - walk, enter                        |
    | [+] Notes (3)                                           |
    +---------------------------------------------------------+
    [ ] Include quests for other dungeons on the way

  A stage is a run of steps in one zone. A travel leg (fly, boat, zeppelin, tram, hearthstone, or a walk
  into another zone) closes the stage it leaves from and is its last line. The stage with the "enter" step
  is "To the dungeon". All stages start open; they can be folded by clicking (per route, this session).
  "Collapse all" folds every stage but the current one; "Expand all" opens them all again.
  "Group by region" (settings.routeGrouped, default on, also in Options) off: one flat list of all steps.
  Right-click a quest step: skip that quest on this route (Route:Skip); Notes > Skipped lists the skipped
  quests, a click adds one back.
]]

local _, ns = ...
local DQA = ns
local RP = DQA:RegisterModule("RoutePage", {})

RP.open = {}          -- [stage index] = true / false (clicked); nil = default (open)
RP.notesOpen = false

local TRAVEL = { fly = true, boat = true, zeppelin = true, tram = true, hearth = true, teleport = true }
local QUEST_STOP = { pickup = true, objective = true, handin = true, run = true }
local OTHERS_TIP = "Adds the quests of other dungeons in your level range, but only when every stop of their " ..
  "quest chains lies in a zone this route visits anyway (zones you only fly over do not count). Re-plans the route."
local TURNIN_OTHERS_TIP = "Turn-in routes add ready quests of other dungeons automatically when they cost at " ..
  "most 3 minutes extra."

local function StepZone(s)
  return s.area or (s.pos and s.pos.area)
end

local function Lower(text)
  if not text or text == "" then return "" end
  return string.lower(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

-- Short summary of a stage: "2 pick-ups, 1 turn-in, fly from A to B".
local function Summary(route, idx)
  local n = { pickup = 0, handin = 0, objective = 0 }
  local travel
  for _, i in ipairs(idx) do
    local s = route.steps[i]
    if n[s.kind] then n[s.kind] = n[s.kind] + 1 end
    if TRAVEL[s.kind] or s.kind == "walk" or s.kind == "enter" or s.kind == "run" then travel = s end
  end
  local parts = {}
  local function add(count, one, many) if count > 0 then parts[#parts + 1] = count .. " " .. (count == 1 and one or many) end end
  add(n.pickup, "pick-up", "pick-ups")
  add(n.objective, "objective", "objectives")
  add(n.handin, "turn-in", "turn-ins")
  if travel and travel.text then parts[#parts + 1] = Lower(travel.text) end
  return table.concat(parts, ", ")
end

-- Pure: route -> stages { { title, steps = { index... }, done, current, summary } }.
function RP.Stages(route, current)
  local DB = DQA.Database
  local stages, cur = {}, nil
  local function new(zone)
    cur = { zone = zone, steps = {} }
    stages[#stages + 1] = cur
  end
  -- the steps after the last quest stop, up to the entrance, are one "To the dungeon" stage
  local lastQuest, hasEnter = 0, false
  for i, s in ipairs(route.steps) do
    if QUEST_STOP[s.kind] then lastQuest = i end
    if s.kind == "enter" then hasEnter = true end
  end
  for i, s in ipairs(route.steps) do
    local zone = StepZone(s)
    if hasEnter and i > lastQuest then
      if not cur or not cur.enter then new(nil); cur.enter = true end
      cur.steps[#cur.steps + 1] = i
    elseif TRAVEL[s.kind] or (s.kind == "walk" and zone and cur and cur.zone and zone ~= cur.zone) then
      -- a travel leg closes the stage it leaves from and is its last line
      if not cur or cur.closed then new(nil) end
      cur.steps[#cur.steps + 1] = i
      cur.closed = true
    else
      if not cur or cur.closed or (zone and cur.zone and zone ~= cur.zone) then new(zone)
      elseif not cur.zone then cur.zone = zone end
      cur.steps[#cur.steps + 1] = i
    end
  end
  for _, st in ipairs(stages) do
    if st.enter then st.title = "To the dungeon"
    elseif st.zone then st.title = DB:GetZoneName(st.zone)
    else st.title = "On the way" end
    st.done = true
    for _, i in ipairs(st.steps) do
      if not route.steps[i].done then st.done = false end
      if i == current then st.current = true end
    end
    st.summary = Summary(route, st.steps)
  end
  return stages
end

------------------------------------------------------------------------
-- Page
------------------------------------------------------------------------

function RP:Build(parent)
  local K, Route = DQA.UIKit, DQA.Route
  local f = parent

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 4, -4)
  title:SetJustifyH("LEFT")
  f.title = title

  local endBtn = K.Button(f, "End", 80, 24, function() Route:End() end, "End route",
    "Stop following this route. The tracker and the map pin are cleared.")
  endBtn:SetPoint("TOPRIGHT", 0, 0)
  f.endBtn = endBtn
  local recalc = K.Button(f, "Recalculate", 110, 24, function() Route:Recalculate() end, "Recalculate",
    "Plan the route again from where you are now. The order of the steps only changes when you press this.")
  recalc:SetPoint("RIGHT", endBtn, "LEFT", -6, 0)
  f.recalc = recalc
  local foldAll = K.Button(f, "Collapse all", 110, 24, function() RP:ToggleAll() end)
  foldAll:SetPoint("RIGHT", recalc, "LEFT", -6, 0)
  K.SetTooltip(foldAll, function() return RP.anyOpen and "Collapse all" or "Expand all" end,
    function()
      if (RP.stageCount or 0) <= 1 then return "This route has only one stage." end
      return RP.anyOpen and "Fold every stage except the current one." or "Show the steps of every stage."
    end)
  f.foldAll = foldAll

  local progress = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  progress:SetJustifyH("LEFT")
  f.progress = progress
  local bar = K.ProgressBar(f, 8)
  f.progressBar = bar
  local summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  summary:SetJustifyH("LEFT")
  summary:SetTextColor(K.RGB("muted"))
  f.summary = summary

  local warning = CreateFrame("Frame", nil, f)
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

  local panel = K.Panel(f)
  f.panel = panel
  local scroll, list = K.CreateScroll(panel)
  scroll:SetPoint("TOPLEFT", 8, -8)
  scroll:SetPoint("BOTTOMRIGHT", -28, 8)
  list:SetWidth(DQA.MainWindow.WIDTH - 80)
  f.list, f.scroll = list, scroll
  f.stepList = K.NewList(list, { subIndent = 36 })
  f.lines = f.stepList.lines

  local cb = K.CheckButton(f, "Include quests for other dungeons on the way", function(self)
    DQA.settings.routeOthers = self:GetChecked() and true or false
    Route:Recalculate()
  end, "Include quests for other dungeons on the way", OTHERS_TIP)
  cb:SetPoint("BOTTOMLEFT", 0, 0)
  f.others = cb

  local grouped = K.CheckButton(f, "Group by region", function(self)
    DQA.settings.routeGrouped = self:GetChecked() and true or false
    RP.scrollPending = true
    RP:Refresh()
  end, "Group by region", "Group the steps into foldable regions (stages). Off: one flat list of all steps.")
  grouped:SetPoint("BOTTOMLEFT", 440, 0)
  f.grouped = grouped

  -- Empty state
  local empty = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  empty:SetPoint("CENTER", 0, 30)
  empty:SetText("No route yet. Pick a dungeon in the Dungeons tab and click Plan route.")
  f.empty = empty
  local go = K.Button(f, "Go to Dungeons", 140, 24, function() DQA.MainWindow:Select("dungeons") end,
    "Go to Dungeons", "Open the Dungeons tab to choose a dungeon.")
  go:SetPoint("TOP", empty, "BOTTOM", 0, -12)
  f.goBtn = go
  f.routeWidgets = { title, endBtn, recalc, foldAll, progress, bar, summary, panel, cb, grouped }
end

-- A stage is open unless it was folded by a click (or by "Collapse all").
local function IsOpen(k)
  return RP.open[k] ~= false
end

-- Expand all stages, or collapse all but the current one when any other stage is open.
function RP:ToggleAll()
  local route = DQA.Route.route
  if not route then return end
  local stages = RP.Stages(route, DQA.Planner:CurrentIndex(route))
  local collapse = self.anyOpen
  for k, st in ipairs(stages) do
    self.open[k] = (not collapse) or (st.current == true)
  end
  self:Refresh()
end

-- Header block (banner, progress, summary) and the step panel below it.
local function Layout(f, warnings)
  local K = DQA.UIKit
  local y = -30
  f.progress:ClearAllPoints()
  f.progress:SetPoint("TOPLEFT", 4, y)
  f.progressBar:ClearAllPoints()
  f.progressBar:SetPoint("TOPLEFT", 4, y - 18)
  f.progressBar:SetPoint("RIGHT", -4, 0)
  f.summary:ClearAllPoints()
  f.summary:SetPoint("TOPLEFT", 4, y - 32)
  y = y - 50
  if #warnings > 0 then
    local lines = {}
    for _, w in ipairs(warnings) do lines[#lines + 1] = K.Tex(K.ICON.warning, 14) .. " " .. w end
    f.warning.text:SetText(table.concat(lines, "\n"))
    local h = math.max(8 + 16 * #warnings, (f.warning.text:GetStringHeight() or 0) + 10)
    f.warning:ClearAllPoints()
    f.warning:SetPoint("TOPLEFT", 0, y)
    f.warning:SetPoint("RIGHT", 0, 0)
    f.warning:SetHeight(h)
    f.warning:Show()
    y = y - h - 6
  else
    f.warning.text:SetText("")
    f.warning:Hide()
  end
  f.panel:ClearAllPoints()
  f.panel:SetPoint("TOPLEFT", 0, y)
  f.panel:SetPoint("BOTTOMRIGHT", 0, 30)
end

local SKIPPABLE = { pickup = true, objective = true, handin = true, run = true }

local function StepLine(list, route, i, current)
  local K, DB, Route = DQA.UIKit, DQA.Database, DQA.Route
  local s = route.steps[i]
  local mark, color
  if s.done then
    mark, color = Route.CHECK, K.Hex("completed")
  elseif i == current then
    mark, color = Route.CURRENT .. Route:StepIconOf(s), "|cffffffff"
  else
    mark, color = Route:StepIconOf(s), "|cffe6e6e6"
  end
  local tag = ""
  if s.owner and s.owner ~= route.area then tag = "  " .. K.Paint("muted", "[" .. DB:GetDungeonName(s.owner) .. "]") end
  local sub = s.sub
  if s.done and sub and sub ~= "" then sub = K.Paint("completed", sub) end
  local skip, tipText
  if s.qid and SKIPPABLE[s.kind] and not s.done then
    local qid = s.qid
    skip = function() Route:Skip(qid, true) end
    tipText = "Right-click: skip " .. DB:GetQuestName(qid) .. " on this route (and the steps that need it). " ..
      "Notes > Skipped adds it back."
  end
  local line = list:Add(34, string.format("%s %s%d  %s|r%s", mark, color, i, s.text or "", tag), {
    sub = sub, pin = (not s.done) and s.pos or nil, pinLabel = s.text, band = i == current, indent = 12,
    onRightClick = skip, tooltipTitle = skip and (s.text or "") or nil, tooltipText = tipText,
  })
  if s.hint and not s.done then
    list:Add(20, Route:HintIcon(s.hint) .. " " .. K.Paint("muted", RP.HintText(s.hint)), { indent = 34,
      font = "GameFontHighlightSmall", tooltipTitle = "Optional shortcut",
      tooltipText = "Faster than the route: " .. s.hint.text .. ". The route does not need it. " ..
        "Turn these hints off in Options." })
  end
  return line
end

-- "Optional: Teleport to Orgrimmar (saves about 4 min)"
function RP.HintText(hint)
  local m = math.max(1, math.floor((hint.saves or 0) / 60 + 0.5))
  return "Optional: " .. hint.text .. " (saves about " .. m .. " min)"
end

function RP:Refresh()
  local f = self.frame
  if not f then return end
  local K, DB, S, Route = DQA.UIKit, DQA.Database, DQA.settings, DQA.Route
  local route = Route.route
  for _, w in ipairs(f.routeWidgets) do w:SetShown(route ~= nil) end
  f.empty:SetShown(route == nil)
  f.goBtn:SetShown(route == nil)
  if not route then
    f.warning:Hide()
    return
  end
  if route ~= self.shownRoute then
    self.shownRoute, self.open, self.scrollPending = route, {}, true
  end
  local current = DQA.Planner:CurrentIndex(route)
  local stages = RP.Stages(route, current)

  f.title:SetText(Route:Title(route))
  f.others:SetChecked(S.routeOthers and true or false)
  f.others:SetEnabled(not route.turnIn)
  f.others.tooltipText = route.turnIn and TURNIN_OTHERS_TIP or OTHERS_TIP
  Layout(f, route.warnings or {})

  local total, done = #route.steps, 0
  for _, s in ipairs(route.steps) do if s.done then done = done + 1 end end
  local stageNo
  for k, st in ipairs(stages) do if st.current then stageNo = k end end
  local grouped = S.routeGrouped ~= false
  f.grouped:SetChecked(grouped)
  f.foldAll:SetShown(grouped)
  local progress = Route:ProgressText(route, current)
  if grouped and stageNo then progress = "Stage " .. stageNo .. " of " .. #stages .. K.DOT .. progress end
  f.progress:SetText(progress)
  K.SetProgress(f.progressBar, done, total, current and "accepted" or "ready")

  local quests = 0
  for _, s in ipairs(route.steps) do if s.kind == "pickup" then quests = quests + 1 end end
  local text = string.format("~%d stops \194\183 %d quests", total, quests)
  if route.seconds and route.seconds < 24 * 3600 then text = text .. string.format(" \194\183 ~%d min travel", math.ceil(route.seconds / 60)) end
  local extras = {}
  for area, n in pairs(route.extra or {}) do extras[#extras + 1] = { area = area, n = n } end
  table.sort(extras, function(a, b) return a.area < b.area end)
  for _, e in ipairs(extras) do text = text .. string.format(" (+%d %s)", e.n, DB:GetDungeonName(e.area)) end
  f.summary:SetText(text)

  local list = f.stepList
  for _, l in ipairs(list.lines) do l.stage = nil end
  list:Begin()
  local currentTop
  self.anyOpen = false
  for k, st in ipairs(stages) do
    if not st.current and IsOpen(k) then self.anyOpen = true end
  end
  f.foldAll:SetText(self.anyOpen and "Collapse all" or "Expand all")
  self.stageCount = #stages
  f.foldAll:SetEnabled(#stages > 1)
  if not grouped then
    -- flat list: every step in route order, no region headers
    for i = 1, #route.steps do
      local line = StepLine(list, route, i, current)
      if i == current then currentTop = line.top end
    end
    stages = {}
  end
  for k, st in ipairs(stages) do
    local open = IsOpen(k)
    local label
    if st.done then
      label = K.Paint("completed", st.title .. (st.summary ~= "" and (" - " .. st.summary) or ""))
    elseif open then
      label = K.Paint("header", st.title)
    else
      label = K.Paint("text", st.title) .. (st.summary ~= "" and K.Paint("muted", " - " .. st.summary) or "")
    end
    list:Space(list.n > 0 and 2 or 0)
    local stageIndex, isOpen = k, open
    local h = list:Add(24, K.Tex(isOpen and K.ICON.minus or K.ICON.plus, 14) .. " " .. label, {
      onClick = function()
        RP.open[stageIndex] = not isOpen
        RP:Refresh()
      end,
      tooltipTitle = st.title, tooltipText = isOpen and "Click to fold this stage." or "Click to show its steps.",
    })
    h.stage = k
    if open then
      for _, i in ipairs(st.steps) do
        local line = StepLine(list, route, i, current)
        if i == current then currentTop = line.top end
      end
    end
  end

  -- Notes: skipped / picked up inside / blocked / no position / unreachable (collapsed by default)
  local skipped = route.skipped or {}
  local inside = route.inside or {}
  local elsewhere = route.elsewhere or {}
  local notWorth = route.notWorth or {}
  local notes = #skipped + #inside + #route.blocked + #route.noPos + #route.unreachable + #notWorth
  -- ready quests too far off a turn-in route: always visible, never folded away (they were being forgotten)
  if #elsewhere > 0 then
    list:Space(6)
    list:Header("Also ready to turn in (" .. #elsewhere .. ", off this route)", { color = "ready" })
    for _, e in ipairs(elsewhere) do
      list:Add(34, DB:GetQuestName(e.qid), { sub = e.sub, indent = 12, pin = e.pos, pinLabel = DB:GetQuestName(e.qid),
        tooltipTitle = DB:GetQuestName(e.qid),
        tooltipText = "Ready to turn in, but more than 3 minutes off this route. Pin it, or plan its own turn-in " ..
          "route from the Dungeons tab." })
    end
  end
  if notes > 0 then
    list:Space(6)
    list:Header("Notes (" .. notes .. ")", { collapsed = not self.notesOpen, onToggle = function()
      RP.notesOpen = not RP.notesOpen
      RP:Refresh()
    end })
    if self.notesOpen then
      if #skipped > 0 then
        list:Header("Skipped", { color = "muted", indent = 12, height = 22 })
        for _, q in ipairs(skipped) do
          local qid = q
          list:Add(22, DB:GetQuestName(qid), { indent = 20,
            onClick = function() Route:Skip(qid, false) end,
            tooltipTitle = DB:GetQuestName(qid), tooltipText = "Click to add this quest back to the route." })
        end
      end
      if #notWorth > 0 then
        list:Header("Left out: not worth the effort", { color = "muted", indent = 12, height = 22 })
        for _, q in ipairs(notWorth) do
          list:Add(34, DB:GetQuestName(q), { sub = DB:NotWorth(q), indent = 20, tooltipTitle = DB:GetQuestName(q),
            tooltipText = "Not worth it: " .. (DB:NotWorth(q) or "") .. "\nTurn off Options > Route > " ..
              "\"Leave out quests not worth the effort\" to route it anyway." })
        end
      end
      if #inside > 0 then
        list:Header("Picked up inside the dungeon", { color = "muted", indent = 12, height = 22 })
        for _, q in ipairs(inside) do
          list:Add(22, DB:GetQuestName(q), { indent = 20, tooltipTitle = DB:GetQuestName(q),
            tooltipText = "The quest giver is inside the dungeon: pick it up during the run." })
        end
      end
      if #route.blocked > 0 then
        list:Header("Blocked", { color = "blocked", indent = 12, height = 22 })
        for _, b in ipairs(route.blocked) do list:Add(34, DB:GetQuestName(b.qid), { sub = b.reason, indent = 20 }) end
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
  if self.scrollPending and currentTop then
    self.scrollPending = nil
    K.ScrollTo(f.scroll, currentTop - 40)
  end
end

function RP:Show()
  DQA.MainWindow:Show("route")
end

function RP:IsShown()
  return DQA.MainWindow:IsShown() and DQA.MainWindow.current == "route"
end

function RP:OnInitialize()
  DQA.Route:OnChange(function(_, _, changed)
    if changed then RP.scrollPending = true end
    DQA.MainWindow:Refresh("route")
  end)
  DQA.QuestTracker:OnChange(function() DQA.MainWindow:Refresh("route") end)
end

DQA.MainWindow:AddPage("route", "Route", RP)
