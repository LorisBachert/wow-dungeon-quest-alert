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
DUN_MOROGH, WETLANDS, TIRISFAL, SILVERPINE, HILLSBRAD = 1, 11, 85, 130, 267
STORMWIND, UNDERCITY, IRONFORGE = 1519, 1497, 1537
ALLIANCE, HORDE = 77, 178   # race masks: set the faction of a quest without a known giver

# Forever-only dungeons (2026-12-11): The Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands and
# City of Dalaran, from foreverdb.net dungeon pages 3065 / 2999 / 2998 / 2959 and their quest pages (client
# build 1.60.1.71346). Many pick-ups inside the dungeons are "not recorded yet" there: such quests have no
# `start` (they are listed by ID in DUNGEON) and a race mask for their faction. Follow-up quests after a dungeon
# quest (Unending Torment 97289-97292, Fallen in the Fen, Heartwoven, Prehistoric Prism, Earthen Echo) are left
# out: the addon only leads to dungeon quests. Krol'dok Stronghold, The Drowned City, Alcaz Prison, Blackmaw Hold
# and Shaper's Terrace are not in that client build; Manor Mistmantle is, but has no quests yet.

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
    # The Hall of Thanes
    265002: {'coords': [], 'fac': 'A'},                               # Ghostly Attendant, inside the dungeon
    265003: {'coords': [[32.5, 44.7, IRONFORGE, 0]], 'fac': 'A'},     # Thom Filch
    264943: {'coords': [[33.2, 48.0, IRONFORGE, 0]], 'fac': 'A'},     # Afadra Dunwall
    264936: {'coords': [[64.8, 58.4, DUN_MOROGH, 0]], 'fac': 'A'},    # Earthseer Farsen
    # Ruins of Lordaeron
    266484: {'coords': [[57.9, 89.6, UNDERCITY, 0]], 'fac': 'H'},     # Morbin Lightbane
    251001: {'coords': [[65.3, 60.2, TIRISFAL, 0]], 'fac': 'H'},      # Deathguard Kristof
    250686: {'coords': [[44.5, 42.9, SILVERPINE, 0]], 'fac': 'H'},    # Tabitha Heartweaver
    276020: {'coords': [[82.8, 46.2, TIRISFAL, 0]]},                  # Riptear (Rear Guard Patrol)
    # City of Dalaran
    247264: {'coords': [[48.3, 60.0, HILLSBRAD, 0]], 'fac': 'A'},     # Emissary Jacques, Southshore
    269127: {'coords': [[68.6, 45.2, SILVERPINE, 0]], 'fac': 'AH'},   # Image of Archmage Modera, Lordamere shore
    268743: {'coords': []},                                           # giver inside (foreverdb: no name)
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
    265002: "Ghostly Attendant",
    265003: "Thom Filch",
    264943: "Afadra Dunwall",
    264936: "Earthseer Farsen",
    266484: "Morbin Lightbane",
    251001: "Deathguard Kristof",
    250686: "Tabitha Heartweaver",
    276020: "Riptear",
    247264: "Emissary Jacques",
    269127: "Image of Archmage Modera",
    268743: "Kirin Tor contact (inside)",
}

# pfQuest units without any spawn that Forever quests need: { unit: coords } (pfQuest's record keeps its name
# and faction). An entry for a unit that has spawns in pfQuest is an error.
FILL_COORDS = {
    13155: [[51.4, 59.3, WETLANDS, 0]],     # Deathstalker Agent, hills above the Dragonmaw camp
    15991: [[68.9, 28.9, STORMWIND, 0]],    # Lady Dena Kennedy -- verify (Forever Stormwind map)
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

    # --- The Hall of Thanes (beneath Ironforge), Alliance ---
    # Underground Map: pick-up not recorded (the Dark Iron Map), handed in to Earthseer Farsen.
    96391: {'lvl': 15, 'min': 9, 'race': ALLIANCE, 'end': {'U': [264936]}},
    96393: {'lvl': 16, 'min': 9, 'start': {'U': [264936]}, 'end': {'U': [2784]},          # Old Ironforge Incursion
            'pre': [96391]},                                                               # -> King Magni
    96394: {'lvl': 15, 'min': 10, 'start': {'U': [264943]}, 'end': {'U': [264943]}},       # The Restless Dead
    96395: {'lvl': 15, 'min': 10, 'start': {'U': [265002]}, 'end': {'U': [265002]}},       # An Ancient Grudge
    96403: {'lvl': 15, 'min': 10, 'start': {'U': [265003]}, 'end': {'U': [265003]}},       # Important Heirlooms

    # --- Ruins of Lordaeron (above the Undercity) ---
    92421: {'lvl': 22, 'min': 15, 'start': {'U': [266484]}, 'end': {'U': [266484]}},       # Light's Justice
    99156: {'lvl': 13, 'min': 10, 'start': {'U': [1495]}, 'end': {'U': [1495]},           # Rear Guard Patrol
            'obj': {'U': [276020]}, 'pre': [356]},                                         # Riptear's Heart
    92422: {'lvl': 22, 'min': 15, 'start': {'U': [251001]}, 'end': {'U': [251001]},       # The Wrath of Rath'mael
            'pre': [99156]},
    92401: {'lvl': 22, 'min': 15, 'start': {'U': [250686]}, 'end': {'U': [250686]}},       # A Frightened Request
    95216: {'lvl': 22, 'min': 15, 'start': {'U': [11835]}, 'end': {'U': [11835]},         # The New Plague
            'pre': [451]},
    # Pick-ups not recorded (items or NPCs inside):
    97288: {'lvl': 21, 'min': 15, 'race': HORDE, 'end': {'U': [2055]}},                    # Unending Torment
    95250: {'lvl': 21, 'min': 15},                                                         # Abominable Creatures
    95195: {'lvl': 22, 'min': 15, 'race': ALLIANCE, 'end': {'U': [466]}},                  # Bloodied Insignia
    95189: {'lvl': 22, 'min': 15, 'race': ALLIANCE, 'end': {'U': [15991]}},                # Crest of Lordaeron
    95204: {'lvl': 22, 'min': 15, 'race': HORDE, 'end': {'U': [7825]}},                    # Crest of Lordaeron
    92415: {'lvl': 22, 'min': 15, 'race': ALLIANCE, 'end': {'U': [14450]}},                # Remember That I Love You

    # --- Excavation Site: Wetlands ---
    98815: {'lvl': 28, 'min': 24, 'start': {'U': [2094]}, 'end': {'U': [2094]},           # Highland Hides
            'pre': [484]},
    95697: {'lvl': 31, 'min': 24, 'start': {'U': [3368]}, 'end': {'U': [3368]}},           # Changing Tastes
    95663: {'lvl': 31, 'min': 24, 'start': {'U': [2787]}, 'end': {'U': [13155]},          # Dragonmaw Rumors
            'pre': [688]},
    95682: {'lvl': 31, 'min': 24, 'start': {'U': [13155]}, 'end': {'U': [13155]},         # Open the Maw
            'pre': [95663]},
    95646: {'lvl': 31, 'min': 24, 'start': {'U': [1244]}, 'end': {'U': [1244]},           # Horrors in the Highland
            'pre': [275]},
    95772: {'lvl': 31, 'min': 24, 'start': {'U': [956]}},                                  # Songblade Search
    95737: {'lvl': 31, 'min': 24, 'start': {'U': [3970]}, 'end': {'U': [1480]}},           # Seeking Caitlin
    98282: {'lvl': 22, 'min': 20, 'start': {'U': [1480]}, 'end': {'U': [1480]},           # Alchemical Hazards
            'obj': {'U': [4040, 1111]}, 'pre': [95737]},                                   # Cave / Leech Stalker
    95647: {'lvl': 31, 'min': 24, 'start': {'U': [1480]}, 'pre': [98282]},                 # Lost in the Thicket Things
    # Titan Relic from the dungeon (pick-up not recorded):
    95810: {'lvl': 31, 'min': 24, 'race': ALLIANCE, 'end': {'U': [1077]}},                 # Lost Relic Carry
    95664: {'lvl': 31, 'min': 24, 'race': HORDE, 'end': {'U': [9087]}},                    # Elder Knowledge

    # --- City of Dalaran (Horde entrance at Lordamere Lake, Silverpine; Alliance through Dalaran) ---
    92432: {'lvl': 33, 'min': 30, 'start': {'U': [247264]}, 'end': {'U': [269127]}},       # An Alarming Request
    92457: {'lvl': 33, 'min': 24, 'start': {'U': [269127]}, 'end': {'U': [269127]},       # Starving Arcane
            'pre': [92432]},
    92458: {'lvl': 33, 'min': 24, 'start': {'U': [269127]}, 'end': {'U': [269127]},       # Heart of Disruption
            'pre': [92432]},
    92456: {'lvl': 33, 'min': 24, 'start': {'U': [5502]}, 'end': {'U': [5502]}},           # A Green Sample
    92489: {'lvl': 33, 'min': 24, 'start': {'U': [5694]}, 'end': {'U': [5694]}},           # Power Overwhelming
    92434: {'lvl': 34, 'min': 30, 'start': {'U': [2410]}, 'end': {'U': [269127]},         # Blood in the Streets
            'pre': [545], 'op': [(SILVERPINE, 68.6, 45.8)]},                               # a way in by the lake
    96984: {'lvl': 33, 'min': 24, 'start': {'U': [269127]}, 'end': {'U': [2410]},         # Heart of Disruption
            'pre': [92434]},
    96988: {'lvl': 33, 'min': 24, 'start': {'U': [11044]}, 'end': {'U': [11044]}},         # Source of Power
    96986: {'lvl': 33, 'min': 24, 'start': {'U': [2278]}, 'end': {'U': [2278]}},           # The Grave Knight
    96987: {'lvl': 33, 'min': 24, 'start': {'U': [268743]}, 'end': {'U': [268743]}},       # Opportunistic Education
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
    96391: "Underground Map",
    96393: "Old Ironforge Incursion",
    96394: "The Restless Dead",
    96395: "An Ancient Grudge",
    96403: "Important Heirlooms",
    92421: "Light's Justice",
    99156: "Rear Guard Patrol",
    92422: "The Wrath of Rath'mael",
    92401: "A Frightened Request",
    95216: "The New Plague",
    97288: "Unending Torment",
    95250: "Abominable Creatures",
    95195: "Bloodied Insignia",
    95189: "Crest of Lordaeron",
    95204: "Crest of Lordaeron",
    92415: "Remember That I Love You",
    98815: "Highland Hides",
    95697: "Changing Tastes",
    95663: "Dragonmaw Rumors",
    95682: "Open the Maw",
    95646: "Horrors in the Highland",
    95772: "Songblade Search",
    95737: "Seeking Caitlin",
    98282: "Alchemical Hazards",
    95647: "Lost in the Thicket Things",
    95810: "Lost Relic Carry",
    95664: "Elder Knowledge",
    92432: "An Alarming Request",
    92457: "Starving Arcane",
    92458: "Heart of Disruption",
    92456: "A Green Sample",
    92489: "Power Overwhelming",
    92434: "Blood in the Streets",
    96984: "Heart of Disruption",
    96988: "Source of Power",
    96986: "The Grave Knight",
    96987: "Opportunistic Education",
}

# Dungeon quests of the Forever-only dungeons, by ID (most givers are unknown or inside, so CURATED's
# title + giver match can't find them).
_HOT, _ROL, _EXC, _DAL = "The Hall of Thanes", "Ruins of Lordaeron", "Excavation Site: Wetlands", "City of Dalaran"
DUNGEON = {}
for _qids, _dn in (
        ((96393, 96394, 96395, 96403), _HOT),
        ((92421, 92422, 92401, 95216, 97288, 95250, 95195, 95189, 95204, 92415), _ROL),
        ((98815, 95697, 95682, 95646, 95772, 95647, 95810, 95664), _EXC),
        ((92457, 92458, 92456, 92489, 96984, 96988, 96986, 96987), _DAL)):
    for _q in _qids:
        DUNGEON[_q] = _dn

INS = {
    93404: "Maraudon",
    92753: "The Deadmines",
    96800: "Scarlet Monastery",
}
INS.update(DUNGEON)   # every objective of these dungeon quests is inside (drops, kills, people to find)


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
    for uid, coords in FILL_COORDS.items():
        if uid not in U:
            raise SystemExit('forever_extras: FILL_COORDS unit %d is not in pfQuest -- add it to UNITS' % uid)
        if U[uid].get('coords'):
            raise SystemExit('forever_extras: pfQuest has spawns for unit %d now -- drop its FILL_COORDS entry' % uid)
        U[uid] = dict(U[uid], **_coords({'coords': coords}))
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
