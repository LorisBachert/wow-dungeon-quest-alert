-- Travel network for the route guide (hand-maintained; checked 2026-12-07).
-- Sources:
--   Flight nodes + links: wago.tools DB2 TaxiNodes / TaxiPath. Classic network from build 1.15.7.61582,
--     WoW: Forever additions from build 1.60.1.71309 (live 2026-12-07; the Classic links are identical in both).
--     Names (n) are the client TaxiNodeName strings. Node flags: 1 = Alliance, 2 = Horde, 3 = both -> "N".
--     Battleground nodes (Alterac Valley), Nighthaven (druid only), Eastern Plaguelands towers, Tidegear Coast
--     (no routes) and quest-only taxi paths are left out.
--   Flight point coordinates: pfQuest meta flight masters (MIT, (c) Shagu, see LICENSE-pfQuest.txt) -- the
--     comment on each line names the NPC. Forever-only nodes: converted from TaxiNodes world position with
--     UiMapAssignment (build 1.60.1.71309).
--   Forever transports: wowforever.be/guides/flight-paths and classicwowforever.com/boats-and-zeppelins
--     (updated 2026-12-03). Dock coordinates not given by those sources are approximate (+-2%) and
--     marked "-- verify".
--   Inns: pfQuest meta innkeepers. Entrances: approximate outdoor portal positions (+-2%).
-- Re-verify after patches. Lua 5.1 only.
local _, ns = ...
local T = {}
ns.TravelData = T

-- Forever-only zones that are not in ns.Data.zones: { name, Classic-era uiMapID }
T.zones = {
  [12]    = { "Elwynn Forest", 1429 },
  [616]   = { "Mount Hyjal", 2482 },      -- Forever; uiMapID from wago UiMap 1.60.1.71309
  [16591] = { "Riverglades", 2548 },      -- Forever; uiMapID from wago UiMap 1.60.1.71309
  [16593] = { "Zephras Isle", 2521 },     -- Forever; uiMapID from wago UiMap 1.60.1.71309 (2665 is its minimap)
}

-- [taxiNodeID] = { n = client node name, f = "A"/"H"/"N", a = zone areaID, x, y = map % }
T.flights = {
  [2] = { n = "Stormwind, Elwynn", f = "A", a = 1519, x = 66.3, y = 62.1 },  -- npc 352 Dungar Longdrink
  [4] = { n = "Sentinel Hill, Westfall", f = "A", a = 40, x = 56.6, y = 52.6 },  -- npc 523 Thor
  [5] = { n = "Lakeshire, Redridge", f = "A", a = 44, x = 30.6, y = 59.4 },  -- npc 931 Ariena Stormfeather
  [6] = { n = "Ironforge, Dun Morogh", f = "A", a = 1537, x = 55.5, y = 47.7 },  -- npc 1573 Gryth Thurden
  [7] = { n = "Menethil Harbor, Wetlands", f = "A", a = 11, x = 9.5, y = 59.7 },  -- npc 1571 Shellei Brondir
  [8] = { n = "Thelsamar, Loch Modan", f = "A", a = 38, x = 33.9, y = 51 },  -- npc 1572 Thorgrum Borrelson
  [10] = { n = "The Sepulcher, Silverpine Forest", f = "H", a = 130, x = 45.6, y = 42.6 },  -- npc 2226 Karos Razok
  [11] = { n = "Undercity, Tirisfal", f = "H", a = 1497, x = 63.3, y = 48.6 },  -- npc 4551 Michael Garrett
  [12] = { n = "Darkshire, Duskwood", f = "A", a = 10, x = 77.5, y = 44.3 },  -- npc 2409 Felicia Maline
  [13] = { n = "Tarren Mill, Hillsbrad", f = "H", a = 267, x = 60.1, y = 18.6 },  -- npc 2389 Zarise
  [14] = { n = "Southshore, Hillsbrad", f = "A", a = 267, x = 49.3, y = 52.3 },  -- npc 2432 Darla Harris
  [16] = { n = "Refuge Pointe, Arathi", f = "A", a = 45, x = 45.7, y = 46.1 },  -- npc 2835 Cedrik Prose
  [17] = { n = "Hammerfall, Arathi", f = "H", a = 45, x = 73, y = 32.7 },  -- npc 2851 Urda
  [18] = { n = "Booty Bay, Stranglethorn", f = "H", a = 33, x = 26.9, y = 77.1 },  -- npc 2858 Gringer
  [19] = { n = "Booty Bay, Stranglethorn", f = "A", a = 33, x = 27.5, y = 77.8 },  -- npc 2859 Gyll
  [20] = { n = "Grom'gol, Stranglethorn", f = "H", a = 33, x = 32.5, y = 29.4 },  -- npc 1387 Thysta
  [21] = { n = "Kargath, Badlands", f = "H", a = 3, x = 4, y = 44.8 },  -- npc 2861 Gorrik
  [22] = { n = "Thunder Bluff, Mulgore", f = "H", a = 1638, x = 47, y = 49.8 },  -- npc 2995 Tal
  [23] = { n = "Orgrimmar, Durotar", f = "H", a = 1637, x = 45.1, y = 63.9 },  -- npc 3310 Doras
  [25] = { n = "Crossroads, The Barrens", f = "H", a = 17, x = 51.5, y = 30.3 },  -- npc 3615 Devrak
  [26] = { n = "Auberdine, Darkshore", f = "A", a = 148, x = 36.3, y = 45.6 },  -- npc 3841 Caylais Moonfeather
  [27] = { n = "Rut'theran Village, Teldrassil", f = "A", a = 141, x = 58.4, y = 94 },  -- npc 3838 Vesprystus
  [28] = { n = "Astranaar, Ashenvale", f = "A", a = 331, x = 34.4, y = 48 },  -- npc 4267 Daelyshia
  [29] = { n = "Sun Rock Retreat, Stonetalon Mountains", f = "H", a = 406, x = 45.1, y = 59.8 },  -- npc 4312 Tharm
  [30] = { n = "Freewind Post, Thousand Needles", f = "H", a = 400, x = 45.1, y = 49.1 },  -- npc 4317 Nyse
  [31] = { n = "Thalanaar, Feralas", f = "A", a = 357, x = 89.5, y = 45.9 },  -- npc 4319 Thyssiana
  [32] = { n = "Theramore, Dustwallow Marsh", f = "A", a = 15, x = 67.5, y = 51.3 },  -- npc 4321 Baldruc
  [33] = { n = "Stonetalon Peak, Stonetalon Mountains", f = "A", a = 406, x = 36.4, y = 7.2 },  -- npc 4407 Teloren
  [37] = { n = "Nijel's Point, Desolace", f = "A", a = 405, x = 64.7, y = 10.5 },  -- npc 6706 Baritanas Skyriver
  [38] = { n = "Shadowprey Village, Desolace", f = "H", a = 405, x = 21.6, y = 74.1 },  -- npc 6726 Thalon
  [39] = { n = "Gadgetzan, Tanaris", f = "A", a = 440, x = 51, y = 29.3 },  -- npc 7823 Bera Stonehammer
  [40] = { n = "Gadgetzan, Tanaris", f = "H", a = 440, x = 51.6, y = 25.4 },  -- npc 7824 Bulkrek Ragefist
  [41] = { n = "Feathermoon, Feralas", f = "A", a = 357, x = 30.2, y = 43.2 },  -- npc 8019 Fyldren Moonfeather
  [42] = { n = "Camp Mojache, Feralas", f = "H", a = 357, x = 75.4, y = 44.4 },  -- npc 8020 Shyn
  [43] = { n = "Aerie Peak, The Hinterlands", f = "A", a = 47, x = 11.1, y = 46.2 },  -- npc 8018 Guthrum Thunderfist
  [44] = { n = "Valormok, Azshara", f = "H", a = 16, x = 22, y = 49.6 },  -- npc 8610 Kroum
  [45] = { n = "Nethergarde Keep, Blasted Lands", f = "A", a = 4, x = 65.5, y = 24.3 },  -- npc 8609 Alexandra Constantine
  [48] = { n = "Bloodvenom Post, Felwood", f = "H", a = 361, x = 34.4, y = 54 },  -- npc 11900 Brakkar
  [49] = { n = "Moonglade", f = "A", a = 493, x = 48.1, y = 67.3 },  -- npc 10897 Sindrayl
  [52] = { n = "Everlook, Winterspring", f = "A", a = 618, x = 62.3, y = 36.6 },  -- npc 11138 Maethrya
  [53] = { n = "Everlook, Winterspring", f = "H", a = 618, x = 60.5, y = 36.3 },  -- npc 11139 Yugrek
  [55] = { n = "Brackenwall Village, Dustwallow Marsh", f = "H", a = 15, x = 35.6, y = 31.9 },  -- npc 11899 Shardi
  [56] = { n = "Stonard, Swamp of Sorrows", f = "H", a = 8, x = 46.1, y = 54.8 },  -- npc 6026 Breyk
  [58] = { n = "Zoram'gar Outpost, Ashenvale", f = "H", a = 331, x = 12.2, y = 33.8 },  -- npc 11901 Andruk
  [61] = { n = "Splintertree Post, Ashenvale", f = "H", a = 331, x = 73.2, y = 61.6 },  -- npc 12616 Vhulgra
  [64] = { n = "Talrendis Point, Azshara", f = "A", a = 16, x = 11.9, y = 77.6 },  -- npc 12577 Jarrodenus
  [65] = { n = "Talonbranch Glade, Felwood", f = "A", a = 361, x = 62.5, y = 24.2 },  -- npc 12578 Mishellena
  [66] = { n = "Chillwind Camp, Western Plaguelands", f = "A", a = 28, x = 42.9, y = 85.1 },  -- npc 12596 Bibilfaz Featherwhistle
  [67] = { n = "Light's Hope Chapel, Eastern Plaguelands", f = "A", a = 139, x = 81.6, y = 59.3 },  -- npc 12617 Khaelyn Steelwing
  [68] = { n = "Light's Hope Chapel, Eastern Plaguelands", f = "H", a = 139, x = 80.2, y = 57 },  -- npc 12636 Georgia
  [69] = { n = "Moonglade", f = "H", a = 493, x = 32.1, y = 66.6 },  -- npc 12740 Faustron
  [70] = { n = "Flame Crest, Burning Steppes", f = "H", a = 46, x = 65.7, y = 24.2 },  -- npc 13177 Vahgruk
  [71] = { n = "Morgan's Vigil, Burning Steppes", f = "A", a = 46, x = 84.3, y = 68.3 },  -- npc 2299 Borgus Stoutarm
  [72] = { n = "Cenarion Hold, Silithus", f = "H", a = 1377, x = 48.7, y = 36.7 },  -- npc 15178 Runk Windtamer
  [73] = { n = "Cenarion Hold, Silithus", f = "A", a = 1377, x = 50.6, y = 34.4 },  -- npc 15177 Cloud Skydancer
  [74] = { n = "Thorium Point, Searing Gorge", f = "A", a = 51, x = 37.9, y = 30.9 },  -- npc 2941 Lanie Reed
  [75] = { n = "Thorium Point, Searing Gorge", f = "H", a = 51, x = 34.8, y = 30.9 },  -- npc 3305 Grisha
  [76] = { n = "Revantusk Village, The Hinterlands", f = "H", a = 47, x = 81.7, y = 81.8 },  -- npc 4314 Gorkas
  [77] = { n = "Camp Taurajo, The Barrens", f = "H", a = 17, x = 44.4, y = 59.2 },  -- npc 10378 Omusa Thunderhorn
  [79] = { n = "Marshal's Refuge, Un'Goro Crater", f = "N", a = 490, x = 45.2, y = 5.8 },  -- npc 10583 Gryfe
  [80] = { n = "Ratchet, The Barrens", f = "N", a = 17, x = 63.1, y = 37.2 },  -- npc 16227 Bragok
  [559] = { n = "Summit of Eternity, Mount Hyjal", f = "N", a = 616, x = 68.6, y = 44.1 },  -- WoW: Forever addition; pos converted from TaxiNodes world coords via UiMapAssignment
  [3203] = { n = "Rog'mar, Riverglades", f = "H", a = 16591, x = 59.6, y = 45.1 },  -- WoW: Forever addition; pos converted from TaxiNodes world coords via UiMapAssignment
  [3242] = { n = "Tainted Foothills, Mount Hyjal", f = "N", a = 616, x = 55.1, y = 82.5 },  -- WoW: Forever addition; pos converted from TaxiNodes world coords via UiMapAssignment
  [3276] = { n = "Farholde Keep, Riverglades", f = "A", a = 16591, x = 60.6, y = 81.6 },  -- WoW: Forever addition; pos converted from TaxiNodes world coords via UiMapAssignment
}

-- Bidirectional flight links { nodeA, nodeB } (TaxiPath; Forever additions are the ones touching 559/3203/3242/3276)
T.links = {
  { 2, 4 },
  { 2, 5 },
  { 2, 6 },
  { 2, 12 },
  { 2, 19 },
  { 2, 45 },
  { 2, 71 },
  { 4, 5 },
  { 4, 12 },
  { 4, 19 },
  { 5, 12 },
  { 5, 71 },
  { 5, 3276 },
  { 6, 7 },
  { 6, 8 },
  { 6, 14 },
  { 6, 16 },
  { 6, 43 },
  { 6, 66 },
  { 6, 67 },
  { 6, 74 },
  { 7, 8 },
  { 7, 14 },
  { 7, 16 },
  { 8, 16 },
  { 8, 3276 },
  { 10, 11 },
  { 10, 13 },
  { 11, 13 },
  { 11, 17 },
  { 11, 21 },
  { 11, 68 },
  { 11, 76 },
  { 12, 19 },
  { 12, 45 },
  { 13, 17 },
  { 13, 76 },
  { 14, 16 },
  { 14, 43 },
  { 14, 66 },
  { 16, 43 },
  { 17, 21 },
  { 17, 76 },
  { 17, 3203 },
  { 18, 20 },
  { 18, 21 },
  { 18, 56 },
  { 20, 21 },
  { 20, 56 },
  { 21, 56 },
  { 21, 70 },
  { 21, 75 },
  { 21, 3203 },
  { 22, 23 },
  { 22, 25 },
  { 22, 29 },
  { 22, 30 },
  { 22, 38 },
  { 22, 40 },
  { 22, 42 },
  { 22, 44 },
  { 22, 55 },
  { 22, 77 },
  { 23, 25 },
  { 23, 40 },
  { 23, 44 },
  { 23, 48 },
  { 23, 53 },
  { 23, 55 },
  { 23, 61 },
  { 25, 29 },
  { 25, 30 },
  { 25, 40 },
  { 25, 42 },
  { 25, 44 },
  { 25, 48 },
  { 25, 55 },
  { 25, 58 },
  { 25, 61 },
  { 25, 77 },
  { 25, 80 },
  { 26, 27 },
  { 26, 28 },
  { 26, 32 },
  { 26, 33 },
  { 26, 37 },
  { 26, 41 },
  { 26, 49 },
  { 26, 64 },
  { 26, 65 },
  { 28, 33 },
  { 28, 64 },
  { 29, 38 },
  { 30, 40 },
  { 30, 42 },
  { 30, 77 },
  { 31, 32 },
  { 31, 39 },
  { 31, 41 },
  { 32, 37 },
  { 32, 39 },
  { 32, 64 },
  { 32, 80 },
  { 33, 37 },
  { 37, 41 },
  { 38, 42 },
  { 39, 73 },
  { 39, 79 },
  { 40, 42 },
  { 40, 55 },
  { 40, 72 },
  { 40, 79 },
  { 41, 73 },
  { 42, 72 },
  { 43, 66 },
  { 43, 67 },
  { 44, 48 },
  { 44, 53 },
  { 44, 61 },
  { 45, 71 },
  { 48, 53 },
  { 48, 69 },
  { 49, 52 },
  { 49, 65 },
  { 52, 64 },
  { 52, 65 },
  { 52, 3242 },
  { 53, 69 },
  { 53, 3242 },
  { 56, 70 },
  { 56, 3203 },
  { 58, 61 },
  { 64, 65 },
  { 64, 80 },
  { 66, 67 },
  { 68, 76 },
  { 70, 75 },
  { 70, 3203 },
  { 71, 74 },
  { 71, 3276 },
  { 72, 79 },
  { 73, 79 },
  { 559, 3242 },
}

-- Boats, zeppelins, tram. cost = ride + average wait in seconds. a/b = { area, x, y, name }.
-- oneway = true: the ship only sails a -> b.
-- Zone crossings (Kalimdor): walkable border points between two zones, { a, b = zone areaIDs, x, y = % on
-- zone a's map, n = name }. The route guide walks from one zone into another only through these (zones
-- without crossings, e.g. the Eastern Kingdoms, still walk in straight lines). Coordinates are approximate.
-- forever = true: Forever-only geography off zone b's Classic map (tools/test_travel_data.py skips its bounds check).
T.crossings = {
  { a = 14,   b = 1637, x = 45.5, y = 12.5, n = "Orgrimmar gate" },                  -- verify
  { a = 14,   b = 17,   x = 34.5, y = 42.5, n = "Southfury bridge (Razor Hill road)" }, -- verify
  { a = 14,   b = 17,   x = 35.0, y = 27.0, n = "Southfury crossing (Far Watch road)" }, -- verify
  { a = 17,   b = 331,  x = 48.0, y = 5.5,  n = "Mor'shan Rampart" },                  -- verify
  { a = 17,   b = 406,  x = 35.8, y = 27.6, n = "Road to Stonetalon (Malaka'jin)" },   -- verify
  { a = 17,   b = 215,  x = 38.0, y = 61.0, n = "Road to Mulgore" },                   -- verify
  { a = 17,   b = 400,  x = 44.3, y = 91.5, n = "The Great Lift" },                    -- verify
  { a = 15,   b = 17,   x = 28.5, y = 47.0, n = "Road to Shady Rest" },                -- verify
  { a = 15,   b = 17,   x = 34.5, y = 17.5, n = "Road to Brackenwall" },               -- verify
  { a = 215,  b = 1638, x = 37.5, y = 36.5, n = "Thunder Bluff lifts" },               -- verify
  { a = 215,  b = 405,  x = 21.9, y = 22.5, n = "Skywatcher pass to Desolace" },       -- Forever; in game 2026-12-09
  { a = 215,  b = 406,  x = 40.4, y = 13.1, n = "Skywatcher pass to Stonetalon", forever = true }, -- Forever; in game 2026-12-09 (off the Classic Stonetalon map)
  { a = 400,  b = 357,  x = 11.0, y = 39.0, n = "Road to Feralas (Thalanaar)" },       -- verify
  { a = 400,  b = 440,  x = 74.5, y = 96.0, n = "Road to Tanaris" },                   -- verify
  { a = 440,  b = 490,  x = 27.5, y = 56.5, n = "Un'Goro ramp" },                      -- verify
  { a = 490,  b = 1377, x = 29.0, y = 20.0, n = "Road to Silithus" },                  -- verify
  { a = 405,  b = 357,  x = 48.0, y = 92.5, n = "Road to Feralas" },                   -- verify
  { a = 405,  b = 406,  x = 54.5, y = 5.0,  n = "Road to Stonetalon" },                -- verify
  { a = 405,  b = 16651, x = 53.0, y = 84.0, n = "Valley of Bones to Shen'dralas" },   -- Forever; approximate, verify
  { a = 406,  b = 331,  x = 78.0, y = 42.5, n = "Talondeep Path" },                    -- verify
  { a = 331,  b = 148,  x = 27.5, y = 14.0, n = "Road to Darkshore" },                 -- verify
  { a = 331,  b = 361,  x = 56.0, y = 6.0,  n = "Road to Felwood" },                   -- verify
  { a = 331,  b = 16,   x = 93.5, y = 38.0, n = "Road to Azshara" },                   -- verify
  { a = 361,  b = 618,  x = 65.0, y = 7.0,  n = "Timbermaw Hold" },                    -- verify
  { a = 618,  b = 493,  x = 27.5, y = 34.5, n = "Timbermaw Hold (Moonglade)" },        -- verify
  { a = 141,  b = 1657, x = 34.0, y = 50.0, n = "Darnassus gate" },                    -- verify
}

T.transports = {
  -- Deeprun Tram (Alliance; both ends are the tram entrances in the city)
  { k = "tram", f = "A", cost = 120, a = { 1519, 63.8, 8.5, "Stormwind City" }, b = { 1537, 76.5, 51.2, "Ironforge" } }, -- verify coords
  -- Horde zeppelins (classicwowforever.com/boats-and-zeppelins)
  { k = "zeppelin", f = "H", cost = 240, a = { 14, 50.8, 13.0, "Orgrimmar" }, b = { 85, 60.7, 58.7, "Undercity" } }, -- verify coords
  { k = "zeppelin", f = "H", cost = 240, a = { 14, 50.8, 13.0, "Orgrimmar" }, b = { 33, 31.2, 29.2, "Grom'gol" } }, -- verify coords
  { k = "zeppelin", f = "H", cost = 240, a = { 85, 60.7, 58.7, "Undercity" }, b = { 33, 31.2, 29.2, "Grom'gol" } }, -- verify coords
  -- Classic boats
  { k = "boat", f = "A", cost = 240, a = { 11, 4.9, 57.4, "Menethil Harbor" }, b = { 15, 71.5, 56.4, "Theramore" } }, -- verify coords
  { k = "boat", f = "A", cost = 240, a = { 11, 4.9, 57.4, "Menethil Harbor" }, b = { 148, 33.0, 40.5, "Auberdine" } }, -- verify coords
  { k = "boat", f = "A", cost = 240, a = { 148, 33.0, 40.5, "Auberdine" }, b = { 141, 55.2, 92.5, "Rut'theran Village" } }, -- verify coords
  { k = "boat", f = "N", cost = 240, a = { 33, 25.8, 73.2, "Booty Bay" }, b = { 17, 63.8, 38.9, "Ratchet" } }, -- verify coords
  { k = "boat", f = "A", cost = 240, a = { 357, 31.1, 39.9, "Feathermoon Stronghold" }, b = { 357, 44.8, 43.4, "Forgotten Coast" } }, -- verify: far end not named by sources, coords from memory
  -- WoW: Forever additions
  { k = "boat", f = "A", cost = 240, a = { 1519, 22.0, 56.0, "Stormwind Harbor" }, b = { 148, 33.0, 40.5, "Auberdine" } }, -- verify coords
  -- Menethil -> Southshore -> Auberdine -> Menethil runs as a one-way loop in Forever: the two Southshore legs
  -- are oneway (a -> b only); Auberdine -> Menethil is the two-way Classic boat above. So Southshore -> Menethil
  -- goes via Auberdine and Auberdine -> Southshore via Menethil.
  { k = "boat", f = "A", cost = 240, oneway = true, a = { 11, 4.9, 57.4, "Menethil Harbor" }, b = { 267, 50.5, 65.0, "Southshore" } }, -- Southshore pos from TaxiNode 46 (Southshore Ferry)
  { k = "boat", f = "A", cost = 240, oneway = true, a = { 267, 50.5, 65.0, "Southshore" }, b = { 148, 33.0, 40.5, "Auberdine" } },
  { k = "boat", f = "N", cost = 240, a = { 440, 66.9, 22.5, "Steamwheedle Port" }, b = { 16591, 79.0, 52.3, "Powderfuse Port" } }, -- verify Steamwheedle dock; Powderfuse from TaxiNode 3274
  { k = "zeppelin", f = "H", cost = 240, off = true, a = { 16593, 50, 50, "Valanaar" }, b = { 215, 34.3, 25.8, "Skywatcher Plateau" } }, -- verify in game: Valanaar position unsourced (50,50 placeholder; wago/wowforever have none); Skywatcher: area 215 confirmed by wago AreaTable 17045 (parent Mulgore), coords 34.3/25.8 only from classicwowforever.com
  -- Sources disagree on type and faction: ships disabled until verified in game (Valanaar coords are a placeholder, see above)
  { k = "zeppelin", f = "A", cost = 240, off = true, a = { 36, 12.5, 51.8, "Dalaran" }, b = { 16593, 50, 50, "Valanaar" } }, -- verify in game (classicwowforever calls it a skycutter, Alliance)
}

-- Inns: sub = subzone areaID whose name is the bind location (capitals: the city area).
T.inns = {
  { sub = 131, a = 1, x = 47.4, y = 52.5 },  -- Kharanos
  { sub = 87, a = 12, x = 43.8, y = 65.8 },  -- Goldshire
  { sub = 1519, a = 1519, x = 52.6, y = 65.7 },  -- Stormwind City
  { sub = 1537, a = 1537, x = 18.2, y = 51.4 },  -- Ironforge
  { sub = 144, a = 38, x = 35.5, y = 48.4 },  -- Thelsamar
  { sub = 108, a = 40, x = 52.9, y = 53.7 },  -- Sentinel Hill
  { sub = 150, a = 11, x = 10.7, y = 61 },  -- Menethil Harbor
  { sub = 69, a = 44, x = 27, y = 44.8 },  -- Lakeshire
  { sub = 42, a = 10, x = 73.9, y = 44.4 },  -- Darkshire
  { sub = 348, a = 47, x = 13.6, y = 41.8 },  -- Aerie Peak
  { sub = 513, a = 15, x = 66.6, y = 45.2 },  -- Theramore
  { sub = 271, a = 267, x = 51.2, y = 58.9 },  -- Southshore
  { sub = 272, a = 267, x = 62.8, y = 19 },  -- Tarren Mill
  { sub = 380, a = 17, x = 52, y = 29.9 },  -- Crossroads
  { sub = 378, a = 17, x = 45.6, y = 59 },  -- Camp Taurajo
  { sub = 392, a = 17, x = 62, y = 39.4 },  -- Ratchet
  { sub = 35, a = 33, x = 27, y = 77.3 },  -- Booty Bay
  { sub = 117, a = 33, x = 31.5, y = 29.8 },  -- Grom'gol Base Camp
  { sub = 228, a = 130, x = 43.2, y = 41.3 },  -- Sepulcher
  { sub = 1497, a = 1497, x = 67.7, y = 37.9 },  -- Undercity
  { sub = 159, a = 85, x = 61.7, y = 52 },  -- Brill
  { sub = 321, a = 45, x = 73.8, y = 32.5 },  -- Hammerfall
  { sub = 75, a = 8, x = 45.2, y = 56.7 },  -- Stonard
  { sub = 340, a = 3, x = 2.8, y = 45.9 },  -- Kargath
  { sub = 3317, a = 47, x = 78.1, y = 81.4 },  -- Revantusk Village
  { sub = 362, a = 14, x = 51.5, y = 41.6 },  -- Razor Hill
  { sub = 1637, a = 1637, x = 54.1, y = 68.4 },  -- Orgrimmar
  { sub = 222, a = 215, x = 46.6, y = 61.1 },  -- Bloodhoof Village
  { sub = 1638, a = 1638, x = 45.8, y = 64.7 },  -- Thunder Bluff
  { sub = 460, a = 406, x = 47.5, y = 62.1 },  -- Sun Rock Retreat
  { sub = 1099, a = 357, x = 74.8, y = 45.2 },  -- Camp Mojache
  { sub = 186, a = 141, x = 55.6, y = 59.8 },  -- Dolanaar
  { sub = 1657, a = 1657, x = 67.4, y = 15.6 },  -- Darnassus
  { sub = 442, a = 148, x = 37, y = 44.1 },  -- Auberdine
  { sub = 415, a = 331, x = 37, y = 49.2 },  -- Astranaar
  { sub = 467, a = 406, x = 35.8, y = 5.7 },  -- Stonetalon Peak
  { sub = 608, a = 405, x = 66.3, y = 6.6 },  -- Nijel's Point
  { sub = 2408, a = 405, x = 24.1, y = 68.2 },  -- Shadowprey Village
  { sub = 1116, a = 357, x = 31, y = 43.5 },  -- Feathermoon Stronghold
  { sub = 976, a = 440, x = 52.5, y = 27.9 },  -- Gadgetzan
  { sub = 484, a = 400, x = 46.1, y = 51.5 },  -- Freewind Post
  { sub = 2255, a = 618, x = 61.4, y = 38.8 },  -- Everlook
  { sub = 3425, a = 1377, x = 51.9, y = 39.2 },  -- Cenarion Hold
  { sub = 2268, a = 139, x = 81.6, y = 58.1 },  -- Light's Hope Chapel
  { sub = 431, a = 331, x = 73.8, y = 61 },  -- Splintertree Post
}

-- Dungeon portal / closest outdoor point per dungeon areaID (positions approximate, +-2%; verify in game)
T.entrances = {
  [209] = { 130, 44.8, 67.8 },  -- Shadowfang Keep
  [491] = { 17, 40.8, 90.4 },  -- Razorfen Kraul
  [717] = { 1519, 50.4, 66.2 },  -- The Stockade
  [718] = { 17, 46, 36.4 },  -- Wailing Caverns (cave mouth)
  [719] = { 331, 14.2, 14.2 },  -- Blackfathom Deeps
  [721] = { 1, 24.3, 38.8 },  -- Gnomeregan
  [722] = { 17, 49.8, 93.9 },  -- Razorfen Downs
  -- 3.14.0: a dungeon with wings has one entry per wing (wing areas, Data.wings)
  [907961] = { 85, 84.8, 30.4 },  -- Scarlet Monastery: Graveyard (the portal on the left) -- verify
  [907962] = { 85, 85.4, 32.4 },  -- Scarlet Monastery: Library (the portal on the right) -- verify
  [907963] = { 85, 85.1, 32.3 },  -- Scarlet Monastery: Armory -- verify
  [907964] = { 85, 85.1, 32.3 },  -- Scarlet Monastery: Cathedral -- verify
  [1176] = { 440, 39, 21 },  -- Zul'Farrak
  [1337] = { 3, 42.4, 18.6 },  -- Uldaman
  [1477] = { 8, 69.4, 53.6 },  -- Sunken Temple
  [1581] = { 40, 42.6, 71.7 },  -- The Deadmines
  [915831] = { 46, 29.3, 37.9 },  -- Blackrock Mountain (Lower Blackrock Spire)
  [915832] = { 46, 29.3, 37.9 },  -- Blackrock Mountain (Upper Blackrock Spire, through Lower)
  [1584] = { 46, 29.3, 37.9 },  -- Blackrock Mountain (Blackrock Depths)
  [920171] = { 139, 31.3, 15.1 },  -- Stratholme: Living (main gate)
  [920172] = { 139, 41.6, 17.1 },  -- Stratholme: Undead (service entrance) -- verify
  [2057] = { 28, 69.9, 73 },  -- Scholomance
  [2100] = { 405, 29.4, 62.4 },  -- Maraudon (outer entrance)
  [2437] = { 1637, 52.4, 48.7 },  -- Ragefire Chasm
  [925571] = { 357, 60.5, 30.7 },  -- Dire Maul: East (outer gate) -- verify
  [925572] = { 357, 60.5, 30.7 },  -- Dire Maul: West (outer gate) -- verify
  [925573] = { 357, 60.5, 30.7 },  -- Dire Maul: North (outer gate) -- verify
  -- Forever-only dungeons: entrance pins from foreverdb.net (client build 1.60.1.71346)
  [16919] = { 1537, 77.1, 51.3 },  -- The Hall of Thanes (Ironforge) -- verify
  [16611] = { 85, 63.3, 67.5 },  -- Ruins of Lordaeron (above the Undercity) -- verify
  [16732] = { 11, 24.5, 73.4 },  -- Excavation Site: Wetlands -- verify
  [16544] = { 130, 69.6, 46.1 },  -- City of Dalaran (Horde entrance, Lordamere Lake; Alliance through Dalaran) -- verify
  -- entrance positions from the fan guides (vi.ki, Warcraft Tavern, wowforeverguides) and foreverdb objective spots
  [16842] = { 16591, 37.5, 37.5 },  -- Krol'dok Stronghold (side cave by the meeting stone) -- verify
  [16550] = { 33, 21.8, 26.8 },  -- The Drowned City (underwater cavern past the Vile Reef) -- verify
  [16620] = { 15, 75.8, 13.2 },  -- Alcaz Prison (keep on Alcaz Island) -- verify
  [16554] = { 16, 38.7, 33.4 },  -- Blackmaw Hold (gate in northern Azshara) -- verify
  [16667] = { 490, 48.1, 6.1 },  -- The Shaper's Terrace (titan door, northern Un'Goro) -- verify
}

-- Dungeon exits (3.12.0, "Dungeon done" popup): seconds to walk from the end boss to the instance exit.
-- Estimates (wing dungeons: the usual quest end boss); Forever-only dungeons a generic 240 s. All -- verify.
T.walkOut = {
  [209] = 240,    -- Shadowfang Keep (Arugal)
  [491] = 240,    -- Razorfen Kraul (Charlga Razorflank)
  [717] = 120,    -- The Stockade (Bazil Thredd)
  [718] = 180,    -- Wailing Caverns (Mutanus)
  [719] = 300,    -- Blackfathom Deeps (Aku'mai)
  [721] = 240,    -- Gnomeregan (Thermaplugg)
  [722] = 240,    -- Razorfen Downs (Amnennar)
  [907961] = 150, -- Scarlet Monastery: Graveyard (Bloodmage Thalnos)
  [907962] = 180, -- Scarlet Monastery: Library (Arcanist Doan)
  [907963] = 150, -- Scarlet Monastery: Armory (Herod)
  [907964] = 150, -- Scarlet Monastery: Cathedral (Whitemane)
  [1176] = 240,   -- Zul'Farrak (Chief Ukorz Sandscalp)
  [1337] = 120,   -- Uldaman (Archaedas, back exit)
  [1477] = 300,   -- Sunken Temple (Eranikus)
  [1581] = 300,   -- The Deadmines (Edwin VanCleef)
  [915831] = 360, -- Lower Blackrock Spire (Overlord Wyrmthalak)
  [915832] = 420, -- Upper Blackrock Spire (General Drakkisath)
  [1584] = 480,   -- Blackrock Depths (Emperor Dagran Thaurissan)
  [920171] = 240, -- Stratholme: Living (Balnazzar)
  [920172] = 180, -- Stratholme: Undead (Baron Rivendare)
  [2057] = 300,   -- Scholomance (Darkmaster Gandling)
  [2100] = 360,   -- Maraudon (Princess Theradras)
  [2437] = 150,   -- Ragefire Chasm (Taragaman)
  [925571] = 240, -- Dire Maul: East (Alzzin the Wildshaper)
  [925572] = 240, -- Dire Maul: West (Prince Tortheldrin)
  [925573] = 240, -- Dire Maul: North (King Gordok)
  [16544] = 240,  -- City of Dalaran
  [16550] = 240,  -- The Drowned City
  [16554] = 240,  -- Blackmaw Hold
  [16611] = 240,  -- Ruins of Lordaeron
  [16620] = 240,  -- Alcaz Prison
  [16667] = 240,  -- The Shaper's Terrace
  [16732] = 240,  -- Excavation Site: Wetlands
  [16842] = 240,  -- Krol'dok Stronghold
  [16919] = 240,  -- The Hall of Thanes
}

-- Where a player removed from the instance (left the group) lands: the nearest graveyard. Taken as the
-- pfQuest Spirit Healer (6491) spawn nearest the entrance (2026-12-13); the server's graveyard assignment
-- may differ. Left out when that healer is over 1000 yd away on a Forever map. All -- verify.
T.graveyards = {
  [209] = { 130, 44.3, 41.5 },    -- Shadowfang Keep: Silverpine Forest
  [491] = { 400, 30.5, 23.5 },    -- Razorfen Kraul: Thousand Needles
  [717] = { 12, 39.5, 60.5 },     -- The Stockade: Elwynn Forest
  [718] = { 17, 50.7, 32.6 },     -- Wailing Caverns: The Barrens
  [719] = { 148, 43.5, 92.3 },    -- Blackfathom Deeps: Darkshore
  [721] = { 1, 29.5, 69.8 },      -- Gnomeregan: Dun Morogh
  [722] = { 400, 30.5, 23.5 },    -- Razorfen Downs: Thousand Needles
  [907961] = { 85, 79.0, 40.7 },  -- Scarlet Monastery: Graveyard: Tirisfal Glades
  [907962] = { 85, 79.0, 40.7 },  -- Scarlet Monastery: Library: Tirisfal Glades
  [907963] = { 85, 79.0, 40.7 },  -- Scarlet Monastery: Armory: Tirisfal Glades
  [907964] = { 85, 79.0, 40.7 },  -- Scarlet Monastery: Cathedral: Tirisfal Glades
  [1176] = { 440, 32.0, 28.6 },   -- Zul'Farrak: Tanaris
  [1337] = { 3, 57.0, 24.7 },     -- Uldaman: Badlands
  [1477] = { 8, 50.3, 62.4 },     -- Sunken Temple: Swamp of Sorrows
  [1581] = { 40, 51.7, 49.7 },    -- The Deadmines: Westfall
  [915831] = { 46, 63.1, 23.7 },  -- Lower Blackrock Spire: Burning Steppes
  [915832] = { 46, 63.1, 23.7 },  -- Upper Blackrock Spire: Burning Steppes
  [1584] = { 46, 63.1, 23.7 },    -- Blackrock Depths: Burning Steppes
  [920171] = { 139, 47.3, 44.2 }, -- Stratholme: Living: Eastern Plaguelands
  [920172] = { 139, 47.3, 44.2 }, -- Stratholme: Undead: Eastern Plaguelands
  [2057] = { 28, 65.6, 74.6 },    -- Scholomance: Western Plaguelands
  [2100] = { 405, 50.3, 62.9 },   -- Maraudon: Desolace
  [2437] = { 14, 47.0, 17.6 },    -- Ragefire Chasm: Durotar
  [925571] = { 357, 54.8, 47.7 }, -- Dire Maul: East: Feralas
  [925572] = { 357, 54.8, 47.7 }, -- Dire Maul: West: Feralas
  [925573] = { 357, 54.8, 47.7 }, -- Dire Maul: North: Feralas
  [16611] = { 1497, 67.9, 14.0 }, -- Ruins of Lordaeron: Undercity
  [16732] = { 11, 11.7, 43.3 },   -- Excavation Site: Wetlands: Wetlands
  [16919] = { 1, 54.2, 39.0 },    -- The Hall of Thanes: Dun Morogh
}

-- Seconds until a player who left the group is removed from the instance (Classic: about a minute) -- verify
T.LEAVE_DELAY = 60

-- Instance map ID (8th return of GetInstanceInfo) -> dungeon areaID (Classic instance IDs; verify in game)
T.instances = {
  [389] = 2437,  -- Ragefire Chasm -- verify
  [43]  = 718,   -- Wailing Caverns -- verify
  [36]  = 1581,  -- The Deadmines -- verify
  [33]  = 209,   -- Shadowfang Keep -- verify
  [48]  = 719,   -- Blackfathom Deeps -- verify
  [34]  = 717,   -- The Stockade -- verify
  [90]  = 721,   -- Gnomeregan -- verify
  [47]  = 491,   -- Razorfen Kraul -- verify
  [189] = 796,   -- Scarlet Monastery -- verify
  [129] = 722,   -- Razorfen Downs -- verify
  [70]  = 1337,  -- Uldaman -- verify
  [109] = 1477,  -- Sunken Temple -- verify
  [209] = 1176,  -- Zul'Farrak -- verify
  [349] = 2100,  -- Maraudon -- verify
  [230] = 1584,  -- Blackrock Depths -- verify
  [229] = 1583,  -- Blackrock Spire (Lower and Upper) -- verify
  [429] = 2557,  -- Dire Maul -- verify
  [329] = 2017,  -- Stratholme -- verify
  [289] = 2057,  -- Scholomance -- verify
  -- Forever-only dungeons (wago.tools Map / AreaTable, build 1.60.1.71346)
  [3065] = 16919,  -- The Hall of Thanes
  [2999] = 16611,  -- Ruins of Lordaeron
  [2998] = 16732,  -- Excavation Site: Wetlands
  [2959] = 16544,  -- City of Dalaran
  [3039] = 16842,  -- Krol'dok Stronghold
  [2970] = 16550,  -- The Drowned City
  [2994] = 16620,  -- Alcaz Prison
  [2974] = 16554,  -- Blackmaw Hold
  [3001] = 16667,  -- The Shaper's Terrace
}

-- Mage teleports (route planning, Travel:GetContext): spell ID -> arrival point. Used only by mages who know
-- the spell and carry a Rune of Teleportation (Travel.CONST.RUNE_ITEM), when settings.routeTeleports is on.
-- Arrival coordinates are approximate (the city's mage district).
T.teleports = {
  [3561] = { f = "A", a = 1519, x = 39.0, y = 80.0, n = "Stormwind" },      -- Teleport: Stormwind -- verify
  [3562] = { f = "A", a = 1537, x = 25.5, y = 7.5, n = "Ironforge" },       -- Teleport: Ironforge -- verify
  [3565] = { f = "A", a = 1657, x = 40.0, y = 82.0, n = "Darnassus" },      -- Teleport: Darnassus -- verify
  [3567] = { f = "H", a = 1637, x = 47.0, y = 62.0, n = "Orgrimmar" },      -- Teleport: Orgrimmar -- verify
  [3563] = { f = "H", a = 1497, x = 84.5, y = 16.5, n = "Undercity" },      -- Teleport: Undercity -- verify
  [3566] = { f = "H", a = 1638, x = 22.0, y = 17.0, n = "Thunder Bluff" },  -- Teleport: Thunder Bluff -- verify
}
