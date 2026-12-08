--[[
  DungeonQuestAlert - UI/PartyPage.lua
  Party tab: compare one dungeon's quests with the group (grid, mockup A).

    [The Deadmines  v]  [Check party]          Sam, Alex answered
    Quest                          You       Sam       Alex (no addon)
    The Defias Brotherhood         in log    can take  has it
    Red Silk Bandanas              can take  done      ?
    Sam can pick up The Defias Brotherhood - you have it: share it

  Rows are the dungeon's quests (other-faction quests only when a member reported them), columns You plus up to
  four members (raid: "+N more not shown"). Each cell is one short coloured word with the full text as tooltip.
  The dungeon defaults to the route's dungeon, else the Dungeons tab selection, else Now's best dungeon, until
  the player picks one (picker, or MainWindow:Show("party", area)). The data comes from PartyCheck.results.
]]

local _, ns = ...
local DQA = ns
local PP = DQA:RegisterModule("PartyPage", {})

PP.MAX_MEMBERS = 4
PP.QUEST_WIDTH, PP.CELL_WIDTH, PP.ROW_HEIGHT = 270, 100, 22

-- code -> short word for the grid (the full text is PartyCheck.CODE_TEXT)
PP.WORDS = {
  A = "can take", Q = "in log", R = "ready", C = "done", P = "prereq.", L = "level", F = "faction",
  X = "other quest", I = "ignored", q = "has it", n = "missing",
}

local function Cell(code, name, pending)
  local PC = DQA.PartyCheck
  if pending then return { code = nil, word = "...", color = "muted", tip = name .. ": waiting for an answer" } end
  local t = code and PC.CODE_TEXT[code]
  if not t then return { code = nil, word = "?", color = "muted", tip = name .. ": unknown" } end
  return { code = code, word = PP.WORDS[code] or t[2], color = t[1], tip = name .. ": " .. t[2] }
end

-- Pure view model over PartyCheck.results[area]:
--   { header = { "You", "Sam", "Alex (no addon)" }, rows = { { qid, cells = { {code, word, color, tip} } } },
--     more = n (members not shown), checked = bool, pending = bool }
function PP.Cells(area)
  local PC, DB = DQA.PartyCheck, DQA.Database
  local res = area and PC.results[area]
  local names = {}
  if res then
    for name in pairs(res.players) do names[#names + 1] = name end
  else
    for _, m in ipairs(PC:Members()) do names[#names + 1] = m.name end
  end
  table.sort(names)   -- the same column order before and after a check
  local more = math.max(0, #names - PP.MAX_MEMBERS)
  for i = #names, PP.MAX_MEMBERS + 1, -1 do names[i] = nil end
  local out = { header = { "You" }, rows = {}, more = more, checked = res ~= nil, pending = res and res.pending or false }
  for _, name in ipairs(names) do
    local p = res and res.players[name]
    local mark = (p and not p.addon and not res.pending) and " (no addon)" or ""
    out.header[#out.header + 1] = name .. mark
  end
  if not area then return out end
  for _, qid in ipairs(DB:GetDungeonQuests(area)) do
    local mine = PC.MyCode(qid)
    local any = mine ~= "F"   -- quests of the other faction only when a member reported them
    local cells = { Cell(mine, "You") }
    for _, name in ipairs(names) do
      local p = res and res.players[name]
      local c = p and p.codes[qid]
      if c and c ~= "F" and c ~= "n" then any = true end
      cells[#cells + 1] = Cell(c, name, res and res.pending and p and not p.addon)
    end
    if any then out.rows[#out.rows + 1] = { qid = qid, cells = cells } end
  end
  return out
end

-- The dungeon shown when the player has not picked one.
function PP:DefaultArea()
  local R = DQA.Route
  if R and R.route and R.route.area then return R.route.area end
  local D = DQA.DungeonsPage
  if D and D.selected then return D.selected end
  local N = DQA.NowPage
  local best = N and N.BestDungeon and N.BestDungeon()
  if best then return best end
  return DQA.Database.dungeonOrder and DQA.Database.dungeonOrder[1]
end

-- nil when a check can start, else the reason (PartyCheck.ERROR_TEXT key).
function PP:CheckBlocked()
  return DQA.PartyCheck:CheckBlocked(self.area)
end

------------------------------------------------------------------------
-- Frame

local function CreatePicker(f)
  local K = DQA.UIKit
  local menu = K.Panel(f)
  menu:SetPoint("TOPLEFT", f.picker, "BOTTOMLEFT", 0, -2)
  menu:SetSize(260, 300)
  menu:SetFrameLevel((f:GetFrameLevel() or 1) + 10)
  local scroll, content = K.CreateScroll(menu)
  scroll:SetPoint("TOPLEFT", 6, -6)
  scroll:SetPoint("BOTTOMRIGHT", -26, 6)
  content:SetWidth(226)
  menu.list = K.NewList(content)
  menu:Hide()
  return menu
end

function PP:FillPicker()
  local K, DB, QT = DQA.UIKit, DQA.Database, DQA.QuestTracker
  local list = self.frame.menu.list
  list:Begin()
  for _, area in ipairs(DB.dungeonOrder or {}) do
    if not QT:IsDungeonHidden(area) or area == self.area then
      list:Add(20, K.Paint(area == self.area and "ready" or "header", DB:GetDungeonName(area)), {
        font = "GameFontHighlightSmall",
        onClick = function()
          PP.area, PP.picked = area, true
          PP.frame.menu:Hide()
          PP:Refresh()
        end })
    end
  end
  list:Finish()
end

function PP:Build(parent)
  local K = DQA.UIKit
  local f = parent
  self.frame = f

  f.picker = K.Button(f, "", 240, 24, function()
    if PP.frame.menu:IsShown() then PP.frame.menu:Hide() else PP:FillPicker(); PP.frame.menu:Show() end
  end, "Dungeon", "Pick the dungeon to compare with your group.")
  f.picker:SetPoint("TOPLEFT", 4, -4)

  f.checkBtn = K.Button(f, "Check party", 120, 24, function()
    local ok, err = DQA.PartyCheck:Request(PP.area)
    if not ok then DQA:Print(DQA.PartyCheck.ERROR_TEXT[err] or err) end
  end, "Check party", function()
    local why = PP:CheckBlocked()
    if why then return DQA.PartyCheck.ERROR_TEXT[why] or why end
    return "Asks your group which quests of this dungeon they have. Members with DungeonQuestAlert answer in " ..
      "full; for the others the game only tells whether they have the quests in your quest log."
  end)
  f.checkBtn:SetPoint("LEFT", f.picker, "RIGHT", 8, 0)

  f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.status:SetPoint("LEFT", f.checkBtn, "RIGHT", 10, 0)
  f.status:SetPoint("RIGHT", -6, 0)
  f.status:SetJustifyH("LEFT")

  f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.empty:SetPoint("TOP", 0, -80)
  f.empty:SetText("Join a party to compare quests with your group.")

  local panel = K.Panel(f)
  panel:SetPoint("TOPLEFT", 0, -36)
  panel:SetPoint("BOTTOMRIGHT", 0, 0)
  f.panel = panel
  local scroll, content = K.CreateScroll(panel)
  scroll:SetPoint("TOPLEFT", 8, -8)
  scroll:SetPoint("BOTTOMRIGHT", -28, 8)
  content:SetWidth(PP.QUEST_WIDTH + (PP.MAX_MEMBERS + 1) * PP.CELL_WIDTH)
  f.content = content
  f.cells, f.labels, f.hints = {}, {}, {}

  f.menu = CreatePicker(f)
end

-- pooled widgets inside the grid
local function Label(f, i)
  local l = f.labels[i]
  if not l then
    l = f.content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    l:SetJustifyH("LEFT")
    l:SetWordWrap(false)
    f.labels[i] = l
  end
  l:Show()
  return l
end

local function CellButton(f, i)
  local b = f.cells[i]
  if not b then
    b = CreateFrame("Button", nil, f.content)
    b:SetSize(PP.CELL_WIDTH - 4, PP.ROW_HEIGHT)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 2, 0)
    b.text:SetJustifyH("LEFT")
    f.cells[i] = b
  end
  b:Show()
  return b
end

function PP:Refresh()
  local f = self.frame
  if not f then return end
  local K, DB, PC = DQA.UIKit, DQA.Database, DQA.PartyCheck
  if not self.picked or not self.area then self.area = self:DefaultArea() end
  local area = self.area
  f.picker:SetText(area and DB:GetDungeonName(area) or "Pick a dungeon")
  local why = self:CheckBlocked()
  f.checkBtn:SetEnabled(why == nil)
  local res = area and PC.results[area]
  f.checkBtn:SetText(res and not res.pending and "Check again" or "Check party")

  local inGroup = #PC:Members() > 0
  f.empty:SetShown(not inGroup and not res)
  f.panel:SetShown(inGroup or res ~= nil)
  if why == "pending" then
    f.status:SetText(K.Paint("muted", "Asking the party..."))
  elseif res then
    local n, total = 0, 0
    for _, p in pairs(res.players) do total = total + 1; if p.addon then n = n + 1 end end
    f.status:SetText(K.Paint("muted", n .. " of " .. total .. " answered with the addon"))
  else
    f.status:SetText(inGroup and K.Paint("muted", "Not checked yet") or "")
  end

  local grid = self.Cells(area)
  local nl, nc, y = 0, 0, 0
  local function label(text, x, width, font)
    nl = nl + 1
    local l = Label(f, nl)
    l:SetFontObject(font or "GameFontNormal")
    l:ClearAllPoints()
    l:SetPoint("TOPLEFT", f.content, "TOPLEFT", x, -y - 4)
    l:SetWidth(width)
    l:SetText(text)
    return l
  end
  label(K.Paint("header", "Quest"), 4, PP.QUEST_WIDTH - 8)
  for i, h in ipairs(grid.header) do
    label(K.Paint("header", h), PP.QUEST_WIDTH + (i - 1) * PP.CELL_WIDTH, PP.CELL_WIDTH - 4, "GameFontNormalSmall")
  end
  y = y + PP.ROW_HEIGHT + 4
  for _, row in ipairs(grid.rows) do
    local q = DB:GetQuest(row.qid)
    label(DB:GetQuestName(row.qid) .. " " .. K.Paint("muted", "(" .. tostring(q and q.l or "?") .. ")"),
      4, PP.QUEST_WIDTH - 8, "GameFontHighlightSmall")
    for i, c in ipairs(row.cells) do
      nc = nc + 1
      local b = CellButton(f, nc)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", f.content, "TOPLEFT", PP.QUEST_WIDTH + (i - 1) * PP.CELL_WIDTH, -y)
      b.text:SetText(K.Paint(c.color, c.word))
      b.cell = c
      K.SetTooltip(b, DB:GetQuestName(row.qid), c.tip)
    end
    y = y + PP.ROW_HEIGHT
  end
  if #grid.rows == 0 then
    label(K.Paint("muted", area and "No quests of this dungeon for your group." or "Pick a dungeon."), 4,
      PP.QUEST_WIDTH * 2, "GameFontHighlightSmall")
    y = y + PP.ROW_HEIGHT
  end
  if grid.more > 0 then
    label(K.Paint("muted", "+" .. grid.more .. " more not shown"), 4, PP.QUEST_WIDTH, "GameFontHighlightSmall")
    y = y + PP.ROW_HEIGHT
  end
  y = y + 8
  for _, hint in ipairs(area and PC:Hints(area) or {}) do
    label(K.Paint("ready", hint), 4, PP.QUEST_WIDTH + 4 * PP.CELL_WIDTH, "GameFontHighlightSmall")
    y = y + 18
  end
  for i = nl + 1, #f.labels do f.labels[i]:Hide() end
  for i = nc + 1, #f.cells do f.cells[i]:Hide() end
  f.content:SetHeight(math.max(y, 1))
  self.grid = grid
end

-- MainWindow:Show("party", area): an explicit dungeon counts as picked.
function PP:OnShow(area)
  if area then self.area, self.picked = area, true end
  if self.frame and self.frame.menu then self.frame.menu:Hide() end
end

function PP:Show(area)
  DQA.MainWindow:Show("party", area)
end

function PP:IsShown()
  return DQA.MainWindow:IsShown() and DQA.MainWindow.current == "party"
end

function PP:OnInitialize()
  DQA.MainWindow:AddPage("party", "Party", self)
  local function refresh() DQA.MainWindow:Refresh("party") end
  DQA.PartyCheck:OnChange(refresh)
  DQA.QuestTracker:OnChange(refresh)
  DQA:RegisterEvent("GROUP_ROSTER_UPDATE", self, "OnRoster")
end

function PP:OnRoster()
  DQA.MainWindow:Refresh("party")
end
