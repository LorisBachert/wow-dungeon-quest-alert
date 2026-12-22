-- Route guide scenario tests (Travel graph). Run via tests/run_tests.py after scenarios.lua.
local results = { pass = 0, fail = 0 }
local function check(name, cond, detail)
  if cond then
    results.pass = results.pass + 1
    print("PASS  " .. name)
  else
    results.fail = results.fail + 1
    print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or ""))
  end
end

local Travel, DB = DQA.Travel, DQA.Database
local DX = 3000 / 35   -- map-x percent that equals 3000 yards in the 3500 yard wide mocked Westfall

local function P(area, x, y) return DB:ResolvePoint(area, x, y) end
local function kinds(legs)
  local out = {}
  for i, l in ipairs(legs or {}) do out[i] = l.kind end
  return table.concat(out, ",")
end
local function hasKind(legs, kind)
  for _, l in ipairs(legs or {}) do if l.kind == kind then return true end end
  return false
end
local function near(a, b, eps) return a and math.abs(a - b) <= (eps or 0.01) end

-- Synthetic network: flight nodes 1001 / 1002 (3000 yd apart in Westfall), a boat from a Westfall dock
-- to Darkshore (continent 1) and a Horde-only boat, an inn, one disabled transport.
local function data(extra)
  local d = {
    flights = {
      [1001] = { n = "Node A", f = "A", a = 40, x = 5, y = 50 },
      [1002] = { n = "Node B", f = "A", a = 40, x = 5 + DX, y = 50 },
    },
    links = { { 1001, 1002 } },
    transports = {
      { k = "boat", f = "A", cost = 240, a = { 40, 5, 20, "Dock" }, b = { 148, 50, 50, "Far Dock" } },
      { k = "boat", f = "A", cost = 1, off = true, a = { 40, 5, 25, "Off Dock" }, b = { 148, 60, 60, "Off Far" } },
    },
    inns = { { sub = 87, a = 40, x = 5 + DX, y = 60 } },
  }
  for k, v in pairs(extra or {}) do d[k] = v end
  return d
end
local function ctx(t)
  local c = { faction = "A", known = { [0] = { [1001] = true, [1002] = true } }, hearth = nil }
  for k, v in pairs(t or {}) do c[k] = v end
  return c
end

-- walk cost
do
  local g = Travel:NewGraph({ flights = {}, links = {}, transports = {}, inns = {} }, ctx())
  local a, b = P(40, 40, 50), P(40, 60, 50)
  local sec, legs = g:Cost(g:From(a, false), b)
  check("R1 walk cost", near(sec, 700 * 1.3 / 7) and #legs == 1 and legs[1].kind == "walk", sec)
end

-- zone crossings: walking between two zones passes a crossing (real map bounds of Thousand Needles 400,
-- Tanaris 440, Dustwallow Marsh 15; synthetic crossings)
do
  local function W(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) * 1.3 / 7 end
  local flats, swamp = P(400, 78, 75), P(15, 50, 70)          -- Shimmering Flats, south Dustwallow
  local flights = {
    [39] = { n = "Gadgetzan", f = "A", a = 440, x = 51, y = 29.3 },
    [32] = { n = "Theramore", f = "A", a = 15, x = 67.5, y = 51.3 },
  }
  local crossings = {
    { a = 400, b = 440, x = 74.5, y = 96, n = "Road to Tanaris" },
    { a = 400, b = 15, x = 32.2, y = 22.6, n = "Far pass" },   -- stands for the long way round
  }
  local known = { known = { [1] = { [39] = true, [32] = true } } }
  local g = Travel:NewGraph({ flights = flights, links = { { 39, 32 } }, transports = {}, inns = {} }, ctx(known))
  local sec0, legs0 = g:Cost(g:From(flats, false), swamp)
  check("ZC1 no crossing data: straight walk across the mountains (old rule)", kinds(legs0) == "walk"
    and near(sec0, W(flats, swamp), 0.5), kinds(legs0) .. " " .. tostring(sec0))
  g = Travel:NewGraph({ flights = flights, links = { { 39, 32 } }, transports = {}, inns = {}, crossings = crossings }, ctx(known))
  local sec, legs = g:Cost(g:From(flats, false), swamp)
  check("ZC2 Shimmering Flats -> south Dustwallow: walk to Gadgetzan, fly, walk", kinds(legs) == "walk,fly,walk",
    kinds(legs) .. " " .. tostring(sec))
  local far = P(400, 32.2, 22.6)
  check("ZC3 the flight beats the long walk round", sec < W(flats, far) + W(far, swamp), tostring(sec))
  local a, b = P(400, 70, 70), P(400, 40, 30)
  local s3, l3 = g:Cost(g:From(a, false), b)
  check("ZC4 inside one zone: straight walk", kinds(l3) == "walk" and near(s3, W(a, b), 0.5), tostring(s3))
  -- one crossing between two zones: one merged walk leg through it
  local g2 = Travel:NewGraph({ flights = {}, links = {}, transports = {}, inns = {}, crossings = crossings }, ctx())
  local road = P(400, 74.5, 96)
  local tan = P(440, 51, 40)
  local s4, l4 = g2:Cost(g2:From(flats, false), tan)
  check("ZC5 walk into the next zone goes through the crossing, one walk leg", kinds(l4) == "walk"
    and near(s4, W(flats, road) + W(road, tan), 0.5) and l4[1].to == (tan.name or "destination"),
    kinds(l4) .. " " .. tostring(s4))
  -- covered zones without a crossing path: unreachable on foot
  local g3 = Travel:NewGraph({ flights = {}, links = {}, transports = {}, inns = {},
    crossings = { { a = 400, b = 440, x = 74.5, y = 96 } , { a = 15, b = 17, x = 28, y = 47 } } }, ctx())
  local s5 = g3:Cost(g3:From(flats, false), swamp)
  check("ZC6 no walkable way between two covered zones: unreachable", s5 == math.huge, tostring(s5))
  -- the player's position has a map but no area: the zone comes from the map
  local me = { continent = flats.continent, x = flats.x, y = flats.y, mapID = 1441, mapX = 0.78, mapY = 0.75 }
  local s6 = g3:Cost(g3:From(me, false), swamp)
  check("ZC7 start without area: zone taken from its map", s6 == math.huge, tostring(s6))
end

-- flight beats walking
do
  local g = Travel:NewGraph(data(), ctx())
  local from, to = P(40, 5, 52), P(40, 5 + DX, 52)
  local sec, legs = g:Cost(g:From(from, false), to)
  check("R2 flight beats walking", kinds(legs) == "walk,fly,walk", kinds(legs))
  check("R2 fly leg cost", legs and legs[2] and near(legs[2].cost, 3000 / 30 + 20), legs and legs[2] and legs[2].cost)
  check("R2 total below walking", sec < 3000 * 1.3 / 7)
end

-- unknown flight not used
do
  local g = Travel:NewGraph(data(), ctx({ known = { [0] = { [1001] = true } } }))
  local sec, legs = g:Cost(g:From(P(40, 5, 52), false), P(40, 5 + DX, 52))
  check("R3 unknown flight not used", not hasKind(legs, "fly") and sec < math.huge, kinds(legs))
end

-- unseen continent warns
do
  local g = Travel:NewGraph(data(), ctx({ known = {} }))
  local _, legs = g:Cost(g:From(P(40, 5, 52), false), P(40, 5 + DX, 52))
  check("R4 unseen continent uses flight", hasKind(legs, "fly"), kinds(legs))
  check("R4 unseen continent warns", g.warnings[1] and g.warnings[1]:find("Flight paths not verified", 1, true) ~= nil,
    g.warnings[1])
  local g2 = Travel:NewGraph(data(), ctx())
  check("R4 no warning when known", #g2.warnings == 0)
end

-- multi-hop flight pays the overhead once
do
  local d = data()
  d.flights[1003] = { n = "Node C", f = "A", a = 40, x = 5 + 2 * DX / 3, y = 50 }
  d.flights[1002].x = 5 + DX / 3
  d.links = { { 1001, 1002 }, { 1002, 1003 } }
  local g = Travel:NewGraph(d, ctx({ known = { [0] = { [1001] = true, [1002] = true, [1003] = true } } }))
  local _, legs = g:Cost(g:From(P(40, 5, 50), false), P(40, 5 + 2 * DX / 3, 50))
  local fly
  for _, l in ipairs(legs or {}) do if l.kind == "fly" then fly = l end end
  check("R2b multi-hop flight pays overhead once", fly and near(fly.cost, 2000 / 30 + 20) and fly.to == "Node C",
    fly and fly.cost)
end

-- hearth
do
  local inn = P(40, 5 + DX, 60)
  local g = Travel:NewGraph(data(), ctx({ hearth = inn }))
  local from, to = P(40, 5, 52), P(40, 5 + DX, 62)
  local _, legs = g:Cost(g:From(from, true), to)
  check("R5 hearth used from start", legs and legs[1] and legs[1].kind == "hearth" and kinds(legs):find("hearth", 2, true) == nil, kinds(legs))
  local _, legs2 = g:Cost(g:From(from, false), to)
  check("R5 no hearth when not allowed", not hasKind(legs2, "hearth"), kinds(legs2))
end

-- hearth context
do
  MOCK.bind, MOCK.hearthCD = "Goldshire", 0
  local c = Travel:GetContext()
  check("R6 hearth ready", c.hearth ~= nil and c.faction == "A", c.hearth)
  MOCK.hearthCD = 100
  check("R6 hearth on cooldown", Travel:GetContext().hearth == nil)
  MOCK.hearthCount = 0
  check("R6b no hearthstone in the bags", Travel:GetContext().hearth == nil)
  MOCK.hearthCount = nil
  MOCK.hearthCD, MOCK.bind = 0, "Somewhere"
  local ok, c2 = pcall(Travel.GetContext, Travel)
  check("R7 unknown bind location", ok and c2.hearth == nil, c2)
  MOCK.bind = "Goldshire"
end

-- boats
do
  local g = Travel:NewGraph(data(), ctx())
  local from, to = P(40, 5, 22), P(148, 52, 50)
  local sec, legs = g:Cost(g:From(from, false), to)
  check("R8 cross-continent via boat", hasKind(legs, "boat") and sec < math.huge, kinds(legs))
  do
    local offUsed = false
    for _, l in ipairs(legs or {}) do
      if l.from:find("Off", 1, true) or l.to:find("Off", 1, true) then offUsed = true end
    end
    check("R9 off entries ignored", not offUsed and hasKind(legs, "boat"), kinds(legs))
  end
  local d = data()
  d.transports = { { k = "boat", f = "H", cost = 240, a = { 40, 5, 20, "Dock" }, b = { 148, 50, 50, "Far Dock" } } }
  local g2 = Travel:NewGraph(d, ctx())
  local sec2, legs2 = g2:Cost(g2:From(from, false), to)
  check("R10 unreachable", sec2 == math.huge and legs2 == nil, sec2)
  local d3 = data()
  d3.transports = { data().transports[2] }
  local g3 = Travel:NewGraph(d3, ctx())
  check("R9 off-only transport unreachable", g3:Cost(g3:From(from, false), to) == math.huge)
  local d4 = data()
  d4.transports = { { k = "boat", f = "A", cost = 240, oneway = true, a = { 40, 5, 20, "Dock" }, b = { 148, 50, 50, "Far Dock" } } }
  local g4 = Travel:NewGraph(d4, ctx())
  local fwd, fwdLegs = g4:Cost(g4:From(from, false), to)
  check("R10b oneway boat: sails a -> b", fwd < math.huge and hasKind(fwdLegs, "boat"), kinds(fwdLegs))
  check("R10c oneway boat: no way back b -> a", g4:Cost(g4:From(to, false), from) == math.huge)
end

-- hub table is built once per graph, not per query
do
  local g = Travel:NewGraph(data(), ctx())
  local t0 = os.clock()
  local tree = g:From(P(40, 5, 52), true)
  for _ = 1, 40 do g:Cost(tree, P(40, 30, 40)) end
  check("R11 queries are cheap", os.clock() - t0 < 0.1, os.clock() - t0)
end

-- real data: graph build once, 40 stops x 40 stops
do
  local t0 = os.clock()
  local g = Travel:NewGraph(Travel.data, Travel:GetContext())
  local built = os.clock() - t0
  local pts = {}
  for i = 1, 40 do pts[i] = P(40, 5 + i, 30 + i) end
  t0 = os.clock()
  for i = 1, 40 do
    local tree = g:From(pts[i], i == 1)
    for j = 1, 40 do g:Cost(tree, pts[j]) end
  end
  print(string.format("      real data: %d hubs, build %.3fs, 40x40 queries %.3fs", g.N, built, os.clock() - t0))
  check("R13 real data graph is fast enough", built < 1.0 and os.clock() - t0 < 1.0)
end

-- taxi map learning
do
  MOCK.taxiNodes = {
    { nodeID = 2, name = "Stormwind", map = 1415, state = Enum.FlightPathState.Reachable },
    { nodeID = 4, name = "Sentinel Hill", map = 1415, state = Enum.FlightPathState.Unreachable },
  }
  DQA.charDB.flights = {}
  MOCK.Fire("TAXIMAP_OPENED")
  local f = DQA.charDB.flights[0]
  check("R12 taxi map learning", f and f[2] == true and f[4] == nil, f and f[4])
  -- C_TaxiMap is asked for the continent map, not the zone map the player stands in
  MOCK.taxiNodes = { { nodeID = 2, name = "Stormwind", map = 1436, state = Enum.FlightPathState.Reachable } }
  DQA.charDB.flights = { [0] = { [4] = true } }
  MOCK.Fire("TAXIMAP_OPENED")
  check("R12b zone-map nodes are not returned (old set kept)", DQA.charDB.flights[0][4] == true
    and DQA.charDB.flights[0][2] == nil)
  MOCK.taxiNodes = {}

  -- legacy API (matched by node name)
  MOCK.legacyNodes = {
    { name = "Stormwind, Elwynn", type = "CURRENT" },
    { name = "Sentinel Hill, Westfall", type = "DISTANT" },
    { name = "Unknown Place", type = "REACHABLE" },
  }
  DQA.charDB.flights = {}
  MOCK.Fire("TAXIMAP_OPENED")
  f = DQA.charDB.flights[0]
  check("R12c legacy taxi API learns by name", f and f[2] == true and f[4] == nil, f and tostring(f[4]))

  -- Enum.FlightPathState missing: no error, numeric fallback, nothing wiped
  local savedEnum = Enum.FlightPathState
  Enum.FlightPathState = nil
  MOCK.legacyNodes = {}
  MOCK.taxiNodes = { { nodeID = 4, name = "Sentinel Hill", map = 1415, state = 1 },
    { nodeID = 2, name = "Stormwind", map = 1415, state = 2 } }
  DQA.charDB.flights = { [0] = { [2] = true } }
  local ok, err = pcall(function() MOCK.Fire("TAXIMAP_OPENED") end)
  Enum.FlightPathState = savedEnum
  f = DQA.charDB.flights[0]
  check("R12d missing Enum does not error and uses numeric states", ok and f and f[4] == true and f[2] == nil, err)

  -- an error half way never leaves a half-built set behind
  local savedName = TaxiNodeName
  MOCK.taxiNodes = {}
  MOCK.legacyNodes = { { name = "Stormwind, Elwynn", type = "CURRENT" }, { name = "Sentinel Hill, Westfall", type = "CURRENT" } }
  local calls = 0
  TaxiNodeName = function(i) calls = calls + 1; if calls == 2 then error("boom") end return MOCK.legacyNodes[i].name end
  DQA.charDB.flights = { [0] = { [4] = true } }
  pcall(function() MOCK.Fire("TAXIMAP_OPENED") end)
  TaxiNodeName = savedName
  check("R12e failure mid-way keeps the old set", DQA.charDB.flights[0] and DQA.charDB.flights[0][4] == true
    and DQA.charDB.flights[0][2] == nil)

  -- zero recognised nodes keep the old set
  MOCK.legacyNodes = { { name = "Nowhere", type = "CURRENT" } }
  DQA.charDB.flights = { [0] = { [4] = true } }
  MOCK.Reset()
  MOCK.Fire("TAXIMAP_OPENED")
  check("R12f zero matches keep the old set", DQA.charDB.flights[0] and DQA.charDB.flights[0][4] == true)
  check("R12g zero matches print a debug message", #MOCK.chat > 0, #MOCK.chat)
  MOCK.legacyNodes = {}
  MOCK.taxiNodes = {}
end


-- Chains
do
  local Chains = DQA.Chains
  local AREA = 1584
  local function cctx(q, st, o)
    o = o or {}
    local done, active, ready = o.done or {}, o.active or {}, o.ready or {}
    return { quests = q, steps = st or {}, level = o.level or 60, faction = o.faction or "A", classID = o.classID,
      raceID = o.raceID, hasSkill = o.skills and function(sk) return o.skills[sk] == true end,
      isDone = function(id) return done[id] and true or false end,
      isActive = function(id) return active[id] and true or false end,
      isReady = function(id) return ready[id] and true or false end,
      distanceTo = function(id) return (o.dist or {})[id] or 0 end,
      dungeonName = function() return "Dungeon" end }
  end
  local function order(r)
    local t = {}
    for i, p in ipairs(r.plans) do t[i] = p.qid end
    return table.concat(t, ",")
  end
  local function plan(r, qid) for _, p in ipairs(r.plans) do if p.qid == qid then return p end end end
  local function blockedReason(r, qid) for _, b in ipairs(r.blocked) do if b[1] == qid then return b[2] end end end
  local linear = { [3] = { n = "Three", d = AREA, p = { 2 } } }
  local lsteps = { [1] = { n = "One" }, [2] = { n = "Two", p = { 1 } } }

  local r = Chains:Expand(AREA, cctx(linear, lsteps))
  check("C1 chain from first step", order(r) == "1,2,3" and plan(r, 3).target and plan(r, 3).handin == false
    and plan(r, 2).after == 1 and plan(r, 1).after == nil and plan(r, 2).target == false, order(r))

  r = Chains:Expand(AREA, cctx(linear, lsteps, { done = { [1] = true } }))
  check("C2 skips finished steps", order(r) == "2,3", order(r))

  r = Chains:Expand(AREA, cctx(linear, lsteps, { done = { [1] = true }, active = { [2] = true } }))
  check("C3 active step", plan(r, 2).pickup == false and plan(r, 2).objective == true and plan(r, 2).handin == true)
  r = Chains:Expand(AREA, cctx(linear, lsteps, { done = { [1] = true }, active = { [2] = true }, ready = { [2] = true } }))
  check("C3b ready step", plan(r, 2).objective == false and plan(r, 2).handin == true)

  local bq = { [3] = { n = "Three", d = AREA, p = { 1, 5 } } }
  local bs = { [1] = { n = "One" }, [4] = { n = "Four" }, [5] = { n = "Five", p = { 4 } } }
  r = Chains:Expand(AREA, cctx(bq, bs))
  check("C4 cheapest branch", order(r) == "1,3", order(r))

  -- a prerequisite missing from the data (earlier step of a Forever-only chain)
  local uq = { [3] = { n = "Three", d = AREA, p = { 2 } } }
  local us = { [2] = { n = "Two", p = { 99 } } }
  r = Chains:Expand(AREA, cctx(uq, us))
  check("C4u unknown prerequisite blocks the chain", order(r) == "" and blockedReason(r, 2) == "needs Quest 99 first"
    and blockedReason(r, 3) == "needs Quest 99 first", tostring(blockedReason(r, 2)))
  local uc = cctx(uq, us)
  uc.questName = function(id) return "Name" .. id end
  r = Chains:Expand(AREA, uc)
  check("C4v ... named via ctx.questName", blockedReason(r, 3) == "needs Name99 first", tostring(blockedReason(r, 3)))
  r = Chains:Expand(AREA, cctx(uq, us, { done = { [99] = true } }))
  check("C4w ... done: the chain starts after it", order(r) == "2,3", order(r))
  r = Chains:Expand(AREA, cctx({ [3] = { n = "Three", d = AREA, p = { 99, 1 } } }, { [1] = { n = "One" } }))
  check("C4x ... another branch is taken", order(r) == "1,3", order(r))

  -- real data: the Forever chains in front of Rot and Regret and Destruction in Deadmines (forever_extras.py)
  do
    local D = DQA.Data
    local function realCtx(o)
      local c = cctx(D.quests, D.steps, o)
      c.dungeonName = function(a) return D.dungeons[a] end
      return c
    end
    local function idx(r, qid) for i, p in ipairs(r.plans) do if p.qid == qid then return i end end end
    r = Chains:Expand(2100, realCtx({ level = 45 }))
    local chain = { 92914, 96010, 96018, 93016, 93394, 93341, 93594, 93404 }
    local okOrder = true
    for i = 2, #chain do
      if not (idx(r, chain[i - 1]) and idx(r, chain[i]) and idx(r, chain[i - 1]) < idx(r, chain[i])) then okOrder = false end
    end
    check("C4r Rot and Regret: the whole Shen'dralas chain from Strange Pylons, in order", okOrder
      and plan(r, 93404).target and plan(r, 92914).after == nil, order(r))
    r = Chains:Expand(2100, realCtx({ level = 45, done = { [93016] = true, [96018] = true, [96010] = true, [92914] = true } }))
    check("C4s ... starts at the first unfinished step", idx(r, 93394) and not idx(r, 93016) and not idx(r, 92914), order(r))
    r = Chains:Expand(1581, realCtx({ level = 20 }))
    chain = { 92742, 92745, 92747, 92748, 92749, 92750, 92751, 92752, 92753 }
    okOrder = true
    for i = 2, #chain do
      if not (idx(r, chain[i - 1]) and idx(r, chain[i]) and idx(r, chain[i - 1]) < idx(r, chain[i])) then okOrder = false end
    end
    check("C4t Destruction in Deadmines: the Toxic Soil chain from Testing the Wells", okOrder, order(r))
    r = Chains:Expand(1581, realCtx({ level = 20, faction = "H" }))
    check("C4u2 ... Alliance only", not idx(r, 92742) and not idx(r, 92753), order(r))

    -- Forever-only dungeons (forever_extras.py, 2026-12-11)
    local function before(r2, a, b) return idx(r2, a) and idx(r2, b) and idx(r2, a) < idx(r2, b) end
    local function blockedOrSkipped(r2, qid)
      for _, b in ipairs(r2.blocked or {}) do if b.qid == qid then return true end end
    end
    local TD = DQA.TravelData
    local hot, rol, exc, dal = 16919, 16611, 16732, 16544
    check("FV0 the four Forever dungeons are known, with entrances and level ranges",
      D.dungeons[hot] and D.dungeons[rol] and D.dungeons[exc] and D.dungeons[dal]
      and TD.entrances[hot] and TD.entrances[rol] and TD.entrances[exc] and TD.entrances[dal]
      and DB.LEVEL_RANGES[hot] and DB.LEVEL_RANGES[dal] and TD.instances[2999] == rol and TD.instances[3065] == hot)
    r = Chains:Expand(rol, realCtx({ level = 22, faction = "H" }))
    check("FV1 Ruins Horde: Rear Guard Patrol before The Wrath of Rath'mael, A Recipe For Death before The New Plague",
      before(r, 99156, 92422) and before(r, 451, 95216) and idx(r, 92421) and idx(r, 92401), order(r))
    check("FV2 ... no Alliance quest", not idx(r, 95195) and not idx(r, 95189) and not idx(r, 92415), order(r))
    r = Chains:Expand(rol, realCtx({ level = 22, faction = "A" }))
    check("FV3 Ruins Alliance: none of the Horde quests", not idx(r, 92421) and not idx(r, 92422)
      and not idx(r, 99156) and not idx(r, 95216) and not idx(r, 97288), order(r))
    r = Chains:Expand(exc, realCtx({ level = 24, faction = "H" }))
    check("FV4 Excavation Horde at 24: Dragonmaw Rumors before Open the Maw; Changing Tastes; no Myzrael chain",
      before(r, 95663, 95682) and idx(r, 95697) and not idx(r, 98815) and not idx(r, 688) and not idx(r, 642)
      and #r.blocked == 0, order(r))
    r = Chains:Expand(exc, realCtx({ level = 31, faction = "A" }))
    check("FV5 Excavation Alliance: Seeking Caitlin > Alchemical Hazards > Lost in the Thicket Things",
      before(r, 95737, 98282) and before(r, 98282, 95647) and before(r, 275, 95646) and idx(r, 98815)
      and not idx(r, 95682), order(r))
    r = Chains:Expand(dal, realCtx({ level = 34, faction = "A" }))
    check("FV6 Dalaran Alliance: An Alarming Request before both Modera quests", before(r, 92432, 92457)
      and before(r, 92432, 92458) and idx(r, 92456) and idx(r, 92489) and not idx(r, 96984), order(r))
    r = Chains:Expand(dal, realCtx({ level = 35, faction = "H" }))
    check("FV7 Dalaran Horde: Dalaran Patrols > Blood in the Streets > Heart of Disruption",
      before(r, 545, 92434) and before(r, 92434, 96984) and idx(r, 96988) and idx(r, 96986)
      and not idx(r, 92458) and not idx(r, 92432), order(r))
    r = Chains:Expand(hot, realCtx({ level = 16 }))
    check("FV8 Hall of Thanes: the Alliance quests, Old Ironforge Incursion after Underground Map",
      before(r, 96391, 96393) and idx(r, 96394) and idx(r, 96403), order(r))
    local insOk = true
    for q, a in pairs({ [92421] = rol, [95682] = exc, [96986] = dal, [96395] = hot, [95250] = rol }) do
      if not (D.steps[q] and D.steps[q].ins == a and D.quests[q].d == a) then insOk = false end
    end
    check("FV9 the dungeon quests' objectives are inside their dungeon", insOk)

    local krd, drc, alz, bmh, sht = 16842, 16550, 16620, 16554, 16667
    check("FV10 Krol'dok, Drowned City, Alcaz, Blackmaw, Shaper's Terrace: known, entrances, instance IDs",
      D.dungeons[krd] and D.dungeons[drc] and D.dungeons[alz] and D.dungeons[bmh] and D.dungeons[sht]
      and TD.entrances[krd] and TD.entrances[sht] and TD.instances[3039] == krd and TD.instances[2974] == bmh
      and D.zones[16591] and D.zones[16591][2] == 2548)
    r = Chains:Expand(krd, realCtx({ level = 45, faction = "H" }))
    check("FV11 Krol'dok Horde: the Rog'mar line from A Message in Blood to It Is Time, Brother...",
      before(r, 93786, 94483) and before(r, 94483, 95427) and before(r, 95427, 95428) and before(r, 95428, 94768)
      and before(r, 94768, 95278) and before(r, 95278, 94968) and idx(r, 94975) and not idx(r, 94984), order(r))
    r = Chains:Expand(krd, realCtx({ level = 45, faction = "A" }))
    check("FV12 Krol'dok Alliance: Riftan's line before Twilight Mementos, Ashe's before Tome of Twilight",
      before(r, 94879, 94886) and before(r, 94889, 94890) and before(r, 94890, 94983) and before(r, 94907, 94984)
      and idx(r, 94982) and idx(r, 96771) and not idx(r, 94968), order(r))
    r = Chains:Expand(drc, realCtx({ level = 40, faction = "H" }))
    check("FV13 Drowned City Horde: The Vile Reef > Legends > Locating > The Drowned City",
      before(r, 629, 95748) and before(r, 95748, 95770) and before(r, 95770, 95775) and before(r, 95773, 95776)
      and idx(r, 95789) and not idx(r, 97130), order(r))
    r = Chains:Expand(alz, realCtx({ level = 53, faction = "A" }))
    check("FV14 Alcaz Alliance: Our Man in Theramore > ... > A Bit of Wet Work", before(r, 95194, 95198)
      and before(r, 95198, 96381) and idx(r, 96772) and idx(r, 96335) and not idx(r, 96332), order(r))
    r = Chains:Expand(bmh, realCtx({ level = 60, faction = "H" }))
    check("FV15 Blackmaw: the Timbermaw line before Blackmaw Reclamation; Horde roots",
      before(r, 86752, 86797) and before(r, 87346, 86814) and before(r, 86814, 92065)
      and before(r, 92346, 92343) and not idx(r, 92344) and idx(r, 97198), order(r))
    r = Chains:Expand(sht, realCtx({ level = 60, faction = "A" }))
    check("FV16 Shaper's Terrace Alliance: Curator Thorius's quests only", idx(r, 95924) and idx(r, 95925)
      and not idx(r, 95926) and not idx(r, 95928), order(r))

    -- Lineage (Dungeons tab): the whole chain with each step's state
    local function lin(l)
      local t = {}
      for i, e in ipairs(l) do t[i] = e.qid .. ":" .. e.state end
      return table.concat(t, ",")
    end
    local l = Chains:Lineage(93404, realCtx({ level = 45, done = { [92914] = true, [96010] = true },
      active = { [96018] = true } }))
    check("C4l Lineage: Rot and Regret with the full chain and states", lin(l) ==
      "92914:done,96010:done,96018:active,93016:later,93394:later,93341:later,93594:later,93404:later", lin(l))
    l = Chains:Lineage(93404, realCtx({ level = 30 }))
    check("C4m Lineage: first step needs a higher level", l[1].qid == 92914 and l[1].state == "level"
      and l[2].state == "later", lin(l))
  end

  -- Lineage on synthetic data: branches, unknown prerequisites, ready
  do
    local q = { [3] = { n = "Three", d = AREA, p = { 5, 1 } } }
    local st = { [1] = { n = "One" }, [4] = { n = "Four" }, [5] = { n = "Five", p = { 4 } },
      [6] = { n = "Six", f = "H" } }
    local function lin(l)
      local t = {}
      for i, e in ipairs(l) do t[i] = e.qid .. ":" .. e.state end
      return table.concat(t, ",")
    end
    local l = Chains:Lineage(3, cctx(q, st))
    check("C5l Lineage: shortest branch, next step", lin(l) == "1:next,3:later", lin(l))
    l = Chains:Lineage(3, cctx(q, st, { done = { [4] = true } }))
    check("C5m Lineage: a branch with progress wins", lin(l) == "4:done,5:next,3:later", lin(l))
    l = Chains:Lineage(3, cctx(q, st, { done = { [1] = true } }))
    check("C5n Lineage: done prerequisite, quest is next", lin(l) == "1:done,3:next", lin(l))
    l = Chains:Lineage(3, cctx({ [3] = { n = "Three", d = AREA, p = { 6 } } }, st))
    check("C5o Lineage: other-faction branch left out", lin(l) == "3:next", lin(l))
    l = Chains:Lineage(3, cctx({ [3] = { n = "Three", d = AREA, p = { 2 } } }, { [2] = { n = "Two", p = { 99 } } },
      { active = { [2] = true }, ready = { [2] = true } }))
    check("C5p Lineage: unknown prerequisite, ready step", lin(l) == "99:unknown,2:ready,3:later" and l[1].unknown, lin(l))
    l = Chains:Lineage(3, cctx({ [3] = { n = "Three", d = AREA } }, {}))
    check("C5q Lineage: no chain", lin(l) == "3:next", lin(l))
  end
  bq = { [3] = { n = "Three", d = AREA, p = { 5, 6 } } }
  bs = { [4] = { n = "Four" }, [5] = { n = "Five", p = { 4 } }, [7] = { n = "Seven" }, [6] = { n = "Six", p = { 7 } } }
  r = Chains:Expand(AREA, cctx(bq, bs, { dist = { [7] = 10, [4] = 500 } }))
  check("C4b tie broken by distance", order(r) == "7,6,3", order(r))
  r = Chains:Expand(AREA, cctx(bq, bs, { dist = { [7] = 900, [4] = 5 } }))
  check("C4c tie broken by distance (other)", order(r) == "4,5,3", order(r))

  local xq = { [10] = { n = "Ten", d = AREA, x = { 11 } }, [11] = { n = "Eleven", d = AREA, x = { 10 } } }
  r = Chains:Expand(AREA, cctx(xq, {}))
  check("C5 exclusive pair blocks second target", order(r) == "10" and blockedReason(r, 11) == "excludes Ten", order(r))
  r = Chains:Expand(AREA, cctx(xq, {}, { active = { [10] = true } }))
  check("C5b exclusive with active quest", plan(r, 11) == nil and blockedReason(r, 11) == "excludes Ten")
  local xb = { [3] = { n = "Three", d = AREA, p = { 1, 2 } } }
  local xs = { [1] = { n = "One", x = { 99 } }, [2] = { n = "Two" }, [99] = { n = "NinetyNine" } }
  r = Chains:Expand(AREA, cctx(xb, xs, { done = { [99] = true } }))
  check("C5c exclusive branch not chosen", order(r) == "2,3", order(r))

  local lv = { [3] = { n = "Three", d = AREA, p = { 2 } } }
  r = Chains:Expand(AREA, cctx(lv, { [1] = { n = "One" }, [2] = { n = "Two", m = 30, p = { 1 } } }, { level = 20 }))
  check("C6 level block", #r.plans == 0 and blockedReason(r, 2) == "requires level 30"
    and blockedReason(r, 3) == "requires level 30")

  r = Chains:Expand(AREA, cctx(lv, { [1] = { n = "One" }, [2] = { n = "Two", ins = 1584, p = { 1 } } }))
  check("C7 instance objective", r.runs[1] and r.runs[1][1] == 2 and r.runs[1][2] == 1584
    and blockedReason(r, 3) == "needs a Dungeon run" and order(r) == "1,2", order(r))

  r = Chains:Expand(AREA, cctx({ [3] = { n = "Three", d = AREA, p = { 2 } } },
    { [1] = { n = "One" }, [2] = { n = "Two", p = { 1 }, f = "H" } }))
  check("C8 faction-filtered chain is blocked, not dropped", #r.plans == 0
    and blockedReason(r, 3) == "not available for your faction, class, race or profession", order(r))

  -- race masks (bits 1-8) and professions filter like class masks
  local rq = { [3] = { n = "Three", d = AREA, p = { 2 } } }
  local rs = { [1] = { n = "One" }, [2] = { n = "Two", r = 162, p = { 1 } } }   -- Orc, Tauren, Troll
  r = Chains:Expand(AREA, cctx(rq, rs, { faction = "H", raceID = 5 }))
  check("C8b race-filtered chain is blocked (Undead)", #r.plans == 0
    and blockedReason(r, 3) == "not available for your faction, class, race or profession", order(r))
  r = Chains:Expand(AREA, cctx(rq, rs, { faction = "H", raceID = 2 }))
  check("C8c race mask allows its races (Orc)", order(r) == "1,2,3", order(r))
  r = Chains:Expand(AREA, cctx(rq, rs, { faction = "H", raceID = 10 }))
  check("C8d unknown race is not filtered", order(r) == "1,2,3", order(r))
  local ks = { [1] = { n = "One" }, [2] = { n = "Two", sk = 164, p = { 1 } } }
  r = Chains:Expand(AREA, cctx(rq, ks, { skills = {} }))
  check("C8e profession-filtered chain is blocked", #r.plans == 0, order(r))
  r = Chains:Expand(AREA, cctx(rq, ks, { skills = { [164] = true } }))
  check("C8f profession present", order(r) == "1,2,3", order(r))
  r = Chains:Expand(AREA, cctx(rq, ks))
  check("C8g no skill info: not filtered", order(r) == "1,2,3", order(r))

  -- neutral ("N") steps are never filtered
  r = Chains:Expand(AREA, cctx({ [3] = { n = "Three", d = AREA, f = "N", p = { 2 } } },
    { [1] = { n = "One", f = "N" }, [2] = { n = "Two", p = { 1 }, f = "N" } }, { faction = "H" }))
  check("C8b neutral quests pass the faction filter for both factions", order(r) == "1,2,3", order(r))

  r = Chains:Expand(AREA, cctx({ [3] = { n = "Three", d = AREA, p = { 2 } } },
    { [2] = { n = "Two" }, [9] = { n = "Crumb", bc = 3 } }))
  check("C9 breadcrumb listed", plan(r, 9) ~= nil and plan(r, 9).breadcrumbFor == 3 and order(r) == "2,9,3", order(r))

  -- skipped quests (Route:Skip)
  local function skipping(c, set) c.isSkipped = function(id) return set[id] and true or false end return c end
  r = Chains:Expand(AREA, skipping(cctx(linear, lsteps), { [3] = true }))
  check("CS1 skipped target: no plans, blocked 'skipped'", #r.plans == 0 and blockedReason(r, 3) == "skipped",
    order(r))
  r = Chains:Expand(AREA, skipping(cctx(linear, lsteps), { [1] = true }))
  check("CS2 skipped chain step blocks what needs it", #r.plans == 0 and blockedReason(r, 1) == "skipped"
    and blockedReason(r, 2) == "needs One (skipped)" and blockedReason(r, 3) == "needs One (skipped)", order(r))
  r = Chains:Expand(AREA, skipping(cctx({ [3] = { n = "Three", d = AREA, p = { 1, 5 } } },
    { [1] = { n = "One" }, [4] = { n = "Four" }, [5] = { n = "Five", p = { 4 } } }), { [1] = true }))
  check("CS3 skipped branch: the other branch is taken", order(r) == "4,5,3", order(r))
  r = Chains:Expand(AREA, skipping(cctx(linear, lsteps, { done = { [1] = true }, active = { [2] = true } }),
    { [2] = true }))
  check("CS4 a skipped quest in the log is left out too", #r.plans == 0 and blockedReason(r, 3) == "needs Two (skipped)",
    order(r))
  r = Chains:Expand(AREA, skipping(cctx({ [3] = { n = "Three", d = AREA, p = { 2 } } },
    { [2] = { n = "Two" }, [9] = { n = "Crumb", bc = 3 } }), { [9] = true }))
  check("CS5 skipped breadcrumb is not listed", plan(r, 9) == nil and order(r) == "2,3", order(r))

  -- ignored dungeon quests (Dungeons tab, per character)
  local function ignoring(c, set) c.isIgnored = function(id) return set[id] and true or false end return c end
  r = Chains:Expand(AREA, ignoring(cctx(linear, lsteps), { [3] = true }))
  check("CI1 ignored target: no plans, nothing blocked", #r.plans == 0 and #r.blocked == 0, order(r))
  r = Chains:Expand(AREA, ignoring(cctx({ [3] = { n = "Three", d = AREA, p = { 2 } }, [7] = { n = "Seven", d = AREA } },
    { [2] = { n = "Two" } }), { [3] = true }))
  check("CI2 other quests of the dungeon stay", order(r) == "7", order(r))
  r = Chains:Expand(AREA, ignoring(cctx(linear, lsteps, { done = { [1] = true, [2] = true }, active = { [3] = true } }),
    { [3] = true }))
  check("CI3 an ignored quest already in the log stays", plan(r, 3) ~= nil, order(r))
end

-- Planner
do
  local Planner = DQA.Planner
  local INF = math.huge
  local QSTOP = { pickup = true, objective = true, handin = true }

  -- OrderStops (pure)
  local function line(posOf, finish)
    return function(a, b)
      local pa, pb = posOf[a], posOf[b]
      if b == "finish" then pb = finish end
      return math.abs(pa - pb)
    end
  end
  local function keys(list)
    local t = {}
    for i, s in ipairs(list) do t[i] = s.key end
    return table.concat(t, ",")
  end
  local o = Planner:OrderStops({ { key = "c", deps = { "b" } }, { key = "b", deps = { "a" } }, { key = "a", deps = {} } },
    line({ start = 0, c = 1, b = 2, a = 3 }), "start", nil)
  check("P1 OrderStops respects deps", keys(o) == "a,b,c", keys(o))
  o = Planner:OrderStops({ { key = "d" }, { key = "b" }, { key = "a" }, { key = "c" } },
    line({ start = 0, a = 1, b = 2, c = 3, d = 4 }), "start", nil)
  check("P2 OrderStops greedy + improvement", keys(o) == "a,b,c,d", keys(o))
  o = Planner:OrderStops({ { key = "r1" }, { key = "l" }, { key = "r5" }, { key = "r6" }, { key = "r7" } },
    line({ start = 0, r1 = 1, l = -1.5, r5 = 5, r6 = 6, r7 = 7 }, 8), "start", "finish")
  check("P2b OrderStops or-opt fixes greedy", keys(o) == "l,r1,r5,r6,r7", keys(o))
  -- two chains (pickup -> objective -> hand-in) in a plane: cheapest insertion beats nearest-first
  do
    local pts = { start = { 0, 0 }, ap = { 15, 18 }, ao = { 9, 17 }, ah = { 3, 4 },
                  bp = { 20, 13 }, bo = { 19, 2 }, bh = { 14, 20 } }
    local function c2(a, b)
      if b == nil then return 0 end
      local p, q = pts[a], pts[b]
      return math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2)
    end
    o = Planner:OrderStops({ { key = "ap" }, { key = "ao", deps = { "ap" } }, { key = "ah", deps = { "ao" } },
      { key = "bp" }, { key = "bo", deps = { "bp" } }, { key = "bh", deps = { "bo" } } }, c2, "start", nil)
    local t, prev = 0, "start"
    for _, s in ipairs(o) do t = t + c2(prev, s.key); prev = s.key end
    check("P2c OrderStops insertion beats nearest-first (87.8 before)", t < 75, keys(o) .. " " .. t)
  end

  -- Synthetic world: flight nodes in Westfall (40) and Redridge (44), entrance of 1581 in Westfall.
  local function TD(extra)
    local d = {
      flights = { [2001] = { n = "West Node", f = "A", a = 40, x = 10, y = 10 },
                  [2002] = { n = "Red Node", f = "A", a = 44, x = 10, y = 10 } },
      links = { { 2001, 2002 } }, transports = {}, inns = {},
      entrances = { [1581] = { 40, 12, 12 } },
    }
    for k, v in pairs(extra or {}) do d[k] = v end
    return d
  end
  local function pctx(t)
    t = t or {}
    local done, active, ready = t.done or {}, t.active or {}, t.ready or {}
    return { faction = "A", known = t.known or { [0] = { [2001] = true, [2002] = true, [2003] = true } },
      hearth = t.hearth, hearthName = t.hearthName, teleports = t.teleports, noRune = t.noRune, level = t.level or 20, classID = 1,
      isHidden = t.hidden and function(a) return t.hidden[a] and true or false end or nil,
      isDone = function(id) return done[id] and true or false end,
      isActive = function(id) return active[id] and true or false end,
      isReady = function(id) return ready[id] and true or false end,
      isNotWorth = t.notWorth and function(id) return t.notWorth[id] and true or false end or function() return false end,
      isOutside = t.outside and function(id) return t.outside[id] and true or false end or function() return false end }
  end
  local NPCS = {
    [101] = { n = "Giver One", s = { { 40, 15, 10 } } },
    [102] = { n = "Ender One", s = { { 44, 15, 10 } } },
    [103] = { n = "Giver Two", s = { { 44, 10, 20 } } },
  }
  local function npcs(extra)
    local t = {}
    for k, v in pairs(NPCS) do t[k] = v end
    for k, v in pairs(extra or {}) do t[k] = v end
    return t
  end
  local CHAIN_Q = { [2] = { n = "Target Two", d = 1581, g = { 103 }, p = { 1 } } }
  local CHAIN_S = { [1] = { n = "Step One", g = { 101 }, e = { 102 } } }
  local function merge(a, b)
    local t = {}
    for k, v in pairs(a or {}) do t[k] = v end
    for k, v in pairs(b or {}) do t[k] = v end
    return t
  end
  local function plan(q, st, n, t)
    t = t or {}
    return Planner:Plan(t.area or 1581, { includeOthers = t.others, turnIn = t.turnIn, start = t.start or P(40, 20, 10),
      data = { quests = q, steps = st, travel = t.travel or TD(), npcs = n, objects = t.objects or {} },
      ctx = pctx(t), with = t.with, skip = t.skip, learned = t.learned })
  end
  local function find(route, kind, qid)
    for i, s in ipairs(route.steps) do
      if s.kind == kind and s.qid == qid then return s, i end
    end
  end
  local function has(list, qid)
    for _, v in ipairs(list or {}) do if v == qid or (type(v) == "table" and (v.qid == qid or v[1] == qid)) then return true end end
    return false
  end
  local function stepKinds(route)
    local t = {}
    for i, s in ipairs(route.steps) do t[i] = s.kind .. (s.qid and (":" .. s.qid) or "") end
    return table.concat(t, ",")
  end

  -- quest notes (Data/QuestNotes.lua): not worth it, done outside the instance
  do
    local n = npcs({ [210] = { n = "Outer Mob", s = { { 40, 18, 18 } } }, [211] = { n = "Inner Mob" } })
    local q = { [70] = { n = "Hides", d = 1581, g = { 101 } }, [71] = { n = "Normal", d = 1581, g = { 101 } },
                [72] = { n = "Outer Work", d = 1581, g = { 103 } }, [73] = { n = "Outer Unknown", d = 1581, g = { 103 } } }
    local st = { [72] = { n = "Outer Work", g = { 103 }, e = { 103 }, t = { 210 } },
                 [73] = { n = "Outer Unknown", g = { 103 }, e = { 103 }, t = { 211 } } }
    local r = plan(q, st, n, { notWorth = { [70] = true } })
    check("QN1 a quest not worth it is left out and listed", find(r, "pickup", 70) == nil
      and find(r, "pickup", 71) ~= nil and has(r.notWorth, 70), stepKinds(r))
    r = plan(q, st, n, { notWorth = { [70] = true }, active = { [70] = true } })
    check("QN2 a quest not worth it that is in the log stays", not has(r.notWorth, 70))
    r = plan(q, st, n, { outside = { [72] = true, [73] = true } })
    local pu, pi = find(r, "pickup", 72)
    local ob, oi = find(r, "objective", 72)
    check("QN3 an outside objective is a route stop after the pickup", pu and ob and pi < oi
      and ob.text == "Complete Outer Work (outside the dungeon)" and find(r, "handin", 72) == nil, stepKinds(r))
    check("QN4 an outside objective without a spot: no stop, the quest is still picked up",
      find(r, "pickup", 73) ~= nil and find(r, "objective", 73) == nil and not has(r.noPos, 73), stepKinds(r))
    r = plan(q, st, n, { outside = { [72] = true }, active = { [72] = true }, ready = { [72] = true } })
    check("QN5 done outside work: no objective stop", find(r, "objective", 72) == nil, stepKinds(r))
    local DB = DQA.Database
    check("QN6 real notes: Deviate Hides is not worth it, done inside or outside", DB:NotWorth(1486) ~= nil
      and DB:Where(1486) == "both" and DB:Where(7068) == "out" and DB:Where(166) == "in"
      and DB:NoteTags(1486):find("not worth it", 1, true) ~= nil
      and DB:NoteTooltip(6921):find("Baron Aquanis", 1, true) ~= nil and DB:NoteTooltip(999999) == nil)
    local bad = {}
    for qid, note in pairs(DQA.QuestNotes or {}) do
      if not DB:GetQuest(qid) and not (DQA.Data.steps or {})[qid] then bad[#bad + 1] = qid end
      if note.w and note.w ~= "out" and note.w ~= "both" then bad[#bad + 1] = qid end
    end
    check("QN7 every note is for a known quest and has a valid w", #bad == 0, table.concat(bad, ","))
    local need = DB:NeedsInLog(6564)
    check("QN8 real notes: the Damp Note needs The Essence of Aku'Mai in the log", need and need[1] == 6563)
  end

  -- a quest that starts only while another quest is in the log (QuestNotes `log`, e.g. the Damp Note in BFD)
  do
    local n = npcs({ [204] = { n = "Dropper", s = { { 40, 19, 10 } } } })
    local q = { [80] = { n = "Essence", d = 1581, g = { 101 } },
                [82] = { n = "Allegiance Two", d = 1581, g = { 103 }, p = { 81 } } }
    local st = { [80] = { n = "Essence", g = { 101 }, e = { 101 } },
                 [81] = { n = "Allegiance", gi = { 204 }, it = 5555, e = { 103 } },
                 [82] = { n = "Allegiance Two", g = { 103 }, e = { 103 }, p = { 81 } } }
    local needs = { [81] = { 80 } }
    local function nplan(t)
      t = t or {}
      local c = pctx(t)
      c.needsInLog = function(id) return needs[id] end
      return Planner:Plan(1581, { start = P(40, 20, 10), skip = t.skip,
        data = { quests = q, steps = st, travel = TD(), npcs = n, objects = {} }, ctx = c })
    end
    local r = nplan()
    local _, pe = find(r, "pickup", 80)
    local _, pl = find(r, "pickup", 81)
    local _, h1 = find(r, "handin", 81)
    local _, p2 = find(r, "pickup", 82)
    check("NL1 the needed quest is picked up before the drop, though the dropper is nearer",
      pe and pl and pe < pl and h1 and p2 and h1 < p2, stepKinds(r))
    r = nplan({ done = { [80] = true } })
    check("NL2 needed quest already turned in: the drop and what follows are blocked",
      find(r, "pickup", 81) == nil and find(r, "pickup", 82) == nil and has(r.blocked, 81) and has(r.blocked, 82),
      stepKinds(r))
    local reason
    for _, b in ipairs(r.blocked) do if b.qid == 81 then reason = b.reason end end
    check("NL2 reason", reason == "needs Essence in your quest log (already turned in)", reason)
    r = nplan({ active = { [80] = true } })
    check("NL3 needed quest in the log: the drop is routed", find(r, "pickup", 80) == nil
      and find(r, "pickup", 81) ~= nil and not has(r.blocked, 81), stepKinds(r))
    r = nplan({ skip = { [80] = true } })
    check("NL4 needed quest skipped: the drop is blocked", find(r, "pickup", 81) == nil and has(r.blocked, 81),
      stepKinds(r))
    -- a needed chain step with a hand-in: the drop comes before that hand-in
    n = npcs({ [102] = { n = "Ender One", s = { { 44, 15, 10 } } }, [204] = { n = "Dropper", s = { { 44, 80, 80 } } } })
    st[90] = { n = "Carrier", g = { 101 }, e = { 102 } }
    q[80] = nil
    needs = { [81] = { 90 } }
    r = nplan()
    local _, cp = find(r, "pickup", 90)
    local _, ch = find(r, "handin", 90)
    _, pl = find(r, "pickup", 81)
    check("NL5 the drop comes after the needed quest's pickup and before its hand-in",
      cp and pl and ch and cp < pl and pl < ch, stepKinds(r))
  end

  -- stop positions
  do
    local n = npcs({
      [201] = { n = "Far Giver", s = { { 40, 50, 50 }, { 40, 21, 11 } } },
      [202] = { n = "Target Mob", s = { { 40, 85, 85 }, { 40, 52, 52 } } },
      [203] = { n = "Ender", s = { { 40, 30, 30 } } },
      [204] = { n = "Dropper", s = { { 40, 40, 40 } } },
    })
    local st = { [4] = { n = "Kill Things", g = { 201 }, t = { 202 }, e = { 203 } },
                 [5] = { n = "Found Item", gi = { 204 }, it = 4444, e = { 203 } } }
    local q = { [6] = { n = "Target", d = 1581, g = { 203 }, p = { 4 } },
                [7] = { n = "Target B", d = 1581, g = { 203 }, p = { 5 } } }
    -- start far from the pickup: the target spawn nearest to the start (85,85) differs from the one
    -- nearest to the pickup (52,52)
    local ok, r = pcall(plan, q, st, n, { start = P(40, 90, 90) })
    check("P3 plan runs", ok, r)
    if ok then
      local pu, ob, hi, it = find(r, "pickup", 4), find(r, "objective", 4), find(r, "handin", 4), find(r, "pickup", 5)
      check("P3 pickup at nearest giver spawn", pu and near(pu.pos.mapX, 0.50, 0.001), pu and pu.pos.mapX)
      check("P3 objective at target spawn nearest to pickup", ob and near(ob.pos.mapX, 0.52, 0.001), ob and ob.pos.mapX)
      check("P3 handin at ender", hi and near(hi.pos.mapX, 0.30, 0.001), hi and hi.pos.mapX)
      check("P3 item-started quest", it and near(it.pos.mapX, 0.40, 0.001) and it.text == "Loot item 4444 from Dropper",
        it and it.text)
      check("P3 target is pickup only", find(r, "handin", 6) == nil and find(r, "pickup", 6) ~= nil, stepKinds(r))
    end
  end

  -- quests picked up right at the entrance come last (entrance at Westfall 12,12)
  do
    local n = npcs({
      [301] = { n = "Door Giver", s = { { 40, 12.5, 12.5 } } },
      [302] = { n = "Far Away Giver", s = { { 40, 80, 80 } } },
    })
    local q = { [8] = { n = "At The Door", d = 1581, g = { 301 } }, [9] = { n = "Far Quest", d = 1581, g = { 302 } } }
    local r = plan(q, {}, n, { start = P(40, 11, 11) })
    local _, i8 = find(r, "pickup", 8)
    local _, i9 = find(r, "pickup", 9)
    check("EN1 a quest at the entrance is picked up last, even when it is next to the start",
      i8 and i9 and i8 > i9 and r.steps[#r.steps].kind == "enter", stepKinds(r))
    -- a quest at the entrance that a chain elsewhere needs first keeps its place
    local st = { [11] = { n = "Door Step", g = { 301 }, e = { 302 } } }
    local q2 = { [12] = { n = "After The Step", d = 1581, g = { 302 }, p = { 11 } } }
    r = plan(q2, st, n, { start = P(40, 11, 11) })
    local _, p11 = find(r, "pickup", 11)
    local _, h11 = find(r, "handin", 11)
    check("EN2 an entrance stop needed by a stop elsewhere stays before it", p11 and h11 and p11 < h11, stepKinds(r))
    local first, last = Planner.LastStops({ { key = "a", pos = P(40, 12, 12) }, { key = "b", pos = P(40, 50, 50) },
      { key = "c", pos = P(40, 12.2, 12.2), deps = { "a" } } }, function(s) return s.pos end, P(40, 12, 12), 250)
    check("EN3 LastStops: near stops last, deps among them kept", #first == 1 and first[1].key == "b" and #last == 2)
    first, last = Planner.LastStops({ { key = "a", pos = P(40, 12, 12) } }, function(s) return s.pos end, nil, 250)
    check("EN4 LastStops without an entrance: nothing moves", #first == 1 and #last == 0)
  end

  -- route interleaves legs
  do
    local r = plan(CHAIN_Q, CHAIN_S, npcs())
    local alternate, prevStop = not QSTOP[r.steps[1].kind], false
    local fly = false
    for _, s in ipairs(r.steps) do
      if QSTOP[s.kind] then
        if prevStop then alternate = false end
        prevStop = true
      else
        prevStop = false
      end
      if s.kind == "fly" then fly = true end
    end
    local _, a = find(r, "pickup", 1)
    local _, b = find(r, "handin", 1)
    local _, c = find(r, "pickup", 2)
    check("P4 route interleaves legs", alternate and fly and a and b and c and a < b and b < c, stepKinds(r))
    check("P4 last step is enter", r.steps[#r.steps].kind == "enter", stepKinds(r))
    check("P4 total time", r.seconds > 0 and r.seconds < INF, r.seconds)
    local z = Planner:ZoneSet(r)
    check("P4 zone set", z[40] and z[44], z)
  end

  -- arrival zone counts, flyover does not
  do
    local td = TD({ entrances = { [1581] = { 44, 20, 20 } } })
    td.flights[2003] = { n = "Elwynn Node", f = "A", a = 12, x = 10, y = 10 }
    td.links = { { 2001, 2003 }, { 2003, 2002 } }
    local r = plan({ [11] = { n = "Only West", d = 1581, g = { 101 } } }, {}, npcs(), { travel = td })
    local z = Planner:ZoneSet(r)
    local fly
    for _, s in ipairs(r.steps) do if s.kind == "fly" then fly = s end end
    check("P5 flight to the entrance zone", fly and fly.area == 44, stepKinds(r))
    check("P5 arrival zone counts, flyover does not", z[40] and z[44] and not z[12], stepKinds(r))
    -- start next to the Elwynn node: the route walks inside Elwynn, flies to Westfall, then back over Elwynn
    r = plan({ [11] = { n = "Only West", d = 1581, g = { 101 } } }, {}, npcs(), { travel = td, start = P(12, 15, 10) })
    local walkedElwynn = false
    for _, s in ipairs(r.steps) do if s.kind == "walk" and s.area == 12 then walkedElwynn = true end end
    z = Planner:ZoneSet(r)
    check("P5 zone only crossed between flights does not count", walkedElwynn and z[40] and z[44] and not z[12],
      stepKinds(r))
    z = Planner:ZoneSet({ steps = {
      { kind = "walk", area = 12, pos = { area = 12 } },
      { kind = "fly", area = 44, from = "Elwynn Node", pos = { area = 44 } },
      { kind = "pickup", qid = 1, pos = { area = 40 } },
      { kind = "enter", area = 11, pos = { area = 11 } } } })
    check("P5 ZoneSet counts stops and arrivals only", z[40] and z[44] and not z[12] and not z[11])
  end

  -- other dungeons (rule A)
  do
    local n = npcs({ [301] = { n = "WC Giver", s = { { 44, 50, 50 } } },
                     [302] = { n = "SFK Giver", s = { { 11, 50, 50 } } },
                     [303] = { n = "Low Giver", s = { { 40, 30, 30 } } } })
    local q = merge(CHAIN_Q, { [30] = { n = "WC Quest", d = 718, g = { 301 } },
                               [31] = { n = "SFK Quest", d = 209, g = { 302 } },
                               [32] = { n = "Low Quest", d = 2437, g = { 303 } } })
    local r = plan(q, CHAIN_S, n, { others = true, level = 24 })
    check("P6 in-range dungeon on the route is added", r.extra[718] == 1 and find(r, "pickup", 30) ~= nil
      and find(r, "pickup", 30).owner == 718, stepKinds(r))
    check("P6 dungeon in an unvisited zone is not added", r.extra[209] == nil and find(r, "pickup", 31) == nil)
    check("P6 out-of-range dungeon never added", r.extra[2437] == nil and find(r, "pickup", 32) == nil)
    local st = merge(CHAIN_S, { [60] = { n = "B", g = { 301 }, e = { 301 }, x = { 1 } } })
    local qx = merge(q, { [30] = { n = "WC Quest", d = 718, g = { 301 }, p = { 60 } } })
    local rx = plan(qx, st, n, { others = true, level = 24 })
    check("P6 dungeon needing a quest exclusive with a routed one is not added", rx.extra[718] == nil
      and find(rx, "pickup", 60) == nil and find(rx, "pickup", 1) ~= nil, stepKinds(rx))
    local st2 = merge(CHAIN_S, { [1] = { n = "Step One", g = { 101 }, e = { 102 }, x = { 60 } },
                                 [60] = { n = "B", g = { 301 }, e = { 301 } } })
    rx = plan(qx, st2, n, { others = true, level = 24 })
    check("P6 routed quest excluding the other dungeon's quest", rx.extra[718] == nil and find(rx, "pickup", 60) == nil,
      stepKinds(rx))
    -- accepted other dungeon: its runs and blocked entries are merged
    local q3 = merge(CHAIN_Q, { [30] = { n = "WC Quest", d = 718, g = { 301 } },
                                [33] = { n = "WC Locked", d = 718, g = { 301 }, m = 40 },
                                [34] = { n = "WC Elsewhere", d = 718, g = { 301 }, p = { 61 } } })
    local st3 = merge(CHAIN_S, { [61] = { n = "SFK Step", g = { 301 }, ins = 209 } })
    rx = plan(q3, st3, n, { others = true, level = 24 })
    local run = find(rx, "run", 61)
    check("P6 accepted dungeon merges runs and blocked", rx.extra[718] ~= nil and has(rx.blocked, 33) and has(rx.blocked, 34)
      and run and run.text == "Run Shadowfang Keep for SFK Step" and run.owner == 718, stepKinds(rx))
    -- added dungeon's own target with objectives inside it: no run step
    local q4 = merge(CHAIN_Q, { [35] = { n = "WC Inside", d = 718, g = { 301 }, ins = 718 } })
    rx = plan(q4, CHAIN_S, n, { others = true, level = 24 })
    check("P6 added dungeon's target produces no run step", rx.extra[718] == 1 and find(rx, "pickup", 35) ~= nil
      and find(rx, "run", 35) == nil, stepKinds(rx))
    local r2 = plan(q, CHAIN_S, n, { others = false, level = 24 })
    check("P6 no others without the checkbox", next(r2.extra) == nil and find(r2, "pickup", 30) == nil)
    local rh = plan(q, CHAIN_S, n, { others = true, level = 24, hidden = { [718] = true } })
    check("P6 hidden dungeon is never added", rh.extra[718] == nil and find(rh, "pickup", 30) == nil, stepKinds(rh))
    -- per quest: a quest of the dungeon outside the zone set does not keep the fitting one out
    local q5 = merge(q, { [36] = { n = "WC Far", d = 718, g = { 302 } } })
    local r5 = plan(q5, CHAIN_S, n, { others = true, level = 24 })
    check("P6 fitting quest added, the dungeon's out-of-zone quest left out", r5.extra[718] == 1
      and find(r5, "pickup", 30) ~= nil and find(r5, "pickup", 36) == nil, stepKinds(r5))
    -- a chain step that only leads to an out-of-zone quest is a wasted detour
    local st6 = merge(CHAIN_S, { [62] = { n = "WC Step", g = { 301 }, e = { 301 } } })
    local q6 = merge(q, { [37] = { n = "WC Far Chain", d = 718, g = { 302 }, p = { 62 } } })
    local r6 = plan(q6, st6, n, { others = true, level = 24 })
    check("P6 chain step leading only to an out-of-zone quest is left out", r6.extra[718] == 1
      and find(r6, "pickup", 30) ~= nil and find(r6, "pickup", 62) == nil and find(r6, "pickup", 37) == nil,
      stepKinds(r6))
    -- a fitting chain is added whole
    local q7 = merge(q, { [38] = { n = "WC Near Chain", d = 718, g = { 301 }, p = { 62 } } })
    local r7 = plan(q7, st6, n, { others = true, level = 24 })
    check("P6 fitting chain is added with its steps", r7.extra[718] == 3 and find(r7, "pickup", 62) ~= nil
      and find(r7, "handin", 62) ~= nil and find(r7, "pickup", 38) ~= nil, stepKinds(r7))
  end

  -- turn-in mode: route to the turn-ins of ready quests, other ready quests within 60 s on the way
  do
    local n = npcs({ [301] = { n = "Main Ender", s = { { 40, 30, 30 } } },
                     [302] = { n = "Near Ender", s = { { 40, 26, 22 } } },   -- on the line start (20,10) -> (30,30)
                     [303] = { n = "Far Ender", s = { { 40, 90, 90 } } },
                     [304] = { n = "Hidden Ender", s = { { 40, 26, 21 } } } })
    local q = { [50] = { n = "Main Ready", d = 1581, g = { 301 }, e = { 301 } },
                [51] = { n = "Main Unready", d = 1581, g = { 301 }, e = { 301 } },
                [52] = { n = "Near Other", d = 718, g = { 302 }, e = { 302 } },
                [53] = { n = "Far Other", d = 718, g = { 303 }, e = { 303 } },
                [54] = { n = "Hidden Other", d = 209, g = { 304 }, e = { 304 } },
                [55] = { n = "Nowhere Other", d = 718, g = { 999 }, e = { 999 } } }
    local active = { [50] = true, [51] = true, [52] = true, [53] = true, [54] = true, [55] = true }
    local ready = { [50] = true, [52] = true, [53] = true, [54] = true, [55] = true }
    local ok, r = pcall(plan, q, {}, n, { turnIn = true, active = active, ready = ready, hidden = { [209] = true } })
    check("TI0 turn-in plan runs", ok, r)
    if ok then
      local allowed = { handin = true, walk = true, fly = true, boat = true, zeppelin = true, tram = true, hearth = true }
      local onlyHandins = true
      for _, s in ipairs(r.steps) do if not allowed[s.kind] then onlyHandins = false end end
      check("TI1 only turn-ins of ready quests, no enter step", r.turnIn == true and find(r, "handin", 50) ~= nil
        and onlyHandins and find(r, "enter") == nil and find(r, "handin", 51) == nil, stepKinds(r))
      check("TI2 not ready quest listed as blocked", has(r.blocked, 51))
      local h52 = find(r, "handin", 52)
      check("TI3 ready quest of another dungeon on the way is added with its owner",
        h52 ~= nil and h52.owner == 718 and r.extra[718] == 1, stepKinds(r))
      check("TI4 far ready quest is not added", find(r, "handin", 53) == nil, stepKinds(r))
      check("TI5 hidden dungeon's quest is never added", find(r, "handin", 54) == nil, stepKinds(r))
      check("TI6 candidate without a position is skipped", find(r, "handin", 55) == nil)
      local listed = {}
      for _, e in ipairs(r.elsewhere or {}) do listed[e.qid] = e end
      check("TI4b far ready quest is listed as ready elsewhere, with its position", listed[53] ~= nil
        and listed[53].pos ~= nil and listed[53].owner == 718 and listed[52] == nil and listed[54] == nil)
    end
    -- a ready chain step whose objectives were inside another dungeon is turned in on the way too
    local st = { [56] = { n = "Step In Other", g = { 302 }, e = { 302 }, ins = 718 } }
    local act2 = { [50] = true, [56] = true }
    local r2 = plan(q, st, n, { turnIn = true, active = act2, ready = act2 })
    local h56 = find(r2, "handin", 56)
    check("TI8 ready chain step of another dungeon on the way is added", h56 ~= nil and h56.owner == 718,
      stepKinds(r2))
    local rn = plan(q, {}, n, { active = active, ready = ready })
    check("TI7 normal plan still ends at the entrance", rn.turnIn == nil and rn.steps[#rn.steps]
      and rn.steps[#rn.steps].kind == "enter", stepKinds(rn))
  end

  -- breadcrumbs
  do
    local st = merge(CHAIN_S, { [9] = { n = "Crumb", bc = 2, g = { 105 }, e = { 103 } } })
    local r = plan(CHAIN_Q, st, npcs({ [105] = { n = "Crumb Giver", s = { { 40, 25, 10 } } } }))
    local _, hb = find(r, "handin", 9)
    local _, p2 = find(r, "pickup", 2)
    check("P7 breadcrumb on the route included", find(r, "pickup", 9) and hb and p2 and hb < p2, stepKinds(r))
    r = plan(CHAIN_Q, st, npcs({ [105] = { n = "Crumb Giver", s = { { 11, 50, 50 } } } }))
    check("P7 breadcrumb off the route excluded", find(r, "pickup", 9) == nil and find(r, "pickup", 2) ~= nil,
      stepKinds(r))
  end

  -- skipped quests (Route:Skip)
  do
    local r = plan(CHAIN_Q, CHAIN_S, npcs(), { skip = { [1] = true } })
    check("PS1 skipped chain step: nothing of the chain is routed", find(r, "pickup", 1) == nil
      and find(r, "pickup", 2) == nil and r.steps[#r.steps].kind == "enter", stepKinds(r))
    check("PS2 skipped quest listed in route.skipped, not in blocked", #r.skipped == 1 and r.skipped[1] == 1
      and not has(r.blocked, 1), #r.skipped)
    local reason
    for _, b in ipairs(r.blocked) do if b.qid == 2 then reason = b.reason end end
    check("PS3 dependent quest blocked with the skipped quest's name", reason == "needs Step One (skipped)", reason)
    r = plan(CHAIN_Q, CHAIN_S, npcs(), { skip = { [1] = true }, done = { [1] = true } })
    check("PS4 completed skipped quest is not listed and does not block", #r.skipped == 0
      and find(r, "pickup", 2) ~= nil, stepKinds(r))
    r = plan(CHAIN_Q, CHAIN_S, npcs(), { skip = { [2] = true } })
    check("PS5 skipped dungeon quest: its chain is not routed", find(r, "pickup", 1) == nil
      and find(r, "pickup", 2) == nil and r.skipped[1] == 2, stepKinds(r))
    local n = npcs({ [301] = { n = "Main Ender", s = { { 40, 30, 30 } } }, [302] = { n = "Near Ender", s = { { 40, 26, 22 } } } })
    local q = { [50] = { n = "Main Ready", d = 1581, g = { 301 }, e = { 301 } },
                [52] = { n = "Near Other", d = 718, g = { 302 }, e = { 302 } } }
    local act = { [50] = true, [52] = true }
    r = plan(q, {}, n, { turnIn = true, active = act, ready = act, skip = { [50] = true, [52] = true } })
    check("PS6 turn-in route: skipped quests are not turned in", find(r, "handin", 50) == nil
      and find(r, "handin", 52) == nil and #r.skipped == 2 and not has(r.blocked, 50), stepKinds(r))
  end

  -- more dungeons in one route (Route:AddDungeon)
  do
    local n = npcs({ [301] = { n = "WC Giver", s = { { 44, 50, 50 } } },
                     [302] = { n = "SFK Giver", s = { { 11, 50, 50 } } },
                     [303] = { n = "Low Giver", s = { { 40, 30, 30 } } } })
    local q = merge(CHAIN_Q, { [30] = { n = "WC Quest", d = 718, g = { 301 } },
                               [31] = { n = "SFK Quest", d = 209, g = { 302 } },
                               [32] = { n = "Low Quest", d = 2437, g = { 303 } } })
    local r = plan(q, CHAIN_S, n, { level = 24, with = { 209, 2437, 209, 1581 } })
    local p31, p32 = find(r, "pickup", 31), find(r, "pickup", 32)
    check("PW1 added dungeons are routed whatever their zone and level range", p31 and p31.owner == 209
      and p32 and p32.owner == 2437 and r.extra[209] == 1 and r.extra[2437] == 1, stepKinds(r))
    check("PW2 route.with: no duplicates, not the main dungeon", #r.with == 2 and r.with[1] == 209 and r.with[2] == 2437,
      #r.with)
    check("PW3 the route still ends at the main dungeon's entrance", r.steps[#r.steps].kind == "enter"
      and r.steps[#r.steps].owner == 1581 and find(r, "pickup", 1) ~= nil, stepKinds(r))
    check("PW4 a dungeon not added is not routed", find(r, "pickup", 30) == nil, stepKinds(r))
    local ro = plan(q, CHAIN_S, n, { level = 24, with = { 718 }, others = true })
    check("PW5 'other dungeons' does not add an added dungeon twice", ro.extra[718] == 1, ro.extra[718])
    local st = merge(CHAIN_S, { [60] = { n = "B", g = { 301 }, e = { 301 }, x = { 1 } } })
    local qx = merge(q, { [30] = { n = "WC Quest", d = 718, g = { 301 }, p = { 60 } } })
    local rx = plan(qx, st, n, { level = 24, with = { 718 } })
    local reason
    for _, b in ipairs(rx.blocked) do if b.qid == 60 then reason = b.reason end end
    check("PW6 an added dungeon's quest exclusive with a routed one is blocked", find(rx, "pickup", 60) == nil
      and find(rx, "pickup", 30) == nil and reason == "excludes Step One" and rx.extra[718] == nil, reason)
    -- turn-in mode: an added dungeon's ready quests are turned in however far away
    local tn = npcs({ [311] = { n = "Main Ender", s = { { 40, 30, 30 } } }, [312] = { n = "Far Ender", s = { { 40, 90, 90 } } } })
    local tq = { [50] = { n = "Main Ready", d = 1581, g = { 311 }, e = { 311 } },
                 [53] = { n = "Far Other", d = 718, g = { 312 }, e = { 312 } } }
    local act = { [50] = true, [53] = true }
    local rt = plan(tq, {}, tn, { turnIn = true, active = act, ready = act })
    check("PW7 turn-in: far quest of another dungeon not added by default", find(rt, "handin", 53) == nil, stepKinds(rt))
    rt = plan(tq, {}, tn, { turnIn = true, active = act, ready = act, with = { 718 } })
    local h = find(rt, "handin", 53)
    check("PW8 turn-in: an added dungeon's ready quest is turned in", h and h.owner == 718 and rt.extra[718] == 1
      and find(rt, "enter") == nil, stepKinds(rt))
  end

  -- exit advice (3.12.0): walk out (walk-out time + travel from the entrance) vs. leave the group
  -- (LEAVE_DELAY + travel from the graveyard)
  do
    local DC = DQA.DungeonChecklist
    local xn = npcs({ [321] = { n = "Exit Ender", s = { { 40, 30, 30 } } }, [322] = { n = "Inner Ender" } })
    local xq = { [80] = { n = "Exit Ready", d = 1581, g = { 321 }, e = { 321 } } }
    local act = { [80] = true }
    local function advice(exits, q, n)
      local travel = TD()
      for k, v in pairs(exits) do travel[k] = v end
      return DC:ExitAdvice(1581, { data = { quests = q or xq, steps = {}, travel = travel, npcs = n or xn, objects = {} },
        ctx = pctx({ active = act, ready = act }) })
    end
    local saveParty = MOCK.party
    MOCK.party = { "Mate" }
    local a = advice({ entrances = { [1581] = { 40, 90, 90 } }, graveyards = { [1581] = { 40, 28, 28 } },
      walkOut = { [1581] = 300 }, LEAVE_DELAY = 60 })
    check("EX1 leave faster", a and a.best == "leave" and a.leave < a.walk and a.first.kind == "handin"
      and a.first.qid == 80, a and (tostring(a.walk) .. "/" .. tostring(a.leave)))
    a = advice({ entrances = { [1581] = { 40, 31, 31 } }, graveyards = { [1581] = { 40, 90, 90 } },
      walkOut = { [1581] = 60 }, LEAVE_DELAY = 60 })
    check("EX2 walk faster", a and a.best == "walk" and a.walk < a.leave, a and (tostring(a.walk) .. "/" .. tostring(a.leave)))
    a = advice({ entrances = { [1581] = { 40, 30, 30 } }, graveyards = { [1581] = { 40, 30, 30 } },
      walkOut = { [1581] = 80 }, LEAVE_DELAY = 60 })
    check("EX3 tie counts as walk", a and a.best == "walk" and a.walk - a.leave == 20,
      a and (tostring(a.walk) .. "/" .. tostring(a.leave)))
    MOCK.party = {}
    a = advice({ entrances = { [1581] = { 40, 90, 90 } }, graveyards = { [1581] = { 40, 28, 28 } },
      walkOut = { [1581] = 300 }, LEAVE_DELAY = 60 })
    check("EX4 not in a group: no leave", a and a.leave == nil and a.best == nil and a.walk ~= nil)
    MOCK.party = { "Mate" }
    local ok
    ok, a = pcall(advice, { entrances = { [1581] = { 40, 90, 90 } } })
    check("EX5 no graveyard / walk-out: no comparison, no error", ok and a and a.first and a.best == nil
      and a.walk == nil and a.leave == nil, tostring(a))
    a = advice({ entrances = { [1581] = { 40, 90, 90 } }, graveyards = { [1581] = { 40, 28, 28 } },
      walkOut = { [1581] = 300 }, LEAVE_DELAY = 60 }, { [80] = { n = "Exit Ready", d = 1581, g = { 322 }, e = { 322 } } })
    check("EX6 nothing to turn in outside: nil", a == nil, a and #a)
    -- leave faster: the first stop is the graveyard route's, not the entrance route's
    local xn2 = npcs({ [321] = { n = "Exit Ender", s = { { 40, 30, 30 } } }, [323] = { n = "Near Gate", s = { { 40, 88, 88 } } } })
    local xq2 = { [80] = { n = "Exit Ready", d = 1581, g = { 321 }, e = { 321 } }, [81] = { n = "Gate Ready", d = 1581, g = { 323 }, e = { 323 } } }
    act[81] = true
    a = advice({ entrances = { [1581] = { 40, 90, 90 } }, graveyards = { [1581] = { 40, 28, 28 } },
      walkOut = { [1581] = 900 }, LEAVE_DELAY = 60 }, xq2, xn2)
    check("EX7 leave faster: first stop from the graveyard route", a and a.best == "leave" and a.first.qid == 80,
      a and a.first and a.first.qid)
    act[81] = nil
    MOCK.party = saveParty
  end

  -- learned giver positions replace the static spawns
  do
    local r = plan(CHAIN_Q, CHAIN_S, npcs(), { learned = { ["npc:101"] = {} } })
    local pu = find(r, "pickup", 1)
    check("PL0 incomplete learned entry is ignored", pu and near(pu.pos.mapX, 0.15, 0.001), pu and pu.pos.mapX)
    local l = P(40, 17, 12)
    r = plan(CHAIN_Q, CHAIN_S, npcs(), { learned = { ["npc:101"] = { continent = l.continent, x = l.x, y = l.y,
      mapID = l.mapID, mapX = l.mapX, mapY = l.mapY } } })
    pu = find(r, "pickup", 1)
    check("PL1 pickup at the learned position, zone from the static spawn", pu and near(pu.pos.mapX, 0.17, 0.001)
      and pu.pos.area == 40, pu and pu.pos.mapX)
    -- a giver without any static position: the zone comes from the learned map
    local n = npcs({ [101] = { n = "Giver One", s = {} } })
    r = plan(CHAIN_Q, CHAIN_S, n)
    check("PL2 without static or learned position: no position", has(r.noPos, 1), stepKinds(r))
    r = plan(CHAIN_Q, CHAIN_S, n, { learned = { ["npc:101"] = { continent = l.continent, x = l.x, y = l.y,
      mapID = 1436, mapX = l.mapX, mapY = l.mapY } } })
    pu = find(r, "pickup", 1)
    check("PL3 learned position of a giver without static spawns", pu and pu.pos.area == 40 and not has(r.noPos, 1),
      stepKinds(r))
    r = plan(CHAIN_Q, CHAIN_S, n, { learned = { ["npc:101"] = { continent = l.continent, x = l.x, y = l.y,
      mapID = 99999, mapX = l.mapX, mapY = l.mapY } } })
    check("PL4 learned position on an unknown map without static spawns is ignored", has(r.noPos, 1), stepKinds(r))
  end

  -- no position (Review 3)
  do
    local ok, r = pcall(plan, CHAIN_Q, CHAIN_S, npcs({ [101] = { n = "Giver One", s = {} } }))
    check("P8 no position", ok and has(r.noPos, 1) and has(r.blocked, 2) and find(r, "pickup", 2) == nil
      and find(r, "handin", 1) == nil, ok and stepKinds(r) or r)
  end

  -- a dungeon quest whose giver has no spawn is offered inside the instance (Seed of Life)
  do
    local q = merge(CHAIN_Q, { [4] = { n = "Inside Four", d = 1581, g = { 104 } } })
    local ok, r = pcall(plan, q, CHAIN_S, npcs({ [104] = { n = "Spirit", s = {} } }))
    check("P8b giver inside the dungeon: listed as picked up inside, no stop", ok and has(r.inside, 4)
      and not has(r.noPos, 4) and find(r, "pickup", 4) == nil and find(r, "pickup", 2) ~= nil,
      ok and stepKinds(r) or r)
    -- a giver missing from the NPC data is still "no position"
    ok, r = pcall(plan, merge(CHAIN_Q, { [4] = { n = "Unknown Four", d = 1581, g = { 105 } } }), CHAIN_S, npcs())
    check("P8c unknown giver: no position", ok and has(r.noPos, 4) and not has(r.inside, 4), ok and stepKinds(r) or r)
    -- no giver known at all, objectives inside its dungeon (Forever dungeons: started by a drop inside)
    ok, r = pcall(plan, merge(CHAIN_Q, { [4] = { n = "Dropped Four", d = 1581 } }),
      merge(CHAIN_S, { [4] = { n = "Dropped Four", ins = 1581 } }), npcs())
    check("P8f no giver, objectives inside: picked up inside", ok and has(r.inside, 4) and not has(r.noPos, 4),
      ok and stepKinds(r) or r)
    ok, r = pcall(plan, merge(CHAIN_Q, { [4] = { n = "Lost Four", d = 1581 } }), CHAIN_S, npcs())
    check("P8g no giver, objectives not known to be inside: no position", ok and has(r.noPos, 4)
      and not has(r.inside, 4), ok and stepKinds(r) or r)
  end

  -- objective spots without an NPC or object (op): a Complete stop at the nearest spot
  do
    local st = { [1] = { n = "Step One", g = { 101 }, e = { 102 }, op = { { 40, 80, 80 }, { 40, 30, 30 } } } }
    local ok, r = pcall(plan, CHAIN_Q, st, npcs())
    local o = ok and find(r, "objective", 1)
    check("P8d objective spot: Complete stop at the nearest spot", o and near(o.pos.mapX, 0.30, 0.001)
      and o.pos.area == 40 and o.text == "Complete Step One", ok and stepKinds(r) or r)
    st[1].t = { 102 }
    ok, r = pcall(plan, CHAIN_Q, st, npcs())
    o = ok and find(r, "objective", 1)
    check("P8e objective NPCs win over spots", o and not near(o.pos.mapX, 0.30, 0.001), ok and stepKinds(r) or r)
  end

  -- unreachable (Review 4)
  do
    local ok, r = pcall(plan, CHAIN_Q, CHAIN_S, npcs({ [102] = { n = "Ender One", s = { { 148, 50, 50 } } } }))
    check("P9 unreachable", ok and has(r.unreachable, 1) and find(r, "pickup", 1) == nil
      and find(r, "handin", 1) == nil and has(r.blocked, 2), ok and stepKinds(r) or r)
  end

  -- the Hearthstone never makes a stop reachable: the route itself does not use it (only hints do)
  do
    local ok, r = pcall(plan, CHAIN_Q, CHAIN_S, npcs(),
      { start = P(148, 50, 50), hearth = P(40, 16, 10), hearthName = "Inn" })
    check("P9b the hearth does not make a stop reachable", ok and has(r.unreachable, 1)
      and find(r, "pickup", 1) == nil and #r.steps == 0, ok and (stepKinds(r) .. " u=" ..
      table.concat(r.unreachable, ",") .. " b=" .. #r.blocked .. " w=" .. table.concat(r.warnings, "|")) or r)
  end

  -- the Hearthstone is an optional hint, never a route step; mage teleports are route steps
  local function kinds(r, kind)
    local n = 0
    for _, s in ipairs(r.steps) do if s.kind == kind then n = n + 1 end end
    return n
  end
  local function hints(r)
    local t = {}
    for i, s in ipairs(r.steps) do if s.hint then t[#t + 1] = i .. ":" .. s.hint.kind end end
    return table.concat(t, ",")
  end
  do
    local q51 = { [51] = { n = "Red Target", d = 1581, g = { 103 } } }
    local base = plan(q51, {}, npcs())
    local r = plan(q51, {}, npcs(), { hearth = P(44, 10, 21), hearthName = "Lakeshire Inn" })
    check("P15 no Hearthstone step; the route is the same as without one", kinds(r, "hearth") == 0
      and stepKinds(r) == stepKinds(base) and r.seconds == base.seconds, stepKinds(r))
    local h = r.steps[1].hint
    check("P15b the first step offers the Hearthstone", h and h.kind == "hearth"
      and h.text:find("Use your Hearthstone to Lakeshire Inn", 1, true) == 1 and h.saves >= Planner.HINT_MIN,
      hints(r) .. " " .. tostring(h and h.text))
    check("P15c the Hearthstone is only offered for the first stretch", hints(r) == "1:hearth", hints(r))
    check("P15d hint text", DQA.RoutePage.HintText({ text = "Teleport to Orgrimmar", saves = 250 })
      == "Optional: Teleport to Orgrimmar (saves about 4 min)")
    -- a hearth next to the start saves nothing: no hint
    r = plan(q51, {}, npcs(), { hearth = P(40, 20, 11), hearthName = "Near Inn" })
    check("P15e no hint when it saves too little", hints(r) == "", hints(r))
    -- mage teleports are real route legs: the route is planned around them (not a hint)
    local port = { pos = P(44, 11, 20), name = "Red City", spell = 1 }
    r = plan(q51, {}, npcs(), { teleports = { port } })
    local t1 = r.steps[1]
    check("P17 teleport: a teleport step, no hint", kinds(r, "teleport") >= 1 and hints(r) == ""
      and t1.kind == "teleport" and t1.text:find("Teleport to Red City", 1, true) == 1
      and r.seconds < base.seconds, stepKinds(r))
    -- back to Westfall after the Redridge pickup: teleports are used on later stretches too
    local wport = { pos = P(40, 12, 12), name = "West City", spell = 2 }
    r = plan(q51, {}, npcs(), { teleports = { port, wport } })
    local later = false
    for i, s in ipairs(r.steps) do
      if i > 1 and s.kind == "teleport" then later = true end
    end
    check("P17b teleports are used after the first stretch too", later, stepKinds(r))
    -- the step's icon is that teleport's own icon (Undercity, not the generic Orgrimmar one)
    r = plan(q51, {}, npcs(), { teleports = { { pos = P(44, 11, 20), name = "Undercity", spell = 3563 } } })
    local ts = r.steps[1]
    local icon = ts and DQA.Route:StepIconOf(ts) or ""
    check("P17c teleport step carries its spell and city icon", ts and ts.kind == "teleport" and ts.spell == 3563
      and icon:find("Spell_Arcane_TeleportUnderCity", 1, true) ~= nil and not icon:find("Orgrimmar", 1, true), icon)
    -- with a teleport and a Hearthstone, the Hearthstone is only offered when it beats the teleport route
    r = plan(q51, {}, npcs(), { teleports = { port }, hearth = P(44, 10, 21), hearthName = "Lakeshire Inn" })
    check("P17e Hearthstone not suggested when a teleport already gets there", hints(r) == "", hints(r))
    check("P17d Hearthstone hint keeps the Hearthstone icon",
      DQA.Route:HintIcon({ kind = "hearth" }):find("INV_Misc_Rune_01", 1, true) ~= nil)
  end

  -- which teleports the context offers: mages only, known spells of their faction, a rune in the bags
  do
    local Travel, saveClass, S = DQA.Travel, MOCK.player.classID, DQA.settings
    local function names()
      local t = {}
      for _, p in ipairs(Travel:GetTeleports()) do t[#t + 1] = p.name end
      return table.concat(t, ",")
    end
    MOCK.spells, MOCK.items = { [3561] = true, [3562] = true, [3567] = true }, { [17031] = 3 }
    MOCK.player.classID = 1
    check("P18 not a mage: no teleports", names() == "", names())
    MOCK.player.classID = 8
    check("P18b mage: the known spells of the own faction", names() == "Stormwind,Ironforge", names())
    MOCK.items = {}
    check("P18c no Rune of Teleportation: no teleports", names() == "", names())
    check("P18f no Rune of Teleportation: the context says so", Travel:GetContext().noRune == true)
    local rr = plan({ [51] = { n = "Red Target", d = 1581, g = { 103 } } }, {}, npcs(), { noRune = true })
    local warned = false
    for _, w in ipairs(rr.warnings) do if w:find("Rune of Teleportation", 1, true) then warned = true end end
    check("P18g no Rune of Teleportation: the route warns", warned)
    MOCK.items = { [17031] = 1 }
    local saveS, saveT = S.routeShortcuts, S.routeTeleports
    S.routeShortcuts, S.routeTeleports = false, true
    local c = Travel:GetContext()
    check("P18d hints off: no hearth, teleports still in the context", c.hearth == nil and #c.teleports == 2)
    S.routeTeleports = false
    check("P18e teleports off: none in the context", #Travel:GetContext().teleports == 0)
    S.routeShortcuts, S.routeTeleports = saveS, saveT
    MOCK.player.classID, MOCK.spells, MOCK.items = saveClass, nil, nil
  end

  -- uncached quest titles are requested from the client (item 9)
  do
    local asked = {}
    local savedReq = C_QuestLog.RequestLoadQuestByID
    C_QuestLog.RequestLoadQuestByID = function(id) asked[id] = true end
    plan({ [9901] = { n = "Fresh", d = 1581, g = { 101 } } }, {}, npcs())
    C_QuestLog.RequestLoadQuestByID = savedReq
    check("P16 planner requests uncached quest titles", asked[9901] == true)
  end

  -- quest log warning (Review 5)
  do
    local function has(list, prefix)
      for _, v in ipairs(list or {}) do
        if type(v) == "string" and v:sub(1, #prefix) == prefix then return true end
      end
      return false
    end
    MOCK.logCount = 18
    local q = { [41] = { n = "A", d = 1581, g = { 101 } }, [42] = { n = "B", d = 1581, g = { 103 } },
                [43] = { n = "C", d = 1581, g = { 102 } } }
    local r = plan(q, {}, npcs())
    MOCK.logCount = nil
    check("P10 quest log warning", has(r.warnings, "Your quest log will be full (21/20)"), table.concat(r.warnings, " | "))

    -- peak, not total: pick up 1, hand it in, pick up 2 never holds more than 20 starting from 19
    MOCK.logCount = 19
    local rc = plan(CHAIN_Q, CHAIN_S, npcs())
    MOCK.logCount = nil
    local pk = 0
    for _, s in ipairs(rc.steps) do if s.kind == "pickup" then pk = pk + 1 end end
    check("P10b peak not total pickups (no warning)", pk >= 2 and not has(rc.warnings, "Your quest log will be full (21/20)")
      and #(function() local w = {} for _, x in ipairs(rc.warnings) do if x:find("quest log", 1, true) then w[#w + 1] = x end end return w end)() == 0,
      stepKinds(rc) .. " / " .. table.concat(rc.warnings, " | "))

    -- the peak is what is reported
    MOCK.logCount = 20
    local rp = plan(CHAIN_Q, CHAIN_S, npcs())
    MOCK.logCount = nil
    check("P10c peak is reported", has(rp.warnings, "Your quest log will be full (21/20)"), stepKinds(rp) .. " / " .. table.concat(rp.warnings, " | "))

    -- global fallback when C_QuestLog lacks GetNumQuestLogEntries (2nd return = quests)
    local saved = C_QuestLog.GetNumQuestLogEntries
    C_QuestLog.GetNumQuestLogEntries = nil
    GetNumQuestLogEntries = function() return 26, 18 end
    local rg = plan(q, {}, npcs())
    GetNumQuestLogEntries = nil
    C_QuestLog.GetNumQuestLogEntries = saved
    check("P10d global GetNumQuestLogEntries fallback", has(rg.warnings, "Your quest log will be full (21/20)"), table.concat(rg.warnings, " | "))

    -- zone headers are not quests: 12 quests under 6 headers count as 12
    MOCK.logEntries = {}
    for z = 1, 6 do
      table.insert(MOCK.logEntries, { "Zone " .. z, true })
      table.insert(MOCK.logEntries, { "Q" .. z .. "a" }); table.insert(MOCK.logEntries, { "Q" .. z .. "b" })
    end
    MOCK.logCount = #MOCK.logEntries
    check("P10e headers not counted", DQA.Planner.QuestLogCount() == 12, tostring(DQA.Planner.QuestLogCount()))
    local rh = plan(q, {}, npcs())
    check("P10f no warning with 12 quests + 3", not has(rh.warnings, "Your quest log will be full"), table.concat(rh.warnings, " | "))
    MOCK.logEntries = { { "Zone", true } }
    for i = 1, 18 do table.insert(MOCK.logEntries, { "Q" .. i }) end
    MOCK.logCount = #MOCK.logEntries
    rh = plan(q, {}, npcs())
    check("P10g warning explains the count", has(rh.warnings,
      "Your quest log will be full (21/20): you have 18 quests, the route picks up 3 more"), table.concat(rh.warnings, " | "))
    MOCK.logEntries, MOCK.logCount = nil, nil
  end

  -- nothing to collect
  do
    local r = plan(CHAIN_Q, CHAIN_S, npcs(), { done = { [1] = true, [2] = true } })
    local onlyLegs = true
    for _, s in ipairs(r.steps) do if QSTOP[s.kind] then onlyLegs = false end end
    check("P11 nothing to collect", onlyLegs and #r.steps >= 1 and r.steps[#r.steps].kind == "enter", stepKinds(r))
  end

  -- speed: ~40 stops on two continents
  do
    local q, st, n = {}, {}, {}
    for i = 1, 14 do
      local area, x, y = 40, 5 + i * 4, 30 + (i % 3) * 10
      if i > 7 then area, x, y = 148, 10 + i * 4, 20 + (i % 4) * 10 end
      n[1000 + i] = { n = "G" .. i, s = { { area, x, y } } }
      n[2000 + i] = { n = "E" .. i, s = { { area, x + 2, y + 3 } } }
      st[1000 + i] = { n = "S" .. i, g = { 1000 + i }, e = { 2000 + i } }
      q[3000 + i] = { n = "Q" .. i, d = 1581, g = { 2000 + i }, p = { 1000 + i } }
    end
    local td = TD({ transports = { { k = "boat", f = "A", cost = 240, a = { 40, 5, 20, "Dock" }, b = { 148, 50, 50, "Far Dock" } } } })
    local t0 = os.clock()
    local r = plan(q, st, n, { travel = td })
    local dt = os.clock() - t0
    local stops = 0
    for _, s in ipairs(r.steps) do if QSTOP[s.kind] then stops = stops + 1 end end
    print(string.format("      planner: %d stops in %.3fs", stops, dt))
    check("P12 speed", stops == 42 and dt < 0.1 and #r.unreachable == 0, string.format("%d stops, %.3fs", stops, dt))
  end

  -- instance objectives: run step only for another instance
  do
    local r = plan(CHAIN_Q, { [1] = { n = "Step One", g = { 101 }, ins = 209 } }, npcs())
    local run = find(r, "run", 1)
    check("P14 run step for another instance", run and run.text == "Run Shadowfang Keep for Step One"
      and find(r, "pickup", 1) ~= nil and has(r.blocked, 2) and r.steps[#r.steps].kind == "enter", stepKinds(r))
    r = plan(CHAIN_Q, { [1] = { n = "Step One", g = { 101 }, ins = 1581 } }, npcs())
    check("P14 no run step for the planned dungeon", find(r, "run", 1) == nil and find(r, "pickup", 1) ~= nil, stepKinds(r))
  end

  -- real data smoke test
  do
    local t0 = os.clock()
    local ok, r = pcall(Planner.Plan, Planner, 1581, { start = P(40, 50, 50), includeOthers = true })
    print(string.format("      real data Deadmines: %.3fs", os.clock() - t0))
    check("P13 real data plan", ok and r.steps[#r.steps] and r.steps[#r.steps].kind == "enter", ok and stepKinds(r) or r)
  end
end

-- progress tracking (Task 6)
do
  local Planner, QT = DQA.Planner, DQA.QuestTracker
  local function step(kind, qid, x, y) return { kind = kind, qid = qid, owner = 1581, text = kind, sub = "", done = false,
    pos = x and { continent = 0, x = x, y = y } or nil } end
  local function route()
    return { steps = { step("walk", nil, 100, 0), step("pickup", 1, 1000, 0), step("fly", nil, 2000, 0), step("objective", 1, 3000, 0),
      step("handin", 1, 4000, 0), step("run", 1), step("walk", nil, 5000, 0), step("enter", nil, 6000, 0) } }
  end
  local function doneStr(r) local t = {} for i, s in ipairs(r.steps) do t[i] = s.done and "1" or "0" end return table.concat(t) end
  local function at(x) return { continent = 0, x = x, y = 0 } end
  MOCK.onQuest, MOCK.completed, MOCK.questComplete = {}, {}, {}

  local r = route()
  check("G1 nothing done at start", Planner:UpdateProgress(r, at(-5000)) == false and doneStr(r) == "00000000" and Planner:CurrentIndex(r) == 1)
  check("G2 no throw without route or position", pcall(Planner.UpdateProgress, Planner, nil, nil)
    and pcall(Planner.UpdateProgress, Planner, r, nil) and Planner:CurrentIndex(nil) == nil)
  check("G3 leg done on arrival (60 yd)", Planner:UpdateProgress(r, at(150)) == true and doneStr(r) == "10000000")
  check("G3b second update changes nothing", Planner:UpdateProgress(r, at(150)) == false)
  MOCK.onQuest[1] = true
  Planner:UpdateProgress(r, at(-5000))
  check("G4 pickup done when on quest", doneStr(r) == "11000000" and Planner:CurrentIndex(r) == 3, doneStr(r))
  MOCK.questComplete[1] = true
  Planner:UpdateProgress(r, at(-5000))
  check("G5 objective done when ready; leg before it done", doneStr(r) == "11110100", doneStr(r))
  check("G5b handin not done yet, CurrentIndex", Planner:CurrentIndex(r) == 5, Planner:CurrentIndex(r))
  MOCK.completed[1] = true
  Planner:UpdateProgress(r, at(-5000))
  check("G6 handin done when completed; run done", doneStr(r) == "11111100", doneStr(r))
  check("G7 leg after last quest stop needs arrival", Planner:UpdateProgress(r, at(5000)) and doneStr(r) == "11111110")
  Planner:UpdateProgress(r, at(6000))
  check("G8 enter done on arrival; no current step", doneStr(r) == "11111111" and Planner:CurrentIndex(r) == nil)
  check("G9 order unchanged", r.steps[2].kind == "pickup" and r.steps[8].kind == "enter" and #r.steps == 8)

  MOCK.onQuest, MOCK.completed, MOCK.questComplete = {}, { [1] = true }, {}
  r = route()
  Planner:UpdateProgress(r, nil)
  check("G10 completed quest ticks its stops without position", doneStr(r) == "11111100", doneStr(r))
  check("G11 different continent is not arrival", (function()
    MOCK.completed = {}
    local r2 = route(); r2.steps[1].pos.continent = 1; Planner:UpdateProgress(r2, at(100)); return not r2.steps[1].done end)())

  Planner.active = route()
  MOCK.completed = { [1] = true }
  DQA.NPCScanner.paused = false
  DQA.NPCScanner:Tick()
  check("G12 Tick updates the active route", Planner.active.steps[2].done and Planner.active.steps[5].done, doneStr(Planner.active))
  Planner.active = route()
  QT:Changed()
  check("G12b QT:OnChange updates the active route", Planner.active.steps[2].done and Planner.active.steps[5].done, doneStr(Planner.active))
  -- alerts disabled: a leg still ticks on arrival via the ticker
  do
    local S = DQA.settings
    local was = S.enabled
    S.enabled = false
    MOCK.completed = {}
    Planner.active = route()
    local save = MOCK.player
    local ok = pcall(function() DQA.NPCScanner:RestartTimer() end)
    -- put the mocked player on the first leg's end (map pos -> world pos via the scanner)
    local p = DQA.NPCScanner:GetPlayerWorldPosition()
    if p then Planner.active.steps[1].pos = { continent = p.continent, x = p.x, y = p.y } end
    MOCK.Tick()
    check("G14 leg ticks with alerts disabled", ok and p ~= nil and Planner.active.steps[1].done, p and doneStr(Planner.active) or "no player pos")
    S.enabled = was
    MOCK.player = save
    DQA.NPCScanner:RestartTimer()
  end
  Planner.active = nil
  check("G13 hooks tolerate no active route", pcall(QT.Changed, QT) and pcall(DQA.NPCScanner.Tick, DQA.NPCScanner))
  MOCK.completed = {}
end

-- Route window (Task 7) ----------------------------------------------------------------------------
do
  local UI, Planner, S = DQA.Route, DQA.Planner, DQA.settings
  local CHECK, CURRENT = UI.CHECK, UI.CURRENT
  local P, MW = DQA.RoutePage, DQA.MainWindow
  local saveIntro = S.introSeen
  S.introSeen = true
  local function shown() return P:IsShown() end
  -- open every stage so all step lines render (the open state is per route)
  local function openAll() for k = 1, 200 do P.open[k] = true end; P:Refresh() end
  local function chat(text)
    for _, l in ipairs(MOCK.chat) do if l:find(text, 1, true) then return true end end
    return false
  end
  local function lineTexts()
    local out = {}
    openAll()
    for _, l in ipairs(P.frame.lines) do
      if l._shown ~= false and l.title._text then out[#out + 1] = l.title._text .. " | " .. (l.sub._text or "") end
    end
    return out
  end
  local function anyLine(text)
    for _, t in ipairs(lineTexts()) do if t:find(text, 1, true) then return true end end
    return false
  end
  local function close() DQA.Route:End(); MW:Hide() end
  MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
  MOCK.completed, MOCK.onQuest, MOCK.questComplete = {}, {}, {}
  S.routeOthers = false
  DQA.QuestTracker:Changed()

  MOCK.Reset()
  SlashCmdList.DUNGEONQUESTALERT("route deadmines")
  check("U1 /dqa route deadmines opens the window", shown() and UI.route and UI.route.area == 1581
    and Planner.active == UI.route and not chat("Internal error"), table.concat(MOCK.chat, " || "))
  check("U2 header text", P.frame.title._text == "Route: The Deadmines", P.frame.title._text)
  check("U3 summary line", P.frame.summary._text:find("^~%d+ stops \194\183 %d+ quests") ~= nil, P.frame.summary._text)
  do
    local cur, total = Planner:CurrentIndex(UI.route), #UI.route.steps
    local pt = P.frame.progress and P.frame.progress._text or ""
    check("U3b progress line 'Step X of N'", cur and pt:find("Step " .. cur .. " of " .. total, 1, true) ~= nil, pt)
    check("U3c progress line shows travel minutes left", pt:find("min travel left", 1, true) ~= nil, pt)
    check("U3d other-dungeons checkbox label", P.frame.others.Text._text == "Include quests for other dungeons on the way",
      P.frame.others.Text._text)
  end

  -- integration with real data
  local r = UI.route
  local iHand, iPick
  for i, st in ipairs(r.steps) do
    if st.kind == "handin" and st.qid == 155 and not iHand then iHand = i end
    if st.kind == "pickup" and st.qid == 166 and not iPick then iPick = i end
  end
  local last = r.steps[#r.steps]
  check("U4 real data: handin 155 before pickup 166", iHand and iPick and iHand < iPick, tostring(iHand) .. "/" .. tostring(iPick))
  check("U5 real data: last step is enter", last and last.kind == "enter", last and last.kind)
  check("U6 rows render", anyLine("Pick up") and anyLine("Turn in") and not anyLine("Pick up  Pick up"), table.concat(lineTexts(), " // "))
  check("U7 current step marked", anyLine(CURRENT))

  MOCK.onQuest[166] = true
  Planner:RefreshActive(nil)
  check("U8 done row prefixed with check mark", anyLine(CHECK), table.concat(lineTexts(), " // "))
  MOCK.onQuest = {}

  local pinned
  openAll()
  for _, l in ipairs(P.frame.lines) do
    if l.pin._shown and l.pin.entry and not pinned then pinned = l.pin end
  end
  MOCK.waypoint = nil
  if pinned then pinned._scripts.OnClick(pinned) end
  check("U9 pin button sets the waypoint", pinned and MOCK.waypoint ~= nil)

  -- auto-pin: the map pin follows the current step
  do
    check("U9a auto-pin defaults to on", DQA.Config.DEFAULTS.routeAutoPin == true and S.routeAutoPin == true)
    local r = UI.route
    local function advance()
      local cur = Planner:CurrentIndex(r)
      if cur then r.steps[cur].done = true end
      UI:Refresh()
      return Planner:CurrentIndex(r)
    end
    -- advance until the step after the current one has a map position, then advance onto it
    local nxt
    MOCK.waypoint = nil
    for _ = 1, #r.steps do
      local cur = Planner:CurrentIndex(r)
      local after
      for j = (cur or 0) + 1, #r.steps do if not r.steps[j].done then after = j break end end
      if after and r.steps[after].pos and r.steps[after].pos.mapID then nxt = advance() break end
      advance()
      MOCK.waypoint = nil
    end
    local np = nxt and r.steps[nxt].pos
    check("U9b auto-pin sets the pin to the new current step", np and MOCK.waypoint and MOCK.waypoint.mapID == np.mapID
      and math.abs(MOCK.waypoint.x - np.mapX) < 1e-9 and math.abs(MOCK.waypoint.y - np.mapY) < 1e-9,
      tostring(nxt) .. " " .. tostring(MOCK.waypoint and MOCK.waypoint.x))
    MOCK.waypoint = nil
    UI:Refresh()
    check("U9c no re-pin while the current step is unchanged", MOCK.waypoint == nil)
    S.routeAutoPin = false   -- the setting lives in the Options tab now
    check("U9d auto-pin can be turned off", S.routeAutoPin == false)
    MOCK.waypoint = nil
    advance()
    check("U9e no auto-pin when disabled", MOCK.waypoint == nil)
    S.routeAutoPin = true
    -- "Pin current step" button
    local i = Planner:CurrentIndex(r)
    while i and not (r.steps[i].pos and r.steps[i].pos.mapID) do r.steps[i].done = true; i = Planner:CurrentIndex(r) end
    UI:Refresh()
    MOCK.waypoint = nil
    DQA.Route:PinCurrent(false)
    local cp = i and r.steps[i].pos
    check("U9f Pin current step button", cp and MOCK.waypoint and MOCK.waypoint.mapID == cp.mapID
      and math.abs(MOCK.waypoint.x - cp.mapX) < 1e-9)
    local pt = P.frame.progress and P.frame.progress._text or ""
    check("U9g progress follows the current step", i and pt:find("Step " .. i .. " of " .. #r.steps, 1, true) ~= nil, pt)

    -- the next current step has no position: the old pin is cleared, not left on a done step
    local cur2 = Planner:CurrentIndex(r)
    local nextI
    for j = cur2 + 1, #r.steps do if not r.steps[j].done then nextI = j break end end
    if nextI then
      local saved = r.steps[nextI].pos
      r.steps[nextI].pos = nil
      UI:PinCurrent(true)
      local hadPin = MOCK.waypoint ~= nil
      r.steps[cur2].done = true
      UI:Refresh()
      check("U9h auto-pin clears the pin when the new current step has no position", hadPin and MOCK.waypoint == nil)
      r.steps[nextI].pos = saved
    end
  end

  -- time left drops when travel legs are done (the leg cost is part of the next timed step)
  do
    local synth = { steps = {
      { kind = "walk", cost = 120, done = false }, { kind = "fly", cost = 60, done = false },
      { kind = "pickup", cost = 300, done = false },
      { kind = "walk", cost = 50, done = false }, { kind = "handin", cost = 100, done = false },
    } }
    local t0 = UI:RemainingSeconds(synth)
    synth.steps[1].done = true
    local t1 = UI:RemainingSeconds(synth)
    synth.steps[2].done = true
    local t2 = UI:RemainingSeconds(synth)
    synth.steps[3].done = true
    local t3 = UI:RemainingSeconds(synth)
    check("U9i time left: full before progress, drops on each arrival", t0 == 400 and t1 == 280 and t2 == 220 and t3 == 100,
      t0 .. "/" .. t1 .. "/" .. t2 .. "/" .. t3)
    synth.steps[1].done, synth.steps[2].done, synth.steps[3].done = false, false, false
    synth.steps[1].cost = 500   -- a leg can never make the estimate negative
    synth.steps[1].done = true
    check("U9j time left never negative for a step", UI:RemainingSeconds(synth) == 100, UI:RemainingSeconds(synth))
  end

  local before = UI.route
  P.frame.others:SetChecked(true)
  P.frame.others._scripts.OnClick(P.frame.others)
  check("U10 checkbox sets includeOthers and re-plans", S.routeOthers == true and UI.route ~= before and Planner.active == UI.route)
  local mid = UI.route
  P.frame.recalc._scripts.OnClick(P.frame.recalc)
  check("U11 Recalculate re-plans", UI.route ~= mid and Planner.active == UI.route)
  S.routeOthers = false

  UI.route.blocked = { { qid = 155, reason = "requires level 99" } }
  UI.route.noPos = { 166 }
  UI.route.unreachable = { 214 }
  UI.route.warnings = { "Some warning" }
  UI.route.extra = { [717] = 2 }
  UI:Refresh()
  local function lineWith(text)
    for _, l in ipairs(P.frame.lines) do
      if l._shown ~= false and l.title._text and l.title._text:find(text, 1, true) then return l end
    end
  end
  check("U12a notes collapsed by default", lineWith("Notes (3)") ~= nil and not anyLine("requires level 99")
    and not anyLine("No known position"), table.concat(lineTexts(), " // "))
  check("U12b warnings shown in the banner", P.frame.warning and P.frame.warning:IsShown()
    and (P.frame.warning.text._text or ""):find("Some warning", 1, true) ~= nil)
  do
    local h = lineWith("Notes (3)")
    if h then h._scripts.OnClick(h) end
  end
  check("U12 sections render", anyLine("Blocked") and anyLine("requires level 99") and anyLine("No known position")
    and anyLine("Unreachable") and P.frame.warning and (P.frame.warning.text._text or ""):find("Some warning", 1, true) ~= nil,
    table.concat(lineTexts(), " // "))
  check("U13 extra dungeon in summary", P.frame.summary._text:find("(+2 The Stockade)", 1, true) ~= nil, P.frame.summary._text)

  UI.route.steps[1].owner = 717
  UI:Refresh()
  check("U14 other dungeon tag", anyLine("[The Stockade]"), table.concat(lineTexts(), " // "))

  -- summary shows the estimated total time
  UI.route.seconds = 601
  UI:Refresh()
  check("U14b summary shows estimated minutes", P.frame.summary._text:find("~11 min", 1, true) ~= nil, P.frame.summary._text)
  UI.route.seconds = math.huge
  UI:Refresh()
  check("U14c no minutes for an unreachable total", P.frame.summary._text:find("min", 1, true) == nil, P.frame.summary._text)

  -- blocked chain step: data name (Data.steps), localized title once it arrives, refresh without progress
  do
    local sid
    for id, st in pairs(DQA.Data.steps) do
      if not DQA.Data.quests[id] and st.n and st.n ~= "?" then sid = id break end
    end
    local requestedIds = {}
    local savedReq = C_QuestLog.RequestLoadQuestByID
    C_QuestLog.RequestLoadQuestByID = function(id) requestedIds[#requestedIds + 1] = id end
    if sid then DQA.Database.requested[sid] = nil end   -- pairs order differs per Lua version: may be requested already
    UI.route.blocked = { { qid = sid, reason = "needs a Dungeon run" } }
    UI:Refresh()
    check("U14d blocked chain step shows its data name", sid and anyLine(DQA.Data.steps[sid].n) and not anyLine("Quest " .. sid),
      table.concat(lineTexts(), " // "))
    check("U14e unknown title is requested", requestedIds[1] == sid, tostring(requestedIds[1]))
    C_QuestLog.RequestLoadQuestByID = savedReq
    MOCK.titles[sid] = "Localized Title"
    DQA.QuestTracker:Changed()   -- QUEST_DATA_LOAD_RESULT path: no progress change
    local refreshed = false   -- read the lines without forcing a refresh: the page must refresh by itself
    for _, l in ipairs(P.frame.lines) do
      if l._shown ~= false and (l.title._text or ""):find("Localized Title", 1, true) then refreshed = true end
    end
    check("U14f open window refreshes when titles arrive", refreshed)
    MOCK.titles[sid] = nil
  end

  close()
  check("U15 ending the route clears Planner.active", Planner.active == nil)

  MOCK.Reset()
  SlashCmdList.DUNGEONQUESTALERT("route nonsense")
  check("U16 unknown dungeon", chat("Unknown dungeon") and not shown())
  SlashCmdList.DUNGEONQUESTALERT("route The DEADMINES")
  check("U17 case-insensitive", UI.route and UI.route.area == 1581 and shown())
  close()
  SlashCmdList.DUNGEONQUESTALERT("route stock")
  check("U18 unique partial match", UI.route and UI.route.area == 717, UI.route and UI.route.area)
  close()
  MOCK.Reset()
  SlashCmdList.DUNGEONQUESTALERT("route razorfen")
  check("U18a ambiguous partial match lists the candidates",
    chat("Ambiguous dungeon name: Razorfen Kraul, Razorfen Downs") or chat("Ambiguous dungeon name: Razorfen Downs, Razorfen Kraul"),
    table.concat(MOCK.chat, " || "))
  check("U18a2 ambiguous match opens nothing and is not 'unknown'", not shown() and not chat("Unknown dungeon"))
  MOCK.Reset()
  SlashCmdList.DUNGEONQUESTALERT("route")
  check("U18b usage without a name", chat("Usage") and not shown())

  DQA.DungeonsPage:Show()
  DQA.DungeonsPage.selected = 1581; DQA.DungeonsPage:Refresh()
  local rb = DQA.DungeonsPage.frame.routeBtn
  check("U19 overview has a Route button", rb ~= nil)
  if rb then rb._scripts.OnClick(rb) end
  check("U20 Route button opens the selected dungeon", UI.route and UI.route.area == 1581 and shown())
  close()

  MOCK.Reset()
  MOCK.player.mapID = nil
  local ok = pcall(SlashCmdList.DUNGEONQUESTALERT, "route deadmines")
  check("U21 instance: message, no window, no error", ok and chat("Leave the instance to plan a route") and not shown()
    and not chat("Internal error"), table.concat(MOCK.chat, " || "))
  MOCK.player.mapID = 1436

  -- failed re-open (instance) keeps the shown dungeon
  SlashCmdList.DUNGEONQUESTALERT("route deadmines")
  local shownRoute = UI.route
  MOCK.player.mapID = nil
  UI:Open(717)
  check("U22 failed Open keeps area and route", UI.area == 1581 and UI.route == shownRoute and shown())
  MOCK.player.mapID = 1436
  close()
  S.introSeen = saveIntro
end

-- faction correctness (Task 8): real data, both factions
do
  local Planner, QT, Chains = DQA.Planner, DQA.QuestTracker, DQA.Chains
  local D, TD = DQA.Data, DQA.TravelData
  local save = { faction = MOCK.player.faction, level = MOCK.player.level, mapID = MOCK.player.mapID,
    x = MOCK.player.x, y = MOCK.player.y }
  local function questF(qid) local r = D.quests[qid] or D.steps[qid]; return r and r.f end
  local function setFaction(f)
    MOCK.player.faction = f
    QT:RefreshPlayer()
    QT:Changed()
  end
  local function kindsOf(r)
    local t = {}
    for i, s in ipairs(r.steps) do t[i] = s.kind end
    return table.concat(t, ",")
  end
  local function badQuestStops(r, other)
    local bad
    for _, s in ipairs(r.steps) do
      if s.qid and questF(s.qid) == other then bad = s.qid end
    end
    return bad
  end
  -- every transport / flight leg must exist in TravelData for this faction (N or own)
  local function badLeg(r, own)
    for _, s in ipairs(r.steps) do
      if s.kind == "fly" then
        for _, id in ipairs({ s.fromId or -1, s.toId or -1 }) do
          local n = TD.flights[id]
          if not (n and (n.f == "N" or n.f == own)) then return s.kind .. " node " .. tostring(id) end
        end
      elseif s.kind == "boat" or s.kind == "zeppelin" or s.kind == "tram" then
        local ok
        for _, t in ipairs(TD.transports) do
          if t.k == s.kind and (t.f == "N" or t.f == own)
              and ((t.a[4] == s.from and t.b[4] == s.to) or (t.a[4] == s.to and t.b[4] == s.from)) then ok = true end
        end
        if not ok then return s.kind .. " " .. tostring(s.from) .. ">" .. tostring(s.to) end
      end
    end
  end
  local function realPlan(area, faction, level, areaID, x, y)
    setFaction(faction)
    MOCK.player.level = level
    return pcall(Planner.Plan, Planner, area, { start = DB:ResolvePoint(areaID, x, y) })
  end

  for _, case in ipairs({ { 718, "Wailing Caverns", 18 }, { 2437, "Ragefire Chasm", 14 } }) do
    local ok, r = realPlan(case[1], "Horde", case[3], 1637, 50, 50)
    check("F1 Horde " .. case[2] .. " route ends with enter", ok and r.steps[#r.steps] and r.steps[#r.steps].kind == "enter",
      ok and kindsOf(r) or r)
    if ok then
      local n = 0
      for _, s in ipairs(r.steps) do if s.qid then n = n + 1 end end
      print("      " .. case[2] .. ": " .. kindsOf(r))
      check("F1b Horde " .. case[2] .. " route has quest stops", n > 0, n)
      check("F2 Horde " .. case[2] .. " has no Alliance quest or leg", badQuestStops(r, "A") == nil and badLeg(r, "H") == nil,
        tostring((badQuestStops(r, "A"))) .. " / " .. tostring((badLeg(r, "H"))))
    end
  end
  do
    local ok, r = realPlan(1581, "Alliance", 18, 40, 50, 50)
    check("F3 Alliance Deadmines route ends with enter", ok and r.steps[#r.steps] and r.steps[#r.steps].kind == "enter",
      ok and kindsOf(r) or r)
    if ok then
      check("F4 Alliance Deadmines has no Horde quest or leg", badQuestStops(r, "H") == nil and badLeg(r, "A") == nil,
        tostring((badQuestStops(r, "H"))) .. " / " .. tostring((badLeg(r, "A"))))
    end
  end

  -- Zul'Farrak is neutral: each faction gets its own chain, never the other faction's
  local function zfPlan(fac)
    local ctx = { quests = D.quests, steps = D.steps, level = 45, faction = fac, classID = MOCK.player.classID,
      isDone = function() return false end, isActive = function() return false end, isReady = function() return false end,
      dungeonName = function() return "Dungeon" end }
    return Chains:Expand(1176, ctx)
  end
  local function qids(x) local t = {} for _, p in ipairs(x.plans) do t[p.qid] = true end return t end
  local ra, rh = zfPlan("A"), zfPlan("H")
  local qa, qh = qids(ra), qids(rh)
  local badA, badH
  for q in pairs(qa) do if questF(q) == "H" then badA = q end end
  for q in pairs(qh) do if questF(q) == "A" then badH = q end end
  check("F5 Zul'Farrak Alliance: has quests, no Horde quest, includes 2770", next(qa) ~= nil and badA == nil and qa[2770] == true, tostring(badA))
  check("F6 Zul'Farrak Horde: has quests, no Alliance quest, includes Gahz'rilla (both factions)", next(qh) ~= nil and badH == nil and qh[2770] == true, tostring(badH))

  -- faction of the formerly mis-flagged quests, and what the tracker says
  local want = { [4362] = "A", [4143] = "A", [7485] = "N", [7484] = "N", [2770] = "N", [1198] = "A", [4081] = "H",
    [2843] = "H", [4146] = "H", [6569] = "H", [4063] = "H", [3982] = "H" }
  local wrong
  for q, f in pairs(want) do if D.quests[q].f ~= f or D.steps[q].f ~= f then wrong = q end end
  check("F8 chain-bound neutral quests carry their effective faction", wrong == nil, tostring(wrong))
  setFaction("Horde")
  check("F9 Horde QT:GetStatus(4362) is FACTION", QT:GetStatus(4362) == QT.STATUS.FACTION, tostring(QT:GetStatus(4362)))
  setFaction("Alliance")
  check("F10 Alliance QT:GetStatus(2843) is FACTION", QT:GetStatus(2843) == QT.STATUS.FACTION, tostring(QT:GetStatus(2843)))

  MOCK.player.faction, MOCK.player.level, MOCK.player.mapID = save.faction, save.level, save.mapID
  MOCK.player.x, MOCK.player.y = save.x, save.y
  QT:RefreshPlayer()
  QT:Changed()
end

-- TomTom bridge --------------------------------------------------------------------------------------
do
  local U = DQA.Utils
  local calls = { add = {}, remove = {} }
  local n = 0
  TomTom = {
    AddWaypoint = function(self, m, x, y, o) n = n + 1; local uid = { id = n }
      table.insert(calls.add, { m = m, x = x, y = y, o = o, uid = uid }); return uid end,
    RemoveWaypoint = function(self, uid) table.insert(calls.remove, uid) end,
  }
  local p1 = { mapID = 1436, mapX = 0.5, mapY = 0.4 }
  local p2 = { mapID = 1436, mapX = 0.6, mapY = 0.3 }
  check("T1 TomTom available", U.TomTom ~= nil and U.TomTom.Available() == true)
  if U.TomTom then
    U.TomTom.Set(p1, "Pick up A")
    check("T2 Set adds a waypoint with title", #calls.add == 1 and calls.add[1].m == 1436 and calls.add[1].x == 0.5
      and calls.add[1].o.title == "Pick up A" and calls.add[1].o.from == "DungeonQuestAlert")
    U.TomTom.Set(p2, "Turn in A")
    check("T3 Set removes only our previous waypoint", #calls.remove == 1 and calls.remove[1] == calls.add[1].uid)
    U.TomTom.Clear()
    local afterFirst = #calls.remove
    U.TomTom.Clear()
    check("T4 Clear removes our waypoint; second Clear is a no-op",
      afterFirst == 2 and calls.remove[2] == calls.add[2].uid and #calls.remove == 2)
    TomTom.AddWaypoint = function() error("boom") end
    check("T5 TomTom error is swallowed", pcall(U.TomTom.Set, p1, "x") and U.TomTom.uid == nil)
    check("T6 Set without mapID does nothing", U.TomTom.Set({}, "x") == false)
  end
  TomTom = nil
  check("T7 not available without TomTom; Set/Clear safe", U.TomTom ~= nil
    and U.TomTom.Available() == false and U.TomTom.Set(p1, "x") == false and pcall(U.TomTom.Clear))
end

-- Mini tracker and TomTom navigation --------------------------------------------------------------
do
  local UI, Planner, S = DQA.Route, DQA.Planner, DQA.settings
  local savePlayer = MOCK.player
  MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
  MOCK.completed, MOCK.onQuest, MOCK.questComplete = {}, {}, {}
  S.routeOthers, S.routeAutoPin = false, true
  DQA.QuestTracker:Changed()
  local adds, removes, n = {}, {}, 0
  TomTom = {
    AddWaypoint = function(self, m, x, y, o) n = n + 1; local uid = { id = n }
      table.insert(adds, { m = m, x = x, y = y, o = o, uid = uid }); return uid end,
    RemoveWaypoint = function(self, uid) table.insert(removes, uid) end,
  }
  -- mark the current step done until the new current step has a position; returns its index
  local function advanceToPositioned(r)
    for _ = 1, #r.steps do
      local cur = Planner:CurrentIndex(r)
      if not cur then return nil end
      r.steps[cur].done = true
      UI:Refresh()
      local nxt = Planner:CurrentIndex(r)
      if nxt and r.steps[nxt].pos and r.steps[nxt].pos.mapID then return nxt end
    end
  end

  local P, MW = DQA.RoutePage, DQA.MainWindow
  local saveIntro = S.introSeen
  S.introSeen = true
  SlashCmdList.DUNGEONQUESTALERT("route deadmines")
  local r = UI.route
  check("M0 route opened in the Route tab", r ~= nil and P:IsShown())
  if r then
    check("M1 the small tracker shows while a route is active", DQA.Tracker.frame and DQA.Tracker.frame:IsShown())
    MW:Hide()
    check("M3 closing the main window keeps the route and the tracker", Planner.active == r and UI.route == r
      and DQA.Tracker.frame:IsShown())
    local cur = Planner:CurrentIndex(r)
    local mt = DQA.Tracker.frame and DQA.Tracker.frame.body._text or ""
    local mp = DQA.Tracker.frame and DQA.Tracker.frame.title._text or ""
    check("M2 tracker shows the current step", cur and mt:find(r.steps[cur].text, 1, true) ~= nil
      and mp == "The Deadmines - step " .. cur .. " of " .. #r.steps, mt .. " | " .. mp)
    r.steps[cur].done = true
    UI:Refresh()
    local cur2 = Planner:CurrentIndex(r)
    mp = DQA.Tracker.frame and DQA.Tracker.frame.title._text or ""
    check("M4 tracker follows progress", cur2 and mp:find("step " .. cur2 .. " ", 1, true) ~= nil, mp)

    SlashCmdList.DUNGEONQUESTALERT("route deadmines")
    r = UI.route
    check("M7 a new route keeps the tracker shown", DQA.Tracker.frame:IsShown())
    DQA.Tracker.frame:Hide()
    check("M6 hiding the tracker (UI hidden) keeps the route", Planner.active == r and UI.route == r)
    DQA.Tracker.frame:Show()
    MW:Hide()
    DQA.Tracker.frame._scripts.OnClick(DQA.Tracker.frame)
    check("M8 clicking the tracker opens the Route tab", P:IsShown())

    local before = #adds
    local nxt = advanceToPositioned(r)
    local np = nxt and r.steps[nxt].pos
    local last = adds[#adds]
    check("M9 TomTom waypoint follows the current step", np and #adds > before and last.m == np.mapID
      and last.x == np.mapX and last.y == np.mapY and last.o.title == r.steps[nxt].text)
    S.routeTomTom = false
    before = #adds
    advanceToPositioned(r)
    check("M10 no TomTom waypoint when disabled", #adds == before)
    S.routeTomTom = true
    advanceToPositioned(r)
    local ourUid = adds[#adds] and adds[#adds].uid
    P.frame.endBtn._scripts.OnClick(P.frame.endBtn)
    check("M5 End ends the route and clears our TomTom waypoint",
      Planner.active == nil and UI.route == nil and ourUid and removes[#removes] == ourUid and not DQA.Tracker.frame:IsShown())

    SlashCmdList.DUNGEONQUESTALERT("route deadmines")
    DQA.Tracker.frame.close._scripts.OnClick(DQA.Tracker.frame.close)
    check("M11 tracker close ends the route", Planner.active == nil and UI.route == nil and not DQA.Tracker.frame:IsShown())
  end
  check("M13 routeTomTom defaults to on", DQA.Config.DEFAULTS.routeTomTom == true)
  MW:Hide()
  S.introSeen = saveIntro
  TomTom = nil
  DQA.Utils.TomTom.uid = nil
  MOCK.player = savePlayer
  DQA.QuestTracker:Changed()
end

-- Options: Route section with the TomTom checkbox -------------------------------------------------
do
  local C, S, U = DQA.Config, DQA.settings, DQA.Utils
  local saveIntro = S.introSeen
  S.introSeen = true
  DQA.MainWindow:Show("options")
  local cb = C.checkButtons.routeTomTom
  local missing = {}
  for _, k in ipairs({ "enabled", "popup", "sound", "soundMaster", "chat", "detectTarget", "minimap", "hidePrereq",
      "levelFilter", "alertAccepted", "routeAutoPin", "routeTomTom", "routeTurnIn", "routeOthers", "checklist", "lootReminder", "debug" }) do
    if not C.checkButtons[k] then missing[#missing + 1] = k end
  end
  for _, k in ipairs({ "radiusMeters", "cityRadiusMeters", "repeatMinutes", "soundKey", "factionFilter" }) do
    if not C.cycleButtons[k] then missing[#missing + 1] = k end
  end
  check("O1 every 2.7.0 option is on the Options tab", #missing == 0, table.concat(missing, ","))
  local f = DQA.OptionsPage.frame
  check("O1c Test Alert / Reset popup / Reset tracker buttons", f.testAlert and f.resetPopup and f.resetTracker)
  local saveLevel = S.levelFilter
  local lf = C.checkButtons.levelFilter
  lf:SetChecked(not saveLevel); lf._scripts.OnClick(lf)
  check("O1b a checkbox toggles its setting", S.levelFilter == not saveLevel)
  lf:SetChecked(saveLevel); lf._scripts.OnClick(lf)
  S.trackerPos = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 1, y = 2 }
  f.resetTracker._scripts.OnClick(f.resetTracker)
  check("O3 Reset tracker position clears the saved position", S.trackerPos == nil)
  if cb then
    TomTom = nil
    C:Refresh()
    check("O2 TomTom checkbox disabled without TomTom", not cb:IsEnabled()
      and tostring(cb.tooltipText):find("TomTom is not loaded", 1, true) ~= nil, tostring(cb.tooltipText))
    local removes = {}
    TomTom = { AddWaypoint = function() return { id = 1 } end,
      RemoveWaypoint = function(_, uid) table.insert(removes, uid) end }
    C:Refresh()
    check("O2b TomTom checkbox enabled with TomTom", cb:IsEnabled())
    U.TomTom.Set({ mapID = 1436, mapX = 0.5, mapY = 0.5 }, "x")
    local uid = U.TomTom.uid
    cb:SetChecked(false); cb._scripts.OnClick(cb)
    check("O3b unchecking clears our TomTom waypoint", S.routeTomTom == false and uid and removes[1] == uid
      and U.TomTom.uid == nil)
    cb:SetChecked(true); cb._scripts.OnClick(cb)
    check("O4c checking saves the setting", S.routeTomTom == true)
  end
  TomTom = nil
  DQA.MainWindow:Hide()
  S.introSeen = saveIntro
end

-- Dungeon checklist ------------------------------------------------------------------------------
do
  local DC = DQA.DungeonChecklist
  check("K0 checklist module loaded", DC ~= nil)
  if DC then
    MOCK.onQuest, MOCK.questComplete, MOCK.objectives = {}, {}, {}
    MOCK.instance = { type = "party", id = 36 }
    check("K1 Deadmines instance maps to 1581", DC:CurrentArea() == 1581, tostring(DC:CurrentArea()))
    MOCK.onQuest[166] = true
    MOCK.objectives[166] = { { text = "Edwin VanCleef slain: 0/1", finished = false } }
    local c = DC:Collect(1581)
    local q1 = c.quests[1]
    check("K2 own dungeon quest listed with objectives", #c.quests == 1 and q1.qid == 166
      and q1.objectives[1].text == "Edwin VanCleef slain: 0/1" and q1.objectives[1].done == false
      and q1.ready == false and c.allReady == false and type(q1.title) == "string")
    MOCK.questComplete[166] = true
    c = DC:Collect(1581)
    check("K3 all ready", c.allReady == true and c.quests[1].ready == true)
    MOCK.questComplete[166] = nil
    -- a quest of another dungeon (or a chain step) whose objectives are inside this instance
    local other
    for qid, q in pairs(DQA.Data.steps) do
      local dq = DQA.Data.quests[qid]
      if q.ins == 1581 and not (dq and dq.d == 1581) then other = qid break end
    end
    local injected
    if not other then other, injected = 990001, true; DQA.Data.steps[990001] = { n = "Inside", ins = 1581 } end
    MOCK.onQuest[other] = true
    c = DC:Collect(1581)
    local found
    for _, q in ipairs(c.quests) do if q.qid == other then found = true end end
    check("K4 quest with objectives inside this instance listed", found and #c.quests == 2, tostring(other))
    MOCK.onQuest[other] = nil
    if injected then DQA.Data.steps[990001] = nil end
    MOCK.instance = { type = "party", id = 99999 }
    check("K5 unknown instance -> no area", DC:CurrentArea() == nil)
    local saveGII = GetInstanceInfo
    GetInstanceInfo = nil
    MOCK.instance = { type = "party", id = 36 }
    check("K5b missing GetInstanceInfo -> no area, no error", pcall(DC.CurrentArea, DC) and DC:CurrentArea() == nil)
    GetInstanceInfo = saveGII
    local saveGQO = C_QuestLog.GetQuestObjectives
    C_QuestLog.GetQuestObjectives = nil
    c = DC:Collect(1581)
    check("K7 legacy leaderboard fallback", c.quests[1] ~= nil and c.quests[1].objectives[1] ~= nil
      and c.quests[1].objectives[1].text == "Edwin VanCleef slain: 0/1")
    MOCK.objectives = {}
    c = DC:Collect(1581)
    check("K7b no objectives at all: title only, no error", c.quests[1] ~= nil and #c.quests[1].objectives == 0)
    C_QuestLog.GetQuestObjectives = saveGQO
    MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.instance = {}, {}, {}, nil
  end
end

-- Dungeon checklist: who drops quest items ("drops from" lines) ----------------------------------
do
  local DC, T = DQA.DungeonChecklist, DQA.Tracker
  local function hasLine(lines, text)
    for _, l in ipairs(lines or {}) do if l:find(text, 1, true) then return true end end
    return false
  end
  local saveSteps = {}
  local function inject(qid, rec) saveSteps[qid] = DQA.Data.steps[qid] or false; DQA.Data.steps[qid] = rec end
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives = {}, {}, {}
  MOCK.instance = { type = "party", id = 36 }
  MOCK.Fire("ZONE_CHANGED_NEW_AREA")
  MOCK.itemNames = {}
  -- 166 The Defias Brotherhood: Head of VanCleef (3637) drops from Edwin VanCleef (639)
  MOCK.onQuest[166] = true
  MOCK.objectives[166] = { { text = "Head of VanCleef: 0/1", type = "item", finished = false } }
  MOCK.itemNames[3637] = "Head of VanCleef"
  local _, lines = T:Lines()
  check("L1 boss drop: one action line with the skull, the boss and the item, the quest below",
    lines[1] == T.BOSS_ICON .. " Kill Edwin VanCleef, loot Head of VanCleef"
    and lines[2]:find("for The Defias Brotherhood", 1, true) ~= nil, table.concat(lines or {}, " | "))
  check("L1c an item that starts a quest drops in here: Loot <npc> - starts <quest>",
    hasLine(lines, "Loot Edwin VanCleef - starts The Unsent Letter"), table.concat(lines or {}, " | "))
  local tips = T:BossHints()
  check("L1b the tooltip names the boss", tips[1] == "Head of VanCleef: Edwin VanCleef", tostring(tips[1]))
  MOCK.itemNames = {}
  _, lines = T:Lines()
  tips = T:BossHints()
  check("L2 uncached item name falls back to the English name", tips[1] == "Head of VanCleef: Edwin VanCleef")
  MOCK.objectives[166] = { { text = "Head of VanCleef: 1/1", type = "item", finished = true } }
  _, lines = T:Lines()
  check("L3 finished objective: no icon, no tooltip line", not hasLine(lines, T.BOSS_ICON) and #T:BossHints() == 0)
  MOCK.onQuest[166] = nil
  -- two items, matched by name; one with many droppers
  inject(990002, { n = "Two Items", ins = 1581, lt = { { 990100, { 639 }, 1 }, { 990101, { 642, 643, 644 }, 9 } } })
  DQA.Data.items[990100], DQA.Data.items[990101] = "Alpha Gem", "Beta Rune"
  MOCK.onQuest[990002] = true
  MOCK.objectives[990002] = { { text = "Beta Rune: 0/5", type = "item", finished = false },
                              { text = "Alpha Gem: 0/1", type = "item", finished = false } }
  local c = DC:Collect(1581)
  local q
  for _, x in ipairs(c.quests) do if x.qid == 990002 then q = x end end
  check("L4 each objective matched to its own item by name", q ~= nil
    and q.objectives[1].loot and q.objectives[1].loot[1] == 990101
    and q.objectives[2].loot and q.objectives[2].loot[1] == 990100)
  check("L5 trash drop (many droppers): no hint", q ~= nil and q.objectives[1].droppers == nil
    and q.objectives[2].droppers ~= nil, q and tostring(q.objectives[1].droppers))
  -- one item objective whose text does not contain the name (other wording): matched directly
  inject(990003, { n = "One Item", ins = 1581, lt = { { 990100, { 639 }, 1 } } })
  MOCK.onQuest[990003] = true
  MOCK.objectives[990003] = { { text = "Something odd: 0/1", type = "item", finished = false } }
  c = DC:Collect(1581)
  for _, x in ipairs(c.quests) do if x.qid == 990003 then q = x end end
  check("L6 single item objective matched without the name", q.objectives[1].loot ~= nil)
  for qid, rec in pairs(saveSteps) do DQA.Data.steps[qid] = rec or nil end
  DQA.Data.items[990100], DQA.Data.items[990101] = nil, nil
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.instance, MOCK.itemNames = {}, {}, {}, nil, nil
  MOCK.Fire("ZONE_CHANGED_NEW_AREA")
end

-- Loot reminder ------------------------------------------------------------------------------------
do
  local LR, T, S = DQA.LootReminder, DQA.Tracker, DQA.settings
  check("M0 loot reminder module loaded, option defaults to on", LR ~= nil and DQA.Config.DEFAULTS.lootReminder == true)
  if LR then
    local function hasLine(lines, text)
      for _, l in ipairs(lines or {}) do if l:find(text, 1, true) then return true end end
      return false
    end
    local saveSteps = {}
    local function inject(qid, rec) saveSteps[qid] = DQA.Data.steps[qid] or false; DQA.Data.steps[qid] = rec end
    local BOSS = "Creature-0-1-0-1-9001-0000A"
    local function died(guid, name)
      MOCK.cleu = { 1, "UNIT_DIED", false, "", "", 0, 0, guid, name, 0, 0 }
      MOCK.Fire("COMBAT_LOG_EVENT_UNFILTERED")
      MOCK.cleu = nil
    end
    local function enter() MOCK.instance = { type = "party", id = 36 }; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
    local function leave() MOCK.instance = nil; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
    local saveTime, saveSetting = MOCK.time, S.lootReminder
    MOCK.time = 1000
    S.lootReminder = true
    MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.itemNames = {}, {}, {}, {}
    inject(990004, { n = "Boss Loot", ins = 1581, lt = { { 990100, { 9001 }, 1 }, { 990101, { 9002, 9003, 9004, 9005 }, 4 } } })
    DQA.Data.items[990100], DQA.Data.items[990101] = "Alpha Gem", "Beta Rune"
    MOCK.onQuest[990004] = true
    local function open(a, b)
      MOCK.objectives[990004] = { { text = "Alpha Gem: " .. a .. "/1", type = "item", finished = a == 1 },
                                  { text = "Beta Rune: " .. b .. "/1", type = "item", finished = b == 1 } }
    end
    open(0, 0)
    enter()
    MOCK.sounds = {}
    died(BOSS, "Gem Keeper")
    local LP = DQA.LootPopup
    local title, lines = T:Lines()
    local pl = LP:Lines()
    check("M1 boss with an open quest item dies: reminder, sound, popup line",
      #LR.active == 1 and #MOCK.sounds == 1 and LP:IsShown() and pl[1]:find("Loot Gem Keeper", 1, true) ~= nil
      and pl[1]:find("Alpha Gem", 1, true) ~= nil and (pl[2] or ""):find("for Boss Loot", 1, true) ~= nil,
      pl[1])
    check("M1b the tracker no longer shows the reminder", not hasLine(lines, "Loot Gem Keeper"))
    MOCK.units.target = { guid = BOSS, name = "Gem Keeper", dead = true }
    MOCK.Fire("PLAYER_TARGET_CHANGED")
    check("M2 same corpse seen again: one reminder, one sound", #LR.active == 1 and #MOCK.sounds == 1)
    MOCK.units.target = nil
    LR:Clear()
    local saveCLEU = CombatLogGetCurrentEventInfo
    CombatLogGetCurrentEventInfo = nil
    check("M3a no combat log API: no error", pcall(died, BOSS, "Gem Keeper"))
    MOCK.units.target = { guid = BOSS, name = "Gem Keeper", dead = true }
    MOCK.Fire("PLAYER_TARGET_CHANGED")
    check("M3 no combat log: a dead target still reminds", #LR.active == 1)
    CombatLogGetCurrentEventInfo = saveCLEU
    MOCK.units.target = nil
    LR:Clear()
    open(1, 0)
    died(BOSS, "Gem Keeper")
    check("M4 objective already done: no reminder", #LR.active == 0)
    open(0, 0)
    died("Creature-0-1-0-1-9002-0000B", "Rune Thief")
    check("M5 item with 4 droppers: no reminder", #LR.active == 0)
    _, lines = T:Lines()
    check("M5b trash drop: no hint either", not hasLine(lines, "Rune Thief") and not hasLine(lines, "#9002"))
    died(BOSS, "Gem Keeper")
    open(1, 0)
    MOCK.Fire("QUEST_LOG_UPDATE")
    check("M6 objective counted up: reminder gone, popup closed", #LR.active == 0 and not LP:IsShown())
    LR:Clear()
    open(0, 0)
    died(BOSS, "Gem Keeper")
    MOCK.time = MOCK.time + 121
    LR:Prune()
    check("M7 after 120 s: reminder gone", #LR.active == 0)
    LR:Clear()
    died(BOSS, "Gem Keeper")
    leave()
    check("M8 leaving the instance clears reminders and closes the popup", #LR.active == 0 and not LP:IsShown()
      and T:Mode() ~= "checklist")
    enter()
    S.lootReminder = false
    died(BOSS, "Gem Keeper")
    check("M9 option off: no reminder", #LR.active == 0)
    S.lootReminder = true
    leave()
    MOCK.units.target = { guid = "Creature-0-1-0-1-9001-0000C", name = "Gem Keeper", dead = true }
    MOCK.Fire("PLAYER_TARGET_CHANGED")
    check("M10 outside an instance: no reminder", #LR.active == 0)
    MOCK.units.target = nil
    enter()
    DQA.DungeonChecklist.closed = true
    died(BOSS, "Gem Keeper")
    check("M11 closed checklist: the popup still shows", LP:IsShown() and #LR.active == 1)
    -- an unreadable GUID: matched by the dropper's name
    LR:Clear()
    DQA.DungeonChecklist.closed = nil
    local saveSecret = DQA.Utils.Readable
    DQA.Utils.Readable = function(v) if v == BOSS then return nil end return v end
    DQA.Data.npcs[9001] = { n = "Gem Keeper" }
    died(BOSS, "Gem Keeper")
    check("M12 unreadable GUID: matched by name", #LR.active == 1)
    DQA.Utils.Readable = saveSecret
    DQA.Data.npcs[9001] = nil
    -- final review fixes
    LR:Clear()
    leave()
    local saveFrameReg = LR.frame.RegisterEvent
    LR.frame.RegisterEvent = function(_, ev) if ev == "COMBAT_LOG_EVENT_UNFILTERED" then error("unknown event") end end
    MOCK.chat = {}
    local okEnter = pcall(enter)
    local internal = false
    for _, l in ipairs(MOCK.chat) do if tostring(l):find("Internal error", 1, true) then internal = true end end
    check("F1 combat log event refused: entering still works", okEnter and DQA.DungeonChecklist.area == 1581
      and not internal)
    LR.frame.RegisterEvent = saveFrameReg
    local SECRET = setmetatable({}, { __tostring = function() return "secret" end })
    local saveIsSecret = issecretvalue
    issecretvalue = function(v) return v == SECRET end
    MOCK.objectives[990004] = { { text = SECRET, type = "item", finished = false },
                                { text = "Beta Rune: 0/1", type = "item", finished = false } }
    local okC = pcall(DQA.DungeonChecklist.Collect, DQA.DungeonChecklist, 1581)
    check("F2 secret objective text: Collect does not error", okC)
    died("Creature-0-1-0-1-9001-0000D", "Gem Keeper")
    issecretvalue = saveIsSecret
    open(0, 0)
    leave()
    enter()
    died(BOSS, "Gem Keeper")
    local before = #LR.active
    DQA.Tracker:Close()
    check("F3 tracker close leaves the loot popup alone", before == 1 and #LR.active == 1 and LP:IsShown()
      and T:Mode() ~= "checklist", tostring(before))
    DQA.DungeonChecklist.closed = nil
    LP.frame.close:GetScript("OnClick")(LP.frame.close, "LeftButton")
    check("F3b popup close button dismisses the reminders", #LR.active == 0 and not LP:IsShown())
    died(BOSS, "Gem Keeper")
    check("F3c the same corpse does not remind again after closing", #LR.active == 0)
    LR:Clear()
    MOCK.itemRequests = 0
    DQA.DungeonChecklist.requested = {}
    MOCK.itemNames = {}
    DQA.DungeonChecklist:Collect(1581)
    DQA.DungeonChecklist:Collect(1581)
    check("F4 an uncached item is requested once per session", MOCK.itemRequests == 2, tostring(MOCK.itemRequests))
    local saveSound = S.sound
    S.sound = false
    MOCK.sounds = {}
    died(BOSS, "Gem Keeper")
    check("F5 addon sound off: reminder without sound", #LR.active == 1 and #MOCK.sounds == 0)
    S.sound = saveSound
    -- diagnostics: /dqa loot reports each stage of the chain
    LR:Clear()
    open(0, 0)
    leave()
    enter()
    died("Creature-0-1-0-1-5555-0000E", "Some Trash")
    MOCK.chat = {}
    local okSlash = pcall(SlashCmdList.DUNGEONQUESTALERT, "loot")
    local function said(text)
      for _, l in ipairs(MOCK.chat) do if tostring(l):find(text, 1, true) then return true end end
      return false
    end
    check("D1 /dqa loot reports dungeon, option and combat log", okSlash and said("Dungeon: ")
      and said("Option: on") and said("Combat log: registered") and said("1 deaths seen"),
      table.concat(MOCK.chat, " | "))
    check("D2 /dqa loot lists open boss-drop objectives with their boss",
      said("Alpha Gem: 0/1") and said("9001") and said("Beta Rune: 0/1") and said("trash"), table.concat(MOCK.chat, " | "))
    leave()
    MOCK.chat = {}
    SlashCmdList.DUNGEONQUESTALERT("loot")
    check("D3 /dqa loot outside: says the dungeon is not recognised", said("Dungeon: none"), table.concat(MOCK.chat, " | "))
    for qid, rec in pairs(saveSteps) do DQA.Data.steps[qid] = rec or nil end
    DQA.Data.items[990100], DQA.Data.items[990101] = nil, nil
    MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.itemNames = {}, {}, {}, nil
    MOCK.time, S.lootReminder = saveTime, saveSetting
  end
end

-- Action-first checklist lines and more ways to see a boss die --------------------------------------
do
  local DC, LR, S = DQA.DungeonChecklist, DQA.LootReminder, DQA.settings
  local n, have, need, killed = DC.ParseObjective("Edwin VanCleef slain: 0/1")
  check("AF1 kill objective parsed", n == "Edwin VanCleef" and have == 0 and need == 1 and killed == true, tostring(n))
  n, have, need, killed = DC.ParseObjective("Red Silk Bandana: 4/10")
  check("AF2 item objective parsed", n == "Red Silk Bandana" and have == 4 and need == 10 and not killed)
  check("AF3 text without a count / unreadable: nil", DC.ParseObjective("Find the hideout") == nil
    and DC.ParseObjective(nil) == nil)
  check("AF4 actions per objective type",
    DC:Action({ text = "Defias Pirate slain: 3/8", plain = "Defias Pirate slain: 3/8", type = "monster" }) == "Kill Defias Pirate (3/8)"
    and DC:Action({ text = "X slain: 0/1", plain = "X slain: 0/1" }) == "Kill X"
    and DC:Action({ text = "Red Silk Bandana: 4/10", plain = "Red Silk Bandana: 4/10", type = "item" }) == "Collect Red Silk Bandana (4/10)"
    and DC:Action({ text = "Ore Shipment: 0/1", plain = "Ore Shipment: 0/1", type = "object" }) == "Use Ore Shipment"
    and DC:Action({ text = "Find the hideout", plain = "Find the hideout", type = "event" }) == "Find the hideout"
    and DC:Action({ text = "SECRET", type = "item" }) == "SECRET")
  local saveFmt = QUEST_MONSTERS_KILLED
  QUEST_MONSTERS_KILLED = "%s getötet: %d/%d"
  n = DC.ParseObjective("Edwin VanCleef getötet: 0/1")
  check("AF5 localized kill word from QUEST_MONSTERS_KILLED", n == "Edwin VanCleef", tostring(n))
  QUEST_MONSTERS_KILLED = saveFmt

  -- loot reminder: boss encounter end, hidden names, secret unit API, quest-starting drops
  local saveSteps = {}
  local function inject(qid, rec) saveSteps[qid] = DQA.Data.steps[qid] or false; DQA.Data.steps[qid] = rec end
  local function enter() MOCK.instance = { type = "party", id = 36 }; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
  local function leave() MOCK.instance = nil; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
  local saveSetting = S.lootReminder
  S.lootReminder = true
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.itemNames = {}, {}, {}, {}
  MOCK.completed[373] = true
  inject(990004, { n = "Boss Loot", ins = 1581, lt = { { 990100, { 9001 }, 1 } } })
  DQA.Data.items[990100] = "Alpha Gem"
  DQA.Data.npcs[9001] = { n = "Gem Keeper" }
  MOCK.onQuest[990004] = true
  MOCK.objectives[990004] = { { text = "Alpha Gem: 0/1", type = "item", finished = false } }
  enter()
  local _, lines = DQA.Tracker:Lines()
  check("AF6 boss drop names the boss in the line", lines[1]:find("Kill Gem Keeper, loot Alpha Gem", 1, true) ~= nil,
    lines[1])
  MOCK.Fire("ENCOUNTER_END", 1, "Gem Keeper", 1, 5, 0)
  check("AF7 a wiped encounter: no reminder", #LR.active == 0)
  MOCK.Fire("ENCOUNTER_END", 1, "Gem Keeper", 1, 5, 1)
  check("AF8 a won encounter reminds by the boss name", #LR.active == 1)
  LR:Clear()
  local SECRET = setmetatable({}, { __tostring = function() return "secret" end })
  local saveIsSecret = issecretvalue
  issecretvalue = function(v) return v == SECRET end
  MOCK.cleu = { 1, "UNIT_DIED", false, "", "", 0, 0, SECRET, SECRET, 0, 0 }
  MOCK.Fire("COMBAT_LOG_EVENT_UNFILTERED")
  MOCK.cleu = nil
  check("AF9 hidden name and GUID: counted for /dqa loot, no reminder", #LR.active == 0 and LR.hidden == 1,
    tostring(LR.hidden))
  local saveDead = UnitIsDead
  UnitIsDead = function() return SECRET end
  MOCK.units.target = { guid = "Creature-0-1-0-1-9001-0000F", name = "Gem Keeper", dead = true }
  check("AF10 secret UnitIsDead: no error", pcall(LR.CheckUnit, LR, "target") and #LR.active == 0)
  UnitIsDead = saveDead
  issecretvalue = saveIsSecret
  MOCK.units.target = nil
  -- an item that starts a quest, dropped by an NPC of this dungeon
  LR:Clear()
  MOCK.completed[373] = nil
  MOCK.cleu = { 1, "UNIT_DIED", false, "", "", 0, 0, "Creature-0-1-0-1-639-0000A", "Edwin VanCleef", 0, 0 }
  MOCK.Fire("COMBAT_LOG_EVENT_UNFILTERED")
  MOCK.cleu = nil
  lines = DQA.LootPopup:Lines()
  check("AF11 the dropper of a quest-starting item dies: reminder", #LR.active == 1 and #lines == 1
    and lines[1]:find("Loot Edwin VanCleef - it starts The Unsent Letter", 1, true) ~= nil, lines[1])
  MOCK.onQuest[373] = true
  MOCK.Fire("QUEST_LOG_UPDATE")
  check("AF12 quest picked up: starter reminder gone", #LR.active == 0)
  MOCK.onQuest[373] = nil
  LR:Clear()
  leave()
  for qid, rec in pairs(saveSteps) do DQA.Data.steps[qid] = rec or nil end
  DQA.Data.items[990100], DQA.Data.npcs[9001] = nil, nil
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.itemNames = {}, {}, {}, nil
  MOCK.completed[373], S.lootReminder = nil, saveSetting
end

-- 3.7.0: wings, turn-ins inside, entrance warning, party check on entry, missed loot, quest bosses ------
do
  local DC, LR, S, T, PC, EC, M = DQA.DungeonChecklist, DQA.LootReminder, DQA.settings, DQA.Tracker,
    DQA.PartyCheck, DQA.EntranceCheck, DQA.Marker
  local function said(text)
    for _, l in ipairs(MOCK.chat or {}) do if tostring(l):find(text, 1, true) then return true end end
    return false
  end
  local function enter(id) MOCK.instance = { type = "party", id = id }; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
  local function leave() MOCK.instance = nil; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.itemNames = {}, {}, {}, {}

  -- wings (3.14.0: one dungeon per wing; an objective in another wing is named)
  local SMC, SML, DME, DMN = 907964, 907962, 925571, 925573
  check("WG1 an objective in another wing names that wing, one in this wing nothing",
    DC:WingFor(SMC, 1053, { plain = "Arcanist Doan slain: 0/1" }) == "Library"
    and DC:WingFor(SMC, 1053, { plain = "High Inquisitor Whitemane slain: 0/1" }) == nil)
  check("WG2 item placed by its dropper", DC:WingFor(DMN, 7441,
    { plain = "x: 0/1", loot = { 1, { 14354 }, 1 } }) == "East")
  check("WG3 Maraudon parts: placed by the quest when nothing matches",
    DC:WingFor(2100, 7046, { plain = "Scepter: 0/1" }) == "Inner")
  check("WG4 no wings: nil", DC:WingFor(1581, 166, { plain = "Edwin VanCleef slain: 0/1" }) == nil)
  local DBw = DQA.Database
  check("WG4a wing helpers", DBw:BaseArea(DME) == 2557 and DBw:BaseArea(1581) == 1581
    and #DBw:WingsOf(2557) == 3 and DBw:WingsOf(1581) == nil and DBw:WingName(DMN) == "North"
    and DQA.Data.quests[7441].d == DME and DBw:QuestWings(1053)[1] == SMC)
  MOCK.onQuest[1053] = true
  MOCK.objectives[1053] = { { text = "High Inquisitor Whitemane slain: 0/1", type = "monster", finished = false },
    { text = "Arcanist Doan slain: 0/1", type = "monster", finished = false } }
  enter(189)
  local _, lines = T:Lines()
  local all = table.concat(lines or {}, " | ")
  check("WG5 the wing comes from the quests in the log; another wing's objective is named",
    DC.area == SMC and all:find("Kill High Inquisitor Whitemane", 1, true) ~= nil
    and all:find("Kill Arcanist Doan", 1, true) ~= nil and all:find("Library", 1, true) ~= nil, all)
  -- the uiMap of a wing wins
  local saveMap = MOCK.player.mapID
  MOCK.player.mapID = 303
  DC:Update()
  check("WG6 uiMap 303: Library; In the Name of the Light is listed there too", DC.area == SML
    and DC:QuestIds(SML)[1] == 1053 and #DC:QuestIds(SML, true) == 0)
  -- the Library's objective is done: the Library is all done, the quest (Cathedral's) is not ready
  MOCK.objectives[1053][2].finished = true
  check("WG7 a quest of another wing does not hold 'all done' once this wing's objective is done",
    DC:Collect(SML).allReady == true and DC:Collect(SMC).allReady == false)
  MOCK.player.mapID = saveMap
  MOCK.onQuest[1053], MOCK.objectives[1053] = nil, nil
  leave()
  -- Dire Maul: no quest, no map: the first wing until an NPC tells
  enter(429)
  check("WG8 no hint: the first wing", DC.area == DME, tostring(DC.area))
  MOCK.units.target = { guid = "Creature-0-1-429-1-11501-1", name = "King Gordok" }
  MOCK.Fire("PLAYER_TARGET_CHANGED")
  check("WG9 a targeted NPC of a wing tells the wing", DC.area == DMN, tostring(DC.area))
  MOCK.units.target = nil
  DC:Update()
  check("WG10 the wing stays for the visit", DC.area == DMN, tostring(DC.area))
  leave()
  enter(429)
  check("WG11 a new visit forgets it", DC.area == DME, tostring(DC.area))
  leave()
  local saveLoc = MOCK.locale
  MOCK.locale = "deDE"
  check("WG12 wing names: client dungeon name + wing", DBw:GetDungeonName(DME) == "Dire Maul: East")
  MOCK.locale = "enUS"
  check("WG13 enUS: the data name", DBw:GetDungeonName(915831) == "Lower Blackrock Spire")
  MOCK.locale = saveLoc

  -- a ready quest handed in inside (Deathstalkers in Shadowfang: Deathstalker Vincent)
  MOCK.onQuest[1098], MOCK.questComplete[1098] = true, true
  enter(33)
  _, lines = T:Lines()
  all = table.concat(lines or {}, " | ")
  check("TH1 turn in inside: a line, no 'leave the dungeon'", all:find("Turn in", 1, true) ~= nil
    and all:find("in here", 1, true) ~= nil and all:find("leave the dungeon", 1, true) == nil, all)
  MOCK.onQuest[1098], MOCK.questComplete[1098] = nil, nil
  leave()

  -- Sunken Temple: turned in at an object inside (Into the Depths: Altar of Hakkar)
  MOCK.onQuest[3446], MOCK.questComplete[3446] = true, true
  enter(109)
  _, lines = T:Lines()
  all = table.concat(lines or {}, " | ")
  check("TH2 turn in at an object inside: a line, no 'leave the dungeon'", all:find("Turn in", 1, true) ~= nil
    and all:find("at Altar of Hakkar - in here", 1, true) ~= nil and all:find("leave the dungeon", 1, true) == nil, all)
  MOCK.onQuest[3446], MOCK.questComplete[3446] = nil, nil
  leave()

  -- Sunken Temple: the client's area name is the sub-zone "The Temple of Atal'Hakkar"
  local DBn = DQA.Database
  local saveLocale, saveNames = MOCK.locale, DQA.savedDB.names
  DQA.savedDB.names = {}
  MOCK.locale = "enUS"
  check("ST1 English client: Sunken Temple, not the area name", DBn:GetDungeonName(1477) == "Sunken Temple",
    DBn:GetDungeonName(1477))
  check("ST2 other dungeons keep the client name", DBn:GetDungeonName(1581) == "The Deadmines")
  MOCK.locale = "deDE"
  check("ST3 other locale, not seen yet: the client area name",
    DBn:GetDungeonName(1477) == "The Temple of Atal'Hakkar", DBn:GetDungeonName(1477))
  MOCK.instance = { type = "party", id = 109, name = "Versunkener Tempel" }
  DC:CurrentArea()
  check("ST4 other locale: the instance name seen inside", DBn:GetDungeonName(1477) == "Versunkener Tempel",
    DBn:GetDungeonName(1477))
  MOCK.instance = nil
  MOCK.locale, DQA.savedDB.names = saveLocale, saveNames
  local st = {}
  for qid, q in pairs(DQA.Data.quests) do if q.d == 1477 then st[qid] = true end end
  check("ST5 Sunken Temple quests incl. both temple quests, Marvon's and the Essence of Eranikus",
    st[1445] and st[1475] and st[3446] and st[3447] and st[3373] and st[1446] and st[3528] and st[4143] and st[4146])

  -- entrance warning
  local saveWarn = S.entranceWarning
  S.entranceWarning = true
  local e = DQA.TravelData.entrances[1581]
  local at = DQA.Database:ResolvePoint(e[1], e[2], e[3])
  EC.warned = {}
  MOCK.chat = {}
  EC:Check(at)
  check("EC1 at the Deadmines entrance with quests not picked up: warned", said("Before The Deadmines")
    and said("not picked up"), table.concat(MOCK.chat, " | "))
  MOCK.chat = {}
  EC:Check(at)
  check("EC2 once per approach", not said("Before The Deadmines"))
  EC:Check({ continent = at.continent, x = at.x + 1000, y = at.y, mapID = at.mapID })
  EC:Check(at)
  check("EC3 again after walking away", said("Before The Deadmines"))
  MOCK.chat = {}
  EC.warned = {}
  S.entranceWarning = false
  EC:Check(at)
  check("EC4 option off: silent", not said("Before"))
  S.entranceWarning = saveWarn
  EC.warned = {}

  -- party check on entering
  local saveAuto = S.autoPartyCheck
  S.autoPartyCheck = true
  PC.results, PC.autoDone = {}, {}
  MOCK.party, MOCK.sent = { "Sam", "Alex" }, {}
  MOCK.onQuest[166] = true
  MOCK.objectives[166] = { { text = "Head of VanCleef: 0/1", type = "item", finished = false } }
  enter(36)
  check("AP1 entering in a group asks the party", PC.results[1581] ~= nil and #MOCK.sent == 1, tostring(#MOCK.sent))
  leave(); enter(36)
  check("AP2 same group again: not asked twice", #MOCK.sent == 1)
  PC.results[1581] = { area = 1581, players = { Sam = { codes = { [166] = "A" }, addon = true } } }
  _, lines = T:Lines()
  all = table.concat(lines or {}, " | ")
  check("AP3 the tracker shows the share hint", all:find("Party:", 1, true) ~= nil and all:find("share it", 1, true) ~= nil, all)
  S.autoPartyCheck = false
  PC.results, PC.autoDone, MOCK.party, MOCK.sent = {}, {}, {}, {}
  leave()
  S.autoPartyCheck = true
  MOCK.party = { "Sam" }
  S.autoPartyCheck = false
  enter(36)
  check("AP4 option off: no check", PC.results[1581] == nil)
  S.autoPartyCheck = saveAuto
  MOCK.party = {}
  leave()

  -- quest bosses to mark
  enter(36)
  local ids = M:BossTargets()
  local has639 = false
  for _, id in ipairs(ids) do if id == 639 then has639 = true end end
  check("BM1 boss targets: the boss of an open boss drop", has639)
  local text, list = M:BuildMacro(ids, M.BOSS_ORDER)
  check("BM2 skull first", list[1] and list[1].icon == 8 and text:find("/targetexact Edwin VanCleef", 1, true) ~= nil,
    text)
  M:Clear()
  T:Refresh()
  check("BM3 the tracker shows the mark slot", T.frame and T.frame.mark:IsShown())

  -- missed loot on leaving
  local saveLR = S.lootReminder
  S.lootReminder = true
  MOCK.cleu = { 1, "UNIT_DIED", false, "", "", 0, 0, "Creature-0-1-0-1-639-0000A", "Edwin VanCleef", 0, 0 }
  MOCK.Fire("COMBAT_LOG_EVENT_UNFILTERED")
  MOCK.cleu = nil
  MOCK.chat = {}
  leave()
  check("ML1 left with a killed boss's item not looted: named", said("without looting")
    and said("Edwin VanCleef"), table.concat(MOCK.chat, " | "))
  enter(36)
  MOCK.chat = {}
  leave()
  check("ML2 boss not seen dying: listed as still open", said("Still open from The Deadmines")
    and not said("without looting"), table.concat(MOCK.chat, " | "))
  enter(36)
  MOCK.chat = {}
  MOCK.dead = true
  leave()
  check("ML3 corpse run: no warning", not said("Still open") and not said("without looting"))
  MOCK.dead = nil
  S.lootReminder = saveLR
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.itemNames = {}, {}, {}, nil
  M:Clear()
end

-- Dungeon checklist frame, events, option, slash ------------------------------------------------
do
  local DC, S, UI, Planner = DQA.DungeonChecklist, DQA.settings, DQA.Route, DQA.Planner
  local T = DQA.Tracker
  local function shown() return T.frame ~= nil and T.frame:IsShown() and T:Mode() == "checklist" end
  local function text() return T.frame and T.frame.body._text or "" end
  local function enter(id) MOCK.instance = { type = "party", id = id }; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
  local function leave() MOCK.instance = nil; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives = {}, {}, {}
  check("K14 checklist option defaults to on", DQA.Config.DEFAULTS.checklist == true and S.checklist == true)
  local saveTurnIn = S.routeTurnIn
  S.routeTurnIn = false   -- these checks are about the checklist; the turn-in route has its own block

  MOCK.completed[373] = true   -- The Unsent Letter (starts from VanCleef's drop): done
  enter(36)
  check("K12 no quests and nothing to pick up: no checklist", not shown(), text())
  leave()
  MOCK.completed[373] = nil
  enter(36)
  check("K12b no quests, but a quest-starting drop: the checklist shows it", shown()
    and text():find("Loot Edwin VanCleef - starts", 1, true) ~= nil, text())
  leave()
  MOCK.completed[373] = true
  MOCK.onQuest[166] = true
  MOCK.objectives[166] = { { text = "Edwin VanCleef slain: 0/1", finished = false } }
  enter(36)
  check("K11 checklist shown with title and objective", shown()
    and T.frame.title._text:find("The Deadmines - 0 of 1 ready", 1, true) ~= nil
    and text():find("for The Defias Brotherhood", 1, true) ~= nil and text():find("Kill Edwin VanCleef", 1, true) ~= nil
    and text():find("slain", 1, true) == nil,
    text())
  MOCK.onQuest[214] = true
  MOCK.objectives[214] = { { text = "Red Silk Bandana: 10/10", finished = true },
    { text = "Defias Thug slain: 3/5", finished = false } }
  MOCK.Fire("QUEST_LOG_UPDATE")
  check("K11a done objectives leave, open ones are actions with their count",
    text():find("Red Silk Bandana:", 1, true) == nil and text():find("Kill Defias Thug (3/5)", 1, true) ~= nil, text())
  MOCK.objectives[166] = { { text = "Edwin VanCleef slain: 1/1", finished = true } }
  MOCK.questComplete[166] = true
  MOCK.Fire("QUEST_LOG_UPDATE")
  check("K11b a completed quest leaves the list, the title counts it",
    text():find("The Defias Brotherhood", 1, true) == nil and text():find("Edwin VanCleef", 1, true) == nil
    and text():find("Red Silk Bandanas", 1, true) ~= nil
    and T.frame.title._text:find("1 of 2 ready", 1, true) ~= nil and text():find("All done", 1, true) == nil, text())
  MOCK.questComplete[214] = true
  MOCK.Fire("QUEST_LOG_UPDATE")
  check("K11c all completed: only the all done line", shown() and text():find("Red Silk", 1, true) == nil
    and text():find("All done", 1, true) ~= nil and T.frame.title._text:find("2 of 2 ready", 1, true) ~= nil, text())
  MOCK.onQuest[214], MOCK.objectives[214], MOCK.questComplete[214], MOCK.completed[373] = nil, nil, nil, nil
  leave()
  check("K6 leaving the dungeon hides the checklist", not shown())

  enter(36)
  T.frame.close._scripts.OnClick(T.frame.close)
  MOCK.Fire("QUEST_LOG_UPDATE")
  check("K10 closed stays closed in the same dungeon", not shown())
  SlashCmdList.DUNGEONQUESTALERT("checklist")
  check("K13 /dqa checklist re-shows it", shown())
  T.frame.close._scripts.OnClick(T.frame.close)
  leave(); enter(36)
  check("K10b shown again on the next entry", shown())
  leave()

  S.checklist = false
  enter(36)
  check("K8 option off: no checklist", not shown())
  leave()
  S.checklist = true

  -- route state is not touched by entering a dungeon
  local savePlayer = MOCK.player
  MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
  MOCK.onQuest, MOCK.questComplete = {}, {}
  DQA.QuestTracker:Changed()
  SlashCmdList.DUNGEONQUESTALERT("route deadmines")
  local r = UI.route
  MOCK.onQuest[166] = true
  enter(36)
  check("K9 entering a dungeon leaves the route untouched", r ~= nil and UI.route == r and Planner.active == r
    and shown())
  leave()
  if UI.frame then UI.frame:Hide() end
  MOCK.player = savePlayer
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.instance = {}, {}, {}, nil
  DQA.QuestTracker:Changed()
  MOCK.Reset()
  SlashCmdList.DUNGEONQUESTALERT("checklist")
  check("K13b /dqa checklist outside a dungeon explains", not shown()
    and table.concat(MOCK.chat, " "):find("inside dungeons", 1, true) ~= nil)
  S.routeTurnIn = saveTurnIn
end

-- Tracker: modes, lines, click, close, position ------------------------------------------------------
do
  local T, R, DC, S, QT, MW = DQA.Tracker, DQA.Route, DQA.DungeonChecklist, DQA.settings, DQA.QuestTracker, DQA.MainWindow
  local savePlayer, saveTurnIn, saveIntro = MOCK.player, S.routeTurnIn, S.introSeen
  S.routeTurnIn, S.introSeen = false, true
  MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.completed = {}, {}, {}, {}
  QT:Changed()
  local function enter() MOCK.instance = { type = "party", id = 36 }; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
  local function leave() MOCK.instance = nil; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
  local function shown() return T.frame ~= nil and T.frame:IsShown() end
  local function title() return T.frame and T.frame.title._text or "" end
  local function body() return T.frame and T.frame.body._text or "" end

  R:End()
  check("T1 nothing to track: hidden", T:Mode() == nil and not shown())
  R:Open(1581)
  local r = R.route
  local cur = DQA.Planner:CurrentIndex(r)
  check("T1b a route: route mode", T:Mode() == "route" and shown())
  check("T3 route lines: dungeon, step x of n, step text, distance",
    title() == "The Deadmines - step " .. cur .. " of " .. #r.steps
    and body():find(r.steps[cur].text, 1, true) ~= nil and body():find(" m", 1, true) ~= nil, title() .. " | " .. body())
  MOCK.onQuest[166] = true
  MOCK.objectives[166] = { { text = "Edwin VanCleef slain: 0/1", finished = false } }
  enter()
  check("T1c inside a dungeon with its quests: the checklist wins over the route", T:Mode() == "checklist"
    and title():find("The Deadmines - 0 of 1 ready", 1, true) ~= nil, title())
  T.frame._scripts.OnClick(T.frame)
  check("T4 checklist click opens the Dungeons tab on that dungeon", DQA.DungeonsPage:IsShown()
    and DQA.DungeonsPage.selected == 1581)
  MW:Hide()
  T.frame.close._scripts.OnClick(T.frame.close)
  check("T5 closing the checklist falls through to the route", DC.closed and T:Mode() == "route" and shown()
    and R.route == r, title())
  T.frame._scripts.OnClick(T.frame)
  check("T4b route click opens the Route tab", DQA.RoutePage:IsShown())
  MW:Hide()
  leave()
  check("T1d after leaving the route stays", R.route == r and T:Mode() == "route")

  -- T9: right-click / shift-click shows the current step on the map; closing the map puts the pin back
  do
    local saveMapFrame, saveOpen, saveShift, saveAuto = _G.WorldMapFrame, _G.OpenWorldMap, _G.IsShiftKeyDown, S.routeAutoPin
    local opened
    _G.WorldMapFrame = CreateFrame("Frame")
    _G.OpenWorldMap = function(mapID) opened = mapID; WorldMapFrame:Show() end
    DQA.Utils.mapHooked, DQA.Utils.pinMovedByMap = nil, nil
    S.routeAutoPin = true
    local step = r.steps[DQA.Planner:CurrentIndex(r)]
    T.frame._scripts.OnClick(T.frame, "RightButton")
    check("T9 right-click opens the map on the current step, not the window", opened == step.pos.mapID
      and not MW:IsShown(), tostring(opened))
    opened = nil
    _G.IsShiftKeyDown = function() return true end
    T.frame._scripts.OnClick(T.frame, "LeftButton")
    _G.IsShiftKeyDown = saveShift
    check("T9b shift-click does the same", opened == step.pos.mapID and not MW:IsShown())
    -- show another place on the map: the pin moves there, and back to the current step when the map closes
    DQA.Utils.ShowOnMap({ mapID = 1429, mapX = 0.1, mapY = 0.2 }, "Elsewhere")
    local moved = MOCK.waypoint
    WorldMapFrame:Hide()
    check("T9c closing the map puts the pin back on the current step", moved and moved.mapID == 1429
      and MOCK.waypoint and MOCK.waypoint.mapID == step.pos.mapID and MOCK.waypoint.x == step.pos.mapX,
      tostring(MOCK.waypoint and MOCK.waypoint.mapID))
    _G.WorldMapFrame, _G.OpenWorldMap, S.routeAutoPin = saveMapFrame, saveOpen, saveAuto
    DQA.Utils.mapHooked, DQA.Utils.pinMovedByMap = nil, nil
  end

  -- T2: many objectives: the checklist is not capped, the tracker grows to fit
  local many = {}
  for i = 1, 12 do many[i] = { text = "Thing " .. i .. ": 0/1", finished = false } end
  MOCK.objectives[166] = many
  enter()
  local _, lines = T:Lines()
  check("T2 checklist lists every line, no +N more", #lines >= 13 and lines[12]:find("Thing 12", 1, true) ~= nil
    and not table.concat(lines, "\n"):find("more", 1, true), lines[#lines])
  T:Refresh()
  local tall = T.frame:GetHeight()
  MOCK.objectives[166] = { many[1] }
  QT:Changed()
  check("T2b the tracker grows with its lines", tall > T.frame:GetHeight(), tostring(tall) .. " vs " .. T.frame:GetHeight())
  leave()
  MOCK.onQuest, MOCK.objectives = {}, {}
  QT:Changed()

  -- T7: the parent hides the tracker (Alt-Z): the route and the position stay
  S.trackerPos = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 10, y = -20 }
  T.frame:Hide()
  check("T7 hiding the tracker (Alt-Z) keeps the route and the position", R.route == r
    and S.trackerPos.x == 10 and T.frame._scripts.OnHide == nil)
  T.frame:Show()

  -- T6: dragging saves the position; reset clears it
  T.frame._scripts.OnDragStart(T.frame)
  T.frame._scripts.OnDragStop(T.frame)
  check("T6 dragging saves trackerPos", type(S.trackerPos) == "table" and S.trackerPos.point == "TOP"
    and S.trackerPos.y == -140)
  T.frame._scripts.OnClick(T.frame)
  check("T6b the click that ends a drag does not open the window", not MW:IsShown())
  T:ResetPosition()
  check("T6c reset clears the saved position", S.trackerPos == nil)

  -- T9: font settings
  local saveFont, saveSize = S.trackerFont, S.trackerFontSize
  check("T9 default font: the template's file, outlined, 13/15 pt", T.frame.body._font == "Fonts\\TEMPLATE.TTF"
    and T.frame.body._fontSize == 13 and T.frame.title._fontSize == 15 and T.frame.body._fontFlags == "OUTLINE",
    tostring(T.frame.body._font) .. " " .. tostring(T.frame.body._fontSize))
  DQA.Config:Set("trackerFont", "morpheus")
  DQA.Config:Set("trackerFontSize", 16)
  check("T9b a chosen font and size apply at once", T.frame.body._font == "Fonts\\MORPHEUS.TTF"
    and T.frame.title._font == "Fonts\\MORPHEUS.TTF" and T.frame.body._fontSize == 16
    and T.frame.title._fontSize == 18 and T.frame:IsShown())
  DQA.Config:Set("trackerFont", "default")
  check("T9c back to Default restores the template's font", T.frame.body._font == "Fonts\\TEMPLATE.TTF")
  S.trackerFont, S.trackerFontSize = "nope", 99
  check("T9d invalid settings fall back to the defaults", T.FontInfo(S.trackerFont).key == "default"
    and T:FontSizes() == 13)
  S.trackerFont, S.trackerFontSize = saveFont, saveSize
  T:ApplyFont()

  -- T8: every step done
  for _, s in ipairs(r.steps) do s.done = true end
  R:Refresh()
  check("T8 all steps done: Route complete", title() == "Route complete"
    and body():find("All " .. #r.steps .. " steps done", 1, true) ~= nil, title() .. " | " .. body())
  T.frame.close._scripts.OnClick(T.frame.close)
  check("T5b closing in route mode ends the route", R.route == nil and not shown())

  -- turn-in title
  MOCK.onQuest[166], MOCK.questComplete[166] = true, true
  QT:Changed()
  R:Open(1581, true)
  check("T3b turn-in title", title():find("^Turn in %- %d+ of %d+") ~= nil, title())
  R:End()
  MOCK.onQuest, MOCK.questComplete, MOCK.completed = {}, {}, {}
  MOCK.player, S.routeTurnIn, S.introSeen = savePlayer, saveTurnIn, saveIntro
  QT:Changed()
end

-- Now page: cards ----------------------------------------------------------------------------------------
do
  local NP, R, QT, PC, MW, S = DQA.NowPage, DQA.Route, DQA.QuestTracker, DQA.PartyCheck, DQA.MainWindow, DQA.settings
  local savePlayer, saveTurnIn, saveIntro = MOCK.player, S.routeTurnIn, S.introSeen
  S.routeTurnIn, S.introSeen = false, true
  MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.completed = {}, {}, {}, {}
  MOCK.party, MOCK.sent = {}, {}
  PC.results = {}
  R:End()
  QT:Changed()
  local function card(key)
    for _, c in ipairs(NP.Cards()) do if c.key == key then return c end end
  end

  -- N1 inside a dungeon with its quests
  MOCK.onQuest[166] = true
  MOCK.instance = { type = "party", id = 36 }; MOCK.Fire("ZONE_CHANGED_NEW_AREA")
  local c = card("inside")
  check("N1 inside card", c and c.text == "You are in The Deadmines - 0 of 1 quest ready" and c.button == "Show quests",
    c and c.text)
  if c then c.action() end
  check("N7 inside card button opens the Dungeons tab on the dungeon", DQA.DungeonsPage:IsShown()
    and DQA.DungeonsPage.selected == 1581)
  MW:Hide()
  MOCK.instance = nil; MOCK.Fire("ZONE_CHANGED_NEW_AREA")
  check("N1b outside: no inside card", card("inside") == nil)

  -- N2 ready to turn in, with another dungeon
  MOCK.questComplete[166] = true
  MOCK.onQuest[386], MOCK.questComplete[386] = true, true
  QT:Changed()
  c = card("turnin")
  check("N2 turn-in card with +N other dungeons", c and c.area ~= nil and c.text:find("ready to turn in", 1, true) ~= nil
    and c.text:find("+1 other dungeon", 1, true) ~= nil and c.button == "Turn in", c and c.text)
  if c then c.action() end
  check("N7b Turn in opens the turn-in route in the Route tab", R.route and R.route.turnIn and DQA.RoutePage:IsShown())
  check("N2b no turn-in card for the dungeon whose turn-in route is open", card("turnin") == nil
    or card("turnin").area ~= R.route.area)
  R:End(); MW:Hide()
  MOCK.onQuest, MOCK.questComplete = {}, {}
  QT:Changed()

  -- N3 route card
  R:Open(1581)
  c = card("route")
  check("N3 route card: stage and minutes", c and c.text:find("^Route: The Deadmines %- stage 1 of %d+, about %d+ min travel left") ~= nil,
    c and c.text)
  if c then c.action() end
  check("N3b Continue opens the Route tab", DQA.RoutePage:IsShown())

  -- N8 the visible page refreshes on route changes
  MW:Show("now")
  local function shownTitles()
    local t = {}
    for _, w in ipairs(NP.frame.cards) do if w:IsShown() then t[#t + 1] = w.title._text end end
    return table.concat(t, ",")
  end
  check("N8 visible page shows the route card", shownTitles():find("Current route", 1, true) ~= nil, shownTitles())
  R:End()
  check("N8b ending the route refreshes the visible page", shownTitles():find("Current route", 1, true) == nil, shownTitles())
  MOCK.party = { "Sam", "Alex" }
  MOCK.Fire("GROUP_ROSTER_UPDATE")
  check("N8c joining a group refreshes the visible page", shownTitles():find("Your group", 1, true) ~= nil, shownTitles())
  MW:Hide()

  -- N4 best dungeon: most to pick up, in range, not hidden, ties nearer
  local realSummary = QT.GetDungeonSummary
  local fake = {
    [1581] = { available = 3, inRange = true }, [717] = { available = 3, inRange = true },
    [1477] = { available = 9, inRange = false },
  }
  QT.GetDungeonSummary = function(self, area)
    local f = fake[area]
    if f then return { available = f.available, inRange = f.inRange, quests = {}, total = 0, completed = 0,
      accepted = 0, turnIn = 0, locked = 0 } end
    return { available = 0, inRange = false, quests = {}, total = 0, completed = 0, accepted = 0, turnIn = 0, locked = 0 }
  end
  local best = NP.BestDungeon()
  check("N4 best: tie broken by the nearer entrance (Deadmines from Westfall)", best == 1581, tostring(best))
  fake[717].available = 4
  check("N4b best: most quests to pick up; out of range ignored", NP.BestDungeon() == 717, tostring(NP.BestDungeon()))
  QT:SetDungeonHidden(717, true)
  check("N4c best: hidden dungeons are skipped", NP.BestDungeon() == 1581)
  QT:SetDungeonHidden(717, false)
  c = card("best")
  check("N4d best card: Plan route plus a Show link", c and c.button == "Plan route" and c.link == "Show"
    and c.text == "The Stockade - 4 quests to pick up", c and c.text)
  if c then c.linkAction() end
  check("N7c Show opens the Dungeons tab on it", DQA.DungeonsPage:IsShown() and DQA.DungeonsPage.selected == 717)
  MW:Hide()

  -- N5 group card for the best dungeon
  c = card("group")
  check("N5 group card: not checked yet", c and c.text == "Alex, Sam - not checked yet" or c and c.text == "Sam, Alex - not checked yet",
    c and c.text)
  MOCK.onQuest[386] = true
  PC.results[717] = { area = 717, nonce = "x", pending = false,
    players = { Sam = { codes = { [386] = "A" }, addon = true }, Alex = { codes = { [386] = "C" }, addon = true } } }
  c = card("group")
  check("N5b group card: result summary for the card's dungeon", c and c.text == "The Stockade: 1 can pick up quests you could share",
    c and c.text)
  if c then c.action() end
  check("N7d Check party opens the Party tab on that dungeon", DQA.PartyPage:IsShown() and DQA.PartyPage.area == 717)
  MW:Hide()
  QT.GetDungeonSummary = realSummary
  PC.results, MOCK.party, MOCK.onQuest = {}, {}, {}
  DQA.PartyPage.picked, DQA.PartyPage.area = nil, nil

  -- N10 a fully prepared dungeon (all quests in the log, nothing to pick up) gets a "Ready to run" card
  local prep = {
    [1581] = { available = 0, accepted = 2, turnIn = 0 }, [717] = { available = 0, accepted = 1, turnIn = 0 },
    [1477] = { available = 0, accepted = 1, turnIn = 1 },   -- everything ready to turn in: not "to run"
  }
  QT.GetDungeonSummary = function(self, area)
    local p = prep[area] or { available = 0, accepted = 0, turnIn = 0 }
    return { available = p.available, accepted = p.accepted, turnIn = p.turnIn, inRange = true, quests = {},
      total = p.accepted, completed = 0, locked = 0 }
  end
  c = card("prepared")
  check("N10 prepared card: most open quests first, +N others", c and c.area == 1581 and c.title == "Ready to run"
    and c.button == "Plan route" and c.text:find("The Deadmines - 2 quests in your log", 1, true) == 1
    and c.text:find("+1 other dungeon", 1, true) ~= nil, c and c.text)
  check("N10b no best card for a prepared dungeon", card("best") == nil)
  QT:SetDungeonHidden(1581, true)
  c = card("prepared")
  check("N10c hidden dungeons are skipped", c and c.area == 717, c and tostring(c.area))
  QT:SetDungeonHidden(1581, false)
  R:Open(1581)
  c = card("prepared")
  check("N10d not for the dungeon the route goes to", c == nil or c.area ~= 1581, c and tostring(c.area))
  R:End(); MW:Hide()
  QT.GetDungeonSummary = realSummary

  -- N6 nothing to show
  MOCK.player.level = 1
  QT:RefreshPlayer(); QT:Changed()
  local cards = NP.Cards()
  check("N6 nothing to do: one empty card", #cards == 1 and cards[1].key == "empty"
    and cards[1].title == "Nothing to do right now", cards[1] and cards[1].key)
  MOCK.player.level = 20
  QT:RefreshPlayer(); QT:Changed()

  -- N9 APIs missing: every page and the tracker still draw without errors
  local names = { "C_Map", "IsInInstance", "GetInstanceInfo", "C_ChatInfo", "SendAddonMessage", "IsInGroup", "IsInRaid",
    "GetNumGroupMembers", "UnitIsDeadOrGhost", "IsResting", "C_TaxiMap", "GetItemCount", "GetItemCooldown" }
  local saved = {}
  for _, n in ipairs(names) do saved[n] = _G[n]; _G[n] = nil end
  MOCK.Reset()
  local ok, err = pcall(function()
    for _, t in ipairs(MW.TABS) do MW:Show(t[1]) end
    R:Open(1581)
    DQA.Tracker:Refresh()
    MW:Show("now")
    R:End()
  end)
  for _, n in ipairs(names) do _G[n] = saved[n] end
  check("N9 missing APIs: no errors on any page or the tracker", ok and not table.concat(MOCK.chat, " "):find("Internal error", 1, true),
    tostring(err) .. " " .. table.concat(MOCK.chat, " | "))
  MW:Hide()
  MOCK.player, S.routeTurnIn, S.introSeen = savePlayer, saveTurnIn, saveIntro
  MOCK.onQuest, MOCK.questComplete, MOCK.completed = {}, {}, {}
  QT:RefreshPlayer(); QT:Changed()
end

-- Turn-in route: automatic on leaving a dungeon, Overview button, /dqa turnin -------------------------
do
  local UI, Planner, S, DC, QT = DQA.Route, DQA.Planner, DQA.settings, DQA.DungeonChecklist, DQA.QuestTracker
  local savePlayer = MOCK.player
  MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.completed = {}, {}, {}, { [155] = true }
  QT:Changed()
  local function reset() if UI.route then UI:End() end; DQA.MainWindow:Hide() end
  local function enter() MOCK.instance = { type = "party", id = 36 }; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
  local function leave() MOCK.instance = nil; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
  check("X0 turn-in option defaults to on", DQA.Config.DEFAULTS.routeTurnIn == true and S.routeTurnIn == true)

  reset()
  MOCK.onQuest[166], MOCK.questComplete[166] = true, true
  QT:Changed()
  enter(); leave()
  check("X1 leaving with a ready quest opens the turn-in route", UI.route ~= nil and UI.route.turnIn == true
    and UI.route.area == 1581 and DQA.Route:Title(UI.route) == "Turn in: The Deadmines")
  check("R9 the automatic turn-in route shows in the tracker, not in the window", DQA.Tracker.frame and DQA.Tracker.frame:IsShown()
    and not DQA.MainWindow:IsShown() and table.concat(MOCK.chat, " "):find("Turn-in route for The Deadmines started", 1, true) ~= nil)
  local hasHandin
  for _, s in ipairs(UI.route and UI.route.steps or {}) do if s.kind == "handin" and s.qid == 166 then hasHandin = true end end
  check("X1b the route turns in the dungeon quest", hasHandin)
  UI:Recalculate()
  local saveIntroX = S.introSeen
  S.introSeen = true
  DQA.RoutePage:Show()
  local RPf = DQA.RoutePage.frame
  check("X6 Recalculate keeps the turn-in mode", UI.route and UI.route.turnIn == true
    and RPf.title._text == "Turn in: The Deadmines", RPf.title._text)
  check("X6b other-dungeons checkbox disabled in turn-in mode", not RPf.others:IsEnabled())
  DQA.MainWindow:Hide()
  S.introSeen = saveIntroX

  -- no position right after leaving: opens on the first update with a position
  reset()
  enter()
  MOCK.player.mapID = nil
  leave()
  check("X2 no position yet: nothing opened, no error", UI.route == nil and not table.concat(MOCK.chat, " "):find("Internal error", 1, true))
  MOCK.player.mapID = 1436
  MOCK.Fire("QUEST_LOG_UPDATE")
  check("X2b opened on the first update with a position", UI.route ~= nil and UI.route.turnIn == true)

  reset()
  MOCK.questComplete[166] = nil
  QT:Changed()
  enter(); leave()
  check("X3 nothing ready: no turn-in route", UI.route == nil)
  -- a quest without objectives (deliver / talk to) is ready as soon as it is in the log
  local saveObjX = MOCK.objectives
  MOCK.objectives = { [166] = {} }
  check("X3c a quest without objectives is ready", QT:IsReadyForTurnIn(166) == true)
  MOCK.objectives = { [166] = { { text = "x", finished = false } } }
  check("X3d a quest with an open objective is not", QT:IsReadyForTurnIn(166) == false)
  MOCK.onQuest[166] = nil
  MOCK.objectives = { [166] = {} }
  check("X3e not in the log: not ready", QT:IsReadyForTurnIn(166) == false)
  MOCK.onQuest[166] = true
  MOCK.objectives = saveObjX
  MOCK.questComplete[166] = true
  S.routeTurnIn = false
  QT:Changed()
  enter(); leave()
  check("X3b option off: no turn-in route", UI.route == nil)
  S.routeTurnIn = true

  SlashCmdList.DUNGEONQUESTALERT("route stockade")
  local other = UI.route
  enter(); leave()
  check("X4 an active route for another dungeon is untouched", other ~= nil and UI.route == other and other.area == 717
    and not other.turnIn)
  reset()

  QT:SetDungeonHidden(1581, true)
  enter(); leave()
  check("X5 hidden dungeon: no automatic turn-in route", UI.route == nil)
  QT:SetDungeonHidden(1581, false)

  -- Overview button and slash command
  local OV = DQA.DungeonsPage
  OV:Show(1581)
  local b = OV.frame.turnInBtn
  check("X7 Overview Turn in button enabled with a ready quest", b ~= nil and b:IsEnabled())
  if b then b._scripts.OnClick(b) end
  check("X7b Turn in button opens the turn-in route", UI.route ~= nil and UI.route.turnIn == true)
  reset()
  MOCK.questComplete[166] = nil
  QT:Changed()
  OV:Refresh()
  check("X7c Turn in button disabled when nothing is ready", b ~= nil and not b:IsEnabled()
    and tostring(b.tooltipText):find("ready", 1, true) ~= nil, b and tostring(b.tooltipText))
  DQA.MainWindow:Hide()
  MOCK.Reset()
  SlashCmdList.DUNGEONQUESTALERT("turnin deadmines")
  check("X8 /dqa turnin with nothing ready explains", UI.route == nil
    and table.concat(MOCK.chat, " "):find("No quests of The Deadmines are ready to turn in", 1, true) ~= nil,
    table.concat(MOCK.chat, " "))
  MOCK.questComplete[166] = true
  QT:Changed()
  SlashCmdList.DUNGEONQUESTALERT("turnin deadmines")
  check("X8b /dqa turnin opens the turn-in route", UI.route ~= nil and UI.route.turnIn == true)
  reset()

  -- dead / ghost after a wipe: no turn-in route during the corpse run
  MOCK.dead = true
  enter(); leave()
  check("X9 released as a ghost: no turn-in route", UI.route == nil)
  MOCK.dead = false
  MOCK.Tick()
  check("X9b alive again outside: the scanner tick opens it", UI.route ~= nil and UI.route.turnIn == true)
  reset()

  -- standing at the entrance (between wings): wait until the player has walked away
  MOCK.player.x, MOCK.player.y = 0.426, 0.717   -- The Deadmines entrance in Westfall
  enter(); leave()
  check("X10 at the dungeon entrance: no turn-in route yet", UI.route == nil)
  MOCK.player.x, MOCK.player.y = 0.55, 0.45
  MOCK.Tick()
  check("X10b walked away: the scanner tick opens it", UI.route ~= nil and UI.route.turnIn == true)
  -- entering a dungeon (the next wing) ends an automatically opened turn-in route
  enter()
  check("X11 entering a dungeon ends an automatic turn-in route", UI.route == nil)
  leave()
  reset()
  -- a turn-in route opened by hand stays when entering a dungeon
  SlashCmdList.DUNGEONQUESTALERT("turnin deadmines")
  local manual = UI.route
  enter()
  check("X11b a turn-in route opened by hand is kept", manual ~= nil and UI.route == manual)
  MOCK.instance = nil
  reset()

  MOCK.player = savePlayer
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.instance, MOCK.completed = {}, {}, {}, nil, {}
  QT:Changed()
end

-- Party check: protocol, request / reply, partial info without the addon -----------------------------
do
  local PC, QT = DQA.PartyCheck, DQA.QuestTracker
  check("Y0 party check module loaded", PC ~= nil)
  if PC then
    local savePlayer = MOCK.player
    MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
    MOCK.onQuest, MOCK.questComplete, MOCK.completed = { [166] = true }, {}, { [155] = true }
    QT:Changed()
    local function fire(msg, sender) PC:OnAddonMessage("CHAT_MSG_ADDON", "DQAP", msg, "PARTY", sender) end

    -- Y1 encode / decode
    local msgs = PC:EncodeReply(1581, "n1", 20)
    local d = PC:Decode(msgs[1])
    check("Y1 reply round trip", #msgs == 1 and d and d.kind == "S" and d.area == 1581 and d.nonce == "n1"
      and d.part == 1 and d.parts == 1 and d.level == 20 and d.codes[166] == "Q", msgs[1])
    local r = PC:Decode("1|R|1581|abc")
    check("Y1b request decodes", r and r.kind == "R" and r.area == 1581 and r.nonce == "abc")

    -- Y8 not in a group
    MOCK.party, MOCK.sent = {}, {}
    local ok, err = PC:Request(1581)
    check("Y8 not in a group: no request", ok == false and err == "not in a group" and #MOCK.sent == 0)

    -- Y2 request
    MOCK.party = { "Sam", "Alex" }
    ok = PC:Request(1581)
    local res = PC.results[1581]
    local sent = MOCK.sent[1]
    check("Y2 request sent to the party", ok and sent and sent.prefix == "DQAP" and sent.channel == "PARTY"
      and sent.msg == "1|R|1581|" .. res.nonce and res.pending == true, sent and sent.msg)

    -- Y4 reply merged; Y7 realm suffix
    fire("1|S|1581|" .. res.nonce .. "|1/1|18|166A,214Q", "Sam-SomeRealm")
    local sam = res.players.Sam
    check("Y4/Y7 reply from Sam-Realm merged", sam and sam.addon == true and sam.level == 18 and sam.codes[166] == "A"
      and sam.codes[214] == "Q")

    -- Y5 malformed messages ignored
    local bad = { "1|S|1581", "2|S|1581|" .. res.nonce .. "|1/1|18|166C", "1|S|1581|" .. res.nonce .. "|1/1|18|999999C",
      "1|S|1581|" .. res.nonce .. "|1/1|18|166Z", "1|S|1581|" .. res.nonce .. "|x/y|18|166C",
      "1|S|717|" .. res.nonce .. "|1/1|18|166C", string.rep("9", 400), "", "1|R" }
    local allOk = true
    for _, m in ipairs(bad) do if not pcall(fire, m, "Alex") then allOk = false end end
    local alex = res.players.Alex
    check("Y5 malformed messages ignored without error", allOk and alex and alex.addon == false and next(alex.codes) == nil)

    -- Y6 non-member and stale nonce
    fire("1|S|1581|" .. res.nonce .. "|1/1|18|166C", "Stranger")
    fire("1|S|1581|oldnonce|1/1|18|166C", "Alex")
    check("Y6 non-member and stale nonce ignored", res.players.Stranger == nil and alex.addon == false)

    -- Y9 timeout: Alex has no addon -> partial info for quests in your log
    MOCK.unitQuests = { Alex = { [166] = true } }
    PC:Finish(1581, res.nonce)
    check("Y9 no addon: partial info from the game", res.pending == false and alex.addon == false
      and alex.codes[166] == "q" and alex.codes[214] == nil)
    MOCK.onQuest[214] = true
    PC:Finish(1581, res.nonce)
    check("Y9b quest in your log the member lacks -> not in their log", alex.codes[214] == "n")
    MOCK.onQuest[214] = nil

    -- Y11 hints
    local hints = table.concat(PC:Hints(1581), " / ")
    check("Y11 share hint", hints:find("Sam can pick up", 1, true) ~= nil and hints:find("share it", 1, true) ~= nil, hints)

    -- Y10 responder side
    MOCK.sent = {}
    fire("1|R|1581|zz", "Sam")
    local reply = MOCK.sent[1]
    local rd = reply and PC:Decode(reply.msg)
    check("Y10 request from a member is answered", rd and rd.kind == "S" and rd.nonce == "zz" and rd.codes[166] == "Q")
    fire("1|R|1581|zz2", "Sam")
    check("Y10b second request within 2 s is ignored", #MOCK.sent == 1)
    fire("1|R|1581|zz3", "Stranger")
    check("Y10c request from a non-member is ignored", #MOCK.sent == 1)

    -- Y3 chunking: a dungeon with 60 quests
    local saveQ = {}
    for i = 1, 60 do
      local qid = 900000 + i * 37
      saveQ[#saveQ + 1] = qid
      DQA.Data.quests[qid] = { n = "Fake " .. i, d = 4242, f = "A" }
    end
    DQA.Database.byDungeon[4242] = saveQ
    QT:Changed()
    local parts = PC:EncodeReply(4242, "abcdef", 60)
    local fits, merged = true, {}
    for _, m in ipairs(parts) do
      if #m > 250 then fits = false end
      local dd = PC:Decode(m)
      if dd then for q, c in pairs(dd.codes) do merged[q] = c end end
    end
    local count = 0
    for _ in pairs(merged) do count = count + 1 end
    check("Y3 long replies are split into parts of at most 250 bytes", #parts > 1 and fits and count == 60,
      #parts .. " parts, " .. count .. " quests")
    for _, qid in ipairs(saveQ) do DQA.Data.quests[qid] = nil end
    DQA.Database.byDungeon[4242] = nil

    -- Y12 a quick second check for another dungeon is still answered (rate limit per dungeon)
    PC.results, PC.lastRequest = {}, {}
    MOCK.party, MOCK.sent = { "Sam" }, {}
    fire("1|R|1581|aa", "Sam")
    fire("1|R|718|bb", "Sam")
    check("Y12 requests for two dungeons within 2 s are both answered", #MOCK.sent == 2, #MOCK.sent)
    -- Y12b the requester does not ask again for a dungeon while the answers are pending
    MOCK.sent = {}
    local ok1 = PC:Request(1581)
    local ok2, err2 = PC:Request(1581)
    check("Y12b second check while pending is refused", ok1 == true and ok2 == false and err2 == "pending"
      and #MOCK.sent == 1)
    -- Y13 secret values are ignored without an error
    local saveSecret = issecretvalue
    issecretvalue = function(v) return v == "SECRET" or v == "Sam-SecretRealm" end
    MOCK.sent, PC.lastRequest = {}, {}
    local okS = pcall(fire, "1|R|1581|cc", "Sam-SecretRealm")
    local okM = pcall(fire, "SECRET", "Sam")
    issecretvalue = saveSecret
    check("Y13 secret sender / message ignored", okS and okM and #MOCK.sent == 0)
    PC.results, PC.lastRequest = {}, {}

    -- Party page (grid) and /dqa party
    local PP, MW, S = DQA.PartyPage, DQA.MainWindow, DQA.settings
    local saveIntro = S.introSeen
    S.introSeen = true
    PC.results, PC.lastRequest = {}, {}
    MOCK.party, MOCK.sent, MOCK.unitQuests = { "Sam", "Alex" }, {}, { Alex = { [166] = true } }
    PP.picked, PP.area = nil, nil
    local function row(qid, grid)
      for _, r in ipairs((grid or PP.Cells(1581)).rows) do if r.qid == qid then return r end end
    end
    MW:Show("party", 1581)
    local f = PP.frame
    local g0 = PP.Cells(1581)
    check("P0 before a check: You plus members, members unknown", PP:IsShown() and g0.header[1] == "You"
      and g0.header[2] == "Alex" and g0.header[3] == "Sam" and row(166, g0) and row(166, g0).cells[1].word == "in log"
      and row(166, g0).cells[2].word == "?", table.concat(g0.header, ","))
    check("P4 Check party enabled in a group", f.checkBtn:IsEnabled())
    f.checkBtn._scripts.OnClick(f.checkBtn)
    local zres = PC.results[1581]
    check("P5a Check party sends a request", #MOCK.sent == 1 and zres ~= nil)
    local gp = PP.Cells(1581)
    check("P1a while asking: members without an answer show ...", row(166, gp).cells[2].word == "...")
    check("P4b Check party disabled while asking, with the reason", not f.checkBtn:IsEnabled()
      and tostring(f.checkBtn.tooltipText(f.checkBtn)):find("Still waiting", 1, true) ~= nil)
    if zres then
      fire("1|S|1581|" .. zres.nonce .. "|1/1|18|166A", "Sam")
      PC:Finish(1581, zres.nonce)
    end
    local g = PP.Cells(1581)
    local r166 = row(166, g)
    check("P1 grid cells: You in log, Alex has it (no addon), Sam can take", r166 and r166.cells[1].word == "in log"
      and r166.cells[2].word == "has it" and r166.cells[3].word == "can take"
      and g.header[2] == "Alex (no addon)" and g.header[3] == "Sam"
      and r166.cells[3].tip == "Sam: can pick up", r166 and r166.cells[3].tip)
    local hintShown = false
    for _, l in ipairs(f.labels) do
      if l._shown ~= false and (l._text or ""):find("share it", 1, true) then hintShown = true end
    end
    check("P1b share hint shown below the grid", hintShown)
    local saveF = QT.faction; QT.faction = "Horde"; QT:Changed()
    local gh = PP.Cells(1581)
    check("P1c quests nobody in the group can take are not listed", row(166, gh) ~= nil and #gh.rows == 1, #gh.rows)
    QT.faction = saveF; QT:Changed()

    -- raid: 4 columns + "+N more"
    PC.results = {}
    MOCK.party = { "Sam", "Alex", "Bo", "Cy", "Di", "Ed" }
    local gr = PP.Cells(1581)
    check("P2 more than 4 others: 4 member columns and +N more", #gr.header == 5 and gr.more == 2, #gr.header .. "/" .. gr.more)

    MOCK.party = {}
    MW:Refresh()
    check("P4c not in a group: empty state, Check party disabled", f.empty:IsShown() and not f.checkBtn:IsEnabled()
      and tostring(f.checkBtn.tooltipText(f.checkBtn)):find("Join a party", 1, true) ~= nil)

    -- default dungeon: route > Dungeons selection
    PP.picked = nil
    DQA.DungeonsPage.selected = 717
    PP:Refresh()
    check("P3 default dungeon: the Dungeons selection without a route", PP.area == 717, tostring(PP.area))
    DQA.Route:Open(1581)
    PP:Refresh()
    check("P3b default dungeon: the route's dungeon first", PP.area == 1581, tostring(PP.area))
    DQA.Route:End()
    PC.results, PC.lastRequest = {}, {}

    MOCK.party, MOCK.sent = { "Sam" }, {}
    MW:Show("party", 717)
    SlashCmdList.DUNGEONQUESTALERT("party deadmines")
    check("P5 /dqa party <dungeon> opens the Party tab and requests", #MOCK.sent == 1 and PP:IsShown()
      and PP.area == 1581 and MOCK.sent[1].msg:find("^1|R|1581|") ~= nil)
    MW:Hide()
    PP.picked, PP.area = nil, nil
    S.introSeen = saveIntro
    PC.results, PC.lastRequest = {}, {}

    MOCK.party, MOCK.sent, MOCK.unitQuests = {}, {}, {}
    MOCK.player = savePlayer
    MOCK.onQuest, MOCK.questComplete, MOCK.completed = {}, {}, {}
    QT:Changed()
  end
end

-- Main window shell ------------------------------------------------------------------------------------
do
  local MW, S = DQA.MainWindow, DQA.settings
  check("W0 main window module loaded", MW ~= nil)
  if MW then
    local saveTab, saveIntro = S.mainTab, S.introSeen
    -- a test page that counts builds and refreshes
    local probe = { builds = 0, refreshes = 0 }
    function probe:Build(parent) self.builds = self.builds + 1; self.built = parent end
    function probe:Refresh() self.refreshes = self.refreshes + 1 end
    local realRoute = MW.pages.route
    MW:AddPage("route", "Route", probe)
    S.mainTab, S.introSeen = nil, false
    DQA.Config:InitSavedVariables()
    MW:Show()
    local f = MW.frame
    local keys, titles = {}, {}
    for i, t in ipairs(MW.tabs) do keys[i] = t.key; titles[i] = t:GetText() end
    check("W1 window 'Dungeon Quests' with five tabs in order", f and f.TitleText:GetText() == "Dungeon Quests"
      and table.concat(keys, ",") == "now,dungeons,route,party,options"
      and table.concat(titles, ",") == "Now,Dungeons,Route,Party,Options", table.concat(keys, ","))
    check("W2 first open: Now tab and the intro", MW.current == "now" and MW.intro and MW.intro:IsShown())
    MW.intro.gotIt._scripts.OnClick(MW.intro.gotIt)
    check("W3 Got it hides the intro and remembers it", not MW.intro:IsShown() and S.introSeen == true)
    MW:Select("party")
    MW:Hide()
    MW:Show()
    check("W4 reopens on the last tab", MW.current == "party" and S.mainTab == "party" and f:IsShown()
      and not MW.intro:IsShown())
    -- W6: refreshing a hidden page does nothing; the visible one is built once and refreshed
    MW:Refresh("route")
    check("W6 refresh of a page that is not visible is skipped", probe.builds == 0 and probe.refreshes == 0)
    MW:Select("route")
    MW:Refresh("route")
    MW:Refresh()
    check("W6b visible page built once and refreshed", probe.builds == 1 and probe.refreshes >= 2)
    -- W5: closing the window keeps the route
    MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
    DQA.Route:Open(1581)
    local r = DQA.Route.route
    MW:Hide()
    check("W5 closing the main window keeps the route", r ~= nil and DQA.Route.route == r)
    check("W5b Escape closes it (UISpecialFrames)", (function()
      for _, n in ipairs(UISpecialFrames) do if n == "DungeonQuestAlertMain" then return true end end
    end)() == true)
    DQA.Route:End()
    -- W7: 2.x saved variables
    S.mainTab, S.trackerPos = nil, nil
    S.routeMiniPos = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 10, y = -20 }
    DQA.Config:InitSavedVariables()
    S = DQA.settings
    check("W7 upgrade: defaults filled, tracker position migrated", S.mainTab == "now" and S.introSeen ~= nil
      and S.trackerPos and S.trackerPos.x == 10 and S.trackerPos.point == "TOPLEFT")
    MW.pages.route = realRoute
    S.mainTab, S.introSeen = saveTab, saveIntro
  end
end

-- Dungeons page ----------------------------------------------------------------------------------------
do
  local MW, DP = DQA.MainWindow, DQA.DungeonsPage
  local saveIntro = DQA.settings.introSeen
  DQA.settings.introSeen = true
  check("D3 the old Overview module is gone", DQA.Overview == nil and DP ~= nil)
  MW:Show("dungeons", 1581)
  local f = DP.frame
  check("D0 Dungeons tab shows the selected dungeon", MW.current == "dungeons" and DP.selected == 1581
    and f.detailName:GetText() == "The Deadmines")
  check("D0b header buttons: Plan route, Turn in, ...", f.routeBtn:GetText() == "Plan route"
    and f.turnInBtn:GetText() == "Turn in" and f.moreBtn:GetText() == "...")
  f.moreBtn._scripts.OnClick(f.moreBtn)
  check("D1a ... opens the menu with Hide and Check party", f.menu:IsShown() and f.hideBtn:GetText() == "Hide"
    and f.partyBtn:GetText() == "Check party")
  f.partyBtn._scripts.OnClick(f.partyBtn)
  check("D1 menu Check party opens the Party tab", MW.current == "party" and not f.menu:IsShown())
  -- D2: the alert popup's Show button
  MW:Hide()
  DQA.settings.introSeen = saveIntro
end

-- Route page: stages ----------------------------------------------------------------------------------
do
  local RP, DB = DQA.RoutePage, DQA.Database
  local SW, WF = 1519, 40   -- Stormwind City, Westfall
  local function st(kind, area, done, text) return { kind = kind, area = area, done = done, text = text or kind } end
  local route = { area = 1581, steps = {
    st("pickup", SW, true, "Pick up A"),
    st("fly", WF, true, "Fly from Stormwind to Sentinel Hill"),
    st("pickup", WF, false, "Pick up B"),
    st("handin", WF, false, "Turn in C"),
    st("walk", WF, false, "Walk to Moonbrook"),
    st("enter", WF, false, "Enter The Deadmines"),
  }, blocked = {}, noPos = {}, unreachable = {}, warnings = {} }
  local stages = RP.Stages(route, 3)
  local function idx(s) return table.concat(s.steps, ",") end
  check("R1 stages split by zone", #stages == 3 and stages[1].title == DB:GetZoneName(SW)
    and stages[2].title == DB:GetZoneName(WF), #stages .. " " .. tostring(stages[1] and stages[1].title))
  check("R2 a flight closes its stage and is its last line", idx(stages[1]) == "1,2", idx(stages[1]))
  check("R3 the stage with the enter step is 'To the dungeon'", stages[3] and stages[3].title == "To the dungeon"
    and idx(stages[3]) == "5,6" or idx(stages[2]) == "3,4", stages[3] and idx(stages[3]))
  check("R4 done / current flags and summary", stages[1].done and not stages[1].current and stages[2].current
    and not stages[2].done and stages[1].summary:find("1 pick-up", 1, true) ~= nil
    and stages[1].summary:find("fly from Stormwind", 1, true) ~= nil, stages[1].summary)
  -- a walk into another zone closes the stage
  local r2 = { steps = { st("pickup", SW, false), st("walk", WF, false, "Walk to Westfall"), st("pickup", WF, false) } }
  local s2 = RP.Stages(r2, 1)
  check("R2b a walk into another zone closes the stage", #s2 == 2 and idx(s2[1]) == "1,2" and idx(s2[2]) == "3")

  -- page: header, folding, empty state, all done
  local MW, S = DQA.MainWindow, DQA.settings
  local saveIntro = S.introSeen
  S.introSeen = true
  DQA.Route:End()
  RP:Show()
  local f = RP.frame
  check("R7 no route: empty state with a way to the Dungeons tab", f.empty:IsShown() and f.goBtn:IsShown()
    and not f.title:IsShown() and f.empty:GetText():find("No route yet", 1, true) ~= nil)
  MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
  -- 92753 (Forever-only) done: its prerequisite chain is not in the data and would add a Notes section,
  -- whose lines stepLines() would count
  MOCK.onQuest, MOCK.questComplete, MOCK.completed = {}, {}, { [92753] = true }
  DQA.QuestTracker:Changed()
  DQA.Route:Open(1581)
  local r = DQA.Route.route
  local cur = DQA.Planner:CurrentIndex(r)
  check("R5 header: title, stage and step progress", f.title:GetText() == "Route: The Deadmines"
    and f.progress:GetText():find("^Stage %d+ of %d+") ~= nil
    and f.progress:GetText():find("Step " .. cur .. " of " .. #r.steps, 1, true) ~= nil, f.progress:GetText())
  local function stepLines()
    local n = 0
    for i = 1, f.stepList.n do if f.lines[i].stage == nil then n = n + 1 end end
    return n
  end
  local stageCount = #RP.Stages(r, cur)
  check("R4a every stage is open by default", stepLines() == #r.steps and f.foldAll:GetText() == "Collapse all",
    stepLines() .. "/" .. #r.steps .. " " .. tostring(f.foldAll:GetText()))
  f.foldAll._scripts.OnClick(f.foldAll)
  check("R4b Collapse all folds every stage but the current one", stageCount < 2 or (stepLines() < #r.steps
    and f.foldAll:GetText() == "Expand all"), stepLines() .. "/" .. #r.steps)
  local header
  for i = 1, f.stepList.n do
    local k = f.lines[i].stage
    if k and not RP.Stages(r, cur)[k].current then header = f.lines[i] break end
  end
  local before = f.stepList.n
  if header then header.onClick(header) end
  check("R4c clicking a folded stage header unfolds it", stageCount < 2 or f.stepList.n > before)
  f.foldAll._scripts.OnClick(f.foldAll)
  f.foldAll._scripts.OnClick(f.foldAll)
  check("R4d Expand all opens every stage again", stepLines() == #r.steps, stepLines() .. "/" .. #r.steps)
  -- flat list: no region headers, every step, no Collapse all button
  local saveGrouped = S.routeGrouped
  f.grouped:SetChecked(false)
  f.grouped._scripts.OnClick(f.grouped)
  local headers = 0
  for i = 1, f.stepList.n do if f.lines[i].stage then headers = headers + 1 end end
  check("R4f flat list: all steps, no region headers", S.routeGrouped == false and headers == 0
    and stepLines() == #r.steps and not f.foldAll:IsShown()
    and f.progress:GetText():find("^Stage") == nil, headers .. " " .. stepLines() .. "/" .. #r.steps)
  f.grouped:SetChecked(true)
  f.grouped._scripts.OnClick(f.grouped)
  check("R4g grouped again: region headers and Collapse all are back", S.routeGrouped == true
    and f.foldAll:IsShown() and f.lines[1].stage ~= nil)
  S.routeGrouped = saveGrouped
  -- the current step has a Show-on-map button next to its pin
  local mapBtn
  for i = 1, f.stepList.n do
    local l = f.lines[i]
    if l.map and l.map:IsShown() and l.map.entry then mapBtn = l.map break end
  end
  local saveOpen, opened = _G.OpenWorldMap, nil
  _G.OpenWorldMap = function(mapID) opened = mapID end
  if mapBtn then mapBtn._scripts.OnClick(mapBtn) end
  _G.OpenWorldMap = saveOpen
  check("R4e Show on map opens the world map on the step's zone", mapBtn ~= nil and opened == mapBtn.entry.mapID,
    tostring(opened))
  for _, s in ipairs(r.steps) do s.done = true end
  DQA.Route:Refresh()
  check("R8 every step done: 'All N steps done', no error", f.progress:GetText():find("All " .. #r.steps .. " steps done", 1, true) ~= nil,
    f.progress:GetText())
  DQA.Route:End()
  check("R6 End: the page shows the empty state again", f.empty:IsShown())
  MW:Hide()
  S.introSeen = saveIntro
end

-- Route controller without frames ---------------------------------------------------------------------
do
  local Route = DQA.Route
  check("RC0 route controller module loaded", Route ~= nil and Route.OnChange ~= nil)
  if Route then
    local saveP = MOCK.player
    MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
    MOCK.onQuest, MOCK.questComplete, MOCK.completed = {}, {}, {}
    DQA.QuestTracker:Changed()
    local events = {}
    Route:OnChange(function(route, current, changed)
      events[#events + 1] = { route = route, current = current, changed = changed }
    end)
    local mwShown = DQA.MainWindow:IsShown()
    local ok = Route:Open(1581)
    local e1 = events[#events]
    check("RC1 OnChange fires on Open with the route", ok and e1 and e1.route == Route.route and e1.changed == true)
    local n = #events
    Route:Refresh()
    check("RC1b OnChange fires on progress refresh", #events == n + 1 and events[#events].changed == false)
    Route:End()
    check("RC1c OnChange fires on End with nil", events[#events].route == nil and Route.route == nil
      and DQA.Planner.active == nil)
    check("RC2 Open / End work without creating a window", DQA.MainWindow:IsShown() == mwShown)
    table.remove(Route.listeners)

    -- RP: the open route survives /reload (per character) and is re-planned after login
    local C = DQA.charDB
    Route:Open(1581)
    check("RP1 opening a route saves it per character", C.route and C.route.area == 1581 and not C.route.turnIn)
    -- /reload: the in-memory route is gone, the saved one stays
    Route.route, Route.area, DQA.Planner.active = nil, nil, nil
    Route:OnLogin()
    MOCK.instance = { type = "party", id = 36 }
    MOCK.Tick()
    check("RP2 inside an instance: restore waits", Route.route == nil and Route.pendingRestore ~= nil)
    MOCK.instance = nil
    local chatBefore = #MOCK.chat
    MOCK.Tick()
    check("RP3 outside: the route is planned again from here", Route.route ~= nil and Route.route.area == 1581
      and Route.pendingRestore == nil and table.concat(MOCK.chat, " ", chatBefore + 1):find("Route restored", 1, true) ~= nil,
      table.concat(MOCK.chat, " | ", chatBefore + 1))
    Route:End()
    check("RP4 End forgets the saved route", C.route == nil)
    Route:OnLogin()
    check("RP5 nothing saved: nothing to restore", Route.pendingRestore == nil)
    -- an automatic turn-in route is dropped when the player logs in inside a dungeon
    C.route = { area = 1581, turnIn = true, auto = true }
    Route:OnLogin()
    MOCK.instance = { type = "party", id = 36 }
    MOCK.Tick()
    check("RP6 auto turn-in route + inside a dungeon: dropped", Route.route == nil and Route.pendingRestore == nil
      and C.route == nil)
    MOCK.instance = nil
    C.route = { area = 999999 }
    Route:OnLogin()
    check("RP7 unknown dungeon in the save: ignored and cleared", Route.pendingRestore == nil and C.route == nil)

    -- JM: teleported / hearthed off the route -> planned again from the new position
    do
      local home = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
      MOCK.player = home
      Route:Open(1581)
      MOCK.Tick()
      local before = Route.route
      MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.56, y = 0.45 }
      MOCK.Tick()
      check("JM1 walking: no re-plan", Route.route == before)
      MOCK.instance = { type = "party", id = 36 }
      MOCK.Tick()
      MOCK.instance = nil
      check("JM2 no position (instance): no re-plan", Route.route == before)
      -- onto an open step of the route (a boat arriving): progress, no re-plan
      local target
      for _, st in ipairs(Route.route.steps) do
        if not st.done and st.pos and st.pos.mapID and (st.pos.continent ~= 0 or st.pos.mapID ~= 1436
            or math.abs(st.pos.mapX - 0.56) > 0.2) then target = st break end
      end
      if target then
        MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = target.pos.mapID,
          x = target.pos.mapX, y = target.pos.mapY }
        MOCK.Tick()
        check("JM3 landing on a route step: no re-plan", Route.route == before)
      end
      -- far away, off the route: re-planned from there, with a chat line
      local chatBefore = #MOCK.chat
      MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1433, x = 0.5, y = 0.5 }
      MOCK.Tick()
      check("JM4 teleported off the route: re-planned", Route.route ~= nil and Route.route ~= before
        and table.concat(MOCK.chat, " ", chatBefore + 1):find("Route updated from your new position", 1, true) ~= nil,
        table.concat(MOCK.chat, " | ", chatBefore + 1))
      local after = Route.route
      MOCK.Tick()
      check("JM5 no second re-plan while standing there", Route.route == after)
      -- TX: a flight path landing re-plans the route (no position yet: waits a tick)
      MOCK.onTaxi = true
      MOCK.Tick()
      check("TX1 in flight: no re-plan", Route.route == after)
      MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1433, x = 0.52, y = 0.5 }
      MOCK.Tick()
      check("TX2 still flying (moving): no re-plan", Route.route == after)
      MOCK.onTaxi = nil
      local flying = MOCK.player
      MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = nil, x = 0, y = 0 }
      MOCK.Tick()
      check("TX3 landed without a position: waits", Route.route == after and Route.onTaxi == true)
      MOCK.player = flying
      local auto = Route.route.auto
      MOCK.Tick()
      check("TX4 landed: re-planned from the landing spot", Route.route ~= after and Route.onTaxi == nil
        and Route.route.auto == auto)
      local landed = Route.route
      MOCK.Tick()
      check("TX5 only once per flight", Route.route == landed)
      Route:End()
      MOCK.player = home
    end

    -- Skip a quest on the route; add another dungeon (3.1.0)
    local function stepOf(route, qid)
      for _, st in ipairs(route.steps) do if st.qid == qid then return st end end
    end
    check("SK0 no route: nothing to add to", Route:AddBlocked(717) ~= nil and not Route:AddDungeon(717)
      and not Route:Skip(123, true))
    Route:Open(1581)
    local qid
    for _, st in ipairs(Route.route.steps) do if st.kind == "pickup" and st.qid then qid = st.qid break end end
    check("SK1 the route has a quest step to skip", qid ~= nil)
    if qid then
      local chatBefore = #MOCK.chat
      check("SK2 Skip re-plans without the quest", Route:Skip(qid, true) and stepOf(Route.route, qid) == nil
        and Route.route.skipped[1] == qid and Route:IsSkipped(qid)
        and table.concat(MOCK.chat, " ", chatBefore + 1):find("Skipped", 1, true) ~= nil)
      check("SK3 the skip is saved with the route", C.route.skip and C.route.skip[1] == qid)
      Route:Recalculate()
      check("SK4 Recalculate keeps the skip", stepOf(Route.route, qid) == nil and Route:IsSkipped(qid))
      check("SK5 skipping twice does nothing", Route:Skip(qid, true) == false)
      -- Route page: Notes > Skipped, a click adds it back; a right-click on a step skips it
      local RP = DQA.RoutePage
      local saveIntro = DQA.settings.introSeen
      DQA.settings.introSeen = true
      RP:Show()
      RP.notesOpen = true
      RP:Refresh()
      local f, back = RP.frame, nil
      for i = 1, f.stepList.n do
        local l = f.lines[i]
        if l.onClick and l.tooltipText == "Click to add this quest back to the route." then back = l end
      end
      check("SK6 Notes lists the skipped quest", back ~= nil)
      if back then back._scripts.OnClick(back, "LeftButton") end
      check("SK7 clicking it puts the quest back", not Route:IsSkipped(qid) and stepOf(Route.route, qid) ~= nil
        and C.route.skip == nil)
      local line
      for i = 1, f.stepList.n do
        local l = f.lines[i]
        if l.onRightClick then line = l break end
      end
      local before = #Route.route.skipped
      if line then
        line._scripts.OnClick(line, "LeftButton")
        check("SK8 a left-click on a step does not skip", #Route.route.skipped == before)
        line._scripts.OnClick(line, "RightButton")
      end
      check("SK9 a right-click on a quest step skips its quest", line ~= nil and #Route.route.skipped == before + 1)
      DQA.MainWindow:Hide()
      DQA.settings.introSeen = saveIntro

      -- more dungeons
      check("AD1 the route's own dungeon cannot be added", Route:AddBlocked(1581) ~= nil and not Route:AddDungeon(1581))
      check("AD2 Add another dungeon", Route:AddDungeon(717) and Route:Includes(717) and Route.route.with[1] == 717
        and Route:Title(Route.route) == "Route: The Deadmines + The Stockade" and C.route.with[1] == 717,
        Route:Title(Route.route))
      local skippedNow = #Route.route.skipped
      check("AD3 adding a dungeon keeps the skips", skippedNow == before + 1)
      check("AD4 Tracker shows the short name", (DQA.Tracker:Lines() or ""):find("The Deadmines +1", 1, true) ~= nil,
        tostring(DQA.Tracker:Lines()))
      -- /reload keeps the added dungeon and the skips
      Route.route, Route.area, DQA.Planner.active = nil, nil, nil
      Route:OnLogin()
      MOCK.Tick()
      check("AD5 restored route keeps added dungeons and skips", Route.route ~= nil and Route:Includes(717)
        and #Route.route.skipped == skippedNow, Route.route and #Route.route.skipped)
      check("AD6 Remove the dungeon again", Route:RemoveDungeon(717) and not Route:Includes(717)
        and #Route.route.with == 0 and C.route.with == nil)
      Route:AddDungeon(717)
      Route:Open(1581)
      check("AD7 a new route starts without added dungeons or skips", #Route.with == 0 and next(Route.skip) == nil
        and #Route.route.skipped == 0)
      -- Dungeons tab "..." menu
      local OV = DQA.DungeonsPage
      DQA.settings.introSeen = true
      DQA.MainWindow:Show("dungeons")
      OV.selected = 717
      DQA.MainWindow:Refresh("dungeons")
      local ab = OV.frame.addBtn
      check("AD8 menu: Add to route is enabled for another dungeon", ab:GetText() == "Add to route" and ab:IsEnabled())
      ab._scripts.OnClick(ab)
      check("AD9 menu: Add to route adds it", Route:Includes(717) and OV.frame.addBtn:GetText() == "Remove from route")
      ab._scripts.OnClick(ab)
      check("AD10 menu: Remove from route removes it", not Route:Includes(717) and OV.frame.addBtn:GetText() == "Add to route")
      OV.selected = 1581
      DQA.MainWindow:Refresh("dungeons")
      check("AD11 menu: disabled for the route's own dungeon", not ab:IsEnabled())
      DQA.MainWindow:Hide()
      DQA.settings.introSeen = saveIntro
      -- /dqa route a, b
      SlashCmdList.DUNGEONQUESTALERT("route deadmines, stockade")
      check("AD12 /dqa route with a list", Route.route and Route.area == 1581 and Route:Includes(717))
      SlashCmdList.DUNGEONQUESTALERT("route deadmines, nonsense")
      check("AD13 /dqa route with an unknown name changes nothing", Route.area == 1581 and Route:Includes(717)
        and MOCK.chat[#MOCK.chat]:find("Unknown dungeon: nonsense", 1, true) ~= nil, MOCK.chat[#MOCK.chat])
      -- ignore a dungeon quest in the Dungeons tab: it leaves the route; click it in "Ignored" to bring it back
      Route:Open(1581)
      local target
      for _, st in ipairs(Route.route.steps) do
        local q = st.qid and DQA.Data.quests[st.qid]
        if st.kind == "pickup" and q and q.d == 1581 then target = st.qid break end
      end
      check("IG0 the route picks up a Deadmines quest", target ~= nil)
      if target then
        DQA.settings.introSeen = true
        DQA.MainWindow:Show("dungeons")
        OV.selected = 1581
        OV.collapsed.ignored = nil
        DQA.MainWindow:Refresh("dungeons")
        local function lineFor(tip)
          local dl = OV.frame.detailList
          for i = 1, dl.n do
            local l = dl.lines[i]
            if l.tooltipTitle == DQA.Database:GetQuestName(target) and (l.tooltipText or ""):find(tip, 1, true) then
              return l
            end
          end
        end
        local l = lineFor("Right-click to ignore")
        check("IG1 the quest line offers ignoring", l ~= nil)
        if l then l._scripts.OnClick(l, "RightButton") end
        check("IG2 right-click ignores it and it leaves the route", DQA.QuestTracker:IsIgnored(target)
          and stepOf(Route.route, target) == nil and #Route.route.skipped == 0)
        l = lineFor("Click to stop ignoring")
        check("IG3 the Ignored section lists it", l ~= nil)
        if l then l._scripts.OnClick(l, "LeftButton") end
        check("IG4 clicking it un-ignores it and it is back on the route", not DQA.QuestTracker:IsIgnored(target)
          and stepOf(Route.route, target) ~= nil)
        DQA.QuestTracker:SetIgnored(target, false)
        DQA.MainWindow:Hide()
        DQA.settings.introSeen = saveIntro
      end
      Route:End()
      check("AD14 End forgets added dungeons and skips", #Route.with == 0 and next(Route.skip) == nil and C.route == nil)
    end
    MOCK.player = saveP
    DQA.QuestTracker:Changed()
  end
end

-- AR: the alert popup knows when the giver is on the open route; Show on map button ------------------
do
  local A, R = DQA.AlertManager, DQA.Route
  R:Open(1581)
  local idx, step
  for i, s in ipairs(R.route and R.route.steps or {}) do
    local q = s.qid and DQA.Database:GetQuest(s.qid)
    if s.kind == "pickup" and not s.done and q and q.d then idx, step = i, s break end
  end
  check("AR0 the route has a pick-up step", step ~= nil)
  if step then
    A:HidePopup()
    A:ShowEntry({ kind = "npc", id = 234, quests = { step.qid }, key = "ar", distanceText = "near",
                  position = { mapID = 1436, x = 0, y = 0, mapX = 0.5, mapY = 0.5 } })
    local body = A.popup.body._text
    check("AR1 popup says it is on the route", body:find("On your route", 1, true) ~= nil, body)
    check("AR2 title and button follow the route", A.popup.title._text == "Dungeon quest on your route"
      and A.popup.route:GetText() == "Show route", A.popup.title._text)
    A.popup.route._scripts.OnClick(A.popup.route)
    check("AR3 Show route keeps the route and opens the Route tab", R.route ~= nil and R.area == 1581
      and DQA.MainWindow.current == "route" and not A.popup:IsShown(), tostring(R.area) .. " " .. tostring(DQA.MainWindow.current) .. " " .. tostring(A.popup:IsShown()))
    DQA.MainWindow:Hide()
    A:ShowEntry({ kind = "npc", id = 234, quests = { step.qid }, key = "ar" })
    R:End()
    check("AR4 route ended: back to Plan route", A.popup.route:GetText() == "Plan route"
      and A.popup.body._text:find("On your route", 1, true) == nil and A.popup.title._text == "Dungeon quest nearby")
    check("AR5 map button disabled without a position", A.popup.map:IsEnabled() == false)
    A:ShowEntry({ kind = "npc", id = 234, quests = { step.qid }, key = "ar",
                  position = { mapID = 1436, x = 0, y = 0, mapX = 0.5, mapY = 0.5 } })
    local opened
    local realOpen = OpenWorldMap
    OpenWorldMap = function(m) opened = m end
    A.popup.map._scripts.OnClick(A.popup.map)
    OpenWorldMap = realOpen
    check("AR6 Show on map opens the giver's map", A.popup.map:IsEnabled() ~= false and opened == 1436, tostring(opened))
    A:HidePopup()
  end
  R:End()
  -- AR7: no proximity alert for a quest the open route picks up
  R:Open(1581)
  step = nil
  for _, s in ipairs(R.route and R.route.steps or {}) do
    local q = s.qid and DQA.Database:GetQuest(s.qid)
    if s.kind == "pickup" and not s.done and q and q.d and s.pos and DQA.QuestTracker:IsAlertable(s.qid) then
      step = s break
    end
  end
  if step then
    local Sc, saveP = DQA.NPCScanner, MOCK.player
    local giverQuests = {}
    MOCK.player = { faction = saveP.faction, classID = saveP.classID, level = saveP.level,
                    mapID = step.pos.mapID, x = step.pos.mapX, y = step.pos.mapY }
    A:HidePopup()
    A.entries = {}
    A:ResetCooldowns()
    Sc:ResetRangeState()
    Sc:Tick()
    local alerted = false
    for _, e in ipairs(A.entries or {}) do
      for _, q in ipairs(e.quests) do if q == step.qid then alerted = true end end
    end
    check("AR7 giver of a route pick-up nearby: no alert for that quest", not alerted)
    R:End()
    A:HidePopup()
    A.entries = {}
    A:ResetCooldowns()
    Sc:ResetRangeState()
    Sc:Tick()
    for _, e in ipairs(A.entries or {}) do
      for _, q in ipairs(e.quests) do if q == step.qid then alerted = true end end
    end
    check("AR8 without the route the alert comes back", alerted, tostring(step.qid))
    A:HidePopup()
    MOCK.player = saveP
    Sc:ResetRangeState()
  else
    check("AR7 route pick-up step with a position", false)
  end
  R:End()
  -- AR9: target / mouseover alerts leave out route quests too (shared filter)
  local Sc = DQA.NPCScanner
  R:Open(1581)
  step = nil
  for _, s in ipairs(R.route and R.route.steps or {}) do
    if s.kind == "pickup" and not s.done and s.qid then step = s break end
  end
  if step then
    local left = Sc:OffRoute({ step.qid, 999999 })
    check("AR9 OffRoute drops the route's pick-up, keeps others", #left == 1 and left[1] == 999999)
  else
    check("AR9 route pick-up step", false)
  end
  R:End()
  check("AR10 without a route OffRoute keeps every quest", #Sc:OffRoute({ 1, 2 }) == 2)
end

-- "Dungeon done" popup (3.12.0): once per visit when the last checklist quest turns ready ---------------
do
  local DC, QT, S, DP, R = DQA.DungeonChecklist, DQA.QuestTracker, DQA.settings, DQA.DonePopup, DQA.Route
  local savePlayer, saveParty, saveSound, saveDone = MOCK.player, MOCK.party, S.sound, S.donePopup
  MOCK.player = { faction = "Alliance", classID = 1, level = 20, mapID = 1436, x = 0.55, y = 0.45 }
  MOCK.party = { "Mate" }
  S.sound = true
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.completed = {}, {}, {}, { [155] = true }
  local function enter() MOCK.instance = { type = "party", id = 36 }; MOCK.Fire("ZONE_CHANGED_NEW_AREA") end
  local function leave() MOCK.instance = nil; MOCK.Fire("ZONE_CHANGED_NEW_AREA"); if R.route then R:End() end end
  check("DD0 option defaults to on", DQA.Config.DEFAULTS.donePopup == true and S.donePopup == true)

  MOCK.onQuest[166] = true
  QT:Changed()
  enter()
  MOCK.sounds = {}
  check("DD0b not ready yet: no popup", not (DP and DP:IsShown()))
  MOCK.questComplete[166] = true
  MOCK.Fire("QUEST_LOG_UPDATE")
  check("DD1 last quest turns ready inside: popup + sound", DP and DP:IsShown() and #MOCK.sounds == 1, #MOCK.sounds)
  local lines = DP and DP:Lines() or {}
  check("DD2 title and first stop", (lines[1] or ""):find("Dungeon done - The Deadmines", 1, true) ~= nil
    and (lines[2] or ""):find("Turn-in starts: Turn in", 1, true) ~= nil, table.concat(lines, " | "))
  check("DD3 comparison marks the faster option", (lines[4] or ""):find("Walk out: ~", 1, true) ~= nil
    and (lines[4] or ""):find("Leave group: ~", 1, true) ~= nil and (lines[4] or ""):find("(faster)", 1, true) ~= nil,
    lines[4])
  local function trackerHas(text)
    local _, tl = DQA.Tracker:Lines()
    for _, l in ipairs(tl or {}) do if l:find(text, 1, true) then return true end end
    return false
  end
  local saveAdvice = DC.advice
  check("DD9 tracker: the advice says which way out", DC.advice and (DC.advice.best ~= "leave"
    or trackerHas("All done - leaving the group is ~")) and (DC.advice.best == "leave" or trackerHas("All done - walk out to turn in")))
  DC.advice = { first = saveAdvice.first, walk = 600, leave = 300, best = "leave" }
  check("DD9b tracker: leaving faster by 5 min", trackerHas("All done - leaving the group is ~5 min faster"))
  DC.advice = { first = saveAdvice.first, walk = 300 }
  check("DD9c tracker: only walk out known", trackerHas("All done - walk out to turn in"))
  DC.advice = nil
  check("DD9d tracker: no advice keeps the old line", trackerHas("All done - leave the dungeon to turn in"))
  DC.advice = saveAdvice
  MOCK.Fire("QUEST_LOG_UPDATE")
  check("DD4 another quest log update: no second sound", #MOCK.sounds == 1)
  leave()
  check("DD7 leaving the instance hides it", not DP:IsShown())

  MOCK.sounds = {}
  enter()
  check("DD5 entering with every quest ready: shown once on entry", DP:IsShown() and #MOCK.sounds == 1, #MOCK.sounds)
  DP:Hide()
  MOCK.Fire("QUEST_LOG_UPDATE")
  check("DD5b closed: not shown again on this visit", not DP:IsShown())
  leave()

  S.donePopup = false
  enter()
  check("DD8 option off: no popup", not DP:IsShown())
  leave()
  S.donePopup = true

  -- every ready quest is turned in to an NPC inside: nothing to plan, no popup
  MOCK.onQuest, MOCK.questComplete = {}, {}
  DQA.Data.steps[990300] = { n = "Inside Turn In", ins = 1581, e = { 990301 } }
  DQA.Data.npcs[990301] = { n = "Inner Keeper" }
  MOCK.onQuest[990300], MOCK.questComplete[990300] = true, true
  QT:Changed()
  enter()
  check("DD6 all ready quests turned in inside: no popup", not DP:IsShown())
  leave()
  DQA.Data.steps[990300], DQA.Data.npcs[990301] = nil, nil

  MOCK.player, MOCK.party, S.sound, S.donePopup = savePlayer, saveParty, saveSound, saveDone
  MOCK.onQuest, MOCK.questComplete, MOCK.objectives, MOCK.completed = {}, {}, {}, {}
  QT:Changed()
end

print(string.format("\nroute: %d passed, %d failed", results.pass, results.fail))
return results.fail
