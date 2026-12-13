--[[
  DungeonQuestAlert - Travel.lua
  Travel graph for the route guide: walking, flight paths the character knows, boats/zeppelins/trams,
  the hearthstone (used at most once, at the start) and mage teleports (ctx.teleports: usable from anywhere,
  at any point of the route, as often as they pay off). The Planner routes with teleports (route steps) but
  without the hearthstone, and uses a second graph with it only for optional shortcut hints
  (settings.routeShortcuts). The hub table (all-pairs costs between flight nodes and
  transport docks) is built once per graph; per query only a cheap combination step runs.

  The static data (Data/TravelData.lua) is ns.TravelData.
]]

local _, ns = ...
local DQA = ns
local Travel = DQA:RegisterModule("Travel", {})
Travel.data = ns.TravelData

Travel.CONST = { RUN = 7, DETOUR = 1.3, FLY = 30, FLY_OVERHEAD = 20, HEARTH = 30, HEARTH_ITEM = 6948, ARRIVE = 60,
  TELEPORT = 30, RUNE_ITEM = 17031 }   -- TELEPORT: 10 s cast + loading screen; RUNE_ITEM: Rune of Teleportation
local C = Travel.CONST
local INF = math.huge

local CONTINENT_NAMES = { [0] = "Eastern Kingdoms", [1] = "Kalimdor", [530] = "Outland", [571] = "Northrend" }

function Travel:OnInitialize()
  DQA:RegisterEvent("TAXIMAP_OPENED", self, "OnTaxiMapOpened")
end

------------------------------------------------------------------------
-- Context
------------------------------------------------------------------------

local function HearthReady()
  local fn = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
  if GetItemCount and GetItemCount(C.HEARTH_ITEM) <= 0 then return false end
  if not fn then return true end
  local start, duration = fn(C.HEARTH_ITEM)
  return not start or start == 0 or not duration or duration == 0
end

-- Position of the inn the hearthstone returns to (nil: unknown bind location or on cooldown).
function Travel:GetHearthPos(data)
  data = data or self.data
  if not HearthReady() then return nil end
  local bind = GetBindLocation and GetBindLocation()
  if not bind or bind == "" then return nil end
  for _, inn in ipairs(data.inns or {}) do
    if C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(inn.sub) == bind then
      return ns.Database:ResolvePoint(inn.a, inn.x, inn.y), bind
    end
  end
  return nil
end

local MAGE = 8   -- classID

-- Is the player a mage? (Options greys the teleport setting out for other classes.)
function Travel:IsMage()
  local _, _, classID = UnitClass("player")
  return classID == MAGE
end

-- Mage teleports usable now: { { pos, name, spell } } for the player's faction, known spells and a rune in
-- the bags; empty for other classes.
function Travel:GetTeleports(data)
  data = data or self.data
  local list = {}
  if not self:IsMage() then return list end
  if GetItemCount and GetItemCount(C.RUNE_ITEM) <= 0 then return list end
  local known = IsPlayerSpell or IsSpellKnown
  if not known then return list end
  local faction = UnitFactionGroup("player") == "Horde" and "H" or "A"
  local ids = {}
  for id in pairs(data.teleports or {}) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local t = data.teleports[id]
    if t.f == faction and known(id) then
      local pos = ns.Database:ResolvePoint(t.a, t.x, t.y)
      local name = GetSpellInfo and GetSpellInfo(id)
      if pos then list[#list + 1] = { pos = pos, name = t.n, spell = id, spellName = name } end
    end
  end
  return list
end

-- A mage who knows a teleport of their faction but has no Rune of Teleportation in the bags.
function Travel:MissingRune(data)
  data = data or self.data
  if not self:IsMage() or not GetItemCount or GetItemCount(C.RUNE_ITEM) > 0 then return false end
  local known = IsPlayerSpell or IsSpellKnown
  if not known then return false end
  local faction = UnitFactionGroup("player") == "Horde" and "H" or "A"
  for id, t in pairs(data.teleports or {}) do
    if t.f == faction and known(id) then return true end
  end
  return false
end

-- hearth: only for the optional shortcut hints (settings.routeShortcuts). Mage teleports are part of the route
-- itself (settings.routeTeleports): a mage travels by teleport whenever it is the fastest way.
function Travel:GetContext()
  local S = DQA.settings
  local shortcuts = S and S.routeShortcuts
  local hearth, bind
  if shortcuts then hearth, bind = self:GetHearthPos() end
  return {
    faction = UnitFactionGroup("player") == "Horde" and "H" or "A",
    known = (DQA.charDB and DQA.charDB.flights) or {},
    hearth = hearth,
    hearthName = bind,
    teleports = (S and S.routeTeleports ~= false) and self:GetTeleports() or {},
    noRune = (S and S.routeTeleports ~= false) and self:MissingRune() or nil,
  }
end

------------------------------------------------------------------------
-- Graph
------------------------------------------------------------------------

local function Dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local function WalkCost(a, b)
  if a.continent ~= b.continent then return INF end
  return Dist(a, b) * C.DETOUR / C.RUN
end

local Graph = {}
Graph.__index = Graph

-- Zones of a point: a crossing hub has both of its zones, any other point its area (else the area of its
-- map, e.g. the player's position). nil = unknown. Cached per point table.
function Graph:Zones(pos)
  local z = self.zcache[pos]
  if z == nil then
    if pos.zones then z = pos.zones
    else
      local a = pos.area or (pos.mapID and ns.Database:AreaForMap(pos.mapID))
      z = a and { a } or false
    end
    self.zcache[pos] = z
  end
  return z or nil
end

-- Walking seconds between two points of one continent (straight line x DETOUR at RUN speed).
-- Zone crossings (data.crossings): between two zones that have crossing data, walking directly is only
-- possible inside one zone (or to / from a crossing of that zone); the way to another zone leads through
-- crossings (crossing hubs in the graph). A point in a zone without crossing data walks freely (old rule).
function Graph:Walk(a, b)
  if a.continent ~= b.continent then return INF end
  local covered = self.covered
  if covered then
    local za, zb = self:Zones(a), self:Zones(b)
    if za and zb then
      local free = false
      for i = 1, #za do if not covered[za[i]] then free = true end end
      for i = 1, #zb do if not covered[zb[i]] then free = true end end
      if not free then
        local meet = false
        for i = 1, #za do for j = 1, #zb do if za[i] == zb[j] then meet = true end end end
        if not meet then return INF end
      end
    end
  end
  return WalkCost(a, b)
end

local function FactionOK(f, ctx) return f == nil or f == "N" or f == ctx.faction end

function Travel:NewGraph(data, ctx)
  local DB = ns.Database
  local g = setmetatable({ ctx = ctx, hubs = {}, warnings = {}, zcache = setmetatable({}, { __mode = "k" }) }, Graph)
  local hubs, byKey = g.hubs, {}

  local function addHub(key, pos, name, kind, nodeId)
    if byKey[key] then return byKey[key] end
    local h = { pos = pos, name = name, kind = kind, idx = #hubs + 1, nodeId = nodeId }
    hubs[h.idx] = h
    byKey[key] = h
    return h
  end

  -- Usable flight nodes
  local ids = {}
  for id in pairs(data.flights or {}) do ids[#ids + 1] = id end
  table.sort(ids)
  local unseen, unseenList = {}, {}
  for _, id in ipairs(ids) do
    local f = data.flights[id]
    if not f.off and FactionOK(f.f, ctx) then
      local pos = DB:ResolvePoint(f.a, f.x, f.y)
      if pos then
        local seen = ctx.known and ctx.known[pos.continent]
        if seen == nil then
          if not unseen[pos.continent] then
            unseen[pos.continent] = true
            unseenList[#unseenList + 1] = pos.continent
          end
        end
        if seen == nil or seen[id] then addHub("f" .. id, pos, f.n, "fly", id) end
      end
    end
  end
  for _, cont in ipairs(unseenList) do
    g.warnings[#g.warnings + 1] = "Flight paths not verified for " ..
      (CONTINENT_NAMES[cont] or ("continent " .. cont)) .. " - open any flight master"
  end

  -- Transport endpoints
  local transports = {}
  for _, t in ipairs(data.transports or {}) do
    if not t.off and FactionOK(t.f, ctx) then
      local pa, pb = DB:ResolvePoint(t.a[1], t.a[2], t.a[3]), DB:ResolvePoint(t.b[1], t.b[2], t.b[3])
      if pa and pb then
        local ha = addHub("d" .. t.a[1] .. ":" .. t.a[2] .. ":" .. t.a[3], pa, t.a[4], "dock")
        local hb = addHub("d" .. t.b[1] .. ":" .. t.b[2] .. ":" .. t.b[3], pb, t.b[4], "dock")
        transports[#transports + 1] = { ha, hb, t }
      end
    end
  end

  -- Zone crossings: walkable border points between two zones (hub kind "pass")
  local covered = {}
  for i, c in ipairs(data.crossings or {}) do
    local pos = DB:ResolvePoint(c.a, c.x, c.y)
    if pos then
      pos.zones = { c.a, c.b }
      covered[c.a], covered[c.b] = true, true
      local h = addHub("c" .. i, pos, c.n or (DB:GetZoneName(c.a) .. " / " .. DB:GetZoneName(c.b)), "pass")
      h.zones = pos.zones
    end
  end
  if next(covered) then g.covered = covered end

  -- Mage teleport arrival points
  local ports = {}
  for _, t in ipairs(ctx.teleports or {}) do
    local h = addHub("t" .. t.spell, t.pos, t.name, "port")
    h.spell = t.spell
    ports[#ports + 1] = h
  end
  g.ports = ports

  -- Direct edges: walking between hubs of one continent, then flight links, transports and teleports
  local N = #hubs
  local D, nxt, ek, ec = {}, {}, {}, {}
  for i = 1, N do
    local Di, ni = {}, {}
    for j = 1, N do
      Di[j] = i == j and 0 or g:Walk(hubs[i].pos, hubs[j].pos)
      if Di[j] < INF then ni[j] = j; ek[i * (N + 1) + j] = "walk"; ec[i * (N + 1) + j] = Di[j] end
    end
    D[i], nxt[i] = Di, ni
  end
  local function addEdge(a, b, kind, cost)
    local i, j = a.idx, b.idx
    if i == j then return end
    local key = i * (N + 1) + j
    if cost < D[i][j] then
      D[i][j], nxt[i][j], ek[key], ec[key] = cost, j, kind, cost
    end
  end
  -- Flights: shortest path over the links among usable nodes (flight-only subgraph), then one direct
  -- hub-to-hub edge per pair with the overhead charged once (one ticket = one flight).
  local fh, F = {}, 0
  for _, h in ipairs(hubs) do if h.kind == "fly" then F = F + 1; fh[F] = h end end
  local fidx = {}
  for i = 1, F do fidx[fh[i].idx] = i end
  local FD = {}
  for i = 1, F do
    FD[i] = {}
    for j = 1, F do FD[i][j] = i == j and 0 or INF end
  end
  for _, l in ipairs(data.links or {}) do
    local a, b = byKey["f" .. l[1]], byKey["f" .. l[2]]
    if a and b and a.pos.continent == b.pos.continent then
      local i, j = fidx[a.idx], fidx[b.idx]
      local d = Dist(a.pos, b.pos)
      if d < FD[i][j] then FD[i][j], FD[j][i] = d, d end
    end
  end
  for k = 1, F do
    local FDk = FD[k]
    for i = 1, F do
      local FDi = FD[i]
      local dik = FDi[k]
      if dik < INF then
        for j = 1, F do
          local nd = dik + FDk[j]
          if nd < FDi[j] then FDi[j] = nd end
        end
      end
    end
  end
  for i = 1, F do
    for j = 1, F do
      if i ~= j and FD[i][j] < INF then addEdge(fh[i], fh[j], "fly", FD[i][j] / C.FLY + C.FLY_OVERHEAD) end
    end
  end
  for _, tr in ipairs(transports) do
    addEdge(tr[1], tr[2], tr[3].k, tr[3].cost)
    if not tr[3].oneway then addEdge(tr[2], tr[1], tr[3].k, tr[3].cost) end   -- oneway: a -> b only
  end
  -- Mage teleports: from every hub (any continent) to the arrival point
  for _, p in ipairs(ports) do
    for i = 1, N do addEdge(hubs[i], p, "teleport", C.TELEPORT) end
  end

  -- Floyd-Warshall over the hubs (once per graph)
  for k = 1, N do
    local Dk = D[k]
    for i = 1, N do
      local Di = D[i]
      local dik = Di[k]
      if dik < INF then
        local ni, nik = nxt[i], nxt[i][k]
        for j = 1, N do
          local nd = dik + Dk[j]
          if nd < Di[j] then Di[j] = nd; ni[j] = nik end
        end
      end
    end
  end
  g.D, g.nxt, g.ek, g.ec, g.N = D, nxt, ek, ec, N
  return g
end

------------------------------------------------------------------------
-- Queries
------------------------------------------------------------------------

-- Cheapest cost from pos to every hub. allowHearth: the hearthstone may be used as the first step.
-- A mage teleport can always be the first step (its arrival point is a hub reached in C.TELEPORT).
function Graph:From(pos, allowHearth)
  local hubs, D, N = self.hubs, self.D, self.N
  local ctx = self.ctx
  local hearth = allowHearth and ctx.hearth or nil
  local tree = { pos = pos, hearth = hearth, best = {}, src = {}, viaHearth = {}, viaPort = {} }
  local best, src, via, viaPort = tree.best, tree.src, tree.viaHearth, tree.viaPort
  for h = 1, N do best[h] = INF end
  for s = 1, N do
    local hub = hubs[s]
    local d0, usedHearth, usedPort = self:Walk(pos, hub.pos), false, false
    if hearth then
      local hc = C.HEARTH + self:Walk(hearth, hub.pos)
      if hc < d0 then d0, usedHearth = hc, true end
    end
    if hub.kind == "port" and C.TELEPORT < d0 then d0, usedHearth, usedPort = C.TELEPORT, false, true end
    if d0 < INF then
      local Ds = D[s]
      for h = 1, N do
        local c = d0 + Ds[h]
        if c < best[h] then best[h], src[h], via[h], viaPort[h] = c, s, usedHearth, usedPort end
      end
    end
  end
  return tree
end

local function MakeLeg(kind, from, to, pos, cost, fromHub, toHub)
  return { kind = kind, from = from, to = to, pos = pos, area = pos and pos.area, cost = cost,
    fromId = fromHub and fromHub.nodeId, toId = toHub and toHub.nodeId, spell = toHub and toHub.spell }
end

-- Consecutive walks (e.g. through zone crossings) become one walk leg.
local function AddWalk(legs, from, to, pos, cost, force)
  local last = legs[#legs]
  if last and last.kind == "walk" then
    last.to, last.pos, last.area, last.cost = to, pos, pos and pos.area, last.cost + cost
    return
  end
  if force or cost >= 0.5 then legs[#legs + 1] = MakeLeg("walk", from, to, pos, cost) end
end

-- Cost from the tree's start to toPos: seconds (math.huge if unreachable) and the legs.
function Graph:Cost(tree, toPos)
  local hubs, N = self.hubs, self.N
  local best, bestKind, bestHub = self:Walk(tree.pos, toPos), "walk", nil
  if tree.hearth then
    local hc = C.HEARTH + self:Walk(tree.hearth, toPos)
    if hc < best then best, bestKind = hc, "hearth" end
  end
  local tb = tree.best
  for h = 1, N do
    if tb[h] < INF then
      local c = tb[h] + self:Walk(hubs[h].pos, toPos)
      if c < best then best, bestKind, bestHub = c, "hub", h end
    end
  end
  if best == INF then return INF, nil end

  local legs = {}
  local dest = toPos.name or "destination"
  local hearthName = self.ctx.hearthName or "Hearthstone"
  if bestKind == "walk" then
    AddWalk(legs, "start", dest, toPos, best, true)
  elseif bestKind == "hearth" then
    legs[1] = MakeLeg("hearth", "start", hearthName, tree.hearth, C.HEARTH)
    AddWalk(legs, hearthName, dest, toPos, best - C.HEARTH, true)
  else
    local s = tree.src[bestHub]
    local first = hubs[s]
    if tree.viaPort[bestHub] then
      legs[1] = MakeLeg("teleport", "start", first.name, first.pos, C.TELEPORT, nil, first)
    elseif tree.viaHearth[bestHub] then
      legs[1] = MakeLeg("hearth", "start", hearthName, tree.hearth, C.HEARTH)
      AddWalk(legs, hearthName, first.name, first.pos, self:Walk(tree.hearth, first.pos))
    else
      AddWalk(legs, "start", first.name, first.pos, self:Walk(tree.pos, first.pos))
    end
    local i, N1 = s, N + 1
    while i ~= bestHub do
      local j = self.nxt[i][bestHub]
      local kind, cost = self.ek[i * N1 + j], self.ec[i * N1 + j]
      local last = legs[#legs]
      if kind == "fly" and last and last.kind == "fly" then
        last.to, last.toId, last.pos, last.area, last.cost = hubs[j].name, hubs[j].nodeId, hubs[j].pos, hubs[j].pos.area, last.cost + cost
      elseif kind == "walk" then
        AddWalk(legs, hubs[i].name, hubs[j].name, hubs[j].pos, cost)
      else
        legs[#legs + 1] = MakeLeg(kind, hubs[i].name, hubs[j].name, hubs[j].pos, cost, hubs[i], hubs[j])
      end
      i = j
    end
    AddWalk(legs, hubs[bestHub].name, dest, toPos, self:Walk(hubs[bestHub].pos, toPos), #legs == 0)
  end
  return best, legs
end

------------------------------------------------------------------------
-- Flight path learning
------------------------------------------------------------------------

-- Taxi node states (Enum.FlightPathState with a numeric fallback)
local function FlightStates()
  local e = Enum and Enum.FlightPathState
  return (e and e.Current) or 0, (e and e.Reachable) or 1
end

-- Continent map of the player's current map (walk up parentMapID to mapType Continent = 2).
local function ContinentMapID()
  local id = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  for _ = 1, 10 do
    local info = id and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
    if not info then return nil end
    if info.mapType == 2 then return id end
    id = info.parentMapID
  end
end

local function DebugPrint(msg)
  if DQA.Print then DQA:Print(msg) elseif DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("DQA: " .. msg) end
end

-- The taxi map is open: remember which flight paths of this continent the character has discovered.
-- Sources: the legacy taxi API (matched by node name) and C_TaxiMap on the continent map; both are merged.
-- A continent's known set is only replaced when at least one of its nodes was recognised.
function Travel:OnTaxiMapOpened()
  if not DQA.charDB then return end
  local flights = self.data.flights
  local curState, reachState = FlightStates()
  local byName = {}
  for id, f in pairs(flights) do
    if f.n then
      byName[f.n] = byName[f.n] or {}
      table.insert(byName[f.n], id)
    end
  end

  local matched, learned = {}, {}   -- [continent] = true / [continent][id] = true
  local count = 0
  local function consider(id, isKnown)
    local f = flights[id]
    local pos = f and ns.Database:ResolvePoint(f.a, f.x, f.y)
    if not pos then return end
    local c = pos.continent
    matched[c] = true
    learned[c] = learned[c] or {}
    if isKnown then learned[c][id] = true end
    count = count + 1
  end

  if NumTaxiNodes and TaxiNodeGetType and TaxiNodeName then
    for i = 1, (NumTaxiNodes() or 0) do
      local ids = byName[TaxiNodeName(i)]
      if ids then
        local t = TaxiNodeGetType(i)
        for _, id in ipairs(ids) do consider(id, t == "CURRENT" or t == "REACHABLE") end
      end
    end
  end
  if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes then
    local cmap = ContinentMapID()
    local nodes = cmap and C_TaxiMap.GetAllTaxiNodes(cmap)
    for _, node in ipairs(nodes or {}) do
      consider(node.nodeID, node.state == curState or node.state == reachState)
    end
  end

  if count == 0 then
    DebugPrint("taxi map: no known flight nodes recognised, keeping stored flight paths")
    return
  end
  local known = DQA.charDB.flights
  local new = {}
  if type(known) == "table" then for c, set in pairs(known) do new[c] = set end end
  for c in pairs(matched) do new[c] = learned[c] end
  DQA.charDB.flights = new
end
