"""WoW: Forever quests that pfQuest's vanilla database does not have (hand-maintained).

build.py adds these records to the pfQuest data before classifying, so chains, factions, spawns and the
generated files treat them like any other quest. The records use pfQuest's own shape:
  quests:  { lvl, min, start = { U = [...], O = [...] }, end = { U = [...] }, obj = { U = [...], O = [...] },
             pre = [...] }   (+ QUEST_NAMES: title)
  units / objects: { coords = [ [x%, y%, zone areaID, respawn] ], fac = 'A' | 'H' | 'AH' }  (+ names)
Extra quest key `op` = [ (zone areaID, x%, y%) ]: objective spots without an NPC or object (an area to explore,
a pedestal); they become the step's `op` and give the route a "Complete" stop there.
Every quest of a chain is listed, from its first step, so the route can lead through the whole chain. Steps
run in a line (each needs the one before) where the sources list several earlier quests.
An ID that pfQuest already has is an error: drop the extra entry once pfQuest gains the record.

INS: quest -> dungeon name for objectives inside an instance whose source (object, dropper) is unknown, so
the step still gets `ins` (pfQuest derives `ins` from droppers without coordinates).

Sources (checked 2026-12-10): foreverdb.net quest pages (positions "seen in Forever"), everlookdb.com and
outof.games (IDs foreverdb does not link: Magister Kirandis, Shen'dralar Pylon), wowf.io, willocompanion.com.
Coordinates and levels differ slightly between those sites; uncertain values are marked "verify".
"""

SHENDRALAS = 16651   # Forever zone south of Desolace, uiMap 2652 (wago.tools AreaTable / UiMap 1.60.1.71091)
WESTFALL, ALTERAC, DESOLACE = 40, 36, 405

UNITS = {
    # Shen'dralas (both factions)
    253471: {'coords': [[35.1, 46.4, SHENDRALAS, 0]], 'fac': 'AH'},   # Mordent Evenshade
    254656: {'coords': [[47.4, 76.2, SHENDRALAS, 0]], 'fac': 'AH'},   # Magister Kirandis (ID: everlookdb, outof.games)
    254578: {'coords': [[53.2, 75.9, SHENDRALAS, 0]], 'fac': 'AH'},   # Mithera
    254674: {'coords': [[69.5, 71.7, SHENDRALAS, 0]], 'fac': 'AH'},   # Woodwyrd (others 69.6-69.7, 71.8-72.1)
    252711: {'coords': [[44.1, 34.8, SHENDRALAS, 0]]},                # Decrepit Pylon Protector (western pylon)
    253526: {'coords': [[73.0, 23.1, SHENDRALAS, 0]]},                # Bristleback Skullcrusher (eastern pylon)
    # Westfall (Alliance)
    253092: {'coords': [[52.5, 53.1, WESTFALL, 0]], 'fac': 'A'},      # Alba Fairmoon, Sentinel Hill
    253279: {'coords': [[38.7, 83.8, WESTFALL, 0]], 'fac': 'A'},      # Alba Fairmoon at the Deadmines exit
    # Alterac Mountains (Alliance)
    264265: {'coords': [[9.7, 62.6, ALTERAC, 0]], 'fac': 'A'},        # Magus Olvek (bytetavern: Dalaran) verify
}
UNIT_NAMES = {
    253471: "Mordent Evenshade",
    254656: "Magister Kirandis",
    254578: "Mithera",
    254674: "Woodwyrd",
    252711: "Decrepit Pylon Protector",
    253526: "Bristleback Skullcrusher",
    253092: "Alba Fairmoon",
    253279: "Alba Fairmoon",
    264265: "Magus Olvek",
}

OBJECTS = {
    577959: {'coords': [[43.6, 34.4, SHENDRALAS, 0]]},   # Shen'dralar Pylon, starts Strange Pylons (ID: outof.games)
    607122: {'coords': [[68.0, 78.9, DESOLACE, 0]]},     # Pylon Fragment, Magram Village
    607123: {'coords': [[36.3, 85.6, DESOLACE, 0]]},     # Pylon Shard, Gelkis Village
    584729: {'coords': [[45.9, 78.1, SHENDRALAS, 0]]},   # Mana Sieve, temple of Shen'dralas
    581777: {'coords': [[43.5, 68.2, WESTFALL, 0]]},     # Suspicious Industrial Supplies, Moonbrook
}
OBJECT_NAMES = {
    577959: "Shen'dralar Pylon",
    607122: "Pylon Fragment",
    607123: "Pylon Shard",
    584729: "Mana Sieve",
    581777: "Suspicious Industrial Supplies",
}

QUESTS = {
    # --- Rot and Regret (Maraudon), both factions, Shen'dralas ---
    92914: {'lvl': 43, 'min': 35, 'start': {'O': [577959]}, 'end': {'U': [253471]},       # Strange Pylons
            'op': [(SHENDRALAS, 73.0, 23.3), (SHENDRALAS, 47.4, 77.9)]},                   # eastern, temple pylon
    96010: {'lvl': 41, 'min': 35, 'start': {'U': [253471]}, 'end': {'U': [253471]},       # Fragments of the Pylons
            'obj': {'O': [607122, 607123]}, 'pre': [92914]},
    96018: {'lvl': 43, 'min': 35, 'start': {'U': [253471]}, 'end': {'U': [253471]},       # Powering the Pylons
            'obj': {'O': [584729], 'U': [252711, 253526]}, 'pre': [96010]},
    93016: {'lvl': 43, 'min': 35, 'start': {'U': [253471]}, 'end': {'U': [253471]},       # A Brief History Lesson
            'pre': [96018]},
    93394: {'lvl': 43, 'min': 35, 'start': {'U': [253471]}, 'end': {'U': [254656]},       # Meeting the Magister
            'pre': [93016]},
    93341: {'lvl': 43, 'min': 35, 'start': {'U': [254578]}, 'end': {'U': [254578]},       # Forlorn Gardens
            'op': [(SHENDRALAS, 70.6, 79.8)], 'pre': [93394]},                            # pedestal
    93594: {'lvl': 43, 'min': 35, 'start': {'U': [254578]}, 'end': {'U': [254674]},       # Word of the Woods
            'pre': [93341]},
    # Vial of Earth Song Water (item 258296) from the Earth Song Splash inside Maraudon.
    # Level 49 on four sites, 43 on outof.games -- verify.
    93404: {'lvl': 49, 'min': 35, 'start': {'U': [254674]}, 'end': {'U': [254674]}, 'pre': [93594]},

    # --- Destruction in Deadmines, Alliance, Westfall and Stormwind ("Toxic Soil") ---
    # Murloc Gills (92744) is a side quest of this line, not needed for it, and left out.
    92742: {'lvl': 12, 'min': 9, 'start': {'U': [253092]}, 'end': {'U': [253092]},        # Testing the Wells
            'op': [(WESTFALL, 56.7, 18.6), (WESTFALL, 46.1, 38.3)]},                       # Jansen Stead, Molsen Farm
    92745: {'lvl': 14, 'min': 9, 'start': {'U': [253092]}, 'end': {'U': [253092]},        # The State of the Mines
            'obj': {'U': [1236, 1426]}, 'pre': [92742]},                                   # Kobold Digger, Riverpaw Miner
    92747: {'lvl': 15, 'min': 9, 'start': {'U': [253092]}, 'end': {'U': [253092]},        # Moonbrook Espionage
            'obj': {'O': [581777]}, 'pre': [92745]},
    92748: {'lvl': 16, 'min': 9, 'start': {'U': [253092]}, 'end': {'U': [11026]},         # Explosive Consultation
            'pre': [92747]},                                                               # -> Sprite Jumpsprocket
    92749: {'lvl': 16, 'min': 9, 'start': {'U': [11026]}, 'end': {'U': [11026]},          # A Dynamite Plan
            'pre': [92748]},                                                               # 10 Rough Dynamite (craft/AH)
    92750: {'lvl': 16, 'min': 9, 'start': {'U': [11026]}, 'end': {'U': [1325]},           # Detonation at a Distance
            'pre': [92749]},                                                               # -> Jasper Fel
    92751: {'lvl': 16, 'min': 9, 'start': {'U': [1325]}, 'end': {'U': [11026]},           # Detonation at a Distance
            'pre': [92750]},
    92752: {'lvl': 16, 'min': 9, 'start': {'U': [11026]}, 'end': {'U': [253092]},         # Explosive Consultation
            'pre': [92751]},
    # Plant explosives at the forge inside. Level 18 (foreverdb, conquestcapped; wowforever.be: min 9 only).
    92753: {'lvl': 18, 'min': 9, 'start': {'U': [253092]}, 'end': {'U': [253279]}, 'pre': [92752]},

    # --- Past Due (Scarlet Monastery), Alliance; "The Lost Magic of the Runemasters". No prerequisite listed.
    96800: {'lvl': 38, 'min': 30, 'start': {'U': [264265]}, 'end': {'U': [264265]}},
}
QUEST_NAMES = {
    92914: "Strange Pylons",
    96010: "Fragments of the Pylons",
    96018: "Powering the Pylons",
    93016: "A Brief History Lesson",
    93394: "Meeting the Magister",
    93341: "Forlorn Gardens",
    93594: "Word of the Woods",
    93404: "Rot and Regret",
    92742: "Testing the Wells",
    92745: "The State of the Mines",
    92747: "Moonbrook Espionage",
    92748: "Explosive Consultation",
    92749: "A Dynamite Plan",
    92750: "Detonation at a Distance",
    92751: "Detonation at a Distance",
    92752: "Explosive Consultation",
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


def _coords(rec):
    out = {'coords': [{1: c[0], 2: c[1], 3: c[2], 4: c[3]} for c in rec['coords']]}
    if 'fac' in rec:
        out['fac'] = rec['fac']
    return out


def apply(d):
    """Adds the extra records to the pfQuest dict `d` (in place). Raises on an ID pfQuest already has."""
    Q, QN = _table(d, ('quests', 'data')), _table(d, ('quests', 'enUS'))
    U, UN = _table(d, ('units', 'data')), _table(d, ('units', 'enUS'))
    O, ON = _table(d, ('objects', 'data')), _table(d, ('objects', 'enUS'))
    clash = sorted(['quest %d' % q for q in QUESTS if q in Q] + ['unit %d' % u for u in UNITS if u in U]
                   + ['object %d' % o for o in OBJECTS if o in O])
    if clash:
        raise SystemExit('forever_extras: pfQuest already has ' + ', '.join(clash) + ' -- remove the extra entries')
    for uid, rec in UNITS.items():
        U[uid] = _coords(rec)
        UN[uid] = UNIT_NAMES[uid]
    for oid, rec in OBJECTS.items():
        O[oid] = _coords(rec)
        ON[oid] = OBJECT_NAMES[oid]
    for qid, rec in QUESTS.items():
        Q[qid] = {k: v for k, v in rec.items() if k != 'op'}
        QN[qid] = {'T': QUEST_NAMES[qid]}
    return d
