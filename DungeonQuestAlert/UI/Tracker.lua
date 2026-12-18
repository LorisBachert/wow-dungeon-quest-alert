--[[
  DungeonQuestAlert - UI/Tracker.lua
  The one on-screen tracker: frameless outlined text like WoW's quest tracker. A faint backdrop, dragging and
  the close button appear on mouse-over only.

    The Deadmines - 1 of 3 ready          (checklist: inside a dungeon; ready quests are not listed)
    (skull) Kill Edwin VanCleef, loot Head of VanCleef
        for The Defias Brotherhood
    Collect Red Silk Bandana (4/10)
        for Red Silk Bandanas
    Loot Edwin VanCleef - starts The Unsent Letter
    Kill High Inquisitor Whitemane · Cathedral     (3.7.0: wing, Data/WingData.lua)
    Turn in Seed of Life to ...                     (3.7.0: a ready quest handed in inside)
    Party: Mara can pick up X - you have it: share it   (3.7.0: automatic party check)
  A skull button left of the close button (checklist mode, when there are bosses to mark) carries the secure
  "Mark quest bosses" overlay (Marker.bossButton, Marker:Sync).

    The Deadmines - step 3 of 9           (route)
    (icon) Pick up Red Silk Bandanas
        Sentinel Hill, Westfall - 120 m north

  Modes, first that applies: checklist (inside a dungeon with quests of it in the log, settings.checklist on,
  not closed for this instance), route (a route is active), else hidden.
  Click: checklist -> Dungeons tab on that dungeon; route -> Route tab (shift-click / right-click: the current
  step on the world map). Close: checklist -> hidden until the
  next instance entry (/dqa checklist shows it again), falling through to the route; route -> ends the route.
  It is a child of UIParent with no OnHide handler: Alt-Z and cinematics hide it without side effects.
]]

local _, ns = ...
local DQA = ns
local T = DQA:RegisterModule("Tracker", {})

T.WIDTH, T.MAX_LINES = 300, 8
-- Marks an open objective whose item a boss drops (the boss is named in the tooltip). In-game check.
T.BOSS_ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:0|t"
T.TITLE_SIZE, T.BODY_SIZE, T.LINE_SPACING, T.PAD = 15, 13, 4, 8
T.DEFAULT_POS = { point = "TOP", relPoint = "TOP", x = 0, y = -180 }
-- Font choices (Options > Tracker, settings.trackerFont). "default" keeps the template's font file, which the
-- client localizes (e.g. Cyrillic / CJK clients); the others are the game's built-in Latin fonts.
T.FONTS = {
  { key = "default",  label = "Default" },
  { key = "arial",    label = "Arial Narrow", file = "Fonts\\ARIALN.TTF" },
  { key = "friz",     label = "Friz Quadrata", file = "Fonts\\FRIZQT__.TTF" },
  { key = "morpheus", label = "Morpheus", file = "Fonts\\MORPHEUS.TTF" },
  { key = "skurri",   label = "Skurri", file = "Fonts\\SKURRI.TTF" },
}
-- Body text sizes (settings.trackerFontSize); the title is TITLE_SIZE - BODY_SIZE (2) points larger.
T.FONT_SIZES = { 10, 11, 12, 13, 14, 15, 16, 18, 20 }

function T.FontInfo(key)
  for _, f in ipairs(T.FONTS) do
    if f.key == key then return f end
  end
  return T.FONTS[1]
end

-- body size, title size from the settings (invalid values -> defaults)
function T:FontSizes()
  local s = DQA.settings and DQA.settings.trackerFontSize
  if not tContains(self.FONT_SIZES, s) then s = self.BODY_SIZE end
  return s, s + (self.TITLE_SIZE - self.BODY_SIZE)
end

-- Outlined font at a fixed size: the chosen font file, else the template's (remembered on first use).
local function Outline(fs, size)
  if not (fs.GetFont and fs.SetFont) then return end
  if not fs.dqaBaseFont then fs.dqaBaseFont = fs:GetFont() end
  local file = T.FontInfo(DQA.settings and DQA.settings.trackerFont).file or fs.dqaBaseFont
  if not file then return end
  -- SetFont fails (returns false) for a missing file: fall back to the template's font
  local ok, set = pcall(fs.SetFont, fs, file, size, "OUTLINE")
  if (not ok or set == false) and file ~= fs.dqaBaseFont and fs.dqaBaseFont then
    pcall(fs.SetFont, fs, fs.dqaBaseFont, size, "OUTLINE")
  end
end

-- Applies the font settings to the tracker (Options) and resizes it.
function T:ApplyFont()
  local f = self.frame
  if not f then return end
  local body, title = self:FontSizes()
  Outline(f.title, title)
  Outline(f.body, body)
  self:Refresh()
end

-- Inside a dungeon with something to show -> its checklist data, else nil.
function T:Checklist()
  local DC, S = DQA.DungeonChecklist, DQA.settings
  local area = DC.area
  if not area then return nil end
  -- loot reminders have their own popup (UI/LootPopup.lua)
  if not S.checklist or DC.closed then return nil end
  local c = DC:Collect(area)
  if #c.quests == 0 and #(c.starters or {}) == 0 and #self:PartyHints(area) == 0 then return nil end
  return area, c
end

function T:Mode()
  if self:Checklist() then return "checklist" end
  if DQA.Route.route then return "route" end
  return nil
end

-- Party check hints for this dungeon (PartyCheck:Hints), e.g. "Mara can pick up X - you have it: share it".
function T:PartyHints(area)
  local PC = DQA.PartyCheck
  return (PC and area and DQA.settings.checklist) and PC:Hints(area) or {}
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
    -- action first: one imperative line per open objective (done ones leave), the quest it is for below in
    -- grey; completed quests (ready to turn in) leave the list, the title still counts them
    for _, q in ipairs(c.quests) do
      if not q.ready then
        local any = false
        for _, o in ipairs(q.objectives) do
          if not o.done then
            any = true
            lines[#lines + 1] = (o.boss and (self.BOSS_ICON .. " ") or "") .. (o.action or o.text or "") ..
              (o.wing and K.Paint("muted", K.DOT .. o.wing) or "")
          end
        end
        -- where (outside the instance?) and what to do (Data/QuestNotes.lua)
        local w = DB.WHERE_TEXT[DB:Where(q.qid)]
        local note = DB:GetNote(q.qid)
        if any then
          lines[#lines + 1] = "    " .. K.Paint("muted", "for " .. q.title .. (w and (K.DOT .. w) or ""))
        else
          lines[#lines + 1] = K.Paint("accepted", q.title) .. (w and K.Paint("muted", K.DOT .. w) or "")
        end
        if note and note.tip and DQA.settings.checklistTips ~= false then
          lines[#lines + 1] = "    " .. K.Paint("muted", note.tip)
        end
      end
    end
    -- ready quests handed in to an NPC inside this dungeon
    local here = 0
    for _, q in ipairs(c.quests) do
      if q.ready and q.turnInHere then
        here = here + 1
        local names = {}
        for i = 1, math.min(#q.turnInHere, 2) do
          names[i] = DB:GetGiverName(q.turnInHere[i].kind, q.turnInHere[i].id)
        end
        local prep = q.turnInHere[1].kind == "object" and " at " or " to "
        lines[#lines + 1] = K.Paint("ready", "Turn in " .. q.title .. prep .. table.concat(names, " or ") .. " - in here")
      end
    end
    for _, st in ipairs(c.starters or {}) do lines[#lines + 1] = self:StarterLine(st) end
    for _, h in ipairs(self:PartyHints(area)) do lines[#lines + 1] = K.Paint("muted", "Party: ") .. h end
    -- no cap: the tracker grows to fit every open quest and objective
    if c.allReady and here < #c.quests then
      -- the "Dungeon done" advice (DungeonChecklist:CheckDone), no re-planning here
      local a = DQA.DungeonChecklist.advice
      local text = "All done - leave the dungeon to turn in"
      if a and a.best == "leave" then
        text = "All done - leaving the group is " .. DQA.DonePopup.Format(a.walk - a.leave) .. " faster"
      elseif a and a.walk then
        text = "All done - walk out to turn in"
      end
      lines[#lines + 1] = K.Paint("ready", text)
    end
    if #c.quests == 0 then return DB:GetDungeonName(area), lines end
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
  local lines = { Route:StepIconOf(step) .. " " .. (step.text or "") }
  local where = step.sub or ""
  local pos = DQA.NPCScanner:GetPlayerWorldPosition()
  if pos and step.pos and step.pos.continent == pos.continent then
    local d = DQA.Utils.Distance(pos.x, pos.y, step.pos.x, step.pos.y)
    local dist = K.ShortDistance(d, DQA.Utils.Direction(pos.x, pos.y, step.pos.x, step.pos.y))
    where = where ~= "" and (where .. K.DOT .. dist) or dist
  end
  if where ~= "" then lines[#lines + 1] = "    " .. K.Paint("muted", where) end
  if step.hint then
    lines[#lines + 1] = "    " .. Route:HintIcon(step.hint) .. " " .. K.Paint("muted", DQA.RoutePage.HintText(step.hint))
  end
  local head = route.turnIn and "Turn in - " or (Route:ShortName(route) .. " - step ")
  return head .. current .. " of " .. #route.steps, Cap(lines, self.MAX_LINES)
end

-- "Loot Edwin VanCleef - starts The Unsent Letter" / "Talk to Zaetar's Spirit - starts Seed of Life".
function T:StarterLine(st)
  local DB, names = DQA.Database, {}
  for i = 1, math.min(#st.npcs, 2) do names[#names + 1] = DB:GetGiverName("npc", st.npcs[i]) end
  local who = table.concat(names, " or ")
  return DQA.UIKit.Paint("available", (st.talk and "Talk to " or "Loot ") .. who .. " - starts " .. st.title)
end

-- Tooltip lines for the checklist's boss drops: "Head of VanCleef: Edwin VanCleef".
function T:BossHints()
  local out = {}
  local area, c = self:Checklist()
  if not area then return out end
  for _, q in ipairs(c.quests) do
    if not q.ready then
      for _, o in ipairs(q.objectives) do
        if not o.done and o.droppers then
          out[#out + 1] = (DQA.DungeonChecklist:ItemName(o.loot[1]) or "Quest item") .. ": " .. o.droppers
        end
      end
    end
  end
  return out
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
  f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  f:SetScript("OnDragStart", function(self)
    self.dragging, self.moving = true, true
    self:StartMoving()
    DQA.Marker:Sync()
  end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self.moving = nil
    DQA.Marker:Sync()
    local point, _, relPoint, x, y = self:GetPoint()
    if point then DQA.settings.trackerPos = { point = point, relPoint = relPoint, x = x, y = y } end
  end)
  f:SetScript("OnMouseDown", function(self) self.dragging = nil end)
  -- a drag ends with a click on some clients: ignore the click that ends a drag
  f:SetScript("OnClick", function(self, button)
    if self.dragging then self.dragging = nil return end
    T:OnClick(button)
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

  -- slot for the secure "Mark quest bosses" overlay (Marker.bossButton); tells why when marking is blocked
  local mark = CreateFrame("Button", nil, f)
  mark:SetSize(16, 16)
  mark:SetPoint("TOPRIGHT", -24, -4)
  local icon = mark:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
  K.SetTooltip(mark, "Mark quest bosses", function()
    return DQA.Marker:Blocked() or "Put raid target icons over the bosses your open quests need."
  end)
  mark:Hide()
  f.mark = mark
  DQA.Marker:CreateBossButton()

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", self.PAD, -self.PAD)
  title:SetPoint("RIGHT", -44, 0)
  title:SetJustifyH("LEFT")
  title:SetTextColor(K.RGB("header"))
  local bodySize, titleSize = self:FontSizes()
  Outline(title, titleSize)
  f.title = title
  local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  body:SetWidth(self.WIDTH - 2 * self.PAD)
  body:SetJustifyH("LEFT")
  Outline(body, bodySize)
  if body.SetSpacing then body:SetSpacing(self.LINE_SPACING) end
  f.body = body

  f:SetScript("OnEnter", function(self)
    SetHover(self, true)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Dungeon Quests")
    if T:Mode() == "checklist" then
      local hints = T:BossHints()
      if #hints > 0 then
        GameTooltip:AddLine(T.BOSS_ICON .. " Dropped by a boss:", 1, 0.82, 0)
        for _, h in ipairs(hints) do GameTooltip:AddLine(h, 1, 1, 1) end
      end
      GameTooltip:AddLine("Click to show this dungeon's quests.", 1, 1, 1)
    else
      GameTooltip:AddLine("Click to open the route.", 1, 1, 1)
      GameTooltip:AddLine("Shift-click or right-click to show the current step on the map.", 1, 1, 1)
    end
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

-- button: "LeftButton" / "RightButton". Route mode: shift-click or right-click shows the current step on the map.
function T:OnClick(button)
  local mode = self:Mode()
  local mapClick = button == "RightButton" or (IsShiftKeyDown and IsShiftKeyDown())
  if mode == "checklist" then
    if button ~= "RightButton" then DQA.MainWindow:Show("dungeons", DQA.DungeonChecklist.area) end
  elseif mode == "route" and mapClick then
    DQA.Route:ShowCurrentOnMap()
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
    DQA.Marker:Sync()
    return
  end
  local f = self:Create()
  f.mark:SetShown(self:Mode() == "checklist" and #DQA.Marker:BossTargets() > 0)
  f.title:SetText(title)
  f.body:SetText(table.concat(lines, "\n"))
  f:SetHeight(math.max(34, (f.title:GetStringHeight() or 15) + (f.body:GetStringHeight() or 13) + 6
    + 2 * self.PAD))
  f:Show()
  DQA.Marker:Sync()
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
  if DQA.PartyCheck then DQA.PartyCheck:OnChange(function() T:Refresh() end) end
end
