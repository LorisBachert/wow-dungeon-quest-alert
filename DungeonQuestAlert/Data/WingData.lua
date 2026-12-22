-- Wings (hand-maintained).
--
-- 3.14.0: Scarlet Monastery, Dire Maul, Stratholme and Blackrock Spire are one dungeon per wing (wing areas in
-- Data.wings, e.g. 925571 = Dire Maul: East). ns.WingAreas[wing area] tells which wing the player is in, for
-- DungeonChecklist:CurrentArea (all wings of a dungeon share one instance map ID):
--   maps  = { uiMapID... }: C_Map.GetBestMapForUnit inside that wing (only Scarlet Monastery known, 302-305)
--   npcs  = { [npcID] = enUS name }: bosses and named NPCs (also the tracker's quest boss marks and the wing of an
--           objective in another wing: "Kill Herod · Armory")
--   trash = { [npcID] = enUS name }: common NPCs of the wing (target / mouseover / nameplate tells the wing)
--
-- ns.WingData[area]: parts of a one-instance dungeon, for the checklist's objective labels
-- ("Kill Celebras the Cursed · Inner"):
--   { { name, npcs = { [npcID] = enUS name } }..., quests = { [questID] = part index } }
--
-- Written from the Classic dungeon layouts (3.7.0) plus ForeverDungeonJournal's wing NPC lists (3.14.0); the whole
-- file is -- verify (Forever may differ).
local _, ns = ...

ns.WingAreas = {
  -- Scarlet Monastery
  [907961] = { maps = { 302 },   -- Graveyard
    npcs = { [3983] = "Interrogator Vishas", [4543] = "Bloodmage Thalnos", [6490] = "Azshir the Sleepless",
      [6488] = "Fallen Champion", [6489] = "Ironspine" },
    trash = { [4283] = "Scarlet Sentry", [4293] = "Scarlet Scryer", [4306] = "Scarlet Torturer",
      [4308] = "Unfettered Spirit", [6426] = "Anguished Dead", [6427] = "Haunting Phantasm" } },
  [907962] = { maps = { 303 },   -- Library
    npcs = { [3974] = "Houndmaster Loksey", [6487] = "Arcanist Doan" },
    trash = { [4287] = "Scarlet Gallant", [4288] = "Scarlet Beastmaster", [4291] = "Scarlet Diviner",
      [4296] = "Scarlet Adept", [4304] = "Scarlet Tracking Hound" } },
  [907963] = { maps = { 304 },   -- Armory
    npcs = { [3975] = "Herod" },
    trash = { [4286] = "Scarlet Soldier", [4289] = "Scarlet Evoker", [4290] = "Scarlet Guardsman",
      [4292] = "Scarlet Protector", [4297] = "Scarlet Conjuror" } },
  [907964] = { maps = { 305 },   -- Cathedral
    npcs = { [3976] = "Scarlet Commander Mograine", [3977] = "High Inquisitor Whitemane",
      [4542] = "High Inquisitor Fairbanks" },
    trash = { [4294] = "Scarlet Sorcerer", [4300] = "Scarlet Wizard", [4301] = "Scarlet Centurion",
      [4302] = "Scarlet Champion", [4303] = "Scarlet Abbot" } },
  -- Dire Maul
  [925571] = {   -- East
    npcs = { [14354] = "Pusillin", [11490] = "Zevrim Thornhoof", [13280] = "Hydrospawn", [14327] = "Lethtendris",
      [11492] = "Alzzin the Wildshaper", [16097] = "Isalien" },
    trash = { [13022] = "Whip Lasher", [13276] = "Wildspawn Imp", [11461] = "Warpwood Guardian",
      [11462] = "Warpwood Treant", [11464] = "Warpwood Tangler", [11465] = "Warpwood Stomper",
      [13021] = "Warpwood Crusher", [13196] = "Phase Lasher", [13197] = "Fel Lash", [11451] = "Wildspawn Satyr",
      [11452] = "Wildspawn Rogue", [11453] = "Wildspawn Trickster", [11454] = "Wildspawn Betrayer",
      [11455] = "Wildspawn Felsworn", [11456] = "Wildspawn Shadowstalker", [11457] = "Wildspawn Hellcaller" } },
  [925572] = {   -- West
    npcs = { [11489] = "Tendris Warpwood", [11488] = "Illyanna Ravenoak", [11487] = "Magister Kalendris",
      [11496] = "Immol'thar", [11486] = "Prince Tortheldrin", [11467] = "Tsu'zee" },
    trash = { [11458] = "Petrified Treant", [11459] = "Ironbark Protector", [11469] = "Eldreth Seether",
      [11470] = "Eldreth Sorcerer", [11471] = "Eldreth Apparition", [11472] = "Eldreth Spirit",
      [11473] = "Eldreth Spectre", [11475] = "Eldreth Phantasm", [11480] = "Arcane Aberration",
      [11483] = "Mana Remnant", [11484] = "Residual Monstrosity" } },
  [925573] = {   -- North
    npcs = { [14326] = "Guard Mol'dar", [14322] = "Stomper Kreeg", [14321] = "Guard Fengus",
      [14323] = "Guard Slip'kik", [14325] = "Captain Kromcrush", [14324] = "Cho'Rush the Observer",
      [11501] = "King Gordok" },
    trash = { [11441] = "Gordok Brute", [11444] = "Gordok Mage-Lord", [11445] = "Gordok Captain",
      [11448] = "Gordok Warlock", [11450] = "Gordok Reaver", [13036] = "Gordok Mastiff" } },
  -- Stratholme
  [920171] = {   -- Living
    npcs = { [10808] = "Timmy the Cruel", [11032] = "Malor the Zealous", [10997] = "Cannon Master Willey",
      [10811] = "Archivist Galford", [10813] = "Balnazzar", [10558] = "Hearthsinger Forresten",
      [10516] = "The Unforgiven", [11120] = "Crimson Hammersmith", [11058] = "Fras Siabi", [10393] = "Skul" },
    trash = { [10418] = "Crimson Guardsman", [10419] = "Crimson Conjuror", [10420] = "Crimson Initiate",
      [10421] = "Crimson Defender", [10422] = "Crimson Sorcerer", [10423] = "Crimson Priest",
      [10424] = "Crimson Gallant", [10425] = "Crimson Battle Mage", [10426] = "Crimson Inquisitor",
      [11043] = "Crimson Monk", [11054] = "Crimson Rifleman" } },
  [920172] = {   -- Undead
    npcs = { [10436] = "Baroness Anastari", [10437] = "Nerub'enkan", [10438] = "Maleki the Pallid",
      [10435] = "Magistrate Barthilas", [10439] = "Ramstein the Gorger", [10440] = "Baron Rivendare",
      [11121] = "Black Guard Swordsmith" },
    trash = { [10394] = "Black Guard Sentry", [10399] = "Thuzadin Acolyte", [10412] = "Crypt Crawler",
      [10413] = "Crypt Beast", [10416] = "Bile Spewer", [10417] = "Venom Belcher" } },
  -- Blackrock Spire
  [915831] = {   -- Lower
    npcs = { [9196] = "Highlord Omokk", [9236] = "Shadow Hunter Vosh'gajin", [9237] = "War Master Voone",
      [10596] = "Mother Smolderweb", [10584] = "Urok Doomhowl", [9736] = "Quartermaster Zigris",
      [10220] = "Halycon", [10268] = "Gizrul the Slavener", [9568] = "Overlord Wyrmthalak",
      [9596] = "Bannok Grimaxe" },
    trash = { [9197] = "Spirestone Battle Mage", [9198] = "Spirestone Mystic", [9199] = "Spirestone Enforcer",
      [9200] = "Spirestone Reaver", [9201] = "Spirestone Ogre Magus", [9239] = "Smolderthorn Mystic",
      [9240] = "Smolderthorn Shadow Priest", [9241] = "Smolderthorn Headhunter", [9259] = "Firebrand Grunt",
      [9261] = "Firebrand Darkweaver", [9264] = "Firebrand Pyromancer", [9262] = "Firebrand Invoker",
      [9583] = "Bloodaxe Veteran", [9692] = "Bloodaxe Raider", [9693] = "Bloodaxe Evoker",
      [9696] = "Bloodaxe Worg", [9716] = "Bloodaxe Warmonger", [9717] = "Bloodaxe Summoner",
      [9265] = "Smolderthorn Shadow Hunter", [9266] = "Smolderthorn Witch Doctor",
      [9267] = "Smolderthorn Axe Thrower", [9268] = "Smolderthorn Berserker", [9269] = "Smolderthorn Seer",
      [9216] = "Spirestone Warlord", [10374] = "Spire Spider", [10375] = "Spire Spiderling" } },
  [915832] = {   -- Upper
    npcs = { [9816] = "Pyroguard Emberseer", [10264] = "Solakar Flamewreath", [10899] = "Goraluk Anvilcrack",
      [10429] = "Warchief Rend Blackhand", [10339] = "Gyth", [10430] = "The Beast",
      [10363] = "General Drakkisath", [10509] = "Jed Runewatcher" },
    trash = { [9096] = "Rage Talon Dragonspawn", [9818] = "Blackhand Summoner", [9819] = "Blackhand Veteran" } },
}

ns.WingData = {
  [2100] = {  -- Maraudon
    { name = "Orange", npcs = { [13282] = "Noxxion", [12258] = "Razorlash" } },
    { name = "Purple", npcs = { [12236] = "Lord Vyletongue", [12237] = "Meshlok the Harvester" } },
    { name = "Inner", npcs = { [12225] = "Celebras the Cursed", [12203] = "Landslide", [13601] = "Tinkerer Gizlock",
      [13596] = "Rotgrip", [12201] = "Princess Theradras" } },
    quests = { [7046] = 3, [7064] = 3, [7065] = 3, [7066] = 3 },
  },
}
