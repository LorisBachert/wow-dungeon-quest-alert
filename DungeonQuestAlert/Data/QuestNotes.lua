-- Dungeon quest notes (hand-maintained, 3.10.0): where a quest's work is done, what to do, and whether it
-- is worth the effort.
--   w    = where the objectives are done: "out" = outside the instance (the dungeon's outer cave or area, or
--          the zone around it), "both" = inside or outside. Default (no w): inside the instance.
--          Routes add a "Complete <quest> (outside the dungeon)" stop for "out" quests.
--   tip  = what to do, shown in the Dungeons tab, the dungeon checklist and its tooltip.
--   skip = why the quest is not worth the effort: shown as "Not worth it", and routes leave it out when the
--          option "Leave out quests not worth the effort" is on.
--   log  = { quest IDs } that must be in the quest log (picked up, not turned in) for this quest to start,
--          e.g. a quest-starting item that only drops while another quest is active. Routes pick those up
--          first and keep them in the log.
-- Sources (checked 2026-12-13): the Warcraft Tavern WoW Forever dungeon quest guides
-- (warcrafttavern.com/forever/guides/<dungeon>-quests, Zul'Farrak, Dire Maul, Scholomance and Stratholme
-- pages are based on Classic), foreverdb.net. No guide rates quests: every `skip` is a judgement from the
-- effort (drop counts, extra trips, crafted items) against the reward. ASCII only (WoW fonts).
local _, ns = ...

ns.QuestNotes = {
  -- The Deadmines
  [166] = { tip = "Kill Edwin VanCleef, the last boss on the ship, and loot his head." },
  [167] = { w = "out", tip = "Foreman Thistlenettle is an elite at the end of the undead mine before the instance portal." },
  [168] = { w = "out", tip = "The Miners' Union Cards drop from the undead elites in the mine before the instance portal." },
  [214] = { w = "both", tip = "Red Silk Bandanas drop from almost every Defias elite inside." },
  [2040] = { tip = "Kill Sneed's Shredder in the lumber camp and loot the Gnoam Sprecklesprocket." },
  [92753] = { tip = "Use the Extra-Destructive Explosives at the forge in Gilnid's chamber." },

  -- Wailing Caverns
  [914] = { tip = "Kill the four Fanglords: Lady Anacondra, Lord Cobrahn, Lord Pythas and Lord Serpentis." },
  [959] = { w = "out", tip = "Mad Magglish wanders the outer cave in front of the instance portal." },
  [962] = { w = "both", tip = "Serpentbloom grows in the outer cave and inside (herbalists see it on the minimap)." },
  [1486] = { w = "both", tip = "Deviate Hides drop from the Deviate beasts in the outer cave and inside.",
    skip = "20 hides at a low drop rate: rarely done in one run, and the reward is small." },
  [1487] = { tip = "Kill 7 each of Deviate Ravager, Viper, Shambler and Deadfang inside." },
  [1491] = { w = "both", tip = "Wailing Essence drops from the ectoplasms in the outer cave and inside." },

  -- Ragefire Chasm
  [5722] = { tip = "Click Maur Grimtotem's corpse in Oggleflint's room (the path to the right early on)." },
  [5723] = { tip = "Kill Ragefire Troggs and Shamans in the first cavern." },
  [5725] = { tip = "The two books drop from the Searing Blade Cultists and Warlocks." },
  [5728] = { tip = "Kill Bazzalan and Jergosh the Invoker." },
  [5761] = { tip = "Kill Taragaman the Hungerer in the middle of the cultist section and loot his heart." },

  -- Shadowfang Keep
  [1013] = { tip = "Take The Book of Ur from the light shelf in Fenrus the Devourer's library." },
  [1014] = { tip = "Kill Archmage Arugal, the last boss, and loot his head." },
  [1098] = { tip = "Free Deathstalker Adamant in the Rethilgore room, then click Deathstalker Vincent's corpse in the courtyard." },
  [1740] = { tip = "A Large Soran'ruk Fragment drops from Shadowfang Darksouls; the small ones are in Blackfathom Deeps." },

  -- Blackfathom Deeps
  [971] = { tip = "The Lorgalis Manuscript lies in an alcove of Ghamoo-ra's room." },
  [1198] = { tip = "Argent Guard Thaelrid waits in an alcove of Ghamoo-ra's room." },
  [1199] = { tip = "Twilight Pendants drop from the Twilight cultists inside." },
  [1200] = { tip = "Kill Twilight Lord Kelris and loot his head." },
  [6561] = { tip = "Kill Twilight Lord Kelris and loot his head." },
  [1275] = { w = "both", tip = "Corrupted Brain Stems drop from satyrs and naga inside and in the outer ruins." },
  [6563] = { w = "out", tip = "The 20 Sapphires of Aku'Mai are crystals on the cave walls leading to the instance portal." },
  [6564] = { log = { 6563 },
    tip = "The Damp Note drops from Blackfathom Tide Priestesses only while The Essence of Aku'Mai is in your quest log." },
  [6565] = { tip = "Kill Lorgus Jett inside." },
  [6921] = { tip = "Click the underwater stone to summon Baron Aquanis; after the fight each player clicks it for a Fathom Core." },

  -- The Stockade
  [377] = { tip = "Kill Dextren Ward and take his hand." },
  [378] = { tip = "Kill Kam Deepfury and take his head." },
  [386] = { tip = "Kill Targorr the Dread and take his head." },
  [387] = { tip = "Kill Defias Prisoners, Convicts and Insurgents in the cell blocks." },
  [388] = { tip = "Red Wool Bandanas drop from the Defias prisoners." },
  [391] = { tip = "Kill Bazil Thredd at the end and take his head." },

  -- Gnomeregan
  [2922] = { w = "out", tip = "Techbot has his own room in the outer area, before the instance portal." },
  [2926] = { w = "out", tip = "Use the empty phial on a dead irradiated trogg (green glow) in the outer area." },
  [2962] = { tip = "Use the heavy phial on a living irradiated mob (green glow) inside; turn in within two hours." },
  [2924] = { w = "both", tip = "Essential Artificials drop from Artificial Extrapolators inside and outside." },
  [2928] = { tip = "Robo-mechanical Guts drop from the mechanical mobs, troggs, slimes and lepers inside." },
  [2929] = { tip = "Kill Mekgineer Thermaplugg, the last boss." },
  [2930] = { w = "both", tip = "Use the punch cards in order: 3005-A outside, B in the Dormitory, C by Electrocutioner 6000, D in the Crowd Pummeler room." },
  [2841] = { tip = "Kill Mekgineer Thermaplugg, loot the combination and open his safe behind him." },
  [2843] = { tip = "Scooty in Booty Bay calibrates the Goblin Transponder." },

  -- Razorfen Kraul
  [1101] = { tip = "Kill Charlga Razorflank, the last boss, and loot her medallion." },
  [1102] = { tip = "Kill Charlga Razorflank, the last boss, and loot her heart." },
  [1109] = { tip = "Kraul Guano drops from the bats after Overlord Ramtusk (they silence)." },
  [1142] = { tip = "Treshala's Pendant is a chance drop from the quilboar inside." },
  [1144] = { tip = "Escort Willix the Importer out of the instance (tent near Charlga); turn in at the portal." },
  [1221] = { tip = "Take the crate, stick and manual from Mebok first; inside, use the crate and send the gopher to dig up 6 tubers." },

  -- Scarlet Monastery
  [1048] = { tip = "Kill Houndmaster Loksey (Library), Herod (Armory), Mograine and Whitemane (Cathedral)." },
  [1053] = { tip = "Kill Houndmaster Loksey (Library), Herod (Armory), Mograine and Whitemane (Cathedral)." },
  [1049] = { tip = "Library: the book is on a shelf in the corner room between the last two hallways." },
  [1050] = { tip = "Library: the book lies on the floor of a hallway, under a window." },
  [1113] = { w = "both", tip = "Hearts of Zeal drop from Scarlet humans in every wing and outside." },
  [1160] = { tip = "Library: the book is on a table in a small room off a red-carpeted hallway." },
  [1951] = { tip = "Library: the book is just inside the last hallway." },
  [96800] = { tip = "Library: kill Arcanist Doan, the last boss of the wing." },

  -- Razorfen Downs
  [3341] = { tip = "Kill Amnennar the Coldbringer, the last boss, and loot his skull." },
  [3636] = { tip = "Kill Amnennar the Coldbringer, the last boss." },
  [3523] = { tip = "Bring the Oathstone to Belnistrasz in his cell inside; everyone should turn it in before the escort." },
  [3525] = { tip = "Escort Belnistrasz to the idol and protect him from the waves." },
  [6626] = { w = "out", tip = "Kill Razorfen Battleguards, Thornweavers and Death's Head Cultists outside the instance." },

  -- Uldaman
  [17] = { w = "both", tip = "Magenta Fungus Caps grow in the outer cave and inside." },
  [2202] = { w = "both", tip = "Magenta Fungus Caps grow in the outer cave and inside." },
  [704] = { w = "out", tip = "The Carved Stone Urns are in the excavation area outside the instance." },
  [709] = { w = "out", tip = "The Tablet of Ryun'eh is in the Ancient Chest just outside the instance." },
  [1360] = { w = "out", tip = "Krom Stoutarm's chest is just outside the instance." },
  [2342] = { w = "out", tip = "The Garrett Family Chest is just outside the instance." },
  [1139] = { tip = "The Tablet of Will stands beside Galgann Firehammer." },
  [2398] = { tip = "Find Baelog inside." },
  [2283] = { w = "both", tip = "The Shattered Necklace drops from Shadowforge dwarves in and around Uldaman.",
    skip = "A long chain that sends you back and forth to Uldaman several times." },
  [2284] = { skip = "A long chain that sends you back and forth to Uldaman several times." },

  -- Zul'Farrak
  [2768] = { tip = "Sergeant Bly carries the Divino-matic Rod (the prisoners on the pyramid)." },
  [2770] = { tip = "Needs the Mallet of Zul'Farrak: strike the gong at the pool near the end to summon Gahz'rilla." },
  [2846] = { tip = "Hydromancer Velratha drops the Tiara of the Deep." },
  [2865] = { tip = "Kill the scarabs (not hostile until attacked) for Uncracked Scarab Shells." },
  [2936] = { tip = "Click the Tablet of Theka near Theka the Martyr." },
  [2991] = { tip = "Free Sergeant Bly's crew on the pyramid; Nekrum Gutchewer drops the medallion." },
  [3042] = { tip = "Troll Temper drops from the elite trolls." },
  [3527] = { tip = "First tablet from Theka the Martyr, second from Hydromancer Velratha." },

  -- Maraudon
  [7028] = { w = "both", tip = "Carvings drop inside; The Nameless Prophet in the outer caves always drops one and respawns quickly." },
  [7029] = { w = "both", tip = "Fill the vial at an orange-crystal pool outside, then use it by the Vylestem Vines inside to heal 8 plants." },
  [7041] = { w = "both", tip = "Fill the vial at an orange-crystal pool outside, then use it by the Vylestem Vines inside to heal 8 plants." },
  [7044] = { tip = "Celebrian Rod from Noxxion, Celebrian Diamond from Lord Vyletongue, then kill Celebras the Cursed." },
  [7046] = { tip = "Follow Celebras the Redeemed and wait for his ritual to finish." },
  [7064] = { tip = "Kill Princess Theradras, the last boss." },
  [7065] = { tip = "Kill Princess Theradras, the last boss." },
  [7066] = { tip = "Zaetar's Spirit appears after Princess Theradras dies; take the seed to Keeper Remulos in Moonglade." },
  [7067] = { w = "out", tip = "Kill The Nameless Prophet, then use the amulet on the five Khans in the outer caves." },
  [7068] = { w = "out", tip = "Shadowshard Rumblers and Smashers in the outer caves drop the fragments." },
  [7070] = { w = "out", tip = "Shadowshard Rumblers and Smashers in the outer caves drop the fragments." },
  [93404] = { w = "both", tip = "Fill the vial at a geyser near Rotgrip inside, then put out Woodwyrd's burning body in Shen'dralas." },
  [96776] = { tip = "Take An'she's Radiance from the Shard of Pure Light behind Landslide." },

  -- Sunken Temple
  [1446] = { tip = "Kill the six trolls on the upper balconies, then Jammal'an, and loot his head." },
  [3528] = { tip = "Summon the Avatar of Hakkar in the Sanctum of the Fallen God and loot the filled egg." },
  [4143] = { tip = "Atal'ai Haze drops from Deep Lurkers, Murk Worms and Saturated Oozes." },
  [4146] = { tip = "Atal'ai Haze drops from Deep Lurkers, Murk Worms and Saturated Oozes." },

  -- Blackrock Depths
  [3802] = { tip = "Kill Fineous Darkvire for Ironfel and bring it to the monument behind Pyromancer Loregrain." },
  [3906] = { w = "out", tip = "Overmaster Pyron patrols in Blackrock Mountain just outside the instance portal." },
  [4262] = { w = "out", tip = "Overmaster Pyron patrols in Blackrock Mountain just outside the instance portal." },
  [3907] = { tip = "Kill Lord Incendius and loot the Tablet of Kurniya." },
  [4263] = { tip = "Kill Lord Incendius." },
  [3981] = { tip = "Loot the Prison Cell Key from High Interrogator Gerstahn and free Gor'shak." },
  [3982] = { tip = "Defend Commander Gor'shak from two waves of elites." },
  [4003] = { tip = "Kill Emperor Dagran Thaurissan without killing Princess Moira." },
  [4362] = { tip = "Kill Emperor Dagran Thaurissan without killing Princess Moira." },
  [4341] = { tip = "Loot the Prison Cell Key from High Interrogator Gerstahn and find Kharan in the cells." },
  [4342] = { tip = "Talk to Kharan Mighthammer through all his dialogue." },
  [4081] = { tip = "Kill Anvilrage Wardens, Guardsmen and Footmen in the Detention Block." },
  [4082] = { tip = "Kill Anvilrage Soldiers, Medics and Officers on the Dark Iron Highway." },
  [4132] = { tip = "Kill General Angerforge in the West Garrison." },
  [4063] = { tip = "Kill Golem Lord Argelmach in the Manufactory; Intact Elemental Cores drop from his constructs." },
  [4126] = { tip = "Break three Thunderbrew Lager Kegs in the Grim Guzzler storage room, then kill Hurley." },
  [4134] = { tip = "Break three Thunderbrew Lager Kegs in the Grim Guzzler storage room, then kill Hurley." },
  [4286] = { tip = "Dark Iron Fanny Packs drop from the Dark Iron dwarves." },

  -- Blackrock Spire
  [4701] = { tip = "Kill Halycon, the wolf boss." },
  [4724] = { tip = "Kill Halycon, the wolf boss." },
  [4729] = { tip = "Use the cage on a Bloodaxe Worg Pup in Hordemar City or Halycon's lair." },
  [4742] = { tip = "Gemstones from War Master Voone, Highlord Omokk and Overlord Wyrmthalak; Vaelan is above the Hordemar City door." },
  [4764] = { tip = "Doomrigger's Coffer is in the Rookery between a standing and a fallen pillar." },
  [4768] = { tip = "The Darkstone Tablet leans against a fallen pillar in the Rookery." },
  [4788] = { tip = "Tablets: behind Shadow Hunter Vosh'gajin and behind War Master Voone." },
  [4862] = { tip = "Loot the spider egg sacs in the Skitterweb Tunnels." },
  [4866] = { tip = "Let Mother Smolderweb poison you with Mother's Milk; do not dispel it." },
  [4867] = { tip = "Put Omokk's Head on a Roughshod Pike at Urok's Tribute Pile to summon Urok Doomhowl." },
  [4974] = { tip = "Kill Warchief Rend Blackhand and loot his head." },
  [4981] = { tip = "Bijou is on a ledge above Hordemar City, up a ramp from Tazz'Alaor." },
  [5081] = { tip = "Kill War Master Voone, Highlord Omokk and Overlord Wyrmthalak." },

  -- Dire Maul
  [5518] = { tip = "Bring Knot 8 Rugged Leather, 4 Bolt of Runecloth, 2 Rune Thread and the Ogre Tannin from upstairs." },
  [5525] = { tip = "The Gordok Shackle Key drops from the Gordok ogres. Do not turn in before the Ogre Suit." },
  [5526] = { tip = "Kill Alzzinn the Wildshaper, loot a Felvine Shard and seal it in the Reliquary of Purity." },
  [7441] = { tip = "Chase Pusillin through Warpwood Quarter and kill him for the Crescent Key and the book." },
  [7461] = { tip = "Kill Immol'thar and Prince Tortheldrin." },
  [7463] = { tip = "Kill Hydrospawn in Dire Maul East." },
  [5247] = { w = "both", tip = "Fill the Empty Water Vial at the Dire Pool in Eldreth Row, outside the instance portals." },
  [7507] = { tip = "Foror's Compendium is found in a Dusty Tome in the Gordok library; turn it in to Lorekeeper Lydros." },
  [7481] = { tip = "Click the remains of Kariel Winthalus beside Lorekeeper Lydros in the Athenaeum and mourn." },
  [7482] = { tip = "Click the remains of Kariel Winthalus beside Lorekeeper Lydros in the Athenaeum and mourn." },
  [7488] = { tip = "Kill Lethtendris in Dire Maul East and loot her web." },
  [7489] = { tip = "Kill Lethtendris in Dire Maul East and loot her web." },
  [7703] = { tip = "Kill Prince Tortheldrin and loot the gauntlet from the chest behind him." },

  -- 3.14.0
  [1806] = { w = "both", tip = "Jordan's Smithing Hammer is in Shadowfang Keep; the Kor Gem comes from Blackfathom Deeps and the Whitestone Oak Lumber from the Deadmines." },

  -- Scholomance
  [5505] = { w = "out", tip = "Hand it in before the run: it gives the Skeleton Key that opens Scholomance." },
  [5511] = { w = "out", tip = "Hand it in before the run: it gives the Skeleton Key that opens Scholomance." },
  [4771] = { tip = "Place Dawn's Gambit in the Viewing Room, then kill Vectus." },
  [5341] = { tip = "Four deeds: Reliquary, room after the Chamber of Summoning, Laboratory near Ras, Barov Vault." },
  [5343] = { tip = "Four deeds: Reliquary, room after the Chamber of Summoning, Laboratory near Ras, Barov Vault." },
  [5382] = { tip = "Kill Doctor Theolen Krastinov, then click the remains of Eva and Lucien Sarkhoff in his room." },
  [5384] = { tip = "Use the Blood of Innocents at the Brazier of the Herald (north balcony, Chamber of Summoning)." },
  [5466] = { tip = "Use the Soulbound Keepsake on Ras Frostwhisper to make him human, then kill him." },
  [5515] = { tip = "Kill Jandice Barov for Krastinov's Bag of Horrors." },
  [5529] = { tip = "Kill 20 Plagued Hatchlings in the Great Ossuary: there are just enough." },

  -- Stratholme
  [5125] = { tip = "Talk to Aurius in the chapel after Baron Rivendare dies." },
  [5212] = { tip = "Plagued Flesh Samples drop from the undead (not the skeletons)." },
  [5213] = { tip = "The Scourge Data box sits at one of the three ziggurats." },
  [5214] = { tip = "Follow the road left from the main gate to Ezra Grimm's tobacco shop." },
  [5243] = { tip = "Holy Water is in the supply crates along the roads; some release plagued insects." },
  [5251] = { tip = "Kill Archivist Galford in the Scarlet Bastion, then burn the Scarlet Archive behind him." },
  [5263] = { tip = "Kill Baron Rivendare and loot his head." },
  [5282] = { tip = "Use Egan's Blaster on the ghostly citizens and shoot the freed souls (15)." },
  [5848] = { tip = "Click the Unfinished Painting in the Scarlet Bastion." },
  [6163] = { tip = "Kill Bile Spewers and Venom Belchers in Slaughter Square until Ramstein the Gorger comes." },
}
