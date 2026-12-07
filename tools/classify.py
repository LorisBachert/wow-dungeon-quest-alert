"""Classify pfQuest quests as dungeon quests.

pfQuest has no coordinates for creatures/objects inside instances (empty coords).
A quest is a dungeon-quest candidate when it is started by an NPC/object and at least
half of its objective sources exist only inside instances. The dungeon is then taken from
the quest text, or from a curated table of instance creatures (UNIT_DUNGEON in curation.py).
"""
import sys, os, pickle, re
from collections import Counter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from curation import DUNGEON_NAMES, UNIT_DUNGEON, RAID_WORDS

def lst(t):
    if not t:
        return []
    if isinstance(t, dict):
        return [t[k] for k in sorted(t)]
    return list(t)


def classify(d, verbose=False):
    Q = d[('quests', 'data')]; QN = d[('quests', 'enUS')]
    U = d[('units', 'data')]; UN = d[('units', 'enUS')]
    O = d[('objects', 'data')]; I = d[('items', 'data')]

    def u_inst(uid):
        u = U.get(uid)
        return u is not None and not u.get('coords')

    def o_inst(oid):
        o = O.get(oid)
        return o is not None and not o.get('coords')

    result, unresolved = {}, []
    for qid, q in Q.items():
        start = q.get('start') or {}
        if not start.get('U') and not start.get('O'):
            continue
        if q.get('event'):
            continue
        obj = q.get('obj') or {}
        sources = []   # (is_instance_only, unit ids)
        for uid in lst(obj.get('U')):
            sources.append((u_inst(uid), [uid]))
        for oid in lst(obj.get('O')):
            sources.append((o_inst(oid), []))
        for iid in lst(obj.get('I')):
            it = I.get(iid) or {}
            us = list((it.get('U') or {}).keys())
            os_ = list((it.get('O') or {}).keys())
            if not us and not os_:
                continue   # vendor / crafted / quest-given items: no location information
            inst = all(u_inst(u) for u in us) and all(o_inst(o) for o in os_)
            sources.append((inst, us))
        if not sources:
            endu = lst((q.get('end') or {}).get('U'))
            if endu and all(u_inst(u) for u in endu):
                sources = [(True, endu)]
        if not sources:
            continue
        inst_sources = [s for s in sources if s[0]]
        if len(inst_sources) * 2 < len(sources):
            continue
        texts = QN.get(qid, {})
        blob = ' '.join(str(texts.get(k, '')) for k in ('T', 'O', 'D'))
        if any(w.lower() in blob.lower() for w in RAID_WORDS):
            continue
        votes = Counter()
        for _, uids in inst_sources:
            for u in uids:
                if u in UNIT_DUNGEON:
                    votes[UNIT_DUNGEON[u]] += 1
        if not votes:
            for name, patterns in DUNGEON_NAMES.items():
                for p in patterns:
                    if re.search(p, blob, re.I):
                        votes[name] += 1
        if votes:
            result[qid] = votes.most_common(1)[0][0]
        else:
            names = sorted({UN.get(u, '?') + '#' + str(u) for _, uids in inst_sources for u in uids})
            unresolved.append((qid, texts.get('T'), names))
    return result, unresolved


if __name__ == '__main__':
    d = pickle.load(open(sys.argv[1], 'rb'))
    res, unres = classify(d)
    QN = d[('quests', 'enUS')]
    print('classified', len(res), Counter(res.values()))
    print('unresolved', len(unres))
    mode = sys.argv[2] if len(sys.argv) > 2 else ''
    if mode == 'unresolved':
        for qid, t, names in sorted(unres):
            print(qid, t, '|', ', '.join(names)[:200])
    elif mode:
        for qid, dn in sorted(res.items()):
            if dn == mode:
                print(qid, QN.get(qid, {}).get('T'))
