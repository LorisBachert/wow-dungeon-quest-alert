# DungeonQuestAlert: Feasibility Analysis and Technical Limitations

## 1. Platform correction: WoW Forever is not a 1.12.1 client

The original specification assumed a Vanilla 1.12.1 client (Lua 5.0, no NPC IDs, no quest
completion API). Research (December 2026) shows that **World of Warcraft: Forever** runs on the
**modern Mainline client and API**:

- Blizzard's UI team: Forever shares "the vast majority of APIs available in 12.1.5", and the
  Midnight addon restrictions ("secret values") are active there too.
  ([Wowhead](https://www.wowhead.com/news/wow-forever-will-have-addon-changes-from-midnight-382921))
- TOC interface number **16001**. Classic Era addons do not load unmodified.
  ([Warcraft Wiki: TOC format](https://warcraft.wiki.gg/wiki/TOC_format))
- Classic-era addons have to be rebuilt against the Forever/Mainline API.
  ([Gfinity setup guide](https://www.gfinityesports.com/article/world-of-warcraft-forever-ui-addons-setup-guide))

Some sources still call 16001 a beta value. If the live client reports a different interface
number, change `## Interface:` in `DungeonQuestAlert.toc`. Until then, "Load out of date AddOns"
in the AddOns list works as a fallback.

The addon therefore targets the modern API (Lua 5.1). Everything is **ID-based**, so it works with
**any client language**.

## 2. What the API provides, and how it is used

| Need | API | Notes |
|---|---|---|
| Identify an NPC | `UnitGUID(unit)` → `Creature-0-…-<npcID>-…` | Language independent. Used for target, mouseover and the NPC you are talking to. |
| Quest completed? | `C_QuestLog.IsQuestFlaggedCompleted(questID)` | Server-side history, including quests completed before the addon was installed. |
| Quest accepted? | `C_QuestLog.IsOnQuest(questID)` | Works for collapsed quest log headers too. |
| Objectives done? | `C_QuestLog.IsComplete(questID)` | Shown in the Dungeon Overview. |
| Localized quest title | `C_QuestLog.GetTitleForQuestID` + `RequestLoadQuestByID` | Shown in the client language. The English name is only a fallback. |
| Localized dungeon/zone name | `C_Map.GetAreaInfo(areaID)` | |
| Player position | `C_Map.GetBestMapForUnit`, `C_Map.GetPlayerMapPosition` | No position inside instances. |
| Real distances | `C_Map.GetWorldPosFromMapPos` → world coordinates in yards | Works across zone borders, with no zone-size tables needed. |
| What a giver offers | `C_GossipInfo.GetAvailableQuests()`, `GetAvailableQuestInfo(i)`, `GetQuestID()` | Quest IDs straight from the dialog. |
| Map pin | `C_Map.SetUserWaypoint`, `C_SuperTrack.SetSuperTrackedUserWaypoint` | "Set Map Pin" buttons. |
| Sound | `PlaySound(soundKitID, "Master")` | Optional Master channel, so the alert is audible with effects muted. |
| Faction / class / level | `UnitFactionGroup`, `UnitClass` (classID), `UnitLevel` | |

**Not possible:** no API lists the NPCs around you or reads an NPC's position. Proximity
detection therefore uses a database of quest giver positions.

## 3. Detection design

1. **Proximity (automatic).** The addon checks once per second. It compares the player's world
   position with the known positions of quest givers on the same continent. When you enter the
   radius of a giver that has an eligible quest, the alert fires. It fires once on entry, and the
   same giver repeats only after the configured repeat interval.
2. **NPC ID recognition (automatic).** Targeting or mousing over a known giver alerts as well.
   This also works inside instances and Blackrock Mountain, where no map position exists.
3. **Learning.** Talking to a giver stores its exact world position, which then replaces the
   database coordinates. The dialog also reveals which database quests the giver does not offer
   right now, and those are suppressed until your next level-up.

## 4. Midnight / Forever restrictions

- Values may be "secret" in restricted situations (`issecretvalue`). The addon checks GUIDs and
  positions and treats secret values as unavailable. It never errors on them.
- Proximity scanning pauses in combat. Alerts during combat would be distracting, and combat is
  where most restrictions apply.
- The addon uses no protected or combat-relevant API.

## 5. Accuracy and limitations

- **Distances are estimates** ("about 25 yards"). They are computed from world coordinates, but
  giver positions come from the database until a giver has been talked to once.
- **Database coordinates come from Vanilla maps** (pfQuest). Zones are matched to the client's
  maps by localized name first, then by known Classic and modern uiMap IDs. If Forever uses
  reworked maps for a zone, the shipped coordinates can be off. The learning layer corrects this
  per giver. `/dqa status` shows how many zones were resolved.
- Givers inside instances and Blackrock Mountain have no usable map position, so they are
  detected by target/mouseover only.
- **Blackrock Spire** shares one area ID in the data, so LBRS and UBRS quests appear together as
  "Blackrock Spire".
- **NPC names** have no ID→name API. The client-localized name is learned the first time you
  target, mouse over or talk to an NPC. Until then the English name is shown.
- "Prerequisites Missing" uses the database's prerequisite data plus server completion flags.
  When a giver's dialog contradicts the data, the dialog wins.
- **Dungeon states in the overview:**
  - *Completed*: every quest your character can get for the dungeon is done.
  - *Ready*: the dungeon is in your level range, not completed, and every quest you can currently
    obtain is already in your log.
  - *Open*: anything else.
