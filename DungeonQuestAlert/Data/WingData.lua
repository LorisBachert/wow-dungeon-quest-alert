-- Wings of the dungeons that have them (hand-maintained, 3.7.0). Used by the dungeon checklist to say where
-- an objective is: "Kill High Inquisitor Whitemane · Cathedral".
--   npcs   = { [npcID] = enUS name }: bosses (and named NPCs) of the wing. An objective is placed by its
--            item's droppers (loot table) or by the NPC name in its text (enUS here, else the localized name
--            the addon has seen).
--   quests = { [questID] = wing index }: quests whose objectives are all in one wing (objects, items without
--            a boss), used when no NPC matches.
-- Written from the Classic dungeon layouts; the whole file is -- verify (Forever may differ).
local _, ns = ...

ns.WingData = {
  [796] = {   -- Scarlet Monastery
    { name = "Graveyard", npcs = { [3983] = "Interrogator Vishas", [4543] = "Bloodmage Thalnos",
      [6490] = "Azshir the Sleepless", [6488] = "Fallen Champion", [6489] = "Ironspine" } },
    { name = "Library", npcs = { [3974] = "Houndmaster Loksey", [6487] = "Arcanist Doan" } },
    { name = "Armory", npcs = { [3975] = "Herod" } },
    { name = "Cathedral", npcs = { [3976] = "Scarlet Commander Mograine", [3977] = "High Inquisitor Whitemane",
      [4542] = "High Inquisitor Fairbanks" } },
    quests = { [1049] = 2, [1050] = 2, [1160] = 2, [1951] = 2 },
  },
  [2557] = {  -- Dire Maul
    { name = "East", npcs = { [14354] = "Pusillin", [11490] = "Zevrim Thornhoof", [13280] = "Hydrospawn",
      [14327] = "Lethtendris", [11492] = "Alzzin the Wildshaper", [16097] = "Isalien" } },
    { name = "West", npcs = { [11489] = "Tendris Warpwood", [11488] = "Illyanna Ravenoak",
      [11487] = "Magister Kalendris", [11496] = "Immol'thar", [11486] = "Prince Tortheldrin", [11467] = "Tsu'zee" } },
    { name = "North", npcs = { [14326] = "Guard Mol'dar", [14322] = "Stomper Kreeg", [14321] = "Guard Fengus",
      [14323] = "Guard Slip'kik", [14325] = "Captain Kromcrush", [14324] = "Cho'Rush the Observer",
      [11501] = "King Gordok" } },
    quests = { [7441] = 1, [7463] = 1, [7488] = 1, [7489] = 1, [5526] = 1,
               [7461] = 2, [7481] = 2, [7482] = 2, [7581] = 2,
               [5525] = 3, [7429] = 3, [5528] = 3, [7703] = 3 },
  },
  [2100] = {  -- Maraudon
    { name = "Orange", npcs = { [13282] = "Noxxion", [12258] = "Razorlash" } },
    { name = "Purple", npcs = { [12236] = "Lord Vyletongue", [12237] = "Meshlok the Harvester" } },
    { name = "Inner", npcs = { [12225] = "Celebras the Cursed", [12203] = "Landslide", [13601] = "Tinkerer Gizlock",
      [13596] = "Rotgrip", [12201] = "Princess Theradras" } },
    quests = { [7046] = 3, [7064] = 3, [7065] = 3, [7066] = 3 },
  },
  [1583] = {  -- Blackrock Spire
    { name = "Lower", npcs = { [9196] = "Highlord Omokk", [9236] = "Shadow Hunter Vosh'gajin",
      [9237] = "War Master Voone", [10596] = "Mother Smolderweb", [10584] = "Urok Doomhowl",
      [9736] = "Quartermaster Zigris", [10220] = "Halycon", [10268] = "Gizrul the Slavener",
      [9568] = "Overlord Wyrmthalak", [9596] = "Bannok Grimaxe" } },
    { name = "Upper", npcs = { [9816] = "Pyroguard Emberseer", [10264] = "Solakar Flamewreath",
      [10899] = "Goraluk Anvilcrack", [10429] = "Warchief Rend Blackhand", [10339] = "Gyth", [10430] = "The Beast",
      [10363] = "General Drakkisath", [10509] = "Jed Runewatcher" } },
    quests = { [4701] = 1, [4724] = 1, [4742] = 1, [4866] = 1, [4867] = 1, [4903] = 1, [4862] = 1, [5306] = 1,
               [4974] = 2, [5102] = 2, [6821] = 2 },
  },
  [2017] = {  -- Stratholme
    { name = "Living side", npcs = { [10808] = "Timmy the Cruel", [11032] = "Malor the Zealous",
      [10997] = "Cannon Master Willey", [10811] = "Archivist Galford", [10813] = "Balnazzar",
      [10558] = "Hearthsinger Forresten", [10516] = "The Unforgiven", [11120] = "Crimson Hammersmith",
      [11058] = "Fras Siabi", [10393] = "Skul" } },
    { name = "Undead side", npcs = { [10436] = "Baroness Anastari", [10437] = "Nerub'enkan",
      [10438] = "Maleki the Pallid", [10435] = "Magistrate Barthilas", [10439] = "Ramstein the Gorger",
      [10440] = "Baron Rivendare", [11121] = "Black Guard Swordsmith" } },
    quests = { [5212] = 1, [5213] = 1, [5251] = 1, [5243] = 1, [5848] = 1, [5263] = 2, [6163] = 2, [5125] = 2 },
  },
}
