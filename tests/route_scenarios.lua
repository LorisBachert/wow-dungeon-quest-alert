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


-- Chains
do
  local Chains = DQA.Chains
  local AREA = 1584
  local function cctx(q, st, o)
    o = o or {}
    local done, active, ready = o.done or {}, o.active or {}, o.ready or {}
    return { quests = q, steps = st or {}, level = o.level or 60, faction = o.faction or "A", classID = o.classID,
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
  check("C8 faction filtered silently", #r.plans == 0 and #r.blocked == 0, order(r))

  r = Chains:Expand(AREA, cctx({ [3] = { n = "Three", d = AREA, p = { 2 } } },
    { [2] = { n = "Two" }, [9] = { n = "Crumb", bc = 3 } }))
  check("C9 breadcrumb listed", plan(r, 9) ~= nil and plan(r, 9).breadcrumbFor == 3 and order(r) == "2,9,3", order(r))
end

print(string.format("\nroute: %d passed, %d failed", results.pass, results.fail))
return results.fail
