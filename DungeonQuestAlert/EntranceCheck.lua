--[[
  DungeonQuestAlert - EntranceCheck.lua
  Near a dungeon entrance (TravelData.entrances, within RADIUS): if quests of that dungeon can still be
  picked up outside, say so before the player goes in:
    Before The Deadmines: 2 quests not picked up - Red Silk Bandanas (Gryan Stoutmantle, Westfall, 1.2 km
    north), ... Plan a route: /dqa route The Deadmines
  Chat (all of them), the centre-screen message line (count only) and the alert sound. Once per approach:
  armed again after moving REARM yards away. Hidden dungeons, ignored quests and quests whose giver is
  inside the dungeon are left out. settings.entranceWarning. Runs from NPCScanner:Tick (outside instances).
]]

local _, ns = ...
local DQA = ns
local EC = DQA:RegisterModule("EntranceCheck", {})

EC.RADIUS = 150     -- yards from the entrance
EC.REARM = 600      -- yards away before the same dungeon warns again
EC.MAX_LISTED = 4   -- quests named in the chat line ("+N more")
EC.warned = {}      -- [area] = true while near it

-- Quests of a dungeon the player can pick up outside: { { qid, title, info = DB:GetPickupInfo } }.
function EC:Missing(area, pos)
  local DB, QT, out = DQA.Database, DQA.QuestTracker, {}
  for _, qid in ipairs(DB:GetDungeonQuests(area)) do
    if QT:GetStatus(qid) == QT.STATUS.AVAILABLE then
      local info = DB:GetPickupInfo(qid, pos)
      if info and info.entry then
        out[#out + 1] = { qid = qid, title = DB:GetQuestName(qid), info = info }
      end
    end
  end
  table.sort(out, function(a, b)
    return (a.info.distance or math.huge) < (b.info.distance or math.huge) or
      ((a.info.distance or math.huge) == (b.info.distance or math.huge) and a.qid < b.qid)
  end)
  return out
end

-- "Red Silk Bandanas (Gryan Stoutmantle, Westfall, 1.2 km north)"
local function Describe(m, pos)
  local U, DB = DQA.Utils, DQA.Database
  local parts = { DB:GetGiverName(m.info.kind, m.info.id) }
  if m.info.zoneText then parts[#parts + 1] = m.info.zoneText end
  local e = m.info.entry
  if pos and e and e.continent == pos.continent then
    parts[#parts + 1] = U.FormatDistance(U.Distance(pos.x, pos.y, e.x, e.y), U.Direction(pos.x, pos.y, e.x, e.y))
  end
  return m.title .. " (" .. table.concat(parts, ", ") .. ")"
end

function EC:Warn(area, missing, pos, quiet)
  local name = DQA.Database:GetDungeonName(area)
  local listed = {}
  for i = 1, math.min(#missing, self.MAX_LISTED) do listed[i] = Describe(missing[i], pos) end
  if #missing > self.MAX_LISTED then listed[#listed + 1] = "+" .. (#missing - self.MAX_LISTED) .. " more" end
  local count = #missing == 1 and "1 quest" or (#missing .. " quests")
  DQA:Print("Before " .. name .. ": " .. count .. " not picked up - " .. table.concat(listed, "; ") ..
    ". Plan a route: /dqa route " .. name)
  if UIErrorsFrame and UIErrorsFrame.AddMessage then
    pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, name .. ": " .. count .. " not picked up yet", 1, 0.82, 0)
  end
  if DQA.settings.sound and not quiet then DQA.SoundManager:Play(true) end
end

-- pos: the player's world position (nil inside instances and restricted areas).
function EC:Check(pos)
  if not (pos and DQA.settings.entranceWarning) then return end
  local T, DB, QT, U = DQA.TravelData, DQA.Database, DQA.QuestTracker, DQA.Utils
  local warned = false   -- wings sharing a door (3.14.0): one line each, one sound
  for area, e in pairs(T.entrances or {}) do
    local ep = DB:ResolvePoint(e[1], e[2], e[3])
    if ep and ep.continent == pos.continent then
      local d = U.Distance(pos.x, pos.y, ep.x, ep.y)
      if d > self.REARM then
        self.warned[area] = nil
      elseif d <= self.RADIUS and not self.warned[area] then
        self.warned[area] = true
        if not QT:IsDungeonHidden(area) then
          local missing = self:Missing(area, pos)
          if #missing > 0 then self:Warn(area, missing, pos, warned); warned = true end
        end
      end
    end
  end
end
