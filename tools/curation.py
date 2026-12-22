"""Manual curation for the dungeon quest classification."""

# Dungeon display name -> regex patterns found in quest texts
DUNGEON_NAMES = {
    "Ragefire Chasm": [r"Ragefire"],
    "Wailing Caverns": [r"Wailing Caverns"],
    "The Deadmines": [r"Dead ?mines"],
    "Shadowfang Keep": [r"Shadowfang"],
    "Blackfathom Deeps": [r"Blackfathom"],
    "The Stockade": [r"Stockades?\b"],
    "Gnomeregan": [r"Gnomeregan"],
    "Razorfen Kraul": [r"Razorfen Kraul"],
    "Scarlet Monastery": [r"Scarlet Monastery"],
    "Razorfen Downs": [r"Razorfen Downs"],
    "Uldaman": [r"Uldaman"],
    "Zul'Farrak": [r"Zul'?Farrak"],
    "Maraudon": [r"Maraudon"],
    "Blackrock Depths": [r"Blackrock Depths", r"Shadowforge City", r"Grim Guzzler"],
    "Blackrock Spire": [r"Blackrock Spire"],
    "Dire Maul": [r"Dire Maul"],
    "Stratholme": [r"Stratholme"],
    "Scholomance": [r"Scholomance"],
}

# Quests mentioning these are raid quests and are excluded.
RAID_WORDS = ["Molten Core", "Blackwing Lair", "Onyxia's Lair", "Zul'Gurub", "Ahn'Qiraj",
              "Naxxramas", "Ragnaros", "Nefarian"]

DUNGEON_NAMES["Sunken Temple"] = [r"Sunken Temple", r"Temple of Atal'?Hakkar"]

# Instance creature id -> dungeon (from reviewing unresolved candidates).
UNIT_DUNGEON = {}
def _add(dungeon, *ids):
    for i in ids:
        UNIT_DUNGEON[i] = dungeon

_add("The Deadmines", 639)
_add("Scarlet Monastery", 3974, 3975, 3976, 3977)
_add("Razorfen Kraul", 4421, 4424, 4428, 4515, 4516, 4517, 4518, 4519)
_add("Razorfen Downs", 8516)
_add("Sunken Temple", 5710, 8443)
_add("Blackrock Depths", 9056, 9020, 9019, 9033, 8983, 8895, 9545, 9547, 9554, 10043, 9021)
_add("Blackrock Spire", 10220, 9196, 9568, 9237, 10584, 10339, 10447, 10814, 10442)
_add("Stratholme", 10439, 10414, 10416, 10417, 10917)
_add("Maraudon", 13716)
_add("Dire Maul", 11496, 11486, 14325, 11441, 14351, 11445, 11444, 11450, 11448, 14321, 14326, 14322, 14368)
_add("Ragefire Chasm", 11322, 11324)

# Quests that must never be included (non-dungeon or not obtainable), by quest id.
EXCLUDE = {
    619,                              # Enticing Negolash (Stranglethorn, not Dire Maul)
    9257, 9269, 9270, 9271,           # Atiesh (Naxxramas raid chain)
    8926, 8927, 8937, 8944,           # Just Compensation (set reward exchange, no dungeon task)
    5063, 5067, 5068, 5166, 5167,     # crafting catalogue turn-ins
}

# areaID (pfQuest zone id) -> (English name, Classic-era uiMapID, modern uiMapID).
# At runtime the addon first matches zones by their client-localized names
# (C_Map.GetAreaInfo vs C_Map.GetMapInfo), then falls back to these IDs.
ZONE_MAPS = {
    1: ("Dun Morogh", 1426, 27), 3: ("Badlands", 1418, 15), 4: ("Blasted Lands", 1419, 17),
    8: ("Swamp of Sorrows", 1435, 51), 10: ("Duskwood", 1431, 47), 11: ("Wetlands", 1437, 56),
    12: ("Elwynn Forest", 1429, 37), 14: ("Durotar", 1411, 1), 15: ("Dustwallow Marsh", 1445, 70),
    16: ("Azshara", 1447, 76), 17: ("The Barrens", 1413, 10), 28: ("Western Plaguelands", 1422, 22),
    33: ("Stranglethorn Vale", 1434, 224), 36: ("Alterac Mountains", 1416, 0), 38: ("Loch Modan", 1432, 48),
    40: ("Westfall", 1436, 52), 41: ("Deadwind Pass", 1430, 42), 44: ("Redridge Mountains", 1433, 49),
    45: ("Arathi Highlands", 1417, 14), 46: ("Burning Steppes", 1428, 36), 47: ("The Hinterlands", 1425, 26),
    51: ("Searing Gorge", 1427, 32), 85: ("Tirisfal Glades", 1420, 18), 130: ("Silverpine Forest", 1421, 21),
    139: ("Eastern Plaguelands", 1423, 23), 141: ("Teldrassil", 1438, 57), 148: ("Darkshore", 1439, 62),
    215: ("Mulgore", 1412, 7), 267: ("Hillsbrad Foothills", 1424, 25), 331: ("Ashenvale", 1440, 63),
    357: ("Feralas", 1444, 69), 361: ("Felwood", 1448, 77), 400: ("Thousand Needles", 1441, 64),
    405: ("Desolace", 1443, 66), 406: ("Stonetalon Mountains", 1442, 65), 440: ("Tanaris", 1446, 71),
    490: ("Un'Goro Crater", 1449, 78), 493: ("Moonglade", 1450, 80), 618: ("Winterspring", 1452, 83),
    1377: ("Silithus", 1451, 81), 1497: ("Undercity", 1458, 90), 1519: ("Stormwind City", 1453, 84),
    1537: ("Ironforge", 1455, 87), 1637: ("Orgrimmar", 1454, 85), 1638: ("Thunder Bluff", 1456, 88),
    1657: ("Darnassus", 1457, 89),
    16651: ("Shen'dralas", 2652, 0),   # Forever zone south of Desolace (see forever_extras.py)
    16591: ("Riverglades", 2548, 0),   # Forever zone (Krol'dok Stronghold), wago UiMap 1.60.1.71309
}

# pfQuest lists a spawn once per zone map that covers it (Thunder Bluff also on the Mulgore and Desolace
# maps). build.py merges those copies and keeps one zone: the one named here, else a city map, else the
# map where the spot lies most centrally. These spots sit at a zone's edge, where that guess is wrong.
# ('U' | 'O', id) -> zone area ID.
SPAWN_ZONE = {
    ('U', 1182): 405,    # Brother Anton, Nijel's Point, Desolace
    ('U', 10182): 405,   # Rexxar, Desolace
    ('U', 11715): 405,   # Talendria, Nijel's Point
    ('U', 13698): 405,   # Keeper Marandis, Nijel's Point
    ('U', 1855): 139,    # Tirion Fordring, Eastern Plaguelands
    ('U', 2216): 267,    # Apothecary Lydon, Tarren Mill, Hillsbrad
    ('U', 6768): 36,     # Lord Jorach Ravenholdt, Ravenholdt Manor, Alterac Mountains
    ('U', 6868): 3,      # Jarkal Mossmeld, Kargath, Badlands
    ('U', 9078): 3,      # Shadowmage Vivian Lagrave, Kargath
    ('U', 9079): 3,      # Hierophant Theodora Mulvadania, Kargath
    ('U', 9084): 3,      # Thunderheart, Kargath
    ('O', 164867): 3,    # WANTED poster, Kargath
    ('O', 164868): 3,    # KILL ON SIGHT poster, Kargath
    ('U', 9619): 490,    # Torwa Pathfinder, Un'Goro Crater
    ('U', 10648): 361,   # Xavaric, Felwood
    ('U', 12866): 17,    # Myriam Moonsinger, Razorfen Downs entrance, The Barrens
    ('O', 19861): 17,    # Henrig Lonebrow's Journal, The Barrens
}
CITY_AREAS = {1497, 1519, 1537, 1637, 1638, 1657}

# Hand-picked dungeon quests: (title, start NPC name, dungeon). Matched against the data by
# title + giver, so IDs, levels, coordinates and prerequisites come from the data source.
CURATED = [
    ("Testing an Enemy's Strength", "Rahauro", "Ragefire Chasm"),
    ("Searching for the Lost Satchel", "Rahauro", "Ragefire Chasm"),
    ("The Power to Destroy...", "Varimathras", "Ragefire Chasm"),
    ("Hidden Enemies", "Thrall", "Ragefire Chasm"),
    ("Slaying the Beast", "Neeru Fireblade", "Ragefire Chasm"),
    ("Deviate Hides", "Nalpak", "Wailing Caverns"),
    ("Deviate Eradication", "Ebru", "Wailing Caverns"),
    ("Trouble at the Docks", "Crane Operator Bigglefuzz", "Wailing Caverns"),
    ("Smart Drinks", "Mebok Mizzyrix", "Wailing Caverns"),
    ("Serpentbloom", "Apothecary Zamah", "Wailing Caverns"),
    ("Leaders of the Fang", "Nara Wildmane", "Wailing Caverns"),
    ("Red Silk Bandanas", "Scout Riell", "The Deadmines"),
    ("Collecting Memories", "Wilder Thistlenettle", "The Deadmines"),
    ("Oh Brother. . .", "Wilder Thistlenettle", "The Deadmines"),
    ("Underground Assault", "Shoni the Shilent", "The Deadmines"),
    ("The Defias Brotherhood", "Gryan Stoutmantle", "The Deadmines"),
    ("Deathstalkers in Shadowfang", "High Executor Hadrec", "Shadowfang Keep"),
    ("The Book of Ur", "Keeper Bel'dugur", "Shadowfang Keep"),
    ("Arugal Must Die", "Dalar Dawnweaver", "Shadowfang Keep"),
    ("Knowledge in the Deeps", "Gerrig Bonegrip", "Blackfathom Deeps"),
    ("Researching the Corruption", "Gershala Nightwhisper", "Blackfathom Deeps"),
    ("In Search of Thaelrid", "Dawnwatcher Shaedlass", "Blackfathom Deeps"),
    ("Twilight Falls", "Argent Guard Manados", "Blackfathom Deeps"),
    ("The Essence of Aku'Mai", "Je'neu Sancrea", "Blackfathom Deeps"),
    ("Amongst the Ruins", "Je'neu Sancrea", "Blackfathom Deeps"),
    ("The Fury Runs Deep", "Motley Garmason", "The Stockade"),
    ("What Comes Around...", "Guard Berton", "The Stockade"),
    ("Crime and Punishment", "Councilman Millstipe", "The Stockade"),
    ("Quell The Uprising", "Warden Thelwater", "The Stockade"),
    ("The Color of Blood", "Nikova Raskol", "The Stockade"),
    ("Save Techbot's Brain!", "Tinkmaster Overspark", "Gnomeregan"),
    ("Gnogaine", "Ozzie Togglevolt", "Gnomeregan"),
    ("The Only Cure is More Green Glow", "Ozzie Togglevolt", "Gnomeregan"),
    ("Essential Artificials", "Klockmort Spannerspan", "Gnomeregan"),
    ("Data Rescue", "Master Mechanic Castpipe", "Gnomeregan"),
    ("Rig Wars", "Nogg", "Gnomeregan"),
    ("Gyrodrillmatic Excavationators", "Shoni the Shilent", "Gnomeregan"),
    ("Gnomer-gooooone!", "Scooty", "Gnomeregan"),
    ("Blueleaf Tubers", "Mebok Mizzyrix", "Razorfen Kraul"),
    ("Mortality Wanes", "Heralath Fallowbrook", "Razorfen Kraul"),   # giver inside, turned in to Treshala
    ("The Crone of the Kraul", "Falfindel Waywarder", "Razorfen Kraul"),
    ("A Vengeful Fate", "Auld Stonespire", "Razorfen Kraul"),
    ("Going, Going, Guano!", "Master Apothecary Faranell", "Razorfen Kraul"),
    ("In the Name of the Light", "Raleigh the Devout", "Scarlet Monastery"),
    ("Mythology of the Titans", "Librarian Mae Paledust", "Scarlet Monastery"),
    ("Hearts of Zeal", "Master Apothecary Faranell", "Scarlet Monastery"),
    ("Into The Scarlet Monastery", "Varimathras", "Scarlet Monastery"),
    ("Test of Lore", "Parqual Fintallas", "Scarlet Monastery"),
    ("Compendium of the Fallen", "Sage Truthseeker", "Scarlet Monastery"),
    ("A Host of Evil", "Myriam Moonsinger", "Razorfen Downs"),
    ("Bring the Light", "Archbishop Benedictus", "Razorfen Downs"),
    ("Bring the End", "Andrew Brownell", "Razorfen Downs"),
    ("Scourge of the Downs", "Belnistrasz", "Razorfen Downs"),
    ("Extinguishing the Idol", "Belnistrasz", "Razorfen Downs"),
    ("The Lost Dwarves", "Prospector Stormpike", "Uldaman"),
    ("Agmond's Fate", "Prospector Ironband", "Uldaman"),
    ("Solution to Doom", "Theldurin the Lost", "Uldaman"),
    ("Uldaman Reagent Run", "Ghak Healtouch", "Uldaman"),
    ("Uldaman Reagent Run", "Jarkal Mossmeld", "Uldaman"),
    ("Reclaimed Treasures", "Krom Stoutarm", "Uldaman"),
    ("Necklace Recovery", "Dran Droffers", "Uldaman"),
    ("The Lost Tablets of Will", "Advisor Belgrum", "Uldaman"),
    ("Divino-matic Rod", "Chief Engineer Bilgewhizzle", "Zul'Farrak"),
    ("Scarab Shells", "Tran'rek", "Zul'Farrak"),
    ("Tiara of the Deep", "Tabetha", "Zul'Farrak"),
    ("The Prophecy of Mosh'aru", "Yeh'kinya", "Zul'Farrak"),
    ("Troll Temper", "Trenton Lighthammer", "Zul'Farrak"),
    ("Gahz'rilla", "Wizzle Brassbolts", "Zul'Farrak"),
    ("Nekrum's Medallion", "Thadius Grimshade", "Zul'Farrak"),
    ("The Spider God", "Master Gadrin", "Zul'Farrak"),
    ("Corruption of Earth and Seed", "Keeper Marandis", "Maraudon"),
    ("Corruption of Earth and Seed", "Selendra", "Maraudon"),
    ("Legends of Maraudon", "Cavindra", "Maraudon"),
    ("The Pariah's Instructions", "Centaur Pariah", "Maraudon"),
    ("Shadowshard Fragments", "Archmage Tervosh", "Maraudon"),
    ("Shadowshard Fragments", "Uthel'nay", "Maraudon"),
    ("Twisted Evils", "Willow", "Maraudon"),
    ("Vyletongue Corruption", "Talendria", "Maraudon"),
    ("Vyletongue Corruption", "Vark Battlescar", "Maraudon"),
    ("Seed of Life", "Zaetar's Spirit", "Maraudon"),     # giver inside Maraudon, turned in to Remulos
    ("Rot and Regret", "Woodwyrd", "Maraudon"),          # Forever-only, forever_extras.py
    ("Destruction in Deadmines", "Alba Fairmoon", "The Deadmines"),   # Forever-only
    ("Past Due", "Magus Olvek", "Scarlet Monastery"),    # Forever-only
    ("An'she's Radiance", "Olana Brighthoof", "Maraudon"),   # Forever-only
    # Sunken Temple: the classifier misses these (tablets / fetishes also have outside spawns in pfQuest,
    # Marvon's two quests have no objectives and end at an object inside)
    ("The Temple of Atal'Hakkar", "Fel'zerul", "Sunken Temple"),
    ("Into The Temple of Atal'Hakkar", "Brohann Caskbelly", "Sunken Temple"),
    ("Into the Depths", "Marvon Rivetseeker", "Sunken Temple"),
    ("Secret of the Circle", "Marvon Rivetseeker", "Sunken Temple"),
    ("Dark Iron Legacy", "Franclorn Forgewright", "Blackrock Depths"),
    ("Ribbly Screwspigot", "Yuka Screwspigot", "Blackrock Depths"),
    ("Hurley Blackbreath", "Ragnar Thunderbrew", "Blackrock Depths"),
    ("Lost Thunderbrew Recipe", "Shadowmage Vivian Lagrave", "Blackrock Depths"),
    ("Incendius!", "Jalinda Sprig", "Blackrock Depths"),
    ("The Heart of the Mountain", "Maxwort Uberglint", "Blackrock Depths"),
    ("The Rise of the Machines", "Lotwil Veriatus", "Blackrock Depths"),
    ("Disharmony of Fire", "Thunderheart", "Blackrock Depths"),
    ("The Royal Rescue", "Thrall", "Blackrock Depths"),
    ("The Fate of the Kingdom", "King Magni Bronzebeard", "Blackrock Depths"),
    ("A Taste of Flame", "Cyrus Therepentous", "Blackrock Depths"),
    ("Attunement to the Core", "Lothos Riftwaker", "Blackrock Depths"),
    ("The Darkstone Tablet", "Shadowmage Vivian Lagrave", "Blackrock Spire"),
    ("Mother's Milk", "Ragged John", "Blackrock Spire"),
    ("En-Ay-Es-Tee-Why", "Kibler", "Blackrock Spire"),
    ("Put Her Down", "Helendis Riverhorn", "Blackrock Spire"),
    ("Seal of Ascension", "Vaelan", "Blackrock Spire"),
    ("Kibler's Exotic Pets", "Kibler", "Blackrock Spire"),
    ("For The Horde!", "Thrall", "Blackrock Spire"),
    ("Elven Legends", "Scholar Runethorn", "Dire Maul"),
    ("Elven Legends", "Sage Korolusk", "Dire Maul"),
    ("Pusillin and the Elder Azj'Tordin", "Azj'Tordin", "Dire Maul"),
    ("Lethtendris's Web", "Latronicus Moonspear", "Dire Maul"),
    ("Lethtendris's Web", "Talo Thornhoof", "Dire Maul"),
    ("Shards of the Felvine", "Rabine Saturna", "Dire Maul"),
    ("Houses of the Holy", "Leonid Barthalomew the Revered", "Stratholme"),
    ("Of Love and Family", "Artist Renfray", "Stratholme"),
    ("The Archivist", "Duke Nicholas Zverenhoff", "Stratholme"),
    ("Dead Man's Plea", "Anthion Harmon", "Stratholme"),
    ("Ramstein", "Nathanos Blightcaller", "Stratholme"),
    ("The Great Fras Siabi", "Smokey LaRue", "Stratholme"),
    ("The Restless Souls", "Egan", "Stratholme"),
    ("The Flesh Does Not Lie", "Betina Bigglezink", "Stratholme"),
    ("The Active Agent", "Betina Bigglezink", "Stratholme"),
    ("Plagued Hatchlings", "Betina Bigglezink", "Scholomance"),
    ("Dawn's Gambit", "Betina Bigglezink", "Scholomance"),
    ("Doctor Theolen Krastinov, the Butcher", "Eva Sarkhoff", "Scholomance"),
    ("Krastinov's Bag of Horrors", "Eva Sarkhoff", "Scholomance"),
    ("Kirtonos the Herald", "Eva Sarkhoff", "Scholomance"),
    ("The Lich, Ras Frostwhisper", "Magistrate Marduke", "Scholomance"),
    ("Barov Family Fortune", "Weldon Barov", "Scholomance"),
    ("Barov Family Fortune", "Alexi Barov", "Scholomance"),
]

# Hand-picked dungeon quests without a start NPC (started by an item dropped inside), by quest id.
# 3.14.0: also the quests ForeverDungeonJournal lists that the classifier misses (item-started, or a title used by
# several steps of one chain).
CURATED_IDS = {
    3373: "Sunken Temple",   # The Essence of Eranikus: Shade of Eranikus drops the item, turned in at the Essence Font
    # 3.14.0, second round (the rest of ForeverDungeonJournal's lists, all dungeons)
    6981: "Wailing Caverns",      # The Glowing Shard (item-started)
    6922: "Blackfathom Deeps",    # Baron Aquanis (item-started, Horde)
    1806: "Shadowfang Keep",      # The Test of Righteousness (Paladin; parts also from the Deadmines and BFD)
    2904: "Gnomeregan",           # A Fine Mess (escort Kernobee)
    2948: "Gnomeregan",           # Gnome Improvement (Alliance)
    2950: "Gnomeregan",           # Nogg's Ring Redo (Horde)
    2951: "Gnomeregan",           # The Sparklematic 5200! (object inside)
    6522: "Razorfen Kraul",       # An Unholy Alliance (item-started)
    6521: "Razorfen Downs",       # An Unholy Alliance (after the Razorfen Kraul part)
    1051: "Scarlet Monastery",    # Vorrel's Revenge (Graveyard, Horde)
    2240: "Uldaman",              # The Hidden Chamber (Baelog, inside)
    2278: "Uldaman",              # The Platinum Discs (the Discs of Norgannon, inside)
    2279: "Uldaman",              # The Platinum Discs (Alliance part)
    2280: "Uldaman",              # The Platinum Discs (Horde part)
    2418: "Uldaman",              # Power Stones
    # Blackrock Depths
    4083: "Blackrock Depths",   # The Spectral Chalice (Mining; the chalice is an object inside)
    4201: "Blackrock Depths",   # The Love Potion (Mistress Nagmara, inside)
    4322: "Blackrock Depths",   # Jail Break! (Marshal Windsor, inside)
    7201: "Blackrock Depths",   # The Last Element (Horde)
    # Blackrock Spire
    4735: "Blackrock Spire",    # Egg Collection
    4743: "Blackrock Spire",    # Seal of Ascension (the Upper part)
    4903: "Blackrock Spire",    # Warlord's Command (item-started, Horde)
    4982: "Blackrock Spire",    # Bijou's Belongings (Horde)
    5001: "Blackrock Spire",    # Bijou's Belongings (Alliance)
    5047: "Blackrock Spire",    # Finkle Einhorn, At Your Service! (inside, after skinning The Beast)
    5089: "Blackrock Spire",    # General Drakkisath's Command (item from Overlord Wyrmthalak, Alliance)
    5160: "Blackrock Spire",    # The Matron Protectorate (Awbee, inside)
    6502: "Blackrock Spire",    # Drakefire Amulet (Onyxia attunement, Alliance)
    6602: "Blackrock Spire",    # Blood of the Black Dragon Champion (Onyxia attunement, Horde)
    # Dire Maul
    5247: "Dire Maul",          # Fragments of the Past (Alliance)
    7483: "Dire Maul",          # Libram of Rapidity (Alliance)
    7498: "Dire Maul", 7499: "Dire Maul", 7500: "Dire Maul", 7501: "Dire Maul", 7502: "Dire Maul",
    7503: "Dire Maul", 7504: "Dire Maul", 7505: "Dire Maul", 7506: "Dire Maul",   # class books (CLASS)
    7507: "Dire Maul",          # Foror's Compendium (item-started)
    7631: "Dire Maul",          # Dreadsteed of Xoroth (Warlock)
    # Stratholme
    5122: "Stratholme",         # The Medallion of Faith (Aurius, inside)
    5262: "Stratholme",         # The Truth Comes Crashing Down (Head of Balnazzar)
    5463: "Stratholme",         # Menethil's Gift
    # Scholomance
    5505: "Scholomance",        # The Key to Scholomance (Alliance)
    5511: "Scholomance",        # The Key to Scholomance (Horde)
    5582: "Scholomance",        # Healthy Dragon Scale (item-started, repeatable)
}

# Class masks pfQuest lacks (item-started class books of Dire Maul North; the item drops for any class).
# Factions pfQuest has as neutral, by ForeverDungeonJournal (3.14.0): the giver serves one faction only.
FACTION = {
    1198: "A",   # In Search of Thaelrid (Dawnwatcher Shaedlass, Darnassus)
    4081: "H",   # KILL ON SIGHT: Dark Iron Dwarves (Kargath bounty board)
    4082: "H",   # KILL ON SIGHT: High Ranking Dark Iron Officials (Kargath bounty board)
    4903: "H",   # Warlord's Command (turned in to Warlord Goretooth, Kargath)
    6522: "H",   # An Unholy Alliance (turned in to Varimathras, Undercity)
    # checked on Wowhead Forever / Warcraft Wiki (2026-12-22): both factions
    2770: "N",   # Gahz'rilla (Wizzle Brassbolts, Shimmering Flats; The Brassbolts Brothers is an optional lead-in)
    7483: "N", 7484: "N", 7485: "N",   # Librams (Lorekeeper Lydros; the Horde IDs 7478-7480 don't exist on Forever)
    96395: "N",  # An Ancient Grudge (Ghostly Attendant, inside)
    96403: "N",  # Important Heirlooms (Thom Filch, Gadgetzan reputation)
}

# Prerequisites pfQuest gives that the quest doesn't need (3.14.0, checked 2026-12-22).
PRE = {
    2770: [],                                # Gahz'rilla: no prerequisite but level 40
    7483: [], 7484: [], 7485: [],            # Librams: turned in by anyone with the libram
}

# Profession skill lines pfQuest lacks: The Spectral Chalice needs Mining (186).
SKILL = {4083: 186}

CLASS = {7498: 8, 7499: 1, 7500: 128, 7501: 2, 7502: 256, 7503: 4, 7504: 16, 7505: 64, 7506: 1024}

# 3.14.0: quests that are no dungeon quests of their own, checked against ForeverDungeonJournal's main lists
# (2026-12-22) for the level 50+ dungeons. A quest here that another dungeon quest needs stays in the data as a chain
# step (e.g. Marshal Windsor before Jail Break!).
NOT_DUNGEON = {
    # Dire Maul
    1193, 7429,                 # A Broken Trap, Free Knot! (repeatable)
    5528,                       # The Gordok Taste Test
    7508,                       # The Forging of Quel'Serrar (Onyxia)
    8948, 8950, 8967, 8990,     # Tier 0.5 (Anthion, Valthalak)
    # Blackrock Spire
    4981,                       # Operative Bijou (breadcrumb to Bijou's Belongings)
    5306,                       # Snakestone of the Shadow Huntress (Blacksmithing)
    6821,                       # Eye of the Emberseer (Hydraxian Waterlords)
    8966, 8989, 8995,           # Tier 0.5 (Valthalak)
    # Blackrock Depths
    3906, 3981,                 # Disharmony of Flame, Commander Gor'shak (steps before Disharmony of Fire / What Is Going On?)
    4241, 4282,                 # Marshal Windsor, A Shred of Hope (steps before Jail Break!)
    4262,                       # Overmaster Pyron (step before Incendius!)
    4295,                       # Rocknot's Ale
    4341, 4342,                 # Kharan Mighthammer, Kharan's Tale (steps before The Fate of the Kingdom)
    8961, 9015,                 # Tier 0.5 (Three Kings of Flame, The Challenge)
    # Stratholme
    5305, 5307,                 # Sweet Serenity, Corruption (Blacksmithing)
    6148,                       # The Scarlet Oracle, Demetria
    # Scholomance
    5803, 5804,                 # Araj's Scarab (steps before The Key to Scholomance)
    7668,                       # The Darkreaver Menace (duplicate of 8258)
    7478, 7479, 7480,           # Horde Libram IDs: not on Wowhead Forever (404); 7483-7485 are for both factions
    8969, 8992,                 # Tier 0.5 (Valthalak)
}

# 3.14.0: dungeons with wings are split into one dungeon per wing (ForeverDungeonJournal's split). A wing gets an
# area ID of its own outside the client's range: 900000 + base area * 10 + wing number.
WINGS = {
    "Scarlet Monastery": ["Graveyard", "Library", "Armory", "Cathedral"],
    "Dire Maul": ["East", "West", "North"],
    "Stratholme": ["Living", "Undead"],
    "Blackrock Spire": ["Lower", "Upper"],
}
# enUS display names of the wings (default "<dungeon>: <wing>")
WING_NAMES = {("Blackrock Spire", "Lower"): "Lower Blackrock Spire",
              ("Blackrock Spire", "Upper"): "Upper Blackrock Spire"}

# Quest -> its wings, the first is where it is listed (dungeon quests: `d`; steps with objectives inside: `ins`).
# Every quest of a split dungeon needs an entry (the build fails otherwise). From ForeverDungeonJournal's wing lists.
WING_OF = {
    # Scarlet Monastery
    1048: ["Cathedral", "Library", "Armory"],   # Into The Scarlet Monastery: Doan, Herod, Mograine, Whitemane
    1053: ["Cathedral", "Library", "Armory"],   # In the Name of the Light: the same bosses
    1113: ["Graveyard", "Library", "Armory", "Cathedral"],   # Hearts of Zeal: any Scarlet
    1049: ["Library"], 1050: ["Library"], 1160: ["Library"], 1951: ["Library"], 96800: ["Library"],
    1150: ["Graveyard"],
    1051: ["Graveyard"],                        # Test of Endurance (step): Azshir the Sleepless
    # Dire Maul
    7441: ["East"], 7488: ["East"], 7489: ["East"], 5526: ["East"], 7463: ["East"], 7581: ["East"],
    5247: ["East", "West", "North"],            # Fragments of the Past
    7461: ["West"], 7643: ["West"], 7631: ["West"],
    7481: ["West", "North"], 7482: ["West", "North"],   # Elven Legends
    7703: ["North", "West"],                    # Unfinished Gordok Business
    5518: ["North"], 5525: ["North"], 7507: ["North"],
    7483: ["North"], 7484: ["North"], 7485: ["North"],
    7498: ["North"], 7499: ["North"], 7500: ["North"], 7501: ["North"], 7502: ["North"], 7503: ["North"],
    7504: ["North"], 7505: ["North"], 7506: ["North"],
    # Stratholme
    5251: ["Living"], 5262: ["Living"], 5212: ["Living"], 5214: ["Living"], 5848: ["Living"], 5122: ["Living"],
    5282: ["Living"],
    5263: ["Undead"], 5213: ["Undead"], 5243: ["Undead"], 6163: ["Undead"], 5125: ["Undead"], 8945: ["Undead"],
    5463: ["Undead"],
    # Just Compensation (steps before Dead Man's Plea, set exchange)
    8926: ["Undead"], 8927: ["Undead"], 8931: ["Undead"], 8932: ["Undead"], 8933: ["Undead"], 8934: ["Undead"],
    8936: ["Undead"], 8937: ["Undead"], 8938: ["Undead"], 8939: ["Undead"], 8940: ["Undead"], 8943: ["Undead"],
    8944: ["Undead"],
    # Blackrock Spire
    4742: ["Lower"], 5001: ["Lower"], 4982: ["Lower"], 5081: ["Lower"], 4903: ["Lower"], 4701: ["Lower"],
    4724: ["Lower"], 4729: ["Lower"], 4862: ["Lower"], 4866: ["Lower"], 4867: ["Lower"], 5089: ["Lower"],
    4788: ["Lower"],
    4743: ["Upper"], 4735: ["Upper"], 5102: ["Upper"], 4974: ["Upper"], 6569: ["Upper"], 6502: ["Upper"],
    6602: ["Upper"], 5127: ["Upper"], 4726: ["Upper"],   # Broodling Essence: step before Egg Collection
    4764: ["Upper"], 4768: ["Upper"], 5047: ["Upper"], 5160: ["Upper"],
}

# Quests whose objectives are inside the dungeon although pfQuest gives their sources outside spawns, by quest
# id: pfQuest puts Sunken Temple's inside units and tablets (Veyzhak, Zekkis, Atal'ai Tablet) on the Swamp of
# Sorrows map. The build sets `ins` and drops `t` / `to`.
INS = {
    1445: "Sunken Temple",   # The Temple of Atal'Hakkar: Fetishes of Hakkar
    1475: "Sunken Temple",   # Into The Temple of Atal'Hakkar: Atal'ai Tablets
    5463: "Stratholme",      # Menethil's Gift: the keepsake is used inside (no objective in the data)
    7631: "Dire Maul",       # Dreadsteed of Xoroth: the summoning is inside Dire Maul West
}
