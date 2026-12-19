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
DUSTWALLOW, AZSHARA, STRANGLETHORN, MULGORE = 15, 16, 33, 215
RIVERGLADES = 16591  # Forever zone, uiMap 2548 (curation.ZONE_MAPS)
ALLIANCE, HORDE = 77, 178   # race masks: set the faction of a quest without a known giver

# Forever-only dungeons (2026-12-11): The Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands and
# City of Dalaran, from foreverdb.net dungeon pages 3065 / 2999 / 2998 / 2959 and their quest pages (client
# build 1.60.1.71346). Many pick-ups inside the dungeons are "not recorded yet" there: such quests have no
# `start` (they are listed by ID in DUNGEON) and a race mask for their faction. Follow-up quests after a dungeon
# quest (Unending Torment 97289-97292, Fallen in the Fen, Heartwoven, Prehistoric Prism, Earthen Echo) are left
# out: the addon only leads to dungeon quests.
# Krol'dok Stronghold, The Drowned City, Alcaz Prison, Blackmaw Hold and The Shaper's Terrace (added 2026-12-11)
# have no foreverdb dungeon page: their quests come from foreverdb quest pages and zone lists, chains and inside
# details from the Warcraft Tavern and Method quest guides. Where a page lists several "complete first" quests,
# they are modelled as a line. Manor Mistmantle is in the client but has no quests yet.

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
    # Krol'dok Stronghold (Riverglades): Farholde Keep (Alliance), Rog'mar (Horde)
    268425: {'coords': [[17.9, 66.0, ALTERAC, 0]], 'fac': 'A'},       # Ranath Nightstride, Dalaran
    258023: {'coords': [[30.7, 49.1, RIVERGLADES, 0]], 'fac': 'A'},   # Sergeant Riftan
    257591: {'coords': [[66.7, 81.1, RIVERGLADES, 0]], 'fac': 'A'},   # Ashe Amberhall, Farholde Keep
    257558: {'coords': [[66.6, 81.0, RIVERGLADES, 0]], 'fac': 'A'},   # Demar Brant, Farholde Keep
    259250: {'coords': [[64.4, 82.1, RIVERGLADES, 0]], 'fac': 'A'},   # Alphonse Dumas, Farholde Keep
    258570: {'coords': [[33.4, 38.0, RIVERGLADES, 0]], 'fac': 'H'},   # Da'grosh
    256710: {'coords': [[59.5, 44.0, RIVERGLADES, 0]], 'fac': 'H'},   # Tran'gul, Rog'mar
    256418: {'coords': [[59.4, 45.7, RIVERGLADES, 0]], 'fac': 'H'},   # Krom'rosh, Rog'mar
    256657: {'coords': [[59.9, 46.0, RIVERGLADES, 0]], 'fac': 'H'},   # Kreza Darkthorn, Rog'mar
    260931: {'coords': [[49.9, 46.9, RIVERGLADES, 0]], 'fac': 'H'},   # Clubtoe
    255829: {'coords': [[64.5, 14.8, RIVERGLADES, 0]], 'fac': 'H'},   # Clugfist
    261208: {'coords': [[49.2, 46.9, RIVERGLADES, 0]], 'fac': 'H'},   # Twilight Brute (gives The Purple Ones 2)
    256881: {'coords': [[25.7, 43.5, RIVERGLADES, 0]]},               # Overlord Kilgar
    256795: {'coords': [[28.6, 39.3, RIVERGLADES, 0], [29.1, 45.4, RIVERGLADES, 0]]},   # Twilight Fanatic
    256797: {'coords': [[26.5, 41.4, RIVERGLADES, 0], [28.8, 39.2, RIVERGLADES, 0]]},   # Twilight Corrupter
    256799: {'coords': [[26.7, 42.2, RIVERGLADES, 0], [27.4, 43.7, RIVERGLADES, 0]]},   # Twilight Champion
    256798: {'coords': [[51.1, 53.9, RIVERGLADES, 0], [53.4, 44.0, RIVERGLADES, 0]]},   # Twilight Neophyte
    254560: {'coords': [[49.4, 46.4, RIVERGLADES, 0]]},               # Twilight Shadowmancer
    256952: {'coords': [[53.4, 43.7, RIVERGLADES, 0], [49.6, 58.0, RIVERGLADES, 0]]},   # Twilight Raider
    256383: {'coords': [[46.7, 79.6, RIVERGLADES, 0]]},               # Meadowsbrook Farmhand
    270667: {'coords': [[44.6, 64.7, RIVERGLADES, 0]]},               # Farholde Priest
    257926: {'coords': [[44.2, 64.0, RIVERGLADES, 0]]},               # Farholde Scout
    260968: {'coords': [[76.5, 29.5, RIVERGLADES, 0]]},               # Twilight Mauler
    261497: {'coords': [[76.9, 27.7, RIVERGLADES, 0]]},               # Twilight Firecaller
    260973: {'coords': [[74.6, 27.2, RIVERGLADES, 0]]},               # Klunk
    261711: {'coords': [[48.4, 48.8, RIVERGLADES, 0]]},               # Empowered Brute
    262169: {'coords': [[48.4, 48.8, RIVERGLADES, 0], [47.0, 52.2, RIVERGLADES, 0]]},   # Twilight Ritualist
    256899: {'coords': [[45.1, 50.4, RIVERGLADES, 0]]},               # Chogg'Zac
    # The Drowned City (Stranglethorn coast)
    31439: {'coords': [[15.4, 74.0, ALTERAC, 0]], 'fac': 'A'},        # Archmage Timear, Dalaran
    264074: {'coords': [[32.5, 20.7, MULGORE, 0]], 'fac': 'H'},       # Mazu'kon, Skywatcher Plateau
    262397: {'coords': [[22.2, 26.9, STRANGLETHORN, 0]]},             # Brinescale Skirmisher
    # Alcaz Prison (Dustwallow Marsh)
    260146: {'coords': [[66.2, 45.1, DUSTWALLOW, 0]], 'fac': 'A'},    # Sully McCleary, Theramore inn
    260271: {'coords': [[63.5, 42.4, DUSTWALLOW, 0]], 'fac': 'A'},    # Sully McCleary, Theramore graveyard
    260383: {'coords': [[70.3, 19.0, DUSTWALLOW, 0]], 'fac': 'H'},    # Sergeant Ulka
    20735: {'coords': [[15.4, 73.9, ALTERAC, 0]], 'fac': 'A'},        # Archmage Lan'dalock, Dalaran
    264770: {'coords': []},                                           # Mason Connery, in a cell inside
    260386: {'coords': [], 'fac': 'H'},                               # Commander Folkar, inside
    # Blackmaw Hold (northern Azshara; Timbermaw, both factions)
    236573: {'coords': [[42.3, 20.1, AZSHARA, 0]], 'fac': 'AH'},      # Gatekeeper Rageroar, Ursolan
    235903: {'coords': [[42.0, 38.8, AZSHARA, 0]], 'fac': 'AH'},      # Ekkal
    236770: {'coords': [[63.0, 21.5, AZSHARA, 0]], 'fac': 'AH'},      # Korsa
    237007: {'coords': [[66.6, 14.6, AZSHARA, 0]], 'fac': 'AH'},      # Graal, Legashi Stronghold
    249853: {'coords': [[41.4, 20.0, AZSHARA, 0]], 'fac': 'AH'},      # Lorekeeper Nok
    249855: {'coords': [[43.2, 18.1, AZSHARA, 0]], 'fac': 'AH'},      # Unele
    249717: {'coords': []},                                           # Flesh-Eating Lasher, inside
    239822: {'coords': [[11.9, 78.3, AZSHARA, 0]], 'fac': 'A'},       # Commander Truesong
    259118: {'coords': [[33.4, 22.5, MULGORE, 0]], 'fac': 'H'},       # Muln Earthfury, Skywatcher Plateau
    236496: {'coords': [[60.1, 24.0, AZSHARA, 0]]},                   # Master Feardred
    236874: {'coords': [[60.7, 15.6, AZSHARA, 0]]},                   # Legashi Hellraiser
    236867: {'coords': [[60.8, 18.9, AZSHARA, 0]]},                   # Legashi Soulstealer
    236876: {'coords': [[62.6, 17.9, AZSHARA, 0]]},                   # Legashi Blackguard
    # The Shaper's Terrace (Un'Goro Crater)
    263445: {'coords': [[34.9, 22.0, MULGORE, 0]], 'fac': 'H'},       # Mayena Earthseeker, Skywatcher Plateau
    # Maraudon (Horde): An'she's Radiance
    268557: {'coords': [[32.7, 24.2, MULGORE, 0]], 'fac': 'H'},       # Olana Brighthoof, Skywatcher Plateau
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
    268557: "Olana Brighthoof",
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
    268425: "Ranath Nightstride", 258023: "Sergeant Riftan", 257591: "Ashe Amberhall", 257558: "Demar Brant",
    259250: "Alphonse Dumas", 258570: "Da'grosh", 256710: "Tran'gul", 256418: "Krom'rosh",
    256657: "Kreza Darkthorn", 260931: "Clubtoe", 255829: "Clugfist", 261208: "Twilight Brute",
    256881: "Overlord Kilgar", 256795: "Twilight Fanatic", 256797: "Twilight Corrupter",
    256799: "Twilight Champion", 256798: "Twilight Neophyte", 254560: "Twilight Shadowmancer",
    256952: "Twilight Raider", 256383: "Meadowsbrook Farmhand", 270667: "Farholde Priest",
    257926: "Farholde Scout", 260968: "Twilight Mauler", 261497: "Twilight Firecaller", 260973: "Klunk",
    261711: "Empowered Brute", 262169: "Twilight Ritualist", 256899: "Chogg'Zac",
    31439: "Archmage Timear", 264074: "Mazu'kon", 262397: "Brinescale Skirmisher",
    260146: "Sully McCleary", 260271: "Sully McCleary", 260383: "Sergeant Ulka", 20735: "Archmage Lan'dalock",
    264770: "Mason Connery", 260386: "Commander Folkar",
    236573: "Gatekeeper Rageroar", 235903: "Ekkal", 236770: "Korsa", 237007: "Graal", 249853: "Lorekeeper Nok",
    249855: "Unele", 249717: "Flesh-Eating Lasher", 239822: "Commander Truesong", 259118: "Muln Earthfury",
    236496: "Master Feardred", 236874: "Legashi Hellraiser", 236867: "Legashi Soulstealer",
    236876: "Legashi Blackguard",
    263445: "Mayena Earthseeker",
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
    623246: {'coords': [[45.0, 52.0, RIVERGLADES, 0]]},  # Twilight Page (Scraps of Knowledge)
    616740: {'coords': [[44.6, 79.7, RIVERGLADES, 0]]},  # Feed Satchel (Food for the Taking)
}
OBJECT_NAMES = {
    577959: "Shen'dralar Pylon",
    607122: "Pylon Fragment",
    607123: "Pylon Shard",
    584729: "Mana Sieve",
    581777: "Suspicious Industrial Supplies",
    623246: "Twilight Page",
    616740: "Feed Satchel",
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

    # --- An'she's Radiance (Maraudon), Horde; recover the crystal from the Shard of Pure Light behind
    # Landslide (Warcraft Tavern). foreverdb.net 96776 / npc 268557, checked 2026-12-13; objective not recorded.
    96776: {'lvl': 51, 'min': 43, 'start': {'U': [268557]}, 'end': {'U': [268557]}},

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
    # Dragonmaw Rumors: no prerequisite. foreverdb lists Myzrael's Allies 688 only as "offered after" (QuestieDB);
    # as a prerequisite it put a min-30 chain (642 > 651 > 652 > 688) in front of these min-24 quests.
    95663: {'lvl': 31, 'min': 24, 'start': {'U': [2787]}, 'end': {'U': [13155]}},          # Dragonmaw Rumors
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

    # --- Krol'dok Stronghold (Riverglades) ---
    # Alliance: Ashe Amberhall's line, Demar Brant's line to the Twilight's Shroud, Eye of Mugg, the Dalaran quest
    94881: {'lvl': 38, 'min': 36, 'start': {'U': [257591]}, 'end': {'U': [257591]},       # Curious Trinkets
            'obj': {'U': [256798, 254560]}},
    94907: {'lvl': 44, 'min': 36, 'start': {'U': [257591]}, 'end': {'U': [257591]},       # A Small Favor
            'op': [(RIVERGLADES, 26.7, 47.9)], 'pre': [94881]},                            # a Twilight Thrall
    94984: {'lvl': 44, 'min': 39, 'start': {'U': [257591]}, 'end': {'U': [257591]},       # Tome of Twilight
            'pre': [94907]},
    94879: {'lvl': 40, 'min': 36, 'start': {'U': [257591]}, 'end': {'U': [257591]},       # Scraps of Knowledge
            'obj': {'O': [623246]}},
    94886: {'lvl': 44, 'min': 38, 'start': {'U': [257558]}, 'end': {'U': [258023]},       # The Western Front
            'pre': [94879]},
    94888: {'lvl': 44, 'min': 38, 'start': {'U': [258023]}, 'end': {'U': [258023]},       # No Soldier Left Behind
            'obj': {'U': [256797, 256795]}, 'pre': [94886]},
    94889: {'lvl': 44, 'min': 38, 'start': {'U': [258023]}, 'end': {'U': [258023]},       # Carving a Path
            'obj': {'U': [256795, 256797, 256799]}, 'pre': [94888]},
    94890: {'lvl': 46, 'min': 38, 'start': {'U': [258023]}, 'end': {'U': [258023]},       # Bring Me His Head
            'obj': {'U': [256881]}, 'pre': [94889]},
    94983: {'lvl': 42, 'min': 38, 'start': {'U': [258023]}, 'end': {'U': [258023]},       # Twilight Mementos
            'pre': [94890]},
    94982: {'lvl': 45, 'min': 40, 'start': {'U': [257558]}, 'end': {'U': [257558]}},       # Eye of Mugg
    96771: {'lvl': 45, 'min': 37, 'start': {'U': [268425]}, 'end': {'U': [268425]}},       # Vengeance of the Highborne
    94980: {'lvl': 41, 'min': 38, 'race': ALLIANCE, 'end': {'U': [259250]}},               # Krol'dok Moulding (Tunk drop)
    # Horde: Krom'rosh > Tran'gul > Clubtoe > Clugfist > Da'grosh, then the dungeon quests of Rog'mar
    93786: {'lvl': 36, 'min': 35, 'start': {'U': [256418]}, 'end': {'U': [256418]},       # A Message in Blood
            'obj': {'U': [256383]}},
    93787: {'lvl': 36, 'min': 36, 'start': {'U': [256418]}, 'end': {'U': [256418]},       # Food for the Taking
            'obj': {'O': [616740]}, 'pre': [93786]},
    94483: {'lvl': 39, 'min': 36, 'start': {'U': [256418]}, 'end': {'U': [256418]},       # Show Them How It's Done
            'obj': {'U': [270667, 257926]}, 'pre': [93787]},
    94672: {'lvl': 41, 'min': 36, 'start': {'U': [256710]}, 'end': {'U': [256710]},       # Encroaching Twilight
            'obj': {'U': [256952, 254560, 256798]}, 'pre': [94483]},
    94680: {'lvl': 41, 'min': 36, 'start': {'U': [256710]}, 'end': {'U': [256710]},       # Twilight Missives
            'obj': {'U': [254560]}, 'pre': [94672]},
    94727: {'lvl': 40, 'min': 36, 'start': {'U': [256710]}, 'end': {'U': [260931]},       # Digging for Answers
            'pre': [94680]},
    95417: {'lvl': 40, 'min': 36, 'start': {'U': [260931]}, 'end': {'U': [261208]},       # The Purple Ones (1)
            'pre': [94727]},
    95601: {'lvl': 40, 'min': 36, 'start': {'U': [261208]}, 'end': {'U': [260931]},       # The Purple Ones (2)
            'obj': {'U': [261711, 262169]}, 'pre': [95417]},
    95602: {'lvl': 40, 'min': 36, 'start': {'U': [260931]}, 'end': {'U': [260931]},       # Sickening Lights
            'obj': {'U': [262169, 261711]}, 'pre': [95601]},
    95427: {'lvl': 41, 'min': 36, 'start': {'U': [260931]}, 'end': {'U': [260931]},       # Twilight No More!
            'obj': {'U': [256899]}, 'pre': [95602]},
    95418: {'lvl': 40, 'min': 36, 'start': {'U': [260931]}, 'end': {'U': [256710]},       # Spread the Word
            'pre': [95427]},
    95420: {'lvl': 40, 'min': 36, 'start': {'U': [256710]}, 'end': {'U': [255829]},       # Land of Giants
            'pre': [95418]},
    95424: {'lvl': 41, 'min': 36, 'start': {'U': [255829]}, 'end': {'U': [255829]},       # Might Makes Right
            'obj': {'U': [260968, 261497, 260973]}, 'pre': [95420]},
    95425: {'lvl': 42, 'min': 36, 'start': {'U': [255829]}, 'end': {'U': [255829]},       # Unworthy Champion
            'obj': {'U': [260973]}, 'pre': [95424]},
    95428: {'lvl': 41, 'min': 36, 'start': {'U': [255829]}, 'end': {'U': [256418]},       # Clugfist's Decree
            'pre': [95425]},
    94744: {'lvl': 43, 'min': 38, 'start': {'U': [256418]}, 'end': {'U': [258570]},       # The Wayward Warrior
            'pre': [95428]},
    94745: {'lvl': 44, 'min': 38, 'start': {'U': [258570]}, 'end': {'U': [258570]},       # Carving a Path
            'obj': {'U': [256795, 256797, 256799]}, 'pre': [94744]},
    94748: {'lvl': 44, 'min': 38, 'start': {'U': [258570]}, 'end': {'U': [258570]},       # Break Their Chains
            'obj': {'U': [256797, 256799]}, 'pre': [94745]},
    94768: {'lvl': 46, 'min': 38, 'start': {'U': [258570]}, 'end': {'U': [258570]},       # Bring Me His Head
            'obj': {'U': [256881]}, 'pre': [94748]},
    94975: {'lvl': 42, 'min': 38, 'start': {'U': [258570]}, 'end': {'U': [258570]},       # A Token of Vengeance
            'pre': [94768]},
    95278: {'lvl': 45, 'min': 38, 'start': {'U': [258570]}, 'end': {'U': [256418]},       # It Is Time, Brother...
            'pre': [94768]},
    94972: {'lvl': 44, 'min': 39, 'start': {'U': [256710]}, 'end': {'U': [256710]},       # Tome of Twilight
            'pre': [95278]},
    94968: {'lvl': 45, 'min': 40, 'start': {'U': [256418]}, 'end': {'U': [256418]},       # Eye of Mugg
            'pre': [95278]},
    94973: {'lvl': 41, 'min': 38, 'race': HORDE, 'end': {'U': [256657]}},                  # Krol'dok Moulding (Tunk drop)

    # --- The Drowned City (off the Stranglethorn coast) ---
    97130: {'lvl': 40, 'min': 34, 'start': {'U': [31439]}, 'end': {'U': [31439]}},         # Ancient Gurubashi Secrets
    96774: {'lvl': 40, 'min': 30, 'start': {'U': [264074]}, 'end': {'U': [264074]}},       # Ancient Gurubashi Idol
    95789: {'lvl': 40, 'min': 34, 'start': {'U': [773]}, 'end': {'U': [773]}},             # Shady Saltseers
    95791: {'lvl': 40, 'min': 34, 'start': {'U': [773]}, 'end': {'U': [773]}},             # The Saltseer Captain
    95786: {'lvl': 40, 'min': 30, 'start': {'U': [739]}, 'end': {'U': [2277]},            # An Acquaintance in Southshore
            'pre': [205]},
    95787: {'lvl': 40, 'min': 30, 'start': {'U': [2277]}, 'end': {'U': [2277]},           # Take Two With Water
            'pre': [95786]},
    95788: {'lvl': 40, 'min': 30, 'start': {'U': [2277]}, 'end': {'U': [2277]},           # Magics of the Drowned City
            'pre': [95786]},
    95748: {'lvl': 40, 'min': 30, 'start': {'U': [2519]}, 'end': {'U': [2519]},           # The Gurubashi Legends of Old
            'op': [(STRANGLETHORN, 23.0, 12.0)], 'pre': [629]},                            # the Third Troll Legend
    95770: {'lvl': 40, 'min': 30, 'start': {'U': [2519]}, 'end': {'U': [2519]},           # Locating the Lost City
            'op': [(STRANGLETHORN, 21.8, 26.8)], 'pre': [95748]},
    95775: {'lvl': 40, 'min': 30, 'start': {'U': [2519]}, 'end': {'U': [2519]},           # The Drowned City
            'pre': [95770]},
    95773: {'lvl': 37, 'min': 30, 'start': {'U': [2464]}, 'end': {'U': [2464]},           # Enemies in the Water
            'obj': {'U': [262397]}, 'pre': [95770]},                                       # (needs 95748; line)
    95776: {'lvl': 38, 'min': 30, 'start': {'U': [2464]}, 'end': {'U': [2464]},           # The Only Good Brinescale...
            'pre': [95773]},

    # --- Alcaz Prison (Alcaz Island, Dustwallow Marsh) ---
    95194: {'lvl': 53, 'min': 48, 'start': {'U': [332]}, 'end': {'U': [260146]}},          # Our Man in Theramore
    95196: {'lvl': 53, 'min': 48, 'start': {'U': [260146]}, 'end': {'U': [260271]},       # Watch Yer Back
            'pre': [95194]},
    95198: {'lvl': 53, 'min': 48, 'start': {'U': [260271]}, 'end': {'U': [260271]},       # The Return of the King?
            'pre': [95196]},
    96381: {'lvl': 53, 'min': 48, 'start': {'U': [260271]}, 'end': {'U': [260271]},       # A Bit of Wet Work
            'pre': [95198]},
    95262: {'lvl': 53, 'min': 48, 'start': {'U': [260271]}, 'pre': [95198]},               # The Secret Prison
    96772: {'lvl': 53, 'min': 46, 'start': {'U': [20735]}, 'end': {'U': [20735]}},         # The Dragon's Journal
    95283: {'lvl': 53, 'min': 48, 'start': {'U': [3144]}, 'end': {'U': [4791]}},           # The Missing Kor'kron
    95284: {'lvl': 53, 'min': 48, 'start': {'U': [4791]}, 'end': {'U': [260383]},         # The Elite of the Elite
            'pre': [95283]},
    95285: {'lvl': 53, 'min': 48, 'start': {'U': [260383]}, 'end': {'U': [260383]},       # Right Place, Wrong Time
            'pre': [95284]},
    96332: {'lvl': 53, 'min': 48, 'start': {'U': [260383]}, 'end': {'U': [260383]},       # A Little Payback
            'pre': [95285]},
    96334: {'lvl': 53, 'min': 48, 'start': {'U': [260383]}, 'end': {'U': [3144]},         # Blood Red Bandanas
            'pre': [95285]},
    95309: {'lvl': 53, 'min': 48, 'start': {'U': [260383]}, 'end': {'U': [260386]},       # No Orc Left Behind
            'pre': [95285]},
    96335: {'lvl': 53, 'min': 48, 'start': {'U': [264770]}, 'end': {'U': [264770]}},       # The Man in the Iron Chains

    # --- Blackmaw Hold (northern Azshara) ---
    86752: {'lvl': 53, 'min': 47, 'start': {'U': [235903]}, 'end': {'U': [236573]}},       # Report to Rageroar
    86791: {'lvl': 53, 'min': 47, 'start': {'U': [236573]}, 'end': {'U': [236770]},       # Missing Blackmaw Scouts
            'pre': [86752]},
    86777: {'lvl': 53, 'min': 47, 'start': {'U': [236770]}, 'end': {'U': [236770]},       # Master Feardred
            'obj': {'U': [236496]}, 'pre': [86791]},
    86792: {'lvl': 54, 'min': 47, 'start': {'U': [236770]}, 'end': {'U': [236770]},       # Thinning Their Forces
            'obj': {'U': [236874, 236867, 236876]}, 'pre': [86777]},
    86796: {'lvl': 54, 'min': 47, 'start': {'U': [237007]}, 'end': {'U': [236770]},       # Later, Satyr
            'pre': [86792]},
    86797: {'lvl': 53, 'min': 47, 'start': {'U': [236770]}, 'end': {'U': [236573]},       # Return to Rageroar
            'pre': [86796]},
    86798: {'lvl': 55, 'min': 47, 'start': {'U': [236573]}, 'end': {'U': [11555]},        # Timbermaw Reinforcements
            'pre': [86797]},
    87346: {'lvl': 55, 'min': 47, 'start': {'U': [11555]}, 'end': {'U': [11555]},         # Chieftain Bloodmaw
            'obj': {'U': [9462]}, 'pre': [86798]},
    86814: {'lvl': 55, 'min': 47, 'start': {'U': [11555]}, 'end': {'U': [236573]},        # Blackmaw Counter-Offensive
            'op': [(AZSHARA, 66.2, 19.0)], 'pre': [87346]},                                # Prince Halanox
    92065: {'lvl': 60, 'min': 47, 'start': {'U': [236573]}, 'end': {'U': [236573]},       # Blackmaw Reclamation
            'pre': [86814]},
    92070: {'lvl': 55, 'min': 47, 'end': {'U': [249855]}},                                 # A Lost Memento (drop)
    97327: {'lvl': 60, 'min': 55, 'start': {'U': [235903]}, 'end': {'U': [235903]}},       # Blackmaw Pouches
    92069: {'lvl': 58, 'min': 45, 'start': {'U': [8405]}, 'end': {'U': [8405]}},           # Claws That Rend, Tusks That Gore
    92066: {'lvl': 55, 'min': 47, 'start': {'U': [249853]}, 'end': {'U': [249853]}},       # The Twin Bears
    92067: {'lvl': 55, 'min': 45, 'start': {'U': [249717]}, 'end': {'U': [249717]}},       # Feeding Time!
    97173: {'lvl': 59, 'min': 52, 'start': {'U': [31439]}, 'end': {'U': [31439]}},         # Blackmaw Magic
    97198: {'lvl': 59, 'min': 52, 'start': {'U': [259118]}, 'end': {'U': [259118]}},       # Blackmaw Magic
    92345: {'lvl': 55, 'min': 45, 'start': {'U': [239822]}, 'end': {'U': [4217]}},         # Beneath Nordrassil
    92344: {'lvl': 55, 'min': 45, 'start': {'U': [4217]}, 'end': {'U': [4217]},           # Get to the Roots of It
            'pre': [92345]},
    92346: {'lvl': 55, 'min': 45, 'start': {'U': [8587]}, 'end': {'U': [5770]}},           # Beneath Nordrassil
    92343: {'lvl': 55, 'min': 45, 'start': {'U': [5770]}, 'end': {'U': [5770]},           # Get to the Roots of It
            'pre': [92346]},

    # --- The Shaper's Terrace (northern Un'Goro Crater) ---
    95790: {'lvl': 60, 'min': 55, 'race': ALLIANCE, 'end': {'U': [8256]}},                 # Digestible Research (journal)
    95925: {'lvl': 60, 'min': 55, 'start': {'U': [8256]}, 'end': {'U': [8256]}},           # Mapping the Way Forward
    95924: {'lvl': 60, 'min': 55, 'start': {'U': [8256]}, 'end': {'U': [8256]}},           # Panic at the Digsite
    95928: {'lvl': 60, 'min': 55, 'start': {'U': [263445]}, 'end': {'U': [263445]}},       # Crystalline Elements
    97049: {'lvl': 60, 'min': 55, 'start': {'U': [10136]}, 'end': {'U': [10136]}},         # Essence of Seeping Slimes
    95926: {'lvl': 60, 'min': 55, 'start': {'U': [2055]}, 'end': {'U': [2055]}},           # The Dark Crystal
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
    96776: "An'she's Radiance",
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
    # Krol'dok Stronghold
    94881: "Curious Trinkets", 94907: "A Small Favor", 94984: "Tome of Twilight", 94879: "Scraps of Knowledge",
    94886: "The Western Front", 94888: "No Soldier Left Behind", 94889: "Carving a Path",
    94890: "Bring Me His Head", 94983: "Twilight Mementos", 94982: "Eye of Mugg",
    96771: "Vengeance of the Highborne", 94980: "Krol'dok Moulding",
    93786: "A Message in Blood", 93787: "Food for the Taking", 94483: "Show Them How It's Done",
    94672: "Encroaching Twilight", 94680: "Twilight Missives", 94727: "Digging for Answers",
    95417: "The Purple Ones", 95601: "The Purple Ones", 95602: "Sickening Lights", 95427: "Twilight No More!",
    95418: "Spread the Word", 95420: "Land of Giants", 95424: "Might Makes Right", 95425: "Unworthy Champion",
    95428: "Clugfist's Decree", 94744: "The Wayward Warrior", 94745: "Carving a Path",
    94748: "Break Their Chains", 94768: "Bring Me His Head", 94975: "A Token of Vengeance",
    95278: "It Is Time, Brother...", 94972: "Tome of Twilight", 94968: "Eye of Mugg", 94973: "Krol'dok Moulding",
    # The Drowned City
    97130: "Ancient Gurubashi Secrets", 96774: "Ancient Gurubashi Idol", 95789: "Shady Saltseers",
    95791: "The Saltseer Captain", 95786: "An Acquaintance in Southshore", 95787: "Take Two With Water",
    95788: "Magics of the Drowned City", 95748: "The Gurubashi Legends of Old", 95770: "Locating the Lost City",
    95775: "The Drowned City", 95773: "Enemies in the Water", 95776: "The Only Good Brinescale...",
    # Alcaz Prison
    95194: "Our Man in Theramore", 95196: "Watch Yer Back", 95198: "The Return of the King?",
    96381: "A Bit of Wet Work", 95262: "The Secret Prison", 96772: "The Dragon's Journal",
    95283: "The Missing Kor'kron", 95284: "The Elite of the Elite", 95285: "Right Place, Wrong Time",
    96332: "A Little Payback", 96334: "Blood Red Bandanas", 95309: "No Orc Left Behind",
    96335: "The Man in the Iron Chains",
    # Blackmaw Hold
    86752: "Report to Rageroar", 86791: "Missing Blackmaw Scouts", 86777: "Master Feardred",
    86792: "Thinning Their Forces", 86796: "Later, Satyr", 86797: "Return to Rageroar",
    86798: "Timbermaw Reinforcements", 87346: "Chieftain Bloodmaw", 86814: "Blackmaw Counter-Offensive",
    92065: "Blackmaw Reclamation", 92070: "A Lost Memento", 97327: "Blackmaw Pouches",
    92069: "Claws That Rend, Tusks That Gore", 92066: "The Twin Bears", 92067: "Feeding Time!",
    97173: "Blackmaw Magic", 97198: "Blackmaw Magic", 92345: "Beneath Nordrassil",
    92344: "Get to the Roots of It", 92346: "Beneath Nordrassil", 92343: "Get to the Roots of It",
    # The Shaper's Terrace
    95790: "Digestible Research", 95925: "Mapping the Way Forward", 95924: "Panic at the Digsite",
    95928: "Crystalline Elements", 97049: "Essence of Seeping Slimes", 95926: "The Dark Crystal",
}

# Dungeon quests of the Forever-only dungeons, by ID (most givers are unknown or inside, so CURATED's
# title + giver match can't find them).
_HOT, _ROL, _EXC, _DAL = "The Hall of Thanes", "Ruins of Lordaeron", "Excavation Site: Wetlands", "City of Dalaran"
DUNGEON = {}
for _qids, _dn in (
        ((96393, 96394, 96395, 96403), _HOT),
        ((92421, 92422, 92401, 95216, 97288, 95250, 95195, 95189, 95204, 92415), _ROL),
        ((98815, 95697, 95682, 95646, 95772, 95647, 95810, 95664), _EXC),
        ((92457, 92458, 92456, 92489, 96984, 96988, 96986, 96987), _DAL),
        ((94984, 94983, 94982, 96771, 94980, 94975, 94972, 94968, 94973), "Krol'dok Stronghold"),
        ((97130, 96774, 95789, 95791, 95787, 95788, 95775, 95776), "The Drowned City"),
        ((96381, 95262, 96772, 96332, 96334, 95309, 96335), "Alcaz Prison"),
        ((92065, 92070, 97327, 92069, 92066, 92067, 97173, 97198, 92344, 92343), "Blackmaw Hold"),
        ((95790, 95925, 95924, 95928, 97049, 95926), "The Shaper's Terrace")):
    for _q in _qids:
        DUNGEON[_q] = _dn

INS = {
    93404: "Maraudon",
    92753: "The Deadmines",
    96800: "Scarlet Monastery",
    96776: "Maraudon",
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
