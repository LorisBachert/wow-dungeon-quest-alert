"""Collect the quest chains that lead to dungeon quests (pfQuest data, MIT, (c) Shagu).

collect_steps(d, dungeon_qids) walks `pre` links backwards from every dungeon quest and returns
{qid: step} with everything the route planner needs: who gives/ends the quest, where its
objectives are (item objectives resolved to the creatures/objects that drop the item), and
whether the objectives exist only inside an instance.
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from classify import lst

ALLIANCE, HORDE = 77, 178
MAX_DROPPERS = 6      # item drop lists can hold hundreds of creatures; keep the likeliest few


def faction(race):
    if not race:
        return 'N'
    a, h = race & ALLIANCE, race & HORDE
    if a and not h:
        return 'A'
    if h and not a:
        return 'H'
    return 'N'


def race_mask(race):
    """The race mask (classic races, bits 1-8) when it leaves out a race of a faction it allows, else None.

    Faction-wide masks (77, 178, 255) are already covered by the faction field."""
    r = (race or 0) & 255
    if not r:
        return None
    if (r & ALLIANCE) not in (0, ALLIANCE) or (r & HORDE) not in (0, HORDE):
        return r
    return None


def quest_faction(q, U):
    """Race mask first; without one, the givers' faction (as pfQuest does)."""
    fac = faction(q.get('race'))
    givers = lst((q.get('start') or {}).get('U'))
    if fac == 'N' and givers:
        facs = {(U.get(u) or {}).get('fac', 'AH') for u in givers}
        if facs == {'A'}:
            fac = 'A'
        elif facs == {'H'}:
            fac = 'H'
    return fac


def effective_faction_fn(Q, U, warnings=None):
    """Returns eff(qid) -> 'A'/'H'/'N': the factions that can complete the quest's prerequisite chain.
    A quest with its own faction keeps it; a neutral quest takes the set of factions for which at least
    one prerequisite branch is completable (recursively, cycle-safe). Both -> 'N'. Neither (should not
    happen) -> 'N' plus an entry in `warnings`."""
    base, memo, result, warned = {}, {}, {}, set()

    def own(qid):
        if qid not in base:
            base[qid] = quest_faction(Q[qid], U)
        return base[qid]

    def can(qid, fac, visiting):
        key = (qid, fac)
        if key in memo:
            return memo[key]
        if own(qid) not in ('N', fac) or qid in visiting:
            return False
        visiting.add(qid)
        pres = [p for p in lst(Q[qid].get('pre')) if p in Q]
        ok = (not pres) or any(can(p, fac, visiting) for p in pres)
        visiting.discard(qid)
        if not visiting:
            memo[key] = ok
        return ok

    def eff(qid):
        if qid in result:
            return result[qid]
        f = own(qid)
        if f == 'N':
            a, h = can(qid, 'A', set()), can(qid, 'H', set())
            if a and not h:
                f = 'A'
            elif h and not a:
                f = 'H'
            elif not a and not h and warnings is not None and qid not in warned:
                warned.add(qid)
                warnings.append('WARNING: quest %d has prerequisites but neither faction can complete any branch' % qid)
        result[qid] = f
        return f
    return eff


def collect_steps(d, dungeon_qids, unit_dungeon=None, warnings=None):
    """dungeon_qids: dict {qid: dungeon areaID} (or any iterable of qids, owner unknown).
    unit_dungeon: optional {unit id: dungeon areaID} for instance-only creatures."""
    Q = d[('quests', 'data')]
    QN = d.get(('quests', 'enUS')) or {}
    U = d.get(('units', 'data')) or {}
    O = d.get(('objects', 'data')) or {}
    I = d.get(('items', 'data')) or {}
    unit_dungeon = unit_dungeon or {}
    eff = effective_faction_fn(Q, U, warnings)
    owners = dict(dungeon_qids) if isinstance(dungeon_qids, dict) else {q: None for q in dungeon_qids}

    # walk prerequisites backwards (any-one-of semantics: keep every branch)
    owner_of, todo = {}, list(owners)
    for q in owners:
        owner_of[q] = owners[q]
    seen = set(todo)
    while todo:
        qid = todo.pop()
        for p in lst((Q.get(qid) or {}).get('pre')):
            if p in Q and p not in seen:
                seen.add(p)
                owner_of[p] = owner_of.get(qid)
                todo.append(p)

    def has_pos(rec):
        return bool(rec and rec.get('coords'))

    def droppers(item):
        rec = I.get(item) or {}
        us = rec.get('U') or {}
        os_ = rec.get('O') or {}
        return us, os_

    def pick(rates, table):
        """Likeliest droppers that have a position (all of them when none has)."""
        ids = sorted(rates, key=lambda k: (-(rates[k] or 0), k))
        placed = [k for k in ids if has_pos(table.get(k))]
        return (placed or ids)[:MAX_DROPPERS]

    next_of = {}
    for qid, q in Q.items():
        n = q.get('next')
        if n:
            next_of.setdefault(n, []).append(qid)

    steps = {}
    for qid in sorted(seen):
        q = Q[qid]
        start, end, obj = q.get('start') or {}, q.get('end') or {}, q.get('obj') or {}
        s = {'n': (QN.get(qid) or {}).get('T') or '?'}
        if q.get('lvl'): s['l'] = q['lvl']
        if q.get('min'): s['m'] = q['min']
        s['f'] = eff(qid)
        if q.get('class'): s['c'] = q['class']
        if race_mask(q.get('race')): s['r'] = race_mask(q.get('race'))
        if q.get('skill'): s['sk'] = q['skill']
        if lst(start.get('U')): s['g'] = lst(start.get('U'))
        if lst(start.get('O')): s['o'] = lst(start.get('O'))
        gi, gio = [], []
        start_items = lst(start.get('I'))
        if start_items: s['it'] = start_items[0]   # the item that starts the quest (shown in the route)
        for it in start_items:
            us, os_ = droppers(it)
            gi += pick(us, U)
            gio += pick(os_, O)
        if gi: s['gi'] = sorted(set(gi))
        if gio: s['gio'] = sorted(set(gio))
        if lst(end.get('U')): s['e'] = lst(end.get('U'))
        if lst(end.get('O')): s['eo'] = lst(end.get('O'))
        pre = [p for p in lst(q.get('pre')) if p in Q]
        if pre: s['p'] = pre

        tu, to = list(lst(obj.get('U'))), list(lst(obj.get('O')))
        all_u, all_o = list(tu), list(to)
        lt = []
        for it in lst(obj.get('I')):
            us, os_ = droppers(it)
            if us:   # loot table: the likeliest droppers (also inside instances) and how many there are
                ranked = sorted(us, key=lambda k: (-(us[k] or 0), k))
                lt.append((it, ranked[:MAX_DROPPERS], len(ranked)))
            tu += pick(us, U); to += pick(os_, O)
            all_u += list(us); all_o += list(os_)
        tu, to = sorted(set(tu)), sorted(set(to))
        if lt: s['lt'] = lt

        sources = [U.get(u) for u in all_u if u in U] + [O.get(o) for o in all_o if o in O]
        if sources and not any(has_pos(r) for r in sources):
            ins = None
            areas = {unit_dungeon[u] for u in all_u if u in unit_dungeon}
            if len(areas) == 1:
                ins = areas.pop()
            elif not areas:
                ins = owner_of.get(qid)
            if ins:
                s['ins'] = ins
        if 'ins' not in s:
            if tu: s['t'] = tu
            if to: s['to'] = to

        close = [c for c in lst(q.get('close')) if c != qid]
        if close: s['x'] = close   # filtered to exported quests below
        steps[qid] = s

    # breadcrumbs: quests whose `next` is a step but which are not one of its prerequisites
    for qid, s in list(steps.items()):
        for b in next_of.get(qid, []):
            if b in steps or b in lst((Q.get(qid) or {}).get('pre')):
                continue
            bq = Q[b]
            bs = {'n': (QN.get(b) or {}).get('T') or '?', 'f': eff(b), 'bc': qid}
            if bq.get('lvl'): bs['l'] = bq['lvl']
            if bq.get('min'): bs['m'] = bq['min']
            st = bq.get('start') or {}
            if lst(st.get('U')): bs['g'] = lst(st.get('U'))
            if lst(st.get('O')): bs['o'] = lst(st.get('O'))
            en = bq.get('end') or {}
            if lst(en.get('U')): bs['e'] = lst(en.get('U'))
            if lst(en.get('O')): bs['eo'] = lst(en.get('O'))
            steps[b] = bs
    for s in steps.values():
        if 'x' in s:
            s['x'] = [c for c in s['x'] if c in steps]
            if not s['x']:
                del s['x']
    return steps
