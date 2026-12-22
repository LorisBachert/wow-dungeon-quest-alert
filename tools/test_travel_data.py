"""Data checks for DungeonQuestAlert/Data/TravelData.lua (loaded with lupa, fake ns table).

usage: python -I tools/test_travel_data.py [path-to-dir-containing-lupa]
"""
import os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = os.path.join(os.path.dirname(HERE), 'DungeonQuestAlert', 'Data')
if len(sys.argv) > 1:
    sys.path.insert(0, sys.argv[1])
try:
    import lupa.lua54 as lupa_mod  # noqa: E402
except ImportError:
    # Windows application control may block one of lupa's runtime DLLs: take the closest one that loads
    try:
        import lupa.lua53 as lupa_mod  # noqa: E402
    except ImportError:
        import lupa.lua51 as lupa_mod  # noqa: E402  (WoW's own Lua version)

lua = lupa_mod.LuaRuntime(unpack_returned_tuples=True)
lua.execute('if _VERSION == "Lua 5.1" then load = loadstring; table.unpack = table.unpack or unpack end')
loader = lua.eval('function(src, name, ns) local f = assert(load(src, "@" .. name)); f("DungeonQuestAlert", ns) end')
ns = lua.table()
for f in ('QuestData.lua', 'TravelData.lua'):
    path = os.path.join(ADDON, f)
    if not os.path.exists(path):
        print('FAIL: missing', path)
        sys.exit(1)
    loader(open(path, encoding='utf-8').read(), f, ns)
D, T = ns.Data, ns.TravelData

fails = []


def check(cond, msg):
    if not cond:
        fails.append(msg)


def items(t):
    return list(t.items())


flights = {int(k): v for k, v in items(T.flights)}
links = [(int(v[1]), int(v[2])) for _, v in items(T.links)]
transports = [v for _, v in items(T.transports)]
entrances = {int(k): v for k, v in items(T.entrances)}
dungeons = {int(k) for k, _ in items(D.dungeons)}
zones = {int(k) for k, _ in items(D.zones)} | {int(k) for k, _ in items(T.zones)}
byname = {v.n: k for k, v in flights.items()}

check(len(dungeons) == 35, 'D.dungeons should have 35 entries (15 Classic + 11 wings + 9 Forever)')
for a, b in links:
    check(a in flights, 'link endpoint %s not in flights' % a)
    check(b in flights, 'link endpoint %s not in flights' % b)
    check(a != b, 'self link %s' % a)
check(len(links) == len({tuple(sorted(l)) for l in links}), 'duplicate links')
check(set(entrances) == dungeons, 'entrances must be exactly the dungeon areas')
for k, e in entrances.items():
    check(int(e[1]) in zones, 'entrance %s area %s unknown' % (k, e[1]))
    check(0 < e[2] <= 100 and 0 < e[3] <= 100, 'entrance %s coords' % k)
for k, v in flights.items():
    check(v.f in ('A', 'H', 'N'), 'flight %s faction' % k)
    check(int(v.a) in zones, 'flight %s area %s unknown' % (k, v.a))
    check(0 < v.x <= 100 and 0 < v.y <= 100, 'flight %s coords' % k)
for t in transports:
    check(t.k in ('boat', 'zeppelin', 'tram'), 'transport kind %s' % t.k)
    check(t.f in ('A', 'H', 'N'), 'transport faction %s' % t.f)
    check(t.cost > 0, 'transport cost')
    check(t.oneway in (None, True), 'transport oneway must be true or absent')
    for end in (t.a, t.b):
        check(int(end[1]) in zones, 'transport area %s unknown' % end[1])
        check(isinstance(end[4], str), 'transport end name')
for e in items(T.inns):
    e = e[1]
    check(int(e.a) in zones, 'inn area %s unknown' % e.a)
    check(int(e.sub) > 0, 'inn sub')
check(len(items(T.inns)) >= 30, 'too few inns')
teleports = {int(k): v for k, v in items(T.teleports)}
check(set(teleports) == {3561, 3562, 3563, 3565, 3566, 3567}, 'mage teleports: the six capital spells')
for k, v in teleports.items():
    check(v.f in ('A', 'H'), 'teleport %s faction' % k)
    check(int(v.a) in zones, 'teleport %s area %s unknown' % (k, v.a))
    check(0 < v.x <= 100 and 0 < v.y <= 100, 'teleport %s coords' % k)
    check(isinstance(v.n, str), 'teleport %s name' % k)

# Forever additions (spec 1b)
for name in ("Farholde Keep, Riverglades", "Rog'mar, Riverglades", 'Tainted Foothills, Mount Hyjal',
             'Summit of Eternity, Mount Hyjal'):
    check(name in byname, 'missing flight ' + name)
linkset = {frozenset(l) for l in links}


def linked(n1, n2):
    return n1 in byname and n2 in byname and frozenset((byname[n1], byname[n2])) in linkset


check(linked('Summit of Eternity, Mount Hyjal', 'Tainted Foothills, Mount Hyjal'), 'Summit-Tainted link')
check(linked("Farholde Keep, Riverglades", 'Lakeshire, Redridge'), 'Farholde-Lakeshire link')
check(linked("Rog'mar, Riverglades", 'Stonard, Swamp of Sorrows'), "Rog'mar-Stonard link")


def has_transport(n1, n2):
    for t in transports:
        if {t.a[4], t.b[4]} == {n1, n2}:
            return t
    return None


for n1, n2 in (('Stormwind Harbor', 'Auberdine'), ('Menethil Harbor', 'Southshore'), ('Southshore', 'Auberdine'),
               ('Steamwheedle Port', 'Powderfuse Port'), ('Valanaar', 'Skywatcher Plateau')):
    check(has_transport(n1, n2) is not None, 'missing transport %s <-> %s' % (n1, n2))
dal = has_transport('Dalaran', 'Valanaar')
check(dal is not None and dal.off is True, 'Dalaran <-> Valanaar must exist with off = true')
val = has_transport('Valanaar', 'Skywatcher Plateau')
check(val is not None and val.off is True, 'Valanaar <-> Skywatcher is off until Valanaar coords are sourced')
others = [t for t in transports if t is not dal and t is not val and t.off]
check(not others, 'only the two Valanaar transports may be off')

# per faction (+ neutral) the flight graph must form exactly two components: Eastern Kingdoms and Kalimdor
# (continents are only joined by transports); Hyjal nodes must sit in the Kalimdor component, Riverglades in EK
comp_of = {}
for fac in ('A', 'H'):
    ok = {k for k, v in flights.items() if v.f in (fac, 'N') and not v.off}
    adj = {k: set() for k in ok}
    for a, b in links:
        if a in ok and b in ok:
            adj[a].add(b); adj[b].add(a)
    comps, seen = [], set()
    for s0 in sorted(ok):
        if s0 in seen:
            continue
        c, stack = {s0}, [s0]
        while stack:
            for n in adj[stack.pop()]:
                if n not in c:
                    c.add(n); stack.append(n)
        seen |= c
        comps.append(c)
    check(len(comps) == 2, 'flight graph for %s has %d components, expected 2: %s' % (fac, len(comps), [sorted(c) for c in comps]))
    comp_of[fac] = comps
for c in comp_of['A']:
    check(not ({559, 3242} & c) or (52 in c and 26 in c), 'Hyjal nodes must be in the Kalimdor component')

# Zone crossings: both zones known, on one continent, and the point lies on (or at the edge of) both maps.
sys.path.insert(0, HERE)
from map_bounds import MAP_BOUNDS  # noqa: E402
zone_map = {int(k): int(v[2]) for k, v in items(D.zones)}
zone_map.update({int(k): int(v[2]) for k, v in items(T.zones)} if T.zones else {})
EDGE = 4   # percent of a map the point may lie outside it


def to_world(m, u, v):
    _, x0, y0, x1, y1 = MAP_BOUNDS[m]
    return x1 - v / 100 * (x1 - x0), y1 - u / 100 * (y1 - y0)


def to_map(m, wx, wy):
    _, x0, y0, x1, y1 = MAP_BOUNDS[m]
    return (y1 - wy) / (y1 - y0) * 100, (x1 - wx) / (x1 - x0) * 100


crossings = [v for _, v in items(T.crossings)] if T.crossings else []
check(len(crossings) >= 20, 'expected the Kalimdor crossings, found %d' % len(crossings))
pairs = set()
for c in crossings:
    a, b = int(c.a), int(c.b)
    tag = '%s (%s/%s)' % (c.n, a, b)
    check(a != b, 'crossing %s joins a zone with itself' % tag)
    check(a in zone_map and b in zone_map, 'crossing %s zone unknown' % tag)
    check(isinstance(c.n, str) and c.n, 'crossing %s needs a name' % tag)
    check(0 < c.x <= 100 and 0 < c.y <= 100, 'crossing %s coords' % tag)
    ma, mb = zone_map.get(a), zone_map.get(b)
    if ma in MAP_BOUNDS and mb in MAP_BOUNDS:
        check(MAP_BOUNDS[ma][0] == MAP_BOUNDS[mb][0], 'crossing %s spans two continents' % tag)
        if c.forever:
            continue   # Forever-only geography: zone b's Classic map does not reach the point
        u, v = to_map(mb, *to_world(ma, c.x, c.y))
        check(-EDGE <= u <= 100 + EDGE and -EDGE <= v <= 100 + EDGE,
              'crossing %s lies at %.1f, %.1f on the map of zone %s (off that map)' % (tag, u, v, b))
    pairs.add(tuple(sorted((a, b))))
# every Kalimdor zone with crossings reaches the others on foot, except the Teldrassil island
adj = {}
for a, b in pairs:
    adj.setdefault(a, set()).add(b); adj.setdefault(b, set()).add(a)
seen, comps = set(), []
for z in adj:
    if z in seen:
        continue
    comp, todo = set(), [z]
    while todo:
        n = todo.pop()
        if n in comp:
            continue
        comp.add(n); todo.extend(adj[n] - comp)
    seen |= comp; comps.append(comp)
check(len(comps) == 2 and {141, 1657} in comps, 'crossing zones should form the mainland and Teldrassil: %s'
      % [sorted(c) for c in comps])

# Dungeon exits (3.12.0): walk-out time per dungeon, graveyard spots, leave-group delay.
walk_out = {int(k): v for k, v in items(T.walkOut)} if T.walkOut else {}
graveyards = {int(k): v for k, v in items(T.graveyards)} if T.graveyards else {}
check(set(walk_out) == dungeons, 'walkOut must be exactly the dungeon areas')
for k, s in walk_out.items():
    check(0 < s <= 900, 'walkOut %s seconds' % k)
check(len(graveyards) > 0 and set(graveyards) <= dungeons, 'graveyards missing or for an unknown dungeon')
for k, g in graveyards.items():
    check(int(g[1]) in zones, 'graveyard %s area %s unknown' % (k, g[1]))
    check(0 < g[2] <= 100 and 0 < g[3] <= 100, 'graveyard %s coords' % k)
    mg, me = zone_map.get(int(g[1])), zone_map.get(int(entrances[k][1])) if k in entrances else None
    if mg in MAP_BOUNDS and me in MAP_BOUNDS:
        check(MAP_BOUNDS[mg][0] == MAP_BOUNDS[me][0], 'graveyard %s on another continent than its entrance' % k)
check(T.LEAVE_DELAY == 60, 'LEAVE_DELAY must be 60')

if fails:
    for f in fails:
        print('FAIL:', f)
    sys.exit(1)
print('travel data ok: %d flights, %d links, %d transports, %d inns, %d entrances' % (
    len(flights), len(links), len(transports), len(items(T.inns)), len(entrances)))
