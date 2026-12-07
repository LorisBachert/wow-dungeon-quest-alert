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
    { nodeID = 2, name = "Stormwind", state = Enum.FlightPathState.Reachable },
    { nodeID = 4, name = "Sentinel Hill", state = Enum.FlightPathState.Unreachable },
  }
  DQA.charDB.flights = {}
  MOCK.Fire("TAXIMAP_OPENED")
  local f = DQA.charDB.flights[0]
  check("R12 taxi map learning", f and f[2] == true and f[4] == nil, f and f[4])
  MOCK.taxiNodes = {}
end

print(string.format("\nroute: %d passed, %d failed", results.pass, results.fail))
return results.fail
