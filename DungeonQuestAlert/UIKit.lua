--[[
  DungeonQuestAlert - UIKit.lua
  Shared UI building blocks for the Overview, Route, Options and popup windows:
  colour palette, windows/panels/scroll frames, tooltips, (icon) buttons, progress bars and a
  pooled list of text lines (with optional map pin button and collapsible section headers).
  No Unicode glyphs: WoW's default fonts lack them, so icons are inline textures (|T...|t).
]]

local _, ns = ...
local DQA = ns
local UIKit = DQA:RegisterModule("UIKit", {})

------------------------------------------------------------------------
-- Palette (one meaning per colour, used by every window)
------------------------------------------------------------------------

UIKit.COLOR = {
  available = { 0.25, 0.85, 0.25 },   -- quest to pick up
  accepted  = { 0.40, 0.75, 1.00 },   -- in your quest log
  ready     = { 0.45, 1.00, 0.45 },   -- objectives complete, ready to turn in
  completed = { 0.55, 0.55, 0.55 },   -- done
  blocked   = { 1.00, 0.45, 0.45 },   -- locked / blocked / unreachable
  header    = { 1.00, 0.82, 0.00 },   -- section headers
  warning   = { 1.00, 0.86, 0.25 },
  muted     = { 0.65, 0.65, 0.65 },   -- secondary text
  text      = { 1.00, 1.00, 1.00 },
}

-- Quest status (QuestTracker.STATUS) -> palette name.
UIKit.STATUS_COLOR = { AVAILABLE = "available", ACCEPTED = "accepted", COMPLETED = "completed", EXCLUSIVE = "completed" }

UIKit.DOT = " \194\183 "   -- Latin-1 middle dot, present in the default fonts

function UIKit.Hex(name)
  local c = UIKit.COLOR[name] or UIKit.COLOR.text
  return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

function UIKit.Paint(name, text)
  return UIKit.Hex(name) .. tostring(text) .. "|r"
end

function UIKit.RGB(name)
  local c = UIKit.COLOR[name] or UIKit.COLOR.text
  return c[1], c[2], c[3]
end

------------------------------------------------------------------------
-- Textures (all exist in the Classic Era client unless marked "in-game check")
------------------------------------------------------------------------

UIKit.ICON = {
  pin      = "Interface\\Icons\\INV_Misc_Map_01",          -- vanilla item icon (map); in-game check
  plus     = "Interface\\Buttons\\UI-PlusButton-Up",       -- quest log expand button
  minus    = "Interface\\Buttons\\UI-MinusButton-Up",      -- quest log collapse button
  bar      = "Interface\\TargetingFrame\\UI-StatusBar",
  check    = "Interface\\Buttons\\UI-CheckBox-Check",
  current  = "Interface\\ChatFrame\\ChatFrameExpandArrow",
  warning  = "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew",   -- StaticPopup alert icon; in-game check
  hilight  = "Interface\\Buttons\\ButtonHilight-Square",
}

-- Inline texture for text: |Tpath:size|t
function UIKit.Tex(path, size)
  return "|T" .. path .. ":" .. (size or 14) .. "|t"
end

-- Inline texture for a 64x64 spell/item icon with its border trimmed.
function UIKit.IconTex(path, size)
  size = size or 14
  return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t", path, size, size)
end

-- Short distance text: "110 m north-east" (yards in, meters out).
function UIKit.ShortDistance(yards, dir)
  if not yards then return nil end
  if yards < 5 then return "here" end
  local text = (math.floor(DQA.Utils.YardsToMeters(yards) / 5 + 0.5) * 5) .. " m"
  if dir then text = text .. " " .. dir end
  return text
end

------------------------------------------------------------------------
-- Tooltips
------------------------------------------------------------------------

-- title/text may be strings, functions (frame) -> value, or text may be a list of lines.
function UIKit.ShowTooltip(frame)
  local title, text = frame.tooltipTitle, frame.tooltipText
  if type(title) == "function" then title = title(frame) end
  if type(text) == "function" then text = text(frame) end
  if not title and not text then return end
  GameTooltip:SetOwner(frame, frame.tooltipAnchor or "ANCHOR_RIGHT")
  GameTooltip:SetText(title or "")
  if type(text) == "table" then
    for _, line in ipairs(text) do GameTooltip:AddLine(line, 1, 1, 1, true) end
  elseif text then
    GameTooltip:AddLine(text, 1, 1, 1, true)
  end
  GameTooltip:Show()
end

function UIKit.SetTooltip(frame, title, text, anchor)
  frame.tooltipTitle, frame.tooltipText, frame.tooltipAnchor = title, text, anchor
  -- Disabled buttons should still explain why they are disabled.
  if frame.SetMotionScriptsWhileDisabled then frame:SetMotionScriptsWhileDisabled(true) end
  frame:SetScript("OnEnter", UIKit.ShowTooltip)
  frame:SetScript("OnLeave", GameTooltip_Hide)
end

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------

-- Movable, closable (Escape) standard window.
function UIKit.Window(name, title, width, height, strata)
  local f = CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset")
  f:SetSize(width, height)
  f:SetPoint("CENTER")
  f:SetFrameStrata(strata or "HIGH")
  f:SetToplevel(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:Hide()
  tinsert(UISpecialFrames, name)
  if f.TitleText then f.TitleText:SetText(title) end
  return f
end

function UIKit.Panel(parent)
  local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  p:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  p:SetBackdropColor(0.04, 0.04, 0.05, 0.85)
  p:SetBackdropBorderColor(0.5, 0.45, 0.35, 0.9)
  return p
end

-- Small movable tracker frame (mini route tracker, dungeon checklist): panel backdrop, left-drag moves it,
-- position saved in DQA.settings[posKey] = { point, relPoint, x, y } (default: defaultPoint, same order).
-- frame.dragging is true from drag start until the next mouse down: callers ignore the click ending a drag.
-- frame.close is a standard close button; the caller sets its OnClick and tooltip. Starts hidden.
function UIKit.TrackerFrame(name, width, posKey, defaultPoint)
  local m = CreateFrame("Button", name, UIParent, "BackdropTemplate")
  m:SetSize(width, 44)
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
  local p = DQA.settings and DQA.settings[posKey]
  m:ClearAllPoints()
  if type(p) == "table" and p.point then
    m:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
  else
    m:SetPoint(defaultPoint[1], UIParent, defaultPoint[2], defaultPoint[3], defaultPoint[4])
  end
  m:RegisterForDrag("LeftButton")
  m:RegisterForClicks("LeftButtonUp")
  m:SetScript("OnDragStart", function(self) self.dragging = true; self:StartMoving() end)
  m:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    if point then DQA.settings[posKey] = { point = point, relPoint = relPoint, x = x, y = y } end
  end)
  m:SetScript("OnMouseDown", function(self) self.dragging = nil end)

  local close = CreateFrame("Button", nil, m, "UIPanelCloseButton")
  close:SetSize(20, 20)
  close:SetPoint("TOPRIGHT", -2, -2)
  m.close = close
  m:Hide()
  return m
end

-- Tab strip: flat buttons in a row. defs = { { key, title, tip } }. onSelect(key) on click.
-- Returns the tab buttons (button.key); UIKit.SelectTab(tabs, key) marks the active one.
function UIKit.Tabs(parent, defs, onSelect)
  local tabs, prev = {}, nil
  for i, d in ipairs(defs) do
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(96, 24)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 12, -28) end
    if b.SetBackdrop then
      b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    end
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("CENTER")
    b:SetFontString(fs)
    b:SetText(d[2])
    b.key = d[1]
    b:SetScript("OnClick", function() onSelect(d[1]) end)
    UIKit.SetTooltip(b, d[2], d[3])
    tabs[i], prev = b, b
  end
  return tabs
end

function UIKit.SelectTab(tabs, key)
  for _, b in ipairs(tabs) do
    local on = b.key == key
    if b.SetBackdropColor then
      if on then b:SetBackdropColor(0.23, 0.18, 0.11, 0.95) else b:SetBackdropColor(0.10, 0.08, 0.06, 0.85) end
      b:SetBackdropBorderColor(on and 0.85 or 0.45, on and 0.70 or 0.38, on and 0.30 or 0.25, 1)
    end
    local fs = b.GetFontString and b:GetFontString()
    if fs and fs.SetTextColor then fs:SetTextColor(UIKit.RGB(on and "header" or "muted")) end
    b.selected = on
  end
end

function UIKit.CreateScroll(parent)
  local ok, scroll = pcall(CreateFrame, "ScrollFrame", nil, parent, "ScrollFrameTemplate")
  if not ok then scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate") end
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(1, 1)
  scroll:SetScrollChild(content)
  return scroll, content
end

-- Scrolls so that content offset y is near the top. The scroll range is only known after layout,
-- so it is applied now and once more on the next frame.
function UIKit.ScrollTo(scroll, y)
  local function apply()
    local range = (scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange()) or 0
    scroll:SetVerticalScroll(math.max(0, math.min(range, y or 0)))
  end
  apply()
  if C_Timer and C_Timer.After then C_Timer.After(0, apply) end
end

function UIKit.Button(parent, text, width, height, onClick, tipTitle, tipText)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, height or 22)
  b:SetText(text)
  if onClick then b:SetScript("OnClick", onClick) end
  if tipTitle or tipText then UIKit.SetTooltip(b, tipTitle or text, tipText) end
  return b
end

-- Square icon button. fallbackText is shown when the client rejects the texture path.
function UIKit.IconButton(parent, texture, size, onClick, tipTitle, tipText, fallbackText)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size, size)
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  local ok = icon:SetTexture(texture)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.icon = icon
  if ok == false and fallbackText then
    icon:Hide()
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER")
    fs:SetText(fallbackText)
    b:SetWidth(math.max(size, 28))
  end
  b:SetHighlightTexture(UIKit.ICON.hilight, "ADD")
  -- Disabled: grey, dimmed icon.
  b:SetScript("OnDisable", function(self) self.icon:SetDesaturated(true); self.icon:SetAlpha(0.45) end)
  b:SetScript("OnEnable", function(self) self.icon:SetDesaturated(false); self.icon:SetAlpha(1) end)
  if onClick then b:SetScript("OnClick", onClick) end
  if tipTitle or tipText then UIKit.SetTooltip(b, tipTitle, tipText) end
  return b
end

-- Map pin icon button; set button.entry (a position with mapID/mapX/mapY) and button.label.
function UIKit.PinButton(parent, size)
  return UIKit.IconButton(parent, UIKit.ICON.pin, size or 18, function(self)
    DQA.Utils.SetWaypoint(self.entry, self.label)
  end, "Map pin", "Place a map pin on this location and track it.", "Pin")
end

function UIKit.CheckButton(parent, label, onClick, tipTitle, tipText, font)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  local text = cb.Text or cb.text
  if not text then
    text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb.Text = text
  end
  text:SetFontObject(font or "GameFontHighlight")
  text:SetText(label)
  if onClick then cb:SetScript("OnClick", onClick) end
  UIKit.SetTooltip(cb, tipTitle or label, tipText)
  return cb
end

function UIKit.ProgressBar(parent, height)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetHeight(height or 6)
  bar:SetStatusBarTexture(UIKit.ICON.bar)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(1, 1, 1, 0.08)
  bar.bg = bg
  return bar
end

function UIKit.SetProgress(bar, done, total, colorName)
  bar.done, bar.total = done, total
  bar:SetMinMaxValues(0, math.max(total or 0, 1))
  bar:SetValue(done or 0)
  bar:SetStatusBarColor(UIKit.RGB(colorName or "available"))
end

-- Thin horizontal divider.
function UIKit.Divider(parent)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetHeight(1)
  t:SetColorTexture(1, 0.82, 0, 0.25)
  return t
end

------------------------------------------------------------------------
-- Pooled line list
-- list:Begin(); list:Add(...) / list:Header(...); list:Finish()
-- list.lines is the pool (lines keep .title, .sub, .pin, .bg); unused lines are hidden.
------------------------------------------------------------------------

local List = {}
List.__index = List

-- opts: pinSize (default 18), subIndent (default 0)
function UIKit.NewList(content, opts)
  opts = opts or {}
  return setmetatable({ content = content, lines = {}, n = 0, y = 0,
    pinSize = opts.pinSize or 18, subIndent = opts.subIndent or 0 }, List)
end

function List:Begin()
  self.n, self.y = 0, 0
end

local function LineOnClick(self)
  if self.onClick then self.onClick(self) end
end

function List:GetLine(i)
  local line = self.lines[i]
  if line then return line end
  line = CreateFrame("Button", nil, self.content)
  line:RegisterForClicks("LeftButtonUp")
  line.bg = line:CreateTexture(nil, "BACKGROUND")
  line.bg:SetAllPoints()
  line.bg:SetColorTexture(1, 0.82, 0, 0.14)
  line.bg:Hide()
  line.title = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  line.title:SetPoint("TOPLEFT", 4, -3)
  line.title:SetPoint("RIGHT", -(self.pinSize + 10), 0)
  line.title:SetJustifyH("LEFT")
  line.title:SetWordWrap(false)
  line.sub = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  line.sub:SetPoint("TOPLEFT", line.title, "BOTTOMLEFT", self.subIndent, -2)
  line.sub:SetPoint("RIGHT", -(self.pinSize + 10), 0)
  line.sub:SetJustifyH("LEFT")
  line.sub:SetWordWrap(false)
  line.pin = UIKit.PinButton(line, self.pinSize)
  line.pin:SetPoint("RIGHT", -4, 0)
  line:SetScript("OnClick", LineOnClick)
  self.lines[i] = line
  return line
end

-- Adds a line. opts: sub, pin (position), pinLabel, font, band (highlight background),
-- onClick, tooltipTitle, tooltipText, indent.
function List:Add(height, title, opts)
  opts = opts or {}
  self.n = self.n + 1
  local line = self:GetLine(self.n)
  line:ClearAllPoints()
  line:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -self.y)
  line:SetPoint("RIGHT", self.content, "RIGHT")
  line:SetHeight(height)
  line.top = self.y
  line.title:SetFontObject(opts.font or "GameFontNormal")
  line.title:ClearAllPoints()
  line.title:SetPoint("TOPLEFT", 4 + (opts.indent or 0), -3)
  line.title:SetPoint("RIGHT", -(self.pinSize + 10), 0)
  line.title:SetText(title)
  line.sub:SetText(opts.sub or "")
  line.sub:SetShown(opts.sub ~= nil and opts.sub ~= "")
  line.pin.entry, line.pin.label = opts.pin, opts.pinLabel
  line.pin:SetShown(opts.pin ~= nil and opts.pin.mapID ~= nil)
  line.bg:SetShown(opts.band == true)
  line.onClick = opts.onClick
  line:EnableMouse(opts.onClick ~= nil or opts.tooltipTitle ~= nil)
  if opts.tooltipTitle then
    UIKit.SetTooltip(line, opts.tooltipTitle, opts.tooltipText)
  else
    line.tooltipTitle, line.tooltipText = nil, nil
    line:SetScript("OnEnter", nil)
    line:SetScript("OnLeave", nil)
  end
  line:Show()
  self.y = self.y + height
  return line
end

-- Section header, optionally collapsible: title "[+] Text (n)" in the header colour.
-- collapsed == nil -> not collapsible.
function List:Header(text, opts)
  opts = opts or {}
  local prefix = ""
  local tipText
  if opts.collapsed ~= nil then
    prefix = UIKit.Tex(opts.collapsed and UIKit.ICON.plus or UIKit.ICON.minus, 14) .. " "
    tipText = opts.collapsed and "Click to show this section." or "Click to hide this section."
  end
  return self:Add(opts.height or 24, prefix .. UIKit.Paint(opts.color or "header", text), {
    font = opts.font or "GameFontNormal", indent = opts.indent, onClick = opts.onToggle,
    tooltipTitle = opts.onToggle and text or nil, tooltipText = tipText,
  })
end

function List:Space(height)
  self.y = self.y + (height or 6)
end

function List:Finish()
  for i = self.n + 1, #self.lines do self.lines[i]:Hide() end
  self.content:SetHeight(math.max(self.y, 1))
  return self.y
end
