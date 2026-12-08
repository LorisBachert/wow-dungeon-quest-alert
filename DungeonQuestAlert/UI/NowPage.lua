--[[
  DungeonQuestAlert - UI/NowPage.lua
  Now tab (home): what to do next, as cards top to bottom. Each card has a title, one line and one button;
  a card that has nothing to say is left out.

    +-----------------------------------------------------------+
    | Ready to turn in                                          |
    | 2 quests of The Deadmines ready - +1 other dungeon [Turn in]
    +-----------------------------------------------------------+
    | Best dungeon for you (level 20)                           |
    | The Deadmines - 4 quests to pick up        [Plan route] Show
    +-----------------------------------------------------------+

  Cards: inside (in a dungeon with its quests), turnin, route, prepared (all quests of a dungeon in the log),
  best, group; none -> one "empty" card.
  NowPage.Cards() builds them from the current state; Refresh() only draws.
]]

local _, ns = ...
local DQA = ns
local NP = DQA:RegisterModule("NowPage", {})

NP.CARD_HEIGHT, NP.CARD_GAP, NP.MAX_CARDS = 74, 8, 6

local function Plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- Yards from the player to a dungeon entrance (nil when unknown or on another continent).
local function EntranceDistance(area, pos)
  local e = pos and DQA.TravelData.entrances and DQA.TravelData.entrances[area]
  local ep = e and DQA.Database:ResolvePoint(e[1], e[2], e[3])
  if not ep or ep.continent ~= pos.continent then return nil end
  return DQA.Utils.Distance(pos.x, pos.y, ep.x, ep.y)
end

-- The dungeon in range, not hidden, with the most quests to pick up (ties: nearer entrance), or nil.
function NP.BestDungeon()
  local QT, DB = DQA.QuestTracker, DQA.Database
  local pos = DQA.NPCScanner and DQA.NPCScanner:GetPlayerWorldPosition()
  local best, bestN, bestD
  for _, area in ipairs(DB.dungeonOrder or {}) do
    if not QT:IsDungeonHidden(area) then
      local s = QT:GetDungeonSummary(area)
      if s.inRange and s.available > 0 then
        local d = EntranceDistance(area, pos) or math.huge
        if not best or s.available > bestN or (s.available == bestN and d < bestD) then
          best, bestN, bestD = area, s.available, d
        end
      end
    end
  end
  return best, bestN
end

local function InsideCard()
  local DC, DB = DQA.DungeonChecklist, DQA.Database
  local area = DC:CurrentArea()
  if not area then return nil end
  local c = DC:Collect(area)
  if #c.quests == 0 then return nil end
  local ready = 0
  for _, q in ipairs(c.quests) do if q.ready then ready = ready + 1 end end
  return { key = "inside", title = "Inside a dungeon",
    text = "You are in " .. DB:GetDungeonName(area) .. " - " .. ready .. " of " .. Plural(#c.quests, "quest", "quests")
      .. " ready",
    button = "Show quests", tip = "Open this dungeon in the Dungeons tab.",
    action = function() DQA.MainWindow:Show("dungeons", area) end }
end

local function TurnInCard()
  local DC, QT, DB, R = DQA.DungeonChecklist, DQA.QuestTracker, DQA.Database, DQA.Route
  local best, bestN, others = nil, 0, 0
  for _, area in ipairs(DB.dungeonOrder or {}) do
    if not QT:IsDungeonHidden(area) then
      local n = DC:ReadyCount(area)
      if n > 0 then
        if n > bestN then
          if best then others = others + 1 end
          best, bestN = area, n
        else
          others = others + 1
        end
      end
    end
  end
  if not best then return nil end
  if R.route and R.route.turnIn and R.route.area == best then return nil end   -- already on that route
  local text = Plural(bestN, "quest", "quests") .. " of " .. DB:GetDungeonName(best) .. " ready to turn in"
  if others > 0 then text = text .. " - +" .. Plural(others, "other dungeon", "other dungeons") end
  return { key = "turnin", title = "Ready to turn in", text = text, area = best,
    button = "Turn in", tip = "Plan a route to the quest givers and open it in the Route tab.",
    action = function() R:Open(best, true, true) end }
end

local function RouteCard()
  local R = DQA.Route
  local route = R.route
  if not route then return nil end
  local current = DQA.Planner:CurrentIndex(route)
  local text = R:Title(route)
  if current then
    local stages = DQA.RoutePage.Stages(route, current)
    local k = 1
    for i, st in ipairs(stages) do if st.current then k = i end end
    text = text .. " - stage " .. k .. " of " .. #stages
    local left = R:RemainingSeconds(route)
    if left > 0 then text = text .. ", about " .. math.max(1, math.floor(left / 60 + 0.5)) .. " min left" end
  else
    text = text .. " - all steps done"
  end
  return { key = "route", title = "Current route", text = text, area = route.area,
    button = "Continue", tip = "Open the route in the Route tab.",
    action = function() DQA.MainWindow:Show("route") end }
end

-- A dungeon whose quests are all in the log (nothing left to pick up, at least one not ready to turn in yet):
-- not hidden, not the dungeon you are in or routing to. Most open quests first, ties nearer entrance.
-- Returns area, open quests, number of other such dungeons (or nil).
function NP.PreparedDungeon()
  local QT, DB, R = DQA.QuestTracker, DQA.Database, DQA.Route
  local pos = DQA.NPCScanner and DQA.NPCScanner:GetPlayerWorldPosition()
  local inside = DQA.DungeonChecklist:CurrentArea()
  local routed = R.route and R.route.area
  local best, bestN, bestD, count = nil, 0, nil, 0
  for _, area in ipairs(DB.dungeonOrder or {}) do
    if area ~= inside and area ~= routed and not QT:IsDungeonHidden(area) then
      local s = QT:GetDungeonSummary(area)
      local open = (s.accepted or 0) - (s.turnIn or 0)
      if s.available == 0 and open > 0 then
        count = count + 1
        local d = EntranceDistance(area, pos) or math.huge
        if not best or open > bestN or (open == bestN and d < bestD) then
          best, bestN, bestD = area, open, d
        end
      end
    end
  end
  if not best then return nil end
  return best, bestN, count - 1
end

local function PreparedCard()
  local area, n, others = NP.PreparedDungeon()
  if not area then return nil end
  local DB = DQA.Database
  local text = DB:GetDungeonName(area) .. " - " .. Plural(n, "quest", "quests") .. " in your log, nothing left to pick up"
  if others > 0 then text = text .. " - +" .. Plural(others, "other dungeon", "other dungeons") end
  return { key = "prepared", title = "Ready to run", area = area, text = text,
    button = "Plan route", tip = "Plan a route to the dungeon entrance.",
    action = function() DQA.Route:Open(area, false, true) end,
    link = "Show", linkTip = "Show this dungeon in the Dungeons tab.",
    linkAction = function() DQA.MainWindow:Show("dungeons", area) end }
end

local function BestCard()
  local area, n = NP.BestDungeon()
  if not area then return nil end
  local DB, QT = DQA.Database, DQA.QuestTracker
  return { key = "best", title = "Best dungeon for you (level " .. tostring(QT.level or "?") .. ")", area = area,
    text = DB:GetDungeonName(area) .. " - " .. Plural(n, "quest", "quests") .. " to pick up",
    button = "Plan route", tip = "Plan a route that collects its quests and ends at the entrance.",
    action = function() DQA.Route:Open(area, false, true) end,
    link = "Show", linkTip = "Show this dungeon in the Dungeons tab.",
    linkAction = function() DQA.MainWindow:Show("dungeons", area) end }
end

local function GroupCard(target)
  local PC, DB = DQA.PartyCheck, DQA.Database
  local members = PC:Members()
  if #members == 0 then return nil end
  local names = {}
  for _, m in ipairs(members) do names[#names + 1] = m.name end
  local text = table.concat(names, ", ") .. " - not checked yet"
  local res = target and PC.results[target]
  if res and res.pending then
    text = "Asking your group about " .. DB:GetDungeonName(target) .. "..."
  elseif res then
    local share = {}
    for name, p in pairs(res.players) do
      for qid, c in pairs(p.codes) do
        if c == "A" and DQA.QuestTracker:IsOnQuest(qid) then share[name] = true end
      end
    end
    local n = 0
    for _ in pairs(share) do n = n + 1 end
    text = DB:GetDungeonName(target) .. ": " .. (n > 0 and (n .. " can pick up quests you could share")
      or "nothing to share")
  end
  return { key = "group", title = "Your group", text = text, area = target,
    button = "Check party", tip = "Compare this dungeon's quests with your group in the Party tab.",
    action = function() DQA.MainWindow:Show("party", target) end }
end

-- { { key, title, text, button, tip, action, link?, linkTip?, linkAction?, area? } }
function NP.Cards()
  local cards = {}
  local function add(c) if c then cards[#cards + 1] = c end end
  add(InsideCard())
  add(TurnInCard())
  local route = RouteCard()
  add(route)
  local prepared = PreparedCard()
  add(prepared)
  local best = BestCard()
  add(best)
  add(GroupCard((route and route.area) or (prepared and prepared.area) or (best and best.area)))
  if #cards == 0 then
    cards[1] = { key = "empty", title = "Nothing to do right now",
      text = "Browse all dungeons in the Dungeons tab.", button = "Dungeons", tip = "Open the Dungeons tab.",
      action = function() DQA.MainWindow:Show("dungeons") end }
  end
  return cards
end

------------------------------------------------------------------------
-- Frame

local function CreateCard(parent)
  local K = DQA.UIKit
  local c = K.Panel(parent)
  c:SetHeight(NP.CARD_HEIGHT)
  c.title = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  c.title:SetPoint("TOPLEFT", 14, -12)
  c.title:SetTextColor(K.RGB("header"))
  c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  c.text:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -8)
  c.text:SetPoint("RIGHT", -200, 0)
  c.text:SetJustifyH("LEFT")
  c.button = K.Button(c, "", 120, 24, function(self) if self.card then self.card.action() end end)
  c.button:SetPoint("RIGHT", -70, 0)
  c.link = K.Button(c, "", 54, 22, function(self) if self.card and self.card.linkAction then self.card.linkAction() end end)
  c.link:SetPoint("LEFT", c.button, "RIGHT", 6, 0)
  return c
end

function NP:Build(parent)
  self.frame = parent
  parent.cards = {}
  for i = 1, self.MAX_CARDS do
    local c = CreateCard(parent)
    c:SetPoint("TOPLEFT", 0, -(i - 1) * (self.CARD_HEIGHT + self.CARD_GAP))
    c:SetPoint("RIGHT", 0, 0)
    c:Hide()
    parent.cards[i] = c
  end
end

function NP:Refresh()
  local f = self.frame
  if not f then return end
  local K = DQA.UIKit
  local cards = self.Cards()
  self.cards = cards
  for i, w in ipairs(f.cards) do
    local card = cards[i]
    if card then
      w.card = card
      w.title:SetText(card.title)
      w.text:SetText(card.text)
      w.button:SetText(card.button)
      w.button.card = card
      K.SetTooltip(w.button, card.button, card.tip)
      w.link:SetShown(card.link ~= nil)
      w.link.card = card
      if card.link then
        w.link:SetText(card.link)
        K.SetTooltip(w.link, card.link, card.linkTip)
      end
      w:Show()
    else
      w.card = nil
      w:Hide()
    end
  end
end

function NP:IsShown()
  return DQA.MainWindow:IsShown() and DQA.MainWindow.current == "now"
end

function NP:OnInitialize()
  DQA.MainWindow:AddPage("now", "Now", self)
  local function refresh() DQA.MainWindow:Refresh("now") end
  DQA.QuestTracker:OnChange(refresh)
  DQA.Route:OnChange(refresh)
  DQA.PartyCheck:OnChange(refresh)
  DQA:RegisterEvent("ZONE_CHANGED_NEW_AREA", self, "OnEvent")
  DQA:RegisterEvent("GROUP_ROSTER_UPDATE", self, "OnEvent")
end

function NP:OnEvent()
  DQA.MainWindow:Refresh("now")
end
