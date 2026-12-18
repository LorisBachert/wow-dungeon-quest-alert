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
    ("Overmaster Pyron", "Jalinda Sprig", "Blackrock Depths"),
    ("Incendius!", "Jalinda Sprig", "Blackrock Depths"),
    ("The Heart of the Mountain", "Maxwort Uberglint", "Blackrock Depths"),
    ("Marshal Windsor", "Marshal Maxwell", "Blackrock Depths"),
    ("The Rise of the Machines", "Lotwil Veriatus", "Blackrock Depths"),
    ("Disharmony of Flame", "Thunderheart", "Blackrock Depths"),
    ("Disharmony of Fire", "Thunderheart", "Blackrock Depths"),
    ("Commander Gor'shak", "Galamav the Marksman", "Blackrock Depths"),
    ("The Royal Rescue", "Thrall", "Blackrock Depths"),
    ("The Fate of the Kingdom", "King Magni Bronzebeard", "Blackrock Depths"),
    ("A Taste of Flame", "Cyrus Therepentous", "Blackrock Depths"),
    ("Attunement to the Core", "Lothos Riftwaker", "Blackrock Depths"),
    ("Warlord's Command", "Warlord Goretooth", "Blackrock Spire"),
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
CURATED_IDS = {
    3373: "Sunken Temple",   # The Essence of Eranikus: Shade of Eranikus drops the item, turned in at the Essence Font
}

# Quests whose objectives are inside the dungeon although pfQuest gives their sources outside spawns, by quest
# id: pfQuest puts Sunken Temple's inside units and tablets (Veyzhak, Zekkis, Atal'ai Tablet) on the Swamp of
# Sorrows map. The build sets `ins` and drops `t` / `to`.
INS = {
    1445: "Sunken Temple",   # The Temple of Atal'Hakkar: Fetishes of Hakkar
    1475: "Sunken Temple",   # Into The Temple of Atal'Hakkar: Atal'ai Tablets
}
