--[[
  DungeonQuestAlert - DungeonChecklist.lua
  Inside a dungeon: a small checklist of the quests you carry for it, with live objective progress.

    +--------------------------------------------+
    | The Deadmines quests                    [x] |
    | The Defias Brotherhood                      |
    |    Edwin VanCleef slain: 0/1                |
    | Red Silk Bandanas - ready                   |
    |    (check) Red Silk Bandana: 10/10          |
    +--------------------------------------------+

  Listed: quests in the log whose dungeon is this one (Data.quests[q].d) and quests or chain steps
  whose objectives are inside this instance (ins). Independent of the route (DQA.Route / Planner). Shown by UI/Tracker.lua.
]]

local _, ns = ...
local DQA = ns
local DC = DQA:RegisterModule("DungeonChecklist", {})

-- Dungeon area of the instance the player is in, or nil (outside, unknown instance, API missing).
function DC:CurrentArea()
  if not (IsInInstance and GetInstanceInfo) then return nil end
  local inside, kind = IsInInstance()
  if not inside or (kind ~= "party" and kind ~= "raid") then return nil end
  local name, _, _, _, _, _, _, id = GetInstanceInfo()
  local map = DQA.TravelData and DQA.TravelData.instances
  local area = id and map and map[id] or nil
  -- the instance's own name, for dungeons whose area name is a sub-zone (Sunken Temple)
  if area and DQA.Database.INSTANCE_NAMED[area] then DQA.Database:RememberDungeonName(area, name) end
  return area
end

-- Objective text for matching: nil when unreadable (secret value); the display keeps the original.
local function Plain(text)
  local v = DQA.Utils.Readable(text)
  return type(v) == "string" and v or nil
end

-- Objectives of a quest in the log: { { text, done } }. Modern API, else the legacy leaderboard, else {}.
local function Objectives(qid)
  local out = {}
  if C_QuestLog and C_QuestLog.GetQuestObjectives then
    local list = C_QuestLog.GetQuestObjectives(qid)
    if type(list) == "table" and #list > 0 then
      for _, o in ipairs(list) do
        if o.text and o.text ~= "" then
          out[#out + 1] = { text = o.text, plain = Plain(o.text), type = o.type, done = o.finished and true or false }
        end
      end
      return out
    end
  end
  if GetQuestLogIndexByID and GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
    local index = GetQuestLogIndexByID(qid)
    if index and index > 0 then
      for i = 1, GetNumQuestLeaderBoards(index) or 0 do
        local text, kind, finished = GetQuestLogLeaderBoard(i, index)
        if text and text ~= "" then
          out[#out + 1] = { text = text, plain = Plain(text), type = kind, done = finished and true or false }
        end
      end
    end
  end
  return out
end

-- Quest item name: client-localized when cached (else requested, GET_ITEM_INFO_RECEIVED refreshes),
-- else the English name from Data.items.
DC.requested = {}   -- [itemID] = true: item data already requested this session

function DC:ItemName(itemID)
  local name = GetItemInfo and DQA.Utils.Readable(GetItemInfo(itemID))
  if type(name) == "string" and name ~= "" then return name end
  if not self.requested[itemID] and C_Item and C_Item.RequestLoadItemDataByID then
    self.requested[itemID] = true   -- once per session: an item unknown to the server must not loop
    pcall(C_Item.RequestLoadItemDataByID, itemID)
  end
  local items = DQA.Data.items
  return items and items[itemID]
end

-- The loot table entry { itemID, { npcID... }, total } of a quest objective: the item whose name is in the
-- objective text (localized, else English), else the quest's only entry when it has one item objective.
function DC:LootFor(qid, text, itemObjectives)
  local step = DQA.Data.steps[qid]
  local lt = step and step.lt
  if not lt then return nil end
  for _, e in ipairs(text and lt or {}) do
    local loc = self:ItemName(e[1])
    local en = DQA.Data.items and DQA.Data.items[e[1]]
    if (loc and text:find(loc, 1, true)) or (en and text:find(en, 1, true)) then return e end
  end
  if #lt == 1 and itemObjectives == 1 then return lt[1] end
  return nil
end

DC.BOSS_DROPPERS = 3   -- items with more droppers are trash drops: no hint, no loot reminder

-- The boss hint of a loot table entry: "Edwin VanCleef" (" +N" for other droppers); nil for trash drops.
function DC:DropperText(entry)
  local total = entry[3] or #entry[2]
  if total > self.BOSS_DROPPERS or not entry[2][1] then return nil end
  local text = DQA.Database:GetGiverName("npc", entry[2][1])
  if total > 1 then text = text .. " +" .. (total - 1) end
  return text
end

-- Adds loot (loot table entry) and droppers (text) to a quest's objectives.
local function AddLoot(qid, objectives)
  local items = 0
  for _, o in ipairs(objectives) do if o.type == "item" then items = items + 1 end end
  if items == 0 and #objectives == 1 then items = 1 end   -- no type (legacy API): a lone objective
  for _, o in ipairs(objectives) do
    if o.type == "item" or o.type == nil then
      o.loot = DC:LootFor(qid, o.plain, items)
      o.droppers = o.loot and DC:DropperText(o.loot) or nil
    end
  end
end

-- "Edwin VanCleef slain: 0/1" -> name "Edwin VanCleef", have 0, need 1. The kill suffix comes from the
-- client's QUEST_MONSTERS_KILLED format ("%s slain: %d/%d"), so other locales strip their own word.
-- Returns nil for text without a count (events, unreadable text).
function DC.ParseObjective(text)
  if type(text) ~= "string" then return nil end
  local name, have, need = text:match("^(.-)%s*:%s*(%d+)%s*/%s*(%d+)%s*$")
  if not name or name == "" then return nil end
  local fmt = type(QUEST_MONSTERS_KILLED) == "string" and QUEST_MONSTERS_KILLED or "%s slain: %d/%d"
  local suffix = fmt:match("^%%s(.-)%s*:")
  local killed = false
  if suffix and suffix ~= "" and #name > #suffix and name:sub(-#suffix) == suffix then
    name, killed = name:sub(1, -#suffix - 1), true
  end
  return name, tonumber(have), tonumber(need), killed
end

-- Names of an item's droppers: "Gem Keeper" / "Gem Keeper or Rune Warden" (bosses only, at most 3).
local function BossNames(entry)
  local names = {}
  for i = 1, math.min(#entry[2], DC.BOSS_DROPPERS) do
    names[#names + 1] = DQA.Database:GetGiverName("npc", entry[2][i])
  end
  return table.concat(names, " or ")
end

-- What to do for an open objective, as one imperative line (no colour codes):
--   boss drop  -> "Kill Edwin VanCleef, loot Head of VanCleef"
--   other drop -> "Collect Red Silk Bandana (4/10)"
--   kill       -> "Kill Defias Pirate (3/8)"
--   object     -> "Use Bailor's Ore Shipment"
--   anything else keeps the game's text. Returns text, isBoss.
function DC:Action(o)
  local name, have, need, killed = DC.ParseObjective(o.plain)
  local count = (need and need > 1) and (" (" .. have .. "/" .. need .. ")") or ""
  if o.loot and o.droppers then
    local item = self:ItemName(o.loot[1]) or name or "the quest item"
    return "Kill " .. BossNames(o.loot) .. ", loot " .. item .. count, true
  end
  if not name then return o.text or "", false end
  if o.type == "item" or o.loot then return "Collect " .. name .. count, false end
  if o.type == "monster" or killed then return "Kill " .. name .. count, false end
  if o.type == "object" then return "Use " .. name .. count, false end
  return o.text or "", false
end

-- NPCs that are inside this dungeon: droppers and targets of its quests and of quests with objectives in
-- it, without any spawn in the world (inside NPCs have none). Cached per area.
DC.npcCache = {}
function DC:DungeonNpcs(area)
  local set = self.npcCache[area]
  if set then return set end
  set = {}
  local D = DQA.Data
  local function spawnless(id)
    local n = D.npcs and D.npcs[id]
    return not (n and n.s and #n.s > 0)
  end
  local function scan(tbl)
    for _, q in pairs(tbl or {}) do
      if q.d == area or q.ins == area then
        for _, e in ipairs(q.lt or {}) do
          for _, id in ipairs(e[2]) do if spawnless(id) then set[id] = true end end
        end
        for _, id in ipairs(q.t or {}) do if spawnless(id) then set[id] = true end end
      end
    end
  end
  scan(D.quests)
  scan(D.steps)
  self.npcCache[area] = set
  return set
end

-- Can the player pick up this quest now? Dungeon quests: AVAILABLE; chain steps: not done, not in the log,
-- own faction, level, one prerequisite done, nothing exclusive taken, not ignored.
local function CanTake(qid)
  local QT = DQA.QuestTracker
  if DQA.Data.quests[qid] then return QT:GetStatus(qid) == QT.STATUS.AVAILABLE end
  local q = DQA.Data.steps[qid]
  if not q or QT:IsCompleted(qid) or QT:IsOnQuest(qid) or QT:IsIgnored(qid) then return false end
  if (q.f == "A" and QT.faction ~= "Alliance") or (q.f == "H" and QT.faction ~= "Horde") then return false end
  if q.m and (QT.level or 0) < q.m then return false end
  for _, x in ipairs(q.x or {}) do
    if QT:IsCompleted(x) or QT:IsOnQuest(x) then return false end
  end
  -- a quest-starting item that drops only while another quest is in the log (QuestNotes `log`)
  for _, need in ipairs(DQA.Database:NeedsInLog(qid) or {}) do
    if not QT:IsOnQuest(need) then return false end
  end
  if q.p and #q.p > 0 then
    for _, pre in ipairs(q.p) do if QT:IsCompleted(pre) then return true end end
    return false
  end
  return true
end

-- Quests to pick up inside this dungeon: { { qid, title, npcs = { id... }, itemID?, talk } }.
--   talk = false: a quest-starting item dropped by an NPC of this dungeon ("Loot Edwin VanCleef - starts ...");
--   talk = true: a dungeon quest whose givers are all inside ("Talk to Zaetar's Spirit - starts Seed of Life").
function DC:Starters(area)
  local D, DB, out, seen = DQA.Data, DQA.Database, {}, {}
  local inside = self:DungeonNpcs(area)
  local function add(qid, q, list, talk)
    if seen[qid] or not CanTake(qid) then return end
    seen[qid] = true
    out[#out + 1] = { qid = qid, title = DB:GetQuestName(qid), npcs = list, itemID = q.it, talk = talk }
  end
  for _, tbl in ipairs({ D.steps or {}, D.quests or {} }) do
    for qid, q in pairs(tbl) do
      local list = {}
      for _, id in ipairs(q.gi or {}) do if inside[id] then list[#list + 1] = id end end
      if #list > 0 then add(qid, q, list, false) end
    end
  end
  for qid, q in pairs(D.quests or {}) do
    if q.d == area and q.g and #q.g > 0 and not (q.o and #q.o > 0) then
      local all = true
      for _, id in ipairs(q.g) do
        local n = D.npcs and D.npcs[id]
        if n and n.s and #n.s > 0 then all = false end
      end
      if all then add(qid, q, q.g, true) end
    end
  end
  table.sort(out, function(a, b) return a.qid < b.qid end)
  return out
end

-- The wing of an objective in a dungeon with wings (Data/WingData.lua), or nil: by its item's droppers, else
-- by the NPC name in its text (enUS or the localized name seen), else by the quest.
function DC:WingFor(area, qid, o)
  local wings = DQA.WingData and DQA.WingData[area]
  if not wings then return nil end
  local DB = DQA.Database
  for _, id in ipairs(o.loot and o.loot[2] or {}) do
    for _, w in ipairs(wings) do if w.npcs[id] then return w.name end end
  end
  local name = DC.ParseObjective(o.plain)
  if name then
    name = name:lower()
    for _, w in ipairs(wings) do
      for id, en in pairs(w.npcs) do
        if en:lower() == name or DB:GetGiverName("npc", id):lower() == name then return w.name end
      end
    end
  end
  local i = wings.quests and wings.quests[qid]
  return i and wings[i] and wings[i].name or nil
end

-- A ready quest handed in inside this dungeon: its turn-in NPCs when all of them have no spawn in the world
-- (and it has no turn-in object), else nil.
function DC:TurnInHere(qid)
  local D = DQA.Data
  local q = D.steps[qid] or D.quests[qid]
  if not q then return nil end
  -- turned in to NPCs or objects (Altar of Hakkar, Essence Font) that all have no spawn: inside
  local out = {}
  for _, pair in ipairs({ { "npc", q.e, D.npcs }, { "object", q.eo, D.objects } }) do
    for _, id in ipairs(pair[2] or {}) do
      local n = pair[3] and pair[3][id]
      if not n or (n.s and #n.s > 0) then return nil end
      out[#out + 1] = { kind = pair[1], id = id }
    end
  end
  return #out > 0 and out or nil
end

-- Quests in the log that belong to a dungeon: its own quests (d) and quests / chain steps whose
-- objectives are inside it (ins). Sorted quest IDs.
function DC:QuestIds(area)
  local QT, D = DQA.QuestTracker, DQA.Data
  local seen, ids = {}, {}
  local function add(qid)
    if not seen[qid] and QT:IsOnQuest(qid) then seen[qid] = true; ids[#ids + 1] = qid end
  end
  for qid, q in pairs(D.quests or {}) do
    if q.d == area or q.ins == area then add(qid) end
  end
  for qid, q in pairs(D.steps or {}) do
    if q.ins == area then add(qid) end
  end
  table.sort(ids)
  return ids
end

-- Number of those quests that are ready to turn in.
function DC:ReadyCount(area)
  local n = 0
  for _, qid in ipairs(self:QuestIds(area)) do
    if DQA.QuestTracker:IsReadyForTurnIn(qid) then n = n + 1 end
  end
  return n
end

-- Rows for the checklist: { quests = { { qid, title, ready, objectives } }, starters, allReady }.
-- Each objective has text, plain, type, done, loot, droppers and action / boss (DC:Action).
function DC:Collect(area)
  local QT, DB = DQA.QuestTracker, DQA.Database
  local ids = self:QuestIds(area)
  local result, allReady = { quests = {} }, #ids > 0
  for _, qid in ipairs(ids) do
    local ready = QT:IsReadyForTurnIn(qid)
    if not ready then allReady = false end
    local objectives = Objectives(qid)
    AddLoot(qid, objectives)
    for _, o in ipairs(objectives) do
      o.action, o.boss = self:Action(o)
      o.wing = self:WingFor(area, qid, o)
    end
    result.quests[#result.quests + 1] = { qid = qid, title = DB:GetQuestName(qid), ready = ready,
      objectives = objectives, turnInHere = ready and self:TurnInHere(qid) or nil }
  end
  result.allReady = allReady
  result.starters = self:Starters(area)
  return result
end

-- Tracks the current instance (leave detection) and refreshes the tracker's checklist.
function DC:Update()
  local area = self:CurrentArea()
  if area ~= self.area then
    -- left a dungeon: offer its turn-in route (once there is a map position); entering one cancels that
    self.leftArea = (area == nil) and self.area or nil
    -- a new visit: the "Dungeon done" popup may show again
    self.advice, self.doneShown = nil, nil
    if DQA.DonePopup then DQA.DonePopup:Hide() end
    -- entering a dungeon (e.g. the next wing) ends a turn-in route that was opened automatically
    local R = DQA.Route
    if area and R and R.route and R.route.auto then R:End() end
    -- before the loot reminder forgets which bosses died
    if self.area then self:WarnMissedLoot(self.area) end
    self.area, self.closed = area, nil   -- a new dungeon (or outside): a closed checklist may show again
    if DQA.LootReminder then DQA.LootReminder:OnArea(area) end
    if area and DQA.PartyCheck then DQA.PartyCheck:AutoCheck(area) end
  end
  if area then self:CheckDone(area) end
  if self.leftArea then self:TryTurnIn() end
  if DQA.Tracker then DQA.Tracker:Refresh() end
end

function DC:OnItemInfo(_, itemID)
  local items = DQA.Data.items
  if self.area and items and items[itemID] and DQA.Tracker then DQA.Tracker:Refresh() end
end

-- On leaving a dungeon: boss drops still open. Bosses the loot reminder saw die are named as "killed, not
-- looted" (with the alert sound); the rest are listed as still open. Chat only; part of settings.lootReminder.
function DC:WarnMissedLoot(area)
  if not DQA.settings.lootReminder then return end
  -- a corpse run (released after dying inside) is not leaving
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
  local LR, DB = DQA.LootReminder, DQA.Database
  local killed, open = {}, {}
  for _, q in ipairs(self:Collect(area).quests) do
    if not q.ready then
      for _, o in ipairs(q.objectives) do
        if o.boss and not o.done then
          local item = self:ItemName(o.loot[1]) or "the quest item"
          local dead
          for _, id in ipairs(o.loot[2]) do
            if LR and LR:WasKilled(id) then dead = DB:GetGiverName("npc", id) end
          end
          if dead then killed[#killed + 1] = item .. " (" .. dead .. ")"
          else open[#open + 1] = item end
        end
      end
    end
  end
  local name = DB:GetDungeonName(area)
  if #killed > 0 then
    if DQA.settings.sound then DQA.SoundManager:Play(true) end
    DQA:Print("You left " .. name .. " without looting: " .. table.concat(killed, ", ") .. ".")
  end
  if #open > 0 then DQA:Print("Still open from " .. name .. ": " .. table.concat(open, ", ") .. ".") end
end

DC.LEAVE_DISTANCE = 200   -- yards from the dungeon entrance before the turn-in route opens

-- After leaving a dungeon: open its turn-in route when the option is on, the dungeon is not hidden, at
-- least one of its quests is ready and no route for another dungeon is open. Waits (retried by the
-- events and NPCScanner:Tick) while there is no map position, while dead or a ghost (corpse run) and
-- while the player is still near the entrance (walking between wings); gives up when nothing is ready.
-- The route is marked auto: entering a dungeon ends it again.
function DC:TryTurnIn()
  local area = self.leftArea
  local S, QT, UI = DQA.settings, DQA.QuestTracker, DQA.Route
  if not S.routeTurnIn or QT:IsDungeonHidden(area) then self.leftArea = nil return end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
  local pos = DQA.NPCScanner:GetPlayerWorldPosition()
  if not pos then return end
  local e = DQA.TravelData.entrances and DQA.TravelData.entrances[area]
  local ep = e and DQA.Database:ResolvePoint(e[1], e[2], e[3])
  if ep and ep.continent == pos.continent
    and DQA.Utils.Distance(pos.x, pos.y, ep.x, ep.y) < self.LEAVE_DISTANCE then return end
  self.leftArea = nil
  if self:ReadyCount(area) == 0 then return end
  if UI.route and UI.route.area ~= area then return end
  if DQA.Route:Open(area, true) then
    DQA.Route.route.auto = true
    DQA.Route:Save()
    DQA:Print("Turn-in route for " .. DQA.Database:GetDungeonName(area) .. " started - see the tracker.")
  end
end

DC.EXIT_TIE = 30   -- seconds: leaving the group must save at least this much to be advised

-- How to get out of a finished dungeon (3.12.0, "Dungeon done" popup). Plans the turn-in route from the
-- entrance and from the dungeon's graveyard (where a player removed from the instance lands) and compares:
-- walk = walk-out time (end boss to the door) + travel, leave = removal delay + travel. leave only in a
-- group. opts (tests) is merged into the Planner options; the exit tables come from opts.data.travel, else
-- TravelData. Returns nil when nothing is turned in outside, else
-- { first = RouteStep, walk = s?, leave = s?, best = "walk"|"leave"|nil, graveyardZone = name? }.
function DC:ExitAdvice(area, opts)
  opts = opts or {}
  local DB, R = DQA.Database, DQA.Route
  local T = (opts.data and opts.data.travel) or DQA.TravelData or {}
  local function FirstStop(route)
    for _, s in ipairs(route.steps) do
      if s.kind == "pickup" or s.kind == "objective" or s.kind == "handin" then return s end
    end
  end
  local function Plan(p)
    if not p then return nil end
    local o = { turnIn = true, start = DB:ResolvePoint(p[1], p[2], p[3]) }
    if not o.start then return nil end
    for k, v in pairs(opts) do o[k] = v end
    local route = DQA.Planner:Plan(area, o)
    return FirstStop(route) and route or nil
  end
  local e, g = T.entrances and T.entrances[area], T.graveyards and T.graveyards[area]
  local fromEntrance = Plan(e)
  local fromGraveyard = IsInGroup and IsInGroup() and Plan(g) or nil
  local first = (fromEntrance and FirstStop(fromEntrance)) or (fromGraveyard and FirstStop(fromGraveyard))
  if not first then return nil end
  local walkOut = T.walkOut and T.walkOut[area]
  local advice = { first = first }
  if fromEntrance and walkOut then advice.walk = walkOut + R:RemainingSeconds(fromEntrance) end
  if fromGraveyard then
    advice.leave = (T.LEAVE_DELAY or 60) + R:RemainingSeconds(fromGraveyard)
    advice.graveyardZone = DB:GetZoneName(g[1])
  end
  if advice.walk and advice.leave then
    advice.best = (advice.walk - advice.leave >= self.EXIT_TIE) and "leave" or "walk"
  end
  -- the route the player will take after leaving the group starts elsewhere: name its first stop
  if advice.best == "leave" then advice.first = FirstStop(fromGraveyard) end
  return advice
end

-- Inside a dungeon: once per visit (doneShown), when every checklist quest is ready and at least one is
-- turned in outside, work out the exit advice and show the "Dungeon done" popup (settings.donePopup).
-- self.advice is kept for the tracker's "All done" line.
function DC:CheckDone(area)
  if self.doneShown == area or not DQA.settings.donePopup then return end
  local c = self:Collect(area)
  if not c.allReady then return end
  local outside = false
  for _, q in ipairs(c.quests) do
    if not q.turnInHere then outside = true end
  end
  self.doneShown = area   -- tried once per visit, also when there is nothing to plan
  if not outside then return end
  self.advice = self:ExitAdvice(area)
  if not self.advice then return end
  if DQA.settings.sound then DQA.SoundManager:Play(true) end
  if DQA.DonePopup then DQA.DonePopup:Show(area, self.advice) end
end

-- /dqa checklist: show it again after closing it.
function DC:Reopen()
  if not self:CurrentArea() then
    DQA:Print("The quest checklist is shown inside dungeons.")
    return
  end
  self.closed = nil
  self:Update()
end

function DC:OnInitialize()
  DQA:RegisterEvent("PLAYER_ENTERING_WORLD", self, "Update")
  DQA:RegisterEvent("ZONE_CHANGED_NEW_AREA", self, "Update")
  DQA:RegisterEvent("QUEST_LOG_UPDATE", self, "Update")
  -- quest item names arrive later on a cold cache: refresh the "drops from" lines (inside a dungeon only)
  DQA:RegisterEvent("GET_ITEM_INFO_RECEIVED", self, "OnItemInfo")
  DQA.QuestTracker:OnChange(function() DC:Update() end)
end
