--[[
  DungeonQuestAlert - Planner.lua
  Route guide core: turns the quest chains of a dungeon (Chains:Expand) into map stops (pick up, objective,
  hand in), orders them (greedy nearest-feasible + or-opt moves that respect dependencies), optionally adds
  other in-range dungeons whose stops all lie in zones the route visits anyway, and interleaves the travel
  legs from the Travel graph. Ends at the dungeon entrance. Stops within ENTRANCE_NEAR of the entrance come
  last (Planner.LastStops), unless a stop elsewhere needs them first.

  Planner:Plan(area, opts) -> Route
    opts = { includeOthers = bool, turnIn = bool, start = Pos, data = { quests, steps, travel, npcs, objects }?,
             ctx = ctx?, with = { area... }?, skip = { [qid] = true }?, learned = { ["npc:id"] = Pos }? }
    with: more dungeons planned together with `area` (route.with). All their quests are routed like the main
    dungeon's (no level-range or zone-set rule); the route still ends at the entrance of `area`. They count in
    route.extra. In turn-in mode their ready quests are turned in like the main dungeon's.
    skip: quests the player skipped (Route:Skip). They and everything that needs them are left out;
    route.skipped lists the skipped quests that are not completed yet.
    learned: giver positions seen in game (DB:Learn); they replace the static spawns of that giver.
    Default: DungeonQuestAlertDB.learned when planning with the real data.
    turnIn: route to the turn-ins of the dungeon's ready quests instead (route.turnIn = true; no entrance, no
    chains); ready quests of other dungeons are added when inserting them costs <= Planner.TURNIN_DETOUR s.
    ctx  = Travel context (faction, known, hearth, hearthName) plus optional quest state overrides
           (level, classID, isDone, isActive, isReady); missing fields come from the QuestTracker.
  Planner:OrderStops(stops, costFn, startKey, finishKey) -> ordered stops   (pure)
    stops = { { key, deps = { key... } }... }; costFn(fromKey, toKey) -> seconds
  Planner:ZoneSet(route) -> { [area] = true }
]]

local _, ns = ...
local DQA = ns
local Planner = DQA:RegisterModule("Planner", {})

local INF = math.huge
local BIG = 1e12            -- stands in for math.huge in cost arithmetic (INF - INF is NaN)
local LOG_MAX = 20

-- Quests in the log now (zone headers and hidden entries not counted), or nil when the log can't be read.
-- The entry counts of GetNumQuestLogEntries include the zone headers, so the entries are walked one by one.
function Planner.QuestLogCount()
  local R = DQA.Utils.Readable
  local CQ = C_QuestLog
  if CQ and CQ.GetNumQuestLogEntries and CQ.GetInfo then
    local n, count = R(CQ.GetNumQuestLogEntries()) or 0, 0
    for i = 1, n do
      local info = CQ.GetInfo(i)
      if type(info) == "table" and not R(info.isHeader) and not R(info.isHidden) then count = count + 1 end
    end
    return count
  end
  if GetNumQuestLogEntries and GetQuestLogTitle then
    local n, count = R(GetNumQuestLogEntries()) or 0, 0
    for i = 1, n do
      local title, _, _, isHeader = GetQuestLogTitle(i)
      if R(title) and not R(isHeader) then count = count + 1 end
    end
    return count
  end
  local getLog = (CQ and CQ.GetNumQuestLogEntries) or GetNumQuestLogEntries
  if not getLog then return nil end
  local entries, numQuests = getLog()
  return R(numQuests) or R(entries) or 0
end

-- The quest log's size: from the client when it says, else the Classic 20.
function Planner.QuestLogMax()
  local fn = (C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept) or GetMaxNumQuestsCanAccept
  local max = fn and DQA.Utils.Readable(fn())
  if type(max) == "number" and max >= 20 and max <= 50 then return max end
  return LOG_MAX
end
Planner.TURNIN_DETOUR = 180   -- seconds: max extra travel for a turn-in of another dungeon "on the way"
Planner.LEARNED_ZONE_RADIUS = 1500   -- yards: a learned position takes the zone of a static spawn this close
Planner.ENTRANCE_NEAR = 250   -- yards: stops this close to the entrance come last (picked up on the way in)
Planner.HINT_MIN = 60   -- seconds: a Hearthstone / mage teleport shortcut must save this much to be offered
local QUEST_STOP = { pickup = true, objective = true, handin = true }
local ARRIVAL = { fly = true, boat = true, zeppelin = true, tram = true, hearth = true, teleport = true }

------------------------------------------------------------------------
-- Ordering (pure)
------------------------------------------------------------------------

function Planner:OrderStops(stops, costFn, startKey, finishKey)
  local n = #stops
  local present, deps = {}, {}
  for _, s in ipairs(stops) do present[s.key] = true end
  for _, s in ipairs(stops) do
    local d = {}
    for _, k in ipairs(s.deps or {}) do
      if present[k] and k ~= s.key then d[#d + 1] = k end
    end
    deps[s.key] = d
  end

  local cache = {}
  local function cost(a, b)
    if a == nil or b == nil then return 0 end
    local row = cache[a]
    if not row then row = {}; cache[a] = row end
    local c = row[b]
    if c == nil then
      c = costFn(a, b) or BIG
      if c > BIG then c = BIG end
      row[b] = c
    end
    return c
  end

  -- Construction 1, greedy: always go to the cheapest stop whose dependencies are done.
  local placed, order, cur = {}, {}, startKey
  for _ = 1, n do
    local best, bestCost
    for _, s in ipairs(stops) do
      if not placed[s.key] then
        local ok = true
        for _, d in ipairs(deps[s.key]) do
          if not placed[d] then ok = false break end
        end
        if ok then
          local c = cost(cur, s.key)
          if not best or c < bestCost then best, bestCost = s, c end
        end
      end
    end
    if not best then
      -- cyclic dependencies: keep the rest in input order rather than looping
      for _, s in ipairs(stops) do
        if not placed[s.key] then placed[s.key] = true; order[#order + 1] = s end
      end
      break
    end
    placed[best.key] = true
    order[#order + 1] = best
    cur = best.key
  end

  local function total(o)
    local t, prev = 0, startKey
    for _, s in ipairs(o) do t = t + cost(prev, s.key); prev = s.key end
    return t + cost(prev, finishKey)
  end

  -- Construction 2, cheapest insertion: of the stops whose dependencies are placed, insert the one that adds
  -- the least, at its cheapest position after its last dependency. Avoids the greedy's long way back for a
  -- stop it passed by early.
  local function insertion()
    local o, at = {}, {}
    for _ = 1, n do
      local bestS, bestI, bestD
      for _, s in ipairs(stops) do
        if not at[s.key] then
          local lo, ok = 1, true
          for _, d in ipairs(deps[s.key]) do
            if not at[d] then ok = false break end
            for i, x in ipairs(o) do
              if x.key == d and i + 1 > lo then lo = i + 1 end
            end
          end
          if ok then
            for i = lo, #o + 1 do
              local a = i == 1 and startKey or o[i - 1].key
              local b = o[i] and o[i].key or finishKey
              local delta = cost(a, s.key) + cost(s.key, b) - cost(a, b)
              if not bestD or delta < bestD then bestS, bestI, bestD = s, i, delta end
            end
          end
        end
      end
      if not bestS then return nil end   -- cyclic dependencies: keep the greedy order
      table.insert(o, bestI, bestS)
      at[bestS.key] = true
    end
    return o
  end

  -- Or-opt: move segments of 1..3 stops to a cheaper position while every stop stays after its deps.
  -- K[0] = start, K[1..n] = stops, K[n+1] = finish (nil finish costs nothing).
  local function improve(order)
    local function key(i)
      if i == 0 then return startKey end
      if i == n + 1 then return finishKey end
      return order[i].key
    end
    local function dependsOn(a, b)   -- does stop a depend on stop b?
      for _, d in ipairs(deps[a]) do
        if d == b then return true end
      end
      return false
    end
    local improved, passes = true, 0
    while improved and passes < 50 do
      improved, passes = false, passes + 1
      for L = 1, 3 do
        local i = 1
        while i + L - 1 <= n do
          local e = i + L - 1
          local removeGain = cost(key(i - 1), key(i)) + cost(key(e), key(e + 1)) - cost(key(i - 1), key(e + 1))
          local bestJ, bestDelta = nil, 1e-6
          for j = 0, n do
            if j < i - 1 or j > e then
              local add = cost(key(j), key(i)) + cost(key(e), key(j + 1)) - cost(key(j), key(j + 1))
              local delta = removeGain - add
              if delta > bestDelta then
                -- precedence: moving forward past K[e+1..j], or backward before K[j+1..i-1]
                local ok = true
                local lo, hi = (j > e) and e + 1 or j + 1, (j > e) and j or i - 1
                for m = lo, hi do
                  local km = order[m].key
                  for s = i, e do
                    local ks = order[s].key
                    if (j > e and dependsOn(km, ks)) or (j < i - 1 and dependsOn(ks, km)) then ok = false break end
                  end
                  if not ok then break end
                end
                if ok then bestJ, bestDelta = j, delta end
              end
            end
          end
          if bestJ then
            local seg = {}
            for s = i, e do seg[#seg + 1] = order[s] end
            local rest = {}
            for m = 1, n do
              if m < i or m > e then rest[#rest + 1] = order[m] end
              if m == bestJ then
                for _, s in ipairs(seg) do rest[#rest + 1] = s end
              end
            end
            if bestJ == 0 then
              local front = {}
              for _, s in ipairs(seg) do front[#front + 1] = s end
              for _, s in ipairs(rest) do front[#front + 1] = s end
              rest = front
            end
            order = rest
            improved = true
          else
            i = i + 1
          end
        end
      end
    end
    return order
  end

  local best = improve(order)
  local alt = n > 2 and insertion()
  if alt then
    alt = improve(alt)
    if total(alt) < total(best) - 1e-6 then best = alt end
  end
  return best
end

-- Splits stops into { stops elsewhere }, { stops near the entrance } (pure). Near: same continent and within
-- radius yards of finishPos. A near stop that a stop elsewhere needs (directly or through other stops) stays
-- with the others, so every stop still comes after what it needs.
function Planner.LastStops(stops, posOf, finishPos, radius)
  if not finishPos then return stops, {} end
  local near, byKey = {}, {}
  for _, s in ipairs(stops) do
    byKey[s.key] = s
    local p = posOf(s)
    if p and p.continent == finishPos.continent
      and math.sqrt((p.x - finishPos.x) ^ 2 + (p.y - finishPos.y) ^ 2) <= radius then
      near[s.key] = true
    end
  end
  -- a near stop needed by a stop elsewhere is not "last"; repeat until nothing changes
  local changed = true
  while changed do
    changed = false
    for _, s in ipairs(stops) do
      if not near[s.key] then
        for _, d in ipairs(s.deps or {}) do
          if near[d] and byKey[d] then near[d] = nil; changed = true end
        end
      end
    end
  end
  local first, last = {}, {}
  for _, s in ipairs(stops) do
    if near[s.key] then last[#last + 1] = s else first[#first + 1] = s end
  end
  return first, last
end

------------------------------------------------------------------------
-- Zone set: zones with a quest stop plus zones reached by flight, boat, zeppelin, tram or hearthstone
------------------------------------------------------------------------

function Planner:ZoneSet(route)
  local set = {}
  for _, s in ipairs(route.steps or {}) do
    if QUEST_STOP[s.kind] or ARRIVAL[s.kind] then
      local a = s.area or (s.pos and s.pos.area)
      if a then set[a] = true end
    end
  end
  return set
end

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function Dist(a, b)
  if not a or not b then return 0 end
  if a.continent ~= b.continent then return 1e8 end
  return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

local function ItemName(id)
  if not id then return "the quest item" end
  local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if name and name ~= "" then return name end
  return "item " .. tostring(id)
end

local LEG_VERB = { boat = "Take the boat", zeppelin = "Take the zeppelin", tram = "Take the tram" }

local function LegText(leg)
  if leg.kind == "walk" then return "Walk to " .. tostring(leg.to) end
  if leg.kind == "fly" then return "Fly from " .. tostring(leg.from) .. " to " .. tostring(leg.to) end
  if leg.kind == "hearth" then return "Use your Hearthstone to " .. tostring(leg.to) end
  if leg.kind == "teleport" then return "Teleport to " .. tostring(leg.to) end
  return (LEG_VERB[leg.kind] or leg.kind) .. " from " .. tostring(leg.from) .. " to " .. tostring(leg.to)
end

------------------------------------------------------------------------
-- Plan
------------------------------------------------------------------------

function Planner:Plan(area, opts)
  opts = opts or {}
  local DB, QT, Travel, Chains = ns.Database, ns.QuestTracker, ns.Travel, ns.Chains
  local data = opts.data or {}
  local D = ns.Data or {}
  local quests, steps = data.quests or D.quests or {}, data.steps or D.steps or {}
  local travel = data.travel or ns.TravelData or {}
  local npcs, objects = data.npcs or D.npcs or {}, data.objects or D.objects or {}
  local realNames = npcs == D.npcs
  local ctx = opts.ctx or Travel:GetContext()

  local AddBlocked   -- forward declaration (defined with the blocked list below)
  local route = { area = area, steps = {}, blocked = {}, noPos = {}, inside = {}, unreachable = {}, warnings = {},
    seconds = 0, extra = {}, with = {}, skipped = {}, notWorth = {} }
  -- the dungeons of this route: area first, then opts.with (known, no duplicates)
  local areaSet = { [area] = true }
  for _, w in ipairs(opts.with or {}) do
    if not areaSet[w] then
      areaSet[w] = true
      route.with[#route.with + 1] = w
    end
  end
  local skip = opts.skip or {}

  local start = opts.start or (DQA.NPCScanner and DQA.NPCScanner:GetPlayerWorldPosition())
  if not start then
    route.noStart = true
    route.warnings[1] = "Leave the instance to plan a route"
    return route
  end

  local function Field(qid, k)
    local s, q = steps[qid], quests[qid]
    return (s and s[k]) or (q and q[k])
  end
  local function QName(qid)
    local title = DB:GetCachedQuestTitle(qid)
    if title then return title end
    return Field(qid, "n") or ("Quest " .. tostring(qid))
  end
  local function GiverName(kind, id)
    if realNames then return DB:GetGiverName(kind, id) end
    local rec = (kind == "npc" and npcs[id]) or (kind == "object" and objects[id])
    return (rec and rec.n) or ("#" .. tostring(id))
  end
  local function ZoneName(a) return a and DB:GetZoneName(a) or "" end
  local function DungeonName(a) return DB:GetDungeonName(a) end

  -- Learned giver positions (seen in game) replace the static spawns of that giver.
  local learned = opts.learned
  if learned == nil and realNames then learned = DQA.savedDB and DQA.savedDB.learned end

  -- Spawn positions, resolved once per plan.
  local spawnCache = {}
  local function Spawns(kind, id)
    local ck = kind .. id
    local list = spawnCache[ck]
    if list then return list end
    list = {}
    local rec = (kind == "npc" and npcs[id]) or (kind == "object" and objects[id])
    for _, s in ipairs((rec and rec.s) or {}) do
      local p = DB:ResolvePoint(s[1], s[2], s[3])
      if p then list[#list + 1] = p end
    end
    local l = learned and learned[kind .. ":" .. id]
    if l and l.continent and l.x and l.y then
      -- zone of the learned spot: the nearest static spawn's zone (same continent), else its map's zone
      local a, bestD
      for _, p in ipairs(list) do
        local d = Dist(l, p)
        if p.continent == l.continent and (not bestD or d < bestD) then a, bestD = p.area, d end
      end
      if not a or bestD > Planner.LEARNED_ZONE_RADIUS then a = DB:AreaForMap(l.mapID) or a end
      if a then
        list = { { continent = l.continent, x = l.x, y = l.y, mapID = l.mapID, mapX = l.mapX, mapY = l.mapY,
          area = a, learned = true } }
      end
    end
    spawnCache[ck] = list
    return list
  end
  -- Nearest spawn among the listed npcs/objects; listed = true if any were listed at all.
  local function Nearest(npcList, objList, ref)
    local best, bestD, bestKind, bestID, listed
    for _, pair in ipairs({ { "npc", npcList }, { "object", objList } }) do
      for _, id in ipairs(pair[2] or {}) do
        listed = true
        for _, p in ipairs(Spawns(pair[1], id)) do
          local d = Dist(ref, p)
          if not best or d < bestD then best, bestD, bestKind, bestID = p, d, pair[1], id end
        end
      end
    end
    return best, bestKind, bestID, listed
  end
  local function Givers(qid)
    local g, o = Field(qid, "g"), Field(qid, "o")
    if (g and #g > 0) or (o and #o > 0) then return g, o, false end
    return Field(qid, "gi"), Field(qid, "gio"), true
  end
  -- True when every listed giver is known but has no spawn (pfQuest leaves instance spawns out) and none
  -- was learned in game.
  local function Inside(npcList, objList)
    local any = false
    for _, pair in ipairs({ { "npc", npcList, npcs }, { "object", objList, objects } }) do
      for _, id in ipairs(pair[2] or {}) do
        local rec = pair[3][id]
        if not rec or (rec.s and #rec.s > 0) or #Spawns(pair[1], id) > 0 then return false end
        any = true
      end
    end
    return any
  end
  local function At(p, kind, id)
    local name = GiverName(kind, id)
    return { continent = p.continent, x = p.x, y = p.y, mapID = p.mapID, mapX = p.mapX, mapY = p.mapY,
      area = p.area, name = name }, name
  end

  -- Quest state for Chains
  local cctx = {
    quests = quests, steps = steps, faction = ctx.faction,
    level = ctx.level or QT.level or 0, classID = ctx.classID or QT.classID,
    raceID = ctx.raceID or QT.raceID,
    hasSkill = ctx.hasSkill or function(sk) return QT:HasSkill(sk) end,
    isDone = ctx.isDone or function(q) return QT:IsCompleted(q) end,
    isActive = ctx.isActive or function(q) return QT:IsOnQuest(q) end,
    isReady = ctx.isReady or function(q) return QT:IsReadyForTurnIn(q) end,
    isSkipped = function(q) return skip[q] and true or false end,
    isIgnored = ctx.isIgnored or function(q) return QT:IsIgnored(q) end,
    isNotWorth = ctx.isNotWorth or function(q)
      return DQA.settings and DQA.settings.routeSkipNotWorth and DB:NotWorth(q) ~= nil or false
    end,
    isOutside = ctx.isOutside or function(q) return DB:Where(q) == "out" end,
    needsInLog = ctx.needsInLog or function(q) return DB:NeedsInLog(q) end,
    dungeonName = DungeonName,
    questName = QName,
  }
  do
    local list = {}
    for qid in pairs(skip) do
      if not cctx.isDone(qid) then list[#list + 1] = qid end
    end
    table.sort(list)
    route.skipped = list
  end
  cctx.distanceTo = function(qid)
    local g, o = Givers(qid)
    local p = Nearest(g, o, start)
    return p and Dist(start, p) or 1e9
  end
  local function InRange(a)
    if ctx.level then
      local r = DB.LEVEL_RANGES[a]
      return r ~= nil and ctx.level >= r[1] and ctx.level <= r[2]
    end
    return QT:GetDungeonSummary(a).inRange
  end
  -- Hidden dungeons (Dungeons tab / per character) are never added as "other dungeons".
  local function IsHidden(a)
    if ctx.isHidden then return ctx.isHidden(a) end
    return QT:IsDungeonHidden(a)
  end

  -- Travel graph: built once per plan. Mage teleports are real route legs (ctx.teleports: the route is ordered
  -- around them); the Hearthstone never is: a second graph with it (only when usable) finds optional
  -- shortcuts, shown as step hints.
  local plainCtx = {}
  for k, v in pairs(ctx) do plainCtx[k] = v end
  plainCtx.hearth = nil
  local graph = Travel:NewGraph(travel, plainCtx)
  for _, w in ipairs(graph.warnings) do route.warnings[#route.warnings + 1] = w end
  if ctx.noRune then
    route.warnings[#route.warnings + 1] = "No Rune of Teleportation in your bags: planned without your teleports"
  end
  local hintGraph
  if ctx.hearth then hintGraph = Travel:NewGraph(travel, ctx) end
  local trees, hintTrees = {}, {}
  local posOf = { start = start }
  local function Tree(k)
    local t = trees[k]
    if not t then t = graph:From(posOf[k], k == "start"); trees[k] = t end
    return t
  end
  -- Optional shortcut from stop key `from` to pos, if it saves at least HINT_MIN over `cost`.
  local function Hint(from, pos, cost)
    if not hintGraph then return nil end
    local t = hintTrees[from]
    if not t then t = hintGraph:From(posOf[from], from == "start"); hintTrees[from] = t end
    local c, legs = hintGraph:Cost(t, pos)
    if c == INF or cost - c < Planner.HINT_MIN then return nil end
    local kind, spell, parts = nil, nil, {}
    for _, l in ipairs(legs or {}) do
      if (l.kind == "hearth" or l.kind == "teleport") and not kind then kind, spell = l.kind, l.spell end
      if l.kind ~= "walk" and #parts < 3 then
        local text = LegText(l)
        parts[#parts + 1] = #parts == 0 and text or (string.lower(string.sub(text, 1, 1)) .. string.sub(text, 2))
      end
    end
    if not kind then return nil end
    return { kind = kind, spell = spell, text = table.concat(parts, ", then "), saves = cost - c }
  end
  local startTree = Tree("start")

  local entrance
  if not opts.turnIn then
    local e = travel.entrances and travel.entrances[area]
    local p = e and DB:ResolvePoint(e[1], e[2], e[3])
    if p then
      entrance = { continent = p.continent, x = p.x, y = p.y, mapID = p.mapID, mapX = p.mapX, mapY = p.mapY,
        area = p.area, name = DungeonName(area) }
      if graph:Cost(startTree, entrance) == INF then
        route.warnings[#route.warnings + 1] = "The entrance of " .. DungeonName(area) .. " is unreachable"
        entrance = nil
      end
    else
      route.warnings[#route.warnings + 1] = "No known entrance position for " .. DungeonName(area)
    end
  end
  posOf.finish = entrance

  -- Stops of one StepPlan: { plan, stops = {...}, bad = nil|"noPos"|"unreachable" }
  local function BuildGroup(plan)
    local qid = plan.qid
    local g = { plan = plan, qid = qid, stops = {} }
    local name = QName(qid)
    local pickupPos, objPos
    if plan.pickup then
      local gn, go, item = Givers(qid)
      local p, kind, id = Nearest(gn, go, start)
      if not p then
        -- a dungeon quest whose givers have no spawn at all is offered inside the instance (Seed of Life);
        -- so is one without any known giver whose objectives are all inside (Forever dungeons: drops)
        local st = steps[qid]
        local none = #(gn or {}) == 0 and #(go or {}) == 0 and st and st.ins ~= nil
        -- (an item-started one too when every dropper is known and spawnless: The Essence of Eranikus)
        g.bad = (plan.target and (Inside(gn, go) or none)) and "inside" or "noPos"
        return g
      end
      local pos, who = At(p, kind, id)
      pickupPos = pos
      g.stops[#g.stops + 1] = { key = qid .. ":p", kind = "pickup", qid = qid, owner = plan.owner, pos = pos,
        text = item and ("Loot " .. ItemName(Field(qid, "it")) .. " from " .. who) or ("Pick up " .. name),
        sub = who .. ", " .. ZoneName(pos.area) }
    end
    if plan.objective then
      local t, to = Field(qid, "t"), Field(qid, "to")
      local p, kind, id, listed = Nearest(t, to, pickupPos or start)
      -- an outside objective of a dungeon quest without a known spot: no stop (done on the way in)
      if listed and not p and not plan.outside then g.bad = "noPos" return g end
      local spot
      if not p then
        -- objective spots without an NPC or object (Forever extras: an area to explore)
        local ref = pickupPos or start
        for _, s in ipairs(Field(qid, "op") or {}) do
          local sp = DB:ResolvePoint(s[1], s[2], s[3])
          if sp and (not spot or Dist(ref, sp) < Dist(ref, spot)) then spot = sp end
        end
      end
      if spot then
        local pos = { continent = spot.continent, x = spot.x, y = spot.y, mapID = spot.mapID, mapX = spot.mapX,
          mapY = spot.mapY, area = spot.area, name = "Objective" }
        objPos = pos
        g.stops[#g.stops + 1] = { key = qid .. ":o", kind = "objective", qid = qid, owner = plan.owner, pos = pos,
          text = "Complete " .. name, sub = ZoneName(pos.area) }
      elseif p then
        local pos, who = At(p, kind, id)
        objPos = pos
        g.stops[#g.stops + 1] = { key = qid .. ":o", kind = "objective", qid = qid, owner = plan.owner, pos = pos,
          text = "Complete " .. name .. (plan.outside and " (outside the dungeon)" or ""),
          sub = who .. ", " .. ZoneName(pos.area) }
      end
    end
    if plan.handin and not plan.target then
      local p, kind, id = Nearest(Field(qid, "e"), Field(qid, "eo"), objPos or pickupPos or start)
      if not p then g.bad = "noPos" return g end
      local pos, who = At(p, kind, id)
      g.stops[#g.stops + 1] = { key = qid .. ":h", kind = "handin", qid = qid, owner = plan.owner, pos = pos,
        text = "Turn in " .. name, sub = who .. ", " .. ZoneName(pos.area) }
    end
    for _, s in ipairs(g.stops) do
      if graph:Cost(startTree, s.pos) == INF then g.bad = "unreachable" return g end
    end
    -- dependencies inside the quest and on the previous chain step
    local prev
    for _, s in ipairs(g.stops) do
      s.deps = { prev and prev.key or nil }
      prev = s
    end
    if plan.after and g.stops[1] then
      local d = g.stops[1].deps
      d[#d + 1] = plan.after .. ":h"
    end
    return g
  end

  -- Main dungeon
  local function AddUnique(list, v)
    for _, x in ipairs(list) do
      if x == v then return end
    end
    list[#list + 1] = v
  end
  local blockedSeen = {}
  AddBlocked = function(qid, reason)
    if blockedSeen[qid] or reason == "skipped" then return end   -- skipped quests: route.skipped
    blockedSeen[qid] = true
    route.blocked[#route.blocked + 1] = { qid, reason, qid = qid, reason = reason }
  end
  local Block = AddBlocked
  local runs = {}
  local function AddRuns(list, owner)
    for _, r in ipairs(list) do
      runs[#runs + 1] = { qid = r.qid or r[1], dungeon = r.dungeon or r[2], owner = owner }
    end
  end

  local groups, crumbs, badQ, inRoute = {}, {}, {}, {}

  -- Never route two mutually exclusive quests: returns the routed quest that qid excludes or that excludes qid.
  local function Excludes(qid)
    for _, x in ipairs(Field(qid, "x") or {}) do
      if inRoute[x] then return x end
    end
    for r in pairs(inRoute) do
      for _, x in ipairs(Field(r, "x") or {}) do
        if x == qid then return r end
      end
    end
    return nil
  end

  -- Quests that must be in the log when plan.qid starts (QuestNotes `log`): each needs a routed pickup stop
  -- (groupOf(need)); plan.qid's pickup then comes after it and before the needed quest's hand-in, if any.
  -- Returns the first quest that is not routed (nothing is changed then), else nil.
  local function LinkNeeds(plan, g, groupOf)
    local pick = g.stops[1] and g.stops[1].kind == "pickup" and g.stops[1]
    if not plan.needs or not pick then return nil end
    for _, need in ipairs(plan.needs) do
      local ng = groupOf(need)
      if not (ng and ng.stops and ng.stops[1] and ng.stops[1].key == need .. ":p") then return need end
    end
    for _, need in ipairs(plan.needs) do
      local ng = groupOf(need)
      pick.deps[#pick.deps + 1] = need .. ":p"
      for _, s in ipairs(ng.stops) do
        if s.key == need .. ":h" then s.deps[#s.deps + 1] = pick.key end
      end
    end
    return nil
  end
  local function NeedsText(need) return "needs " .. QName(need) .. " in your quest log" end

  -- Adds the plans of one dungeon of this route (area or opts.with); returns the number of quests with stops.
  local function AddPlans(exp, owner)
    for _, b in ipairs(exp.blocked) do AddBlocked(b.qid or b[1], b.reason or b[2]) end
    for _, q in ipairs(exp.notWorth or {}) do AddUnique(route.notWorth, q) end
    AddRuns(exp.runs, owner)
    local count = 0
    for _, plan in ipairs(exp.plans) do
      if not inRoute[plan.qid] then
        local g = BuildGroup(plan)
        local x = owner ~= area and Excludes(plan.qid)
        local missing = not g.bad and not x and LinkNeeds(plan, g, function(q) return inRoute[q] end)
        if plan.breadcrumbFor then
          if not g.bad and not x then crumbs[#crumbs + 1] = g end
        elseif g.bad or badQ[plan.after or false] or x or missing then
          badQ[plan.qid] = true
          if x then
            Block(plan.qid, "excludes " .. QName(x))
          elseif missing then
            Block(plan.qid, NeedsText(missing))
          elseif g.bad == "inside" then
            route.inside[#route.inside + 1] = plan.qid
          elseif g.bad == "noPos" then
            route.noPos[#route.noPos + 1] = plan.qid
          elseif g.bad == "unreachable" then
            route.unreachable[#route.unreachable + 1] = plan.qid
          else
            Block(plan.qid, "needs " .. QName(plan.after))
          end
        else
          groups[#groups + 1] = g
          inRoute[plan.qid] = g
          if #g.stops > 0 then count = count + 1 end
        end
      end
    end
    return count
  end

  if opts.turnIn then
    -- turn-in route: the route's dungeons' quests in the log (own quests and quests with objectives inside)
    route.turnIn = true
    local ids, seen, ownerOf = {}, {}, {}
    local function consider(qid, rec)
      if not seen[qid] and (areaSet[rec.d] or areaSet[rec.ins]) and cctx.isActive(qid) then
        seen[qid] = true
        ids[#ids + 1] = qid
        ownerOf[qid] = (rec.d == area or rec.ins == area) and area or (areaSet[rec.d] and rec.d) or rec.ins
      end
    end
    for qid, rec in pairs(quests) do consider(qid, rec) end
    for qid, rec in pairs(steps) do consider(qid, rec) end
    table.sort(ids)
    local byOwner = { [area] = { plans = {}, blocked = {}, runs = {} } }
    for _, w in ipairs(route.with) do byOwner[w] = { plans = {}, blocked = {}, runs = {} } end
    for _, qid in ipairs(ids) do
      local e = byOwner[ownerOf[qid]]
      if skip[qid] then
        -- left out (route.skipped)
      elseif cctx.isReady(qid) then
        e.plans[#e.plans + 1] = { qid = qid, owner = ownerOf[qid], handin = true }
      else
        AddBlocked(qid, "not ready to turn in yet")
      end
    end
    AddPlans(byOwner[area], area)
    for _, w in ipairs(route.with) do
      local n = AddPlans(byOwner[w], w)
      if n > 0 then route.extra[w] = n end
    end
  else
    AddPlans(Chains:Expand(area, cctx), area)
    for _, w in ipairs(route.with) do
      local n = AddPlans(Chains:Expand(w, cctx), w)
      if n > 0 then route.extra[w] = n end
    end
  end

  local function Collect(list)
    local out = {}
    for _, g in ipairs(list) do
      for _, s in ipairs(g.stops) do out[#out + 1] = s; posOf[s.key] = s.pos end
    end
    return out
  end
  local function Cost(a, b)
    local to = posOf[b]
    if not to then return BIG end
    return (graph:Cost(Tree(a), to))
  end

  local function Build(order)
    local out, total = {}, 0
    local minWalk = Travel.CONST.ARRIVE * Travel.CONST.DETOUR / Travel.CONST.RUN
    -- legs, then the hint (if any) on the first step of this stretch (a leg or the stop itself)
    local pendingHint
    local function addLegs(legs, hint)
      pendingHint = hint
      for _, l in ipairs(legs or {}) do
        if l.kind ~= "walk" or l.cost == nil or l.cost >= minWalk then
          out[#out + 1] = { kind = l.kind, text = LegText(l), sub = ZoneName(l.area), pos = l.pos, area = l.area,
            from = l.from, to = l.to, fromId = l.fromId, toId = l.toId, cost = l.cost, done = false,
            spell = l.spell, hint = pendingHint }
          pendingHint = nil
        end
      end
    end
    local prev = "start"
    local skippedQ, skippedKey = {}, {}
    for _, s in ipairs(order) do
      local depSkipped
      for _, d in ipairs(s.deps or {}) do
        if skippedKey[d] then depSkipped = d break end
      end
      local c, legs
      if not skippedQ[s.qid] and not depSkipped then c, legs = graph:Cost(Tree(prev), s.pos) end
      if skippedQ[s.qid] then
        skippedKey[s.key] = true
      elseif depSkipped then
        skippedKey[s.key], skippedQ[s.qid] = true, true
        local dq = tonumber((depSkipped:match("^(%d+):")))
        AddBlocked(s.qid, "needs " .. QName(dq or depSkipped))
      elseif c == INF then
        skippedKey[s.key], skippedQ[s.qid] = true, true
        AddUnique(route.unreachable, s.qid)
      else
        addLegs(legs, Hint(prev, s.pos, c))
        total = total + c
        out[#out + 1] = { kind = s.kind, qid = s.qid, owner = s.owner, text = s.text, sub = s.sub, pos = s.pos,
          area = s.pos.area, cost = c, done = false, hint = pendingHint }
        pendingHint = nil
        prev = s.key
      end
    end
    for _, r in ipairs(runs) do
      -- only runs of an instance other than the quest's owner dungeon: the owner's own objectives are what
      -- that dungeon's run is for
      if r.dungeon ~= r.owner then
        out[#out + 1] = { kind = "run", qid = r.qid, owner = r.owner, sub = "", done = false,
          text = "Run " .. DungeonName(r.dungeon) .. " for " .. QName(r.qid) }
      end
    end
    if entrance then
      local c, legs = graph:Cost(Tree(prev), entrance)
      if c < INF then
        addLegs(legs, Hint(prev, entrance, c))
        total = total + c
        out[#out + 1] = { kind = "enter", owner = area, text = "Enter " .. DungeonName(area), sub = ZoneName(entrance.area),
          pos = entrance, area = entrance.area, cost = c, done = false, hint = pendingHint }
        pendingHint = nil
      else
        AddUnique(route.warnings, "The dungeon entrance is unreachable from the last stop")
      end
    end
    return out, total
  end

  local lastOrder
  local function OrderAndBuild(list)
    local stops = Collect(list)
    -- stops at the entrance come last: ordered from the last stop elsewhere to the entrance
    local first, last = Planner.LastStops(stops, function(s) return s.pos end, entrance, self.ENTRANCE_NEAR)
    local order = self:OrderStops(first, Cost, "start", entrance and "finish" or nil)
    if #last > 0 then
      local tail = self:OrderStops(last, Cost, order[#order] and order[#order].key or "start", "finish")
      for _, s in ipairs(tail) do order[#order + 1] = s end
    end
    lastOrder = order
    route.steps, route.seconds = Build(order)
  end

  OrderAndBuild(groups)

  if opts.turnIn then
    -- On the way: ready quests of other (not hidden) dungeons, cheapest insertion first, while <= the limit.
    -- Candidates: dungeon quests of other dungeons and chain steps whose objectives are inside another dungeon.
    local cands, candSeen = {}, {}
    local function cand(qid, owner)
      if candSeen[qid] or not owner or areaSet[owner] or inRoute[qid] or IsHidden(owner) or skip[qid]
        or not cctx.isActive(qid) or not cctx.isReady(qid) then return end
      candSeen[qid] = true
      local g = BuildGroup({ qid = qid, owner = owner, handin = true })
      if not g.bad and g.stops[1] then
        local s = g.stops[1]
        posOf[s.key] = s.pos
        cands[#cands + 1] = { qid = qid, owner = owner, stop = s }
      end
    end
    for qid, rec in pairs(quests) do cand(qid, rec.d) end
    for qid, rec in pairs(steps) do cand(qid, rec.ins) end
    table.sort(cands, function(a, b) return a.qid < b.qid end)
    local order = lastOrder or {}
    while #cands > 0 do
      local bestI, bestPos, bestDelta
      for ci, c in ipairs(cands) do
        local prev = "start"
        for i = 1, #order + 1 do
          local nxt = order[i]
          local delta = Cost(prev, c.stop.key)
          if nxt then delta = delta + Cost(c.stop.key, nxt.key) - Cost(prev, nxt.key) end
          if not bestDelta or delta < bestDelta then bestI, bestPos, bestDelta = ci, i, delta end
          if nxt then prev = nxt.key end
        end
      end
      if not bestDelta or bestDelta > Planner.TURNIN_DETOUR then break end
      local c = table.remove(cands, bestI)
      table.insert(order, bestPos, c.stop)
      inRoute[c.qid] = true
      route.extra[c.owner] = (route.extra[c.owner] or 0) + 1
    end
    -- the rest is too far off this route: listed (Notes > Also ready elsewhere), never forgotten silently
    table.sort(cands, function(a, b) return a.qid < b.qid end)
    route.elsewhere = {}
    for _, c in ipairs(cands) do
      route.elsewhere[#route.elsewhere + 1] = { qid = c.qid, owner = c.owner, pos = c.stop.pos, sub = c.stop.sub }
    end
    route.steps, route.seconds = Build(order)
    return route
  end

  -- Additions: breadcrumbs and (checkbox) other dungeons, only with every stop in the route's zone set.
  local zones = self:ZoneSet(route)
  local function AllIn(g)
    for _, s in ipairs(g.stops) do
      if not zones[s.pos.area] then return false end
    end
    return true
  end
  local added = false
  local function AddCrumbs(list)
    for _, c in ipairs(list) do
      local target = inRoute[c.plan.breadcrumbFor]
      local targetPickup = target and target.stops[1] and target.stops[1].kind == "pickup" and target.stops[1]
      if targetPickup and not inRoute[c.qid] and #c.stops > 0 and AllIn(c) then
        local d = targetPickup.deps
        d[#d + 1] = c.stops[#c.stops].key
        groups[#groups + 1] = c
        inRoute[c.qid] = c
        added = true
      end
    end
  end
  AddCrumbs(crumbs)

  if opts.includeOthers then
    local others, seenArea = {}, {}
    for a in pairs(areaSet) do seenArea[a] = true end
    for _, q in pairs(quests) do
      if q.d and not seenArea[q.d] then seenArea[q.d] = true; others[#others + 1] = q.d end
    end
    table.sort(others)
    for _, other in ipairs(others) do
      if InRange(other) and not IsHidden(other) then
        -- Per quest (3.9.1): a quest is added when its whole chain fits (positions known, every stop in the
        -- zone set, nothing exclusive with a routed quest); the dungeon's other quests may stay out.
        local ox = Chains:Expand(other, cctx)
        local ok, gOf, failed, ocrumbs = {}, {}, {}, {}
        for _, plan in ipairs(ox.plans) do
          if inRoute[plan.qid] then
            ok[plan.qid] = true
          else
            local g = BuildGroup(plan)
            if plan.breadcrumbFor then
              if not g.bad and not Excludes(plan.qid) then ocrumbs[#ocrumbs + 1] = g end
            elseif not g.bad and AllIn(g) and not Excludes(plan.qid) and (not plan.after or ok[plan.after])
                and not LinkNeeds(plan, g, function(q) return inRoute[q] or gOf[q] end) then
              ok[plan.qid], gOf[plan.qid] = true, g
            else
              failed[#failed + 1] = plan
            end
          end
        end
        -- chain steps that only lead to a quest that does not fit are a wasted detour: left out
        local function Ancestors(qid, into)
          while qid and gOf[qid] and not into[qid] do
            into[qid] = true
            qid = gOf[qid].plan.after
          end
        end
        local needed, wasted = {}, {}
        for _, plan in ipairs(ox.plans) do
          if gOf[plan.qid] and plan.target then Ancestors(plan.qid, needed) end
        end
        for _, plan in ipairs(failed) do Ancestors(plan.after, wasted) end
        local keep, list, count = {}, {}, 0
        for _, plan in ipairs(ox.plans) do
          local g = gOf[plan.qid]
          if g and not (wasted[plan.qid] and not needed[plan.qid])
              and (not plan.after or inRoute[plan.after] or keep[plan.after]) then
            keep[plan.qid] = true
            list[#list + 1] = g
            if #g.stops > 0 then count = count + 1 end
          end
        end
        if count > 0 then
          for _, g in ipairs(list) do
            groups[#groups + 1] = g
            inRoute[g.qid] = g
          end
          route.extra[other] = count
          added = true
          AddCrumbs(ocrumbs)
          for _, b in ipairs(ox.blocked) do AddBlocked(b.qid or b[1], b.reason or b[2]) end
          local orun = {}
          for _, r in ipairs(ox.runs) do
            if keep[r.qid or r[1]] or inRoute[r.qid or r[1]] then orun[#orun + 1] = r end
          end
          AddRuns(orun, other)
        end
      end
    end
  end

  if added then OrderAndBuild(groups) end

  -- Quest log limit
  local now = Planner.QuestLogCount()
  if now then
    local held = now
    local peak = held
    for _, s in ipairs(route.steps) do
      if s.kind == "pickup" then
        held = held + 1
        if held > peak then peak = held end
      elseif s.kind == "handin" then
        held = held - 1
      end
    end
    local max = Planner.QuestLogMax()
    if peak > max then
      route.warnings[#route.warnings + 1] = "Your quest log will be full (" .. peak .. "/" .. max .. "): you have " ..
        now .. " quests, the route picks up " .. (peak - now) .. " more before handing any in"
    end
  end

  return route
end

------------------------------------------------------------------------
-- Progress tracking
------------------------------------------------------------------------

Planner.active = nil   -- the open route (set by DQA.Route)

-- Ticks off steps from the quest state and the player position (pos may be nil: instance).
-- Done steps stay done. Returns true when any step changed.
function Planner:UpdateProgress(route, pos)
  if not route or not route.steps then return false end
  local QT = DQA.QuestTracker
  local arrive = DQA.Travel and DQA.Travel.CONST.ARRIVE or 60
  local changed = false
  -- Steps never un-tick: once done they stay done, even if the quest state later regresses.
  local function mark(s)
    if not s.done then
      s.done = true
      changed = true
    end
  end
  local steps = route.steps
  for _, s in ipairs(steps) do
    if not s.done then
      local q = s.qid
      if s.kind == "pickup" then
        if q and (QT:IsCompleted(q) or QT:IsOnQuest(q)) then mark(s) end
      elseif s.kind == "objective" or s.kind == "run" then
        if q and (QT:IsCompleted(q) or QT:IsReadyForTurnIn(q)) then mark(s) end
      elseif s.kind == "handin" then
        if q and QT:IsCompleted(q) then mark(s) end
      end
    end
  end
  -- Travel legs and the entrance: arrival, or (legs only) a later quest stop already done.
  local laterQuestDone = false
  for i = #steps, 1, -1 do
    local s = steps[i]
    if QUEST_STOP[s.kind] then
      if s.done then laterQuestDone = true end
    elseif not s.done then
      local arrived = pos and s.pos and pos.continent == s.pos.continent
        and DQA.Utils.Distance(pos.x, pos.y, s.pos.x, s.pos.y) <= arrive
      if s.kind == "enter" then
        if arrived then mark(s) end
      elseif s.kind ~= "run" and (arrived or laterQuestDone) then
        mark(s)
      end
    end
  end
  return changed
end

-- Index of the first step that is not done, or nil.
function Planner:CurrentIndex(route)
  if not route or not route.steps then return nil end
  for i, s in ipairs(route.steps) do
    if not s.done then return i end
  end
  return nil
end

-- Called by the scanner tick and on quest changes.
-- force: redraw even when no step changed (e.g. quest titles arrived).
function Planner:RefreshActive(pos, force)
  if not self.active then return end
  local changed = self:UpdateProgress(self.active, pos)
  if (changed or force) and DQA.Route then
    DQA.Route:Refresh()
  end
end

-- QuestTracker loads after this file, so hook it on initialize.
function Planner:OnInitialize()
  DQA.QuestTracker:OnChange(function()
    Planner:RefreshActive(DQA.NPCScanner and DQA.NPCScanner:GetPlayerWorldPosition() or nil, true)
  end)
end
