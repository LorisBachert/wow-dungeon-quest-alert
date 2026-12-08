--[[
  DungeonQuestAlert - Utils.lua
  GUID parsing, secret-value guards, distance and direction formatting.
]]

local _, ns = ...
local DQA = ns
local Utils = DQA:RegisterModule("Utils", {})

-- Midnight/Forever "secret values": some API results cannot be read by addons in
-- restricted situations. Treat them as unavailable.
function Utils.IsSecret(v)
  return issecretvalue ~= nil and v ~= nil and issecretvalue(v) == true
end

function Utils.Readable(v)
  if v == nil or Utils.IsSecret(v) then return nil end
  return v
end

-- Parse a unit GUID. Returns kind ("npc" / "object") and the numeric ID, or nil.
-- Creature-0-[server]-[instance]-[zone]-[npcID]-[spawnUID]
function Utils.ParseGUID(guid)
  guid = Utils.Readable(guid)
  if type(guid) ~= "string" then return nil end
  local unitType, _, _, _, _, id = strsplit("-", guid)
  id = tonumber(id)
  if not id then return nil end
  if unitType == "Creature" or unitType == "Vehicle" then return "npc", id end
  if unitType == "GameObject" then return "object", id end
  return nil
end

function Utils.UnitID(unit)
  if not UnitExists(unit) then return nil end
  return Utils.ParseGUID(UnitGUID(unit))
end

-- World coordinates: x points north, y points west (yards).
function Utils.Distance(ax, ay, bx, by)
  local dx, dy = bx - ax, by - ay
  return math.sqrt(dx * dx + dy * dy)
end

local DIRECTIONS = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }

function Utils.Direction(ax, ay, bx, by)
  local north = bx - ax
  local east = -(by - ay)
  if math.abs(north) < 0.5 and math.abs(east) < 0.5 then return nil end
  local deg = math.deg(math.atan2(east, north))   -- 0 = north, 90 = east
  if deg < 0 then deg = deg + 360 end
  return DIRECTIONS[math.floor((deg + 22.5) / 45) % 8 + 1]
end

-- Distances come from map data; they are estimates, never labelled as exact.
-- Distances are yards internally (the game's world unit) and shown in meters.
Utils.YARD_IN_METERS = 0.9144
function Utils.YardsToMeters(yards) return yards * Utils.YARD_IN_METERS end
function Utils.MetersToYards(meters) return meters / Utils.YARD_IN_METERS end

function Utils.FormatDistance(yards, dir)
  if not yards then return "unknown" end
  local text
  if yards < 5 then
    text = "very close"
  else
    text = "about " .. (math.floor(Utils.YardsToMeters(yards) / 5 + 0.5) * 5) .. " m"
  end
  if dir and yards >= 5 then text = text .. " (" .. dir .. ")" end
  return text
end

-- Place the map pin on a giver position entry (from Database) and track it.
-- quiet: no chat messages (used by the route window's auto-pin).
function Utils.SetWaypoint(entry, label, quiet)
  if not entry or not entry.mapID then
    if not quiet then DQA:Print("No map position known for this quest giver.") end
    return false
  end
  if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then
    if not quiet then DQA:Print("Map pins are not supported by this client.") end
    return false
  end
  if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(entry.mapID) then
    if not quiet then DQA:Print("A map pin cannot be placed on this map.") end
    return false
  end
  C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(entry.mapID, entry.mapX, entry.mapY))
  if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
  end
  if not quiet then DQA:Print("Map pin set" .. (label and (": " .. label) or "") .. ".") end
  return true
end

-- After "Show on map" moved the map pin: closing the world map puts it back on the route's current step
-- (Route:RestorePin, auto-pin only). Hooked once, on first use.
local function HookMapClose()
  if Utils.mapHooked or not (WorldMapFrame and WorldMapFrame.HookScript) then return end
  Utils.mapHooked = true
  WorldMapFrame:HookScript("OnHide", function()
    if not Utils.pinMovedByMap then return end
    Utils.pinMovedByMap = nil
    if DQA.Route then DQA:SafeCall("Route.RestorePin", DQA.Route.RestorePin, DQA.Route) end
  end)
end

-- Opens the world map on the entry's zone and marks the spot with the map pin (quietly), so the location
-- is visible on the opened map. Returns true when the map was opened.
function Utils.ShowOnMap(entry, label)
  if not entry or not entry.mapID then
    DQA:Print("No map position known for this location.")
    return false
  end
  HookMapClose()
  Utils.pinMovedByMap = Utils.SetWaypoint(entry, label, true) or nil
  local ok = false
  if type(OpenWorldMap) == "function" then
    ok = pcall(OpenWorldMap, entry.mapID)
  end
  if not ok and WorldMapFrame then
    ok = pcall(function()
      if not WorldMapFrame:IsShown() then
        if type(ShowUIPanel) == "function" then ShowUIPanel(WorldMapFrame) else WorldMapFrame:Show() end
      end
      if WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(entry.mapID) end
    end)
  end
  if not ok then DQA:Print("The world map cannot be opened here.") end
  return ok
end

-- TomTom bridge (optional addon). Only ever removes the waypoint it added itself (uid).
local TT = {}
Utils.TomTom = TT

function TT.Available()
  return type(TomTom) == "table" and type(TomTom.AddWaypoint) == "function"
    and type(TomTom.RemoveWaypoint) == "function"
end

function TT.Clear()
  local uid = TT.uid
  TT.uid = nil
  if uid and TT.Available() then pcall(TomTom.RemoveWaypoint, TomTom, uid) end
end

function TT.Set(pos, label)
  if not (TT.Available() and pos and pos.mapID and pos.mapX and pos.mapY) then return false end
  TT.Clear()
  local ok, uid = pcall(TomTom.AddWaypoint, TomTom, pos.mapID, pos.mapX, pos.mapY, {
    title = label, persistent = false, minimap = true, world = true, from = "DungeonQuestAlert",
  })
  TT.uid = ok and uid or nil
  return TT.uid ~= nil
end

function Utils.Join(list, sep)
  return table.concat(list, sep or ", ")
end
