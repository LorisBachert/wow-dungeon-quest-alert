"""Build DungeonQuestAlert's QuestData.lua from pfQuest's vanilla database (MIT, (c) Shagu)
plus the hand-maintained WoW: Forever quests of forever_extras.py.

usage: python -I build.py <pf.pickle> <output QuestData.lua> <output ChainData.lua> [report]
"""
import sys, os, pickle
from collections import Counter, defaultdict
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from classify import classify, lst
from curation import INS as CURATION_INS
from curation import CURATED, CURATED_IDS, EXCLUDE, ZONE_MAPS, UNIT_DUNGEON, SPAWN_ZONE
from curation import NOT_DUNGEON, CLASS, SKILL, FACTION, PRE, WINGS, WING_NAMES, WING_OF
from spawns import merge_projections
from chains import collect_steps, quest_faction, effective_faction_fn, race_mask
import forever_extras

DUNGEON_AREA = {
    "Ragefire Chasm": 2437, "Wailing Caverns": 718, "The Deadmines": 1581, "Shadowfang Keep": 209,
    "Blackfathom Deeps": 719, "The Stockade": 717, "Gnomeregan": 721, "Razorfen Kraul": 491,
    "Scarlet Monastery": 796, "Razorfen Downs": 722, "Uldaman": 1337, "Zul'Farrak": 1176,
    "Maraudon": 2100, "Sunken Temple": 1477, "Blackrock Depths": 1584, "Blackrock Spire": 1583,
    "Dire Maul": 2557, "Stratholme": 2017, "Scholomance": 2057,
    # Forever-only dungeons (AreaTable IDs from wago.tools, build 1.60.1.71346; quests in forever_extras.py)
    "The Hall of Thanes": 16919, "Ruins of Lordaeron": 16611, "Excavation Site: Wetlands": 16732,
    "City of Dalaran": 16544, "Krol'dok Stronghold": 16842, "The Drowned City": 16550, "Alcaz Prison": 16620,
    "Blackmaw Hold": 16554, "The Shaper's Terrace": 16667,
}

# 3.14.0: one dungeon per wing (curation.WINGS): area 900000 + base area * 10 + wing number.
WING_AREA = {}   # (dungeon, wing) -> wing area
WING_BASE = {}   # wing area -> (base area, wing, enUS name)
for _dn, _wings in WINGS.items():
    for _i, _w in enumerate(_wings, 1):
        _a = 900000 + DUNGEON_AREA[_dn] * 10 + _i
        WING_AREA[(_dn, _w)] = _a
        WING_BASE[_a] = (DUNGEON_AREA[_dn], _w, WING_NAMES.get((_dn, _w), '%s: %s' % (_dn, _w)))
SPLIT = {DUNGEON_AREA[dn]: dn for dn in WINGS}


def lua_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def main():
    d = forever_extras.apply(pickle.load(open(sys.argv[1], 'rb')))
    report = len(sys.argv) > 4
    Q = d[('quests', 'data')]; QN = d[('quests', 'enUS')]
    U = d[('units', 'data')]; UN = d[('units', 'enUS')]
    O = d[('objects', 'data')]; ON = d[('objects', 'enUS')]
    IN = d.get(('items', 'enUS')) or {}
    if not IN:
        print('WARNING: no item names (re-run fetch_pfquest.py: it now downloads db/enUS/items.lua)')
    ZN = d[('zones', 'enUS')]

    chosen, origin = {}, {}
    auto, _ = classify(d)
    for qid, dn in auto.items():
        chosen[qid] = dn; origin[qid] = 'auto'

    # Curated: match title + start NPC name
    by_title = defaultdict(list)
    for qid, t in QN.items():
        by_title[t.get('T')].append(qid)
    misses = []
    for title, giver, dn in CURATED:
        matches = [qid for qid in by_title.get(title, [])
                   if giver in [UN.get(u) for u in lst((Q.get(qid, {}).get('start') or {}).get('U'))]]
        if len(matches) > 1:
            # Quest chains often reuse one title for several steps (e.g. "The Defias Brotherhood").
            # Keep the step already detected as a dungeon quest, otherwise the highest-level step.
            auto_hits = [qid for qid in matches if origin.get(qid) == 'auto']
            if auto_hits:
                matches = auto_hits
            else:
                matches = [max(matches, key=lambda qid: (Q[qid].get('lvl') or 0, qid))]
        for qid in matches:
            chosen[qid] = dn; origin[qid] = 'curated' if qid not in origin else 'both'
        found = bool(matches)
        if not found:
            misses.append((title, giver, [(q, [UN.get(u) for u in lst((Q.get(q, {}).get('start') or {}).get('U'))]) for q in by_title.get(title, [])]))
    for qid, dn in CURATED_IDS.items():
        if qid not in Q:
            raise SystemExit('CURATED_IDS: quest %d is not in the data' % qid)
        chosen[qid] = dn; origin[qid] = 'curated' if qid not in origin else 'both'
    # Forever extras whose giver is unknown (or inside) can't be matched by title + giver: listed by ID.
    for qid, dn in forever_extras.DUNGEON.items():
        chosen[qid] = dn; origin[qid] = 'forever'
    for qid in EXCLUDE | NOT_DUNGEON:
        chosen.pop(qid, None)

    npcs, objs, quests = {}, {}, {}
    warnings, changed = [], []
    eff = effective_faction_fn(Q, U, warnings)
    for qid, dn in chosen.items():
        q = Q[qid]
        start = q.get('start') or {}
        givers = lst(start.get('U'))
        gobjs = lst(start.get('O'))
        for u in givers:
            npcs[u] = U.get(u, {})
        for o in gobjs:
            objs[o] = O.get(o, {})
        fac = eff(qid)
        if fac != quest_faction(q, U):
            changed.append((qid, QN[qid]['T'], quest_faction(q, U), fac))
        quests[qid] = dict(
            name=QN[qid]['T'], dungeon=DUNGEON_AREA[dn], lvl=q.get('lvl'), min=q.get('min'),
            fac=fac, cls=CLASS.get(qid) or q.get('class') or 0, race=race_mask(q.get('race')), skill=SKILL.get(qid) or q.get('skill'),
            g=givers, o=gobjs,
            pre=lst(q.get('pre')), close=lst(q.get('close')))

    steps = collect_steps(d, {qid: DUNGEON_AREA[dn] for qid, dn in chosen.items()},
                          {u: DUNGEON_AREA[n] for u, n in UNIT_DUNGEON.items() if n in DUNGEON_AREA},
                          warnings)
    # Forever extras: keep prerequisites that are not in the data (earlier Forever chain steps), and set
    # `ins` for objectives inside an instance whose source is unknown.
    for qid, rec in forever_extras.QUESTS.items():
        st = steps.get(qid)
        if st is None:
            continue
        if rec.get('pre'):
            st['p'] = list(rec['pre'])
        if rec.get('op'):
            st['op'] = [tuple(p) for p in rec['op']]
        dn = forever_extras.INS.get(qid)
        if dn:
            st['ins'] = DUNGEON_AREA[dn]
            st.pop('t', None); st.pop('to', None)
    for qid, dn in CURATION_INS.items():
        st = steps.get(qid)
        if st is None:
            raise SystemExit('curation.INS: quest %d is not a step' % qid)
        st['ins'] = DUNGEON_AREA[dn]
        st.pop('t', None); st.pop('to', None)
    for qid, cls in CLASS.items():
        if qid in steps:
            steps[qid]['c'] = cls
    for qid, pre in PRE.items():
        if qid in quests:
            quests[qid]['pre'] = list(pre)
        if qid in steps:
            if pre:
                steps[qid]['p'] = list(pre)
            else:
                steps[qid].pop('p', None)
    for qid, f in FACTION.items():
        if qid in quests:
            quests[qid]['fac'] = f
        if qid in steps:
            steps[qid]['f'] = f
    for qid, sk in SKILL.items():
        if qid in steps:
            steps[qid]['sk'] = sk
    # wings: a split dungeon's quests and inside steps move to their wing (WING_OF; first wing = where listed)
    quest_wings, used_wing_of, no_wing = {}, set(), []
    def to_wing(qid, area):
        dn = SPLIT.get(area)
        if not dn:
            return area
        ws = WING_OF.get(qid)
        if not ws:
            no_wing.append((qid, Q[qid] and QN[qid]['T'], dn))
            return area
        used_wing_of.add(qid)
        areas = [WING_AREA[(dn, w)] for w in ws]
        if len(areas) > 1:
            quest_wings[qid] = areas
        return areas[0]
    for qid, q in quests.items():
        q['dungeon'] = to_wing(qid, q['dungeon'])
    for qid, st in steps.items():
        if 'ins' in st:
            st['ins'] = to_wing(qid, st['ins'])
    if no_wing:
        raise SystemExit('WING_OF: no wing for ' + '; '.join('%d %s (%s)' % x for x in sorted(no_wing)))
    stale = sorted(set(WING_OF) - used_wing_of)
    if stale:
        print('WARNING: WING_OF entries for quests that are neither dungeon quests nor inside steps:', stale)
    for st in steps.values():
        for key in ('g', 'gi', 'e', 't'):
            for u in st.get(key, []):
                npcs.setdefault(u, U.get(u, {}))
        for key in ('o', 'gio', 'eo', 'to'):
            for o in st.get(key, []):
                objs.setdefault(o, O.get(o, {}))

    # quest item droppers (lt): names only, no spawns (most are inside instances; the rest are not givers)
    loot_npcs, items = set(), {}
    for st in steps.values():
        for it, us, _ in st.get('lt', []):
            items[it] = IN.get(it) or '?'
            loot_npcs.update(u for u in us if u not in npcs)

    used_zones = Counter()

    merged = []

    def spawns(kind, gid, rec):
        pts, seen = [], set()
        for c in lst(rec.get('coords')):
            key = (c[3], round(c[1]), round(c[2]))
            if key in seen:
                continue
            seen.add(key)
            pts.append((c[3], c[1], c[2]))
        out = merge_projections((kind, gid), pts, merged)[:8]
        for z, _, _ in out:
            used_zones[z] += 1
        return out

    npc_sp = {nid: spawns('U', nid, npcs[nid]) for nid in npcs}
    obj_sp = {oid: spawns('O', oid, objs[oid]) for oid in objs}
    unused = sorted(k for k in SPAWN_ZONE if not any(m[0] == k for m in merged))
    if unused:
        print('WARNING: SPAWN_ZONE entries that merged nothing:', unused)

    L = []
    L.append('-- GENERATED FILE - do not edit by hand. Regenerate with tools/build.py.')
    L.append('-- Data source: pfQuest vanilla database (https://github.com/shagu/pfQuest),')
    L.append('-- MIT License, Copyright (c) 2017-2021 Eric Mauser (Shagu). See LICENSE-pfQuest.txt.')
    L.append('-- Plus WoW: Forever quests that pfQuest lacks, hand-maintained in tools/forever_extras.py.')
    L.append('-- Names are enUS fallbacks only; the addon matches by ID and shows client-localized names.')
    L.append('local _, ns = ...')
    L.append('local D = {}')
    L.append('ns.Data = D')
    L.append('')
    L.append('-- dungeon areaID -> enUS fallback name (localized at runtime via C_Map.GetAreaInfo)')
    L.append('--   (a dungeon with wings is listed once per wing, see D.wings)')
    L.append('D.dungeons = {')
    names = [(a, dn) for dn, a in DUNGEON_AREA.items() if a not in SPLIT] + \
            [(a, w[2]) for a, w in WING_BASE.items()]
    for a, dn in sorted(names):
        L.append('  [%d] = %s,' % (a, lua_str(dn)))
    L.append('}')
    L.append('')
    L.append('-- wing area -> { base dungeon areaID, enUS wing name, enUS dungeon name } (900000 + base * 10 + wing number)')
    L.append('D.wings = {')
    base_names = {a: dn for dn, a in DUNGEON_AREA.items()}
    for a in sorted(WING_BASE):
        b = WING_BASE[a][0]
        L.append('  [%d] = { %d, %s, %s },' % (a, b, lua_str(WING_BASE[a][1]), lua_str(base_names[b])))
    L.append('}')
    L.append('')
    L.append('-- quest id -> { wing areas } for quests with objectives in several wings (the first is its `d` / `ins`)')
    L.append('D.questWings = {')
    for qid in sorted(quest_wings):
        L.append('  [%d] = { %s },' % (qid, ', '.join(map(str, quest_wings[qid]))))
    L.append('}')
    L.append('')
    L.append('-- zone areaID -> { enUS fallback name, Classic-era uiMapID, modern uiMapID (0 = none) }')
    L.append('D.zones = {')
    # every known zone, not only those with spawns: TravelData (flights, boats, inns) needs them too
    for a in sorted(set(used_zones) | set(ZONE_MAPS)):
        if a not in ZONE_MAPS:
            print('WARNING: zone without map ids', a, ZN.get(a))
            continue
        n, c, m = ZONE_MAPS[a]
        L.append('  [%d] = { %s, %d, %d },' % (a, lua_str(n), c, m))
    L.append('}')
    L.append('')
    L.append('-- quest id -> { n = enUS name, d = dungeon areaID, l = level, m = min level,')
    L.append('--   f = "A"/"H"/"N", c = class mask, r = race mask (only when it leaves out races of a faction),')
    L.append('--   sk = required profession skill line, g = { giver NPC ids }, o = { giver object ids },')
    L.append('--   p = { prerequisite quest ids, any one required }, x = { mutually exclusive quest ids } }')
    L.append('D.quests = {')
    for qid in sorted(quests):
        q = quests[qid]
        parts = ['n = %s' % lua_str(q['name']), 'd = %d' % q['dungeon']]
        if q['lvl']: parts.append('l = %d' % q['lvl'])
        if q['min']: parts.append('m = %d' % q['min'])
        parts.append('f = "%s"' % q['fac'])
        if q['cls']: parts.append('c = %d' % q['cls'])
        if q['race']: parts.append('r = %d' % q['race'])
        if q['skill']: parts.append('sk = %d' % q['skill'])
        if q['g']: parts.append('g = { %s }' % ', '.join(map(str, q['g'])))
        if q['o']: parts.append('o = { %s }' % ', '.join(map(str, q['o'])))
        if q['pre']: parts.append('p = { %s }' % ', '.join(map(str, q['pre'])))
        if q['close']: parts.append('x = { %s }' % ', '.join(map(str, [c for c in q['close'] if c != qid])))
        L.append('  [%d] = { %s },' % (qid, ', '.join(parts)))
    L.append('}')
    L.append('')
    L.append('-- NPC id -> { n = enUS name, s = { { areaID, x, y }, ... } } (x/y in percent of the zone map;')
    L.append('--   quest item droppers without a giver role have no s)')
    L.append('D.npcs = {')
    for nid in sorted(npcs):
        sp = npc_sp[nid]
        sps = ', '.join('{ %d, %s, %s }' % (z, x, y) for z, x, y in sp)
        L.append('  [%d] = { n = %s, s = { %s } },' % (nid, lua_str(UN.get(nid, '?')), sps))
    for nid in sorted(loot_npcs):
        L.append('  [%d] = { n = %s },' % (nid, lua_str(UN.get(nid, '?'))))
    L.append('}')
    L.append('')
    L.append('-- quest item id -> enUS fallback name (items of objectives with a loot table, see Data.steps lt)')
    L.append('D.items = {')
    for it in sorted(items):
        L.append('  [%d] = %s,' % (it, lua_str(items[it])))
    L.append('}')
    L.append('')
    L.append('-- object id -> { n = enUS name, s = { { areaID, x, y }, ... } }')
    L.append('D.objects = {')
    for oid in sorted(objs):
        sp = obj_sp[oid]
        sps = ', '.join('{ %d, %s, %s }' % (z, x, y) for z, x, y in sp)
        L.append('  [%d] = { n = %s, s = { %s } },' % (oid, lua_str(ON.get(oid, '?')), sps))
    L.append('}')
    open(sys.argv[2], 'w', encoding='utf-8', newline='\n').write('\n'.join(L) + '\n')

    C = []
    C.append('-- GENERATED FILE - do not edit by hand. Regenerate with tools/build.py.')
    C.append('-- Data source: pfQuest vanilla database (https://github.com/shagu/pfQuest),')
    C.append('-- MIT License, Copyright (c) 2017-2021 Eric Mauser (Shagu). See LICENSE-pfQuest.txt.')
    C.append('-- Plus WoW: Forever quests that pfQuest lacks, hand-maintained in tools/forever_extras.py.')
    C.append('-- Quest chains leading to dungeon quests. NPC/object positions live in Data.npcs / Data.objects.')
    C.append('local _, ns = ...')
    C.append('local D = ns.Data')
    C.append('')
    C.append('-- quest id -> { n = enUS name, l = level, m = min level, f = "A"/"H"/"N", c = class mask,')
    C.append('--   r = race mask (only when it leaves out races of a faction), sk = required profession skill line,')
    C.append('--   g = { giver NPCs }, o = { giver objects }, gi/gio = { NPCs / objects that drop the starting item },')
    C.append('--   e = { end NPCs }, eo = { end objects }, p = { prerequisites, any one }, x = { exclusive quests },')
    C.append('--   t = { objective NPCs (item objectives resolved to droppers) }, to = { objective objects },')
    C.append('--   it = item id that starts the quest, lt = { { objective item, { likeliest dropper NPCs }, number of droppers } },')
    C.append('--   ins = dungeon areaID when all objectives are inside that instance, bc = quest this is a breadcrumb for,')
    C.append('--   op = { { areaID, x, y } } objective spots without an NPC or object (Forever extras) }')
    C.append('D.steps = {')

    def ids(v):
        return '{ %s }' % ', '.join(map(str, v))
    for qid in sorted(steps):
        st = steps[qid]
        parts = ['n = %s' % lua_str(st['n'])]
        for key in ('l', 'm'):
            if key in st: parts.append('%s = %d' % (key, st[key]))
        parts.append('f = "%s"' % st['f'])
        if 'c' in st: parts.append('c = %d' % st['c'])
        if 'r' in st: parts.append('r = %d' % st['r'])
        if 'sk' in st: parts.append('sk = %d' % st['sk'])
        for key in ('g', 'o', 'gi', 'gio', 'e', 'eo', 'p', 'x', 't', 'to'):
            if key in st: parts.append('%s = %s' % (key, ids(st[key])))
        if 'it' in st: parts.append('it = %d' % st['it'])
        if 'lt' in st:
            parts.append('lt = { %s }' % ', '.join('{ %d, %s, %d }' % (it, ids(us), n) for it, us, n in st['lt']))
        if 'ins' in st: parts.append('ins = %d' % st['ins'])
        if 'op' in st:
            parts.append('op = { %s }' % ', '.join('{ %d, %s, %s }' % p for p in st['op']))
        if 'bc' in st: parts.append('bc = %d' % st['bc'])
        C.append('  [%d] = { %s },' % (qid, ', '.join(parts)))
    C.append('}')
    open(sys.argv[3], 'w', encoding='utf-8', newline='\n').write('\n'.join(C) + '\n')

    nopos = 0
    for st in steps.values():
        pts = [(npc_sp, u) for k in ('g', 'gi', 'e', 't') for u in st.get(k, [])] + \
              [(obj_sp, o) for k in ('o', 'gio', 'eo', 'to') for o in st.get(k, [])]
        if not any(sp.get(i) for sp, i in pts):
            nopos += 1
    print('steps', len(steps), 'steps without any position', nopos, 'with ins flag',
          sum(1 for st in steps.values() if 'ins' in st))
    print('file sizes: QuestData %d bytes, ChainData %d bytes' %
          (os.path.getsize(sys.argv[2]), os.path.getsize(sys.argv[3])))

    for w in sorted(set(warnings)):
        print(w)
    changed_steps = sorted((qid, st['n']) for qid, st in steps.items()
                           if st['f'] != quest_faction(Q[qid], U))
    print('faction changed by prerequisite chain: %d dungeon quests, %d steps' % (len(changed), len(changed_steps)))
    if report:
        for qid, n, old, new in sorted(changed):
            print('  QUEST %5d %-40s %s -> %s' % (qid, n[:40], old, new))
        for qid, n in changed_steps:
            print('  STEP  %5d %-40s %s -> %s' % (qid, n[:40], quest_faction(Q[qid], U), steps[qid]['f']))
    print('quests', len(quests), 'npcs', len(npcs), 'objects', len(objs))
    print(Counter(chosen.values()))
    print('curated misses:', len(misses))
    for m in misses:
        print('  MISS', m)
    print('spawns merged across zone maps: %d' % len(merged))
    if report:
        for (kind, gid), area, zones in sorted(merged):
            name = (UN if kind == 'U' else ON).get(gid, '?')
            print('  MERGE %s %6d %-32s -> %-20s from %s' % (kind, gid, name[:32], ZONE_MAPS[area][0],
                  ', '.join(ZONE_MAPS[z][0] for z in zones)))
    print('zones used:', sorted((z, ZN.get(z), n) for z, n in used_zones.items()))
    if report:
        for qid in sorted(chosen, key=lambda q: (chosen[q], q)):
            q = quests[qid]
            print('%-18s %5d %-45s %-3s L%-3s %s %s' % (chosen[qid][:18], qid, q['name'][:45], q['fac'], q['lvl'],
                  origin[qid], ','.join(UN.get(g, '?') for g in q['g']) + ','.join(ON.get(o, '?') for o in q['o'])))


main()
