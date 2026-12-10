"""WoW: Forever quests that pfQuest's vanilla database does not have (hand-maintained).

build.py adds these records to the pfQuest data before classifying, so chains, factions, spawns and the
generated files treat them like any other quest. The records use pfQuest's own shape:
  quests: { lvl, min, start = { U = [...] }, end = { U = [...] }, pre = [...] }   (+ QUEST_NAMES: title)
  units:  { coords = [ [x%, y%, zone areaID, respawn] ], fac = 'A' | 'H' | 'AH' }  (+ UNIT_NAMES: name)
An ID that pfQuest already has is an error: drop the extra entry once pfQuest gains the record.

INS: quest -> dungeon area for objectives inside an instance whose source (object, dropper) is unknown, so
the step still gets `ins` (pfQuest derives `ins` from droppers without coordinates).

Sources (checked 2026-12-10): foreverdb.net, wowf.io, everlookdb.com, outof.games, willocompanion.com.
Coordinates and levels differ slightly between those sites; uncertain values are marked "verify".
"""

SHENDRALAS = 16651   # Forever zone south of Desolace, uiMap 2652 (wago.tools AreaTable / UiMap 1.60.1.71091)

ZONES = {
    # area -> (English name, uiMapID, modern uiMapID); merged into curation.ZONE_MAPS
    SHENDRALAS: ("Shen'dralas", 2652, 0),
}

WESTFALL, ALTERAC = 40, 36

UNITS = {
    254578: {'coords': [[53.2, 75.9, SHENDRALAS, 0]], 'fac': 'AH'},   # Mithera (foreverdb)
    254674: {'coords': [[69.5, 71.7, SHENDRALAS, 0]], 'fac': 'AH'},   # Woodwyrd (foreverdb; others 69.6-69.7, 71.8-72.1)
    253092: {'coords': [[52.5, 53.1, WESTFALL, 0]], 'fac': 'A'},      # Alba Fairmoon, Sentinel Hill (foreverdb)
    253279: {'coords': [[38.7, 83.8, WESTFALL, 0]], 'fac': 'A'},      # Alba Fairmoon at the Deadmines exit (foreverdb)
    264265: {'coords': [[9.7, 62.6, ALTERAC, 0]], 'fac': 'A'},        # Magus Olvek (foreverdb; bytetavern: Dalaran) verify
}
UNIT_NAMES = {
    254578: "Mithera",
    254674: "Woodwyrd",
    253092: "Alba Fairmoon",
    253279: "Alba Fairmoon",
    264265: "Magus Olvek",
}

# 'pre' may name Forever quests that are not listed here (earlier chain steps): they stay in the data as
# prerequisites, so the quest shows "Prerequisites Missing" and the route blocks it until they are done.
QUESTS = {
    # Word of the Woods: needs Forlorn Gardens (93341), the end of a Forever chain from Strange Pylons (92914).
    93594: {'lvl': 43, 'min': 35, 'start': {'U': [254578]}, 'end': {'U': [254674]}, 'pre': [93341]},
    # Rot and Regret: Vial of Earth Song Water (item 258296) from the Earth Song Splash inside Maraudon.
    # Level 49 on four sites, 43 on outof.games -- verify.
    93404: {'lvl': 49, 'min': 35, 'start': {'U': [254674]}, 'end': {'U': [254674]}, 'pre': [93594]},
    # Destruction in Deadmines: Alliance, part 11 of "Toxic Soil"; plant explosives at the forge inside.
    # Level 18 (foreverdb, conquestcapped; wowforever.be lists only min 9). Prerequisite per foreverdb.
    92753: {'lvl': 18, 'min': 9, 'start': {'U': [253092]}, 'end': {'U': [253279]}, 'pre': [92752]},
    # Past Due: Alliance; "The Lost Magic of the Runemasters" from the Scarlet Monastery. No prerequisite listed.
    96800: {'lvl': 38, 'min': 30, 'start': {'U': [264265]}, 'end': {'U': [264265]}},
}
QUEST_NAMES = {
    93594: "Word of the Woods",
    93404: "Rot and Regret",
    92753: "Destruction in Deadmines",
    96800: "Past Due",
}

INS = {
    93404: "Maraudon",
    92753: "The Deadmines",
    96800: "Scarlet Monastery",
}


def _table(d, key):
    t = d.get(key)
    if t is None:
        t = d[key] = {}
    return t


def apply(d):
    """Adds the extra records to the pfQuest dict `d` (in place). Raises on an ID pfQuest already has."""
    Q, QN = _table(d, ('quests', 'data')), _table(d, ('quests', 'enUS'))
    U, UN = _table(d, ('units', 'data')), _table(d, ('units', 'enUS'))
    clash = sorted(['quest %d' % q for q in QUESTS if q in Q] + ['unit %d' % u for u in UNITS if u in U])
    if clash:
        raise SystemExit('forever_extras: pfQuest already has ' + ', '.join(clash) + ' -- remove the extra entries')
    for uid, rec in UNITS.items():
        U[uid] = {'coords': [{1: c[0], 2: c[1], 3: c[2], 4: c[3]} for c in rec['coords']], 'fac': rec['fac']}
        UN[uid] = UNIT_NAMES[uid]
    for qid, rec in QUESTS.items():
        Q[qid] = dict(rec)
        QN[qid] = {'T': QUEST_NAMES[qid]}
    return d
