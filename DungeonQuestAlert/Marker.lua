--[[
  DungeonQuestAlert - Marker.lua
  "Mark all" on the alert popup: puts raid target icons over the nearby quest givers.

  SetRaidTarget is protected (Forever 1.60 / Midnight 12.0: ADDON_ACTION_FORBIDDEN from addon code), so the
  addon never calls it. The button the player clicks is a secure macro button (SecureActionButtonTemplate,
  type "macro") whose macro is built in PreClick, out of combat, from the nearby givers:
    /cleartarget
    /targetexact <giver name>
    /tm <icon>
  per giver (nearest first, at most 8 icons), then /cleartarget. /cleartarget before each giver makes a giver
  that /targetexact can't find (too far away) a no-op instead of re-marking the previous one.

  The secure button can't be a child of the popup (a protected child would make showing or hiding the popup
  in combat fail), so it lives on UIParent and is laid over the popup's insecure "Mark all" slot button
  (Marker:Sync) while the popup is shown, out of combat and not being dragged. In combat the overlay is hidden
  (PLAYER_REGEN_DISABLED, before the lockdown starts) and the slot button shows why it is disabled.

  The addon can't tell whether a mark stuck. Icons are kept per giver until a zone change (`wanted`); a giver
  seen with its icon already (target, mouseover, nameplates) is left out of the next macro, as /tm toggles.
  Givers are targeted by name: the localized name seen in game (DB:GetGiverName), else the English one.

  3.7.0 "Mark quest bosses": a second secure button (Marker.bossButton) laid over the tracker's slot
  (Tracker.frame.mark) in its checklist mode, same rules (Sync / combat / drag). Its macro marks the bosses of
  the open objectives (Marker:BossTargets: boss-drop droppers, named kill targets, quest-starting droppers),
  skull first (BOSS_ORDER).
]]

local _, ns = ...
local DQA = ns
local Marker = DQA:RegisterModule("Marker", {})

Marker.MAX = 8                  -- raid target icons 1..8
Marker.NAMEPLATES = 40
Marker.MACRO_MAX = 1023         -- secure macrotext limit
Marker.ICON_NAMES = { "star", "circle", "diamond", "triangle", "moon", "square", "cross", "skull" }
Marker.BOSS_ORDER = { 8, 7, 2, 3, 4, 5, 6, 1 }   -- skull, cross, circle, ...
Marker.wanted = {}              -- [npcID] = icon index (kept until a zone change)
Marker.byName = {}              -- [lower-case giver name] = npcID (GUID unreadable: secret value)

local function Icon(index) return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index end
Marker.Icon = Icon

-- inCombat: set by PLAYER_REGEN_DISABLED, whose handlers run before InCombatLockdown() turns true
local function InCombat() return Marker.inCombat or (InCombatLockdown and InCombatLockdown()) end

-- Why marking is not possible right now, or nil.
function Marker:Blocked()
  if InCombat() then return "Not available in combat." end
  local raid = IsInRaid and IsInRaid()
  if raid then
    local lead = UnitIsGroupLeader and UnitIsGroupLeader("player")
    local assist = UnitIsGroupAssistant and UnitIsGroupAssistant("player")
    if not (lead or assist) then return "In a raid only the leader or an assistant can set raid markers." end
  end
  return nil
end

-- Icon index given to an NPC (shown next to its name in the popup), or nil.
function Marker:IconFor(kind, id)
  return kind == "npc" and self.wanted[id] or nil
end

-- Nearby NPC givers with alertable quests: { npcID, ... } nearest first.
function Marker:Nearby()
  local DB, QT = DQA.Database, DQA.QuestTracker
  local list, seen = {}, {}
  local pos = DQA.NPCScanner:GetPlayerWorldPosition()
  if pos then
    local radius = DQA.Config:RadiusYards()
    local best = {}
    for _, e in ipairs(DB:GetGiversOnContinent(pos.continent)) do
      if e.kind == "npc" then
        local d = DQA.Utils.Distance(pos.x, pos.y, e.x, e.y)
        if d <= radius and (not best[e.id] or d < best[e.id]) then best[e.id] = d end
      end
    end
    for id, d in pairs(best) do
      if #QT:GetAlertableQuests("npc", id) > 0 then list[#list + 1] = { id = id, d = d } end
    end
    table.sort(list, function(a, b) return a.d < b.d or (a.d == b.d and a.id < b.id) end)
    for i, v in ipairs(list) do list[i] = v.id; seen[v.id] = true end
  end
  -- the popup's givers too (a target alert may have no position)
  for _, e in ipairs(DQA.AlertManager.entries or {}) do
    if e.kind == "npc" and not seen[e.id] then
      seen[e.id] = true
      list[#list + 1] = e.id
    end
  end
  return list
end

-- The wanted NPC ID shown by a unit token, or nil.
function Marker:UnitGiver(unit)
  if not UnitExists(unit) then return nil end
  if DQA.Utils.Readable(UnitIsPlayer(unit)) ~= false then return nil end
  local kind, id = DQA.Utils.UnitID(unit)
  if kind == "npc" and self.wanted[id] then return id end
  if kind then return nil end
  local name = DQA.Utils.Readable(UnitName(unit))
  return type(name) == "string" and self.byName[name:lower()] or nil
end

-- Givers seen right now with the icon they were given: { [npcID] = true }.
function Marker:SeenMarked()
  local out = {}
  if not GetRaidTargetIndex then return out end
  local function look(unit)
    local id = self:UnitGiver(unit)
    if id and DQA.Utils.Readable(GetRaidTargetIndex(unit)) == self.wanted[id] then out[id] = true end
  end
  look("target"); look("mouseover")
  for i = 1, self.NAMEPLATES do look("nameplate" .. i) end
  return out
end

-- Bosses of the current dungeon's open objectives: { npcID, ... } (droppers of boss drops, named kill
-- targets found in the wing table or the quest's targets, droppers of quest-starting items).
function Marker:BossTargets()
  local DC, D, DB = DQA.DungeonChecklist, DQA.Data, DQA.Database
  local area, out, seen = DC.area, {}, {}
  if not area then return out end
  local function add(id) if id and not seen[id] then seen[id] = true; out[#out + 1] = id end end
  local wings = DQA.WingData and DQA.WingData[area]
  local c = DC:Collect(area)
  for _, q in ipairs(c.quests) do
    if not q.ready then
      for _, o in ipairs(q.objectives) do
        if not o.done and o.boss then
          for _, id in ipairs(o.loot[2]) do add(id) end
        elseif not o.done and not o.loot then
          local name, _, need, killed = DC.ParseObjective(o.plain)
          if name and need == 1 and (killed or o.type == "monster") then
            name = name:lower()
            local cands = {}
            for _, w in ipairs(wings or {}) do for id in pairs(w.npcs) do cands[#cands + 1] = id end end
            -- wings (3.14.0): the bosses of every wing of the dungeon (a quest of another wing may need one here)
            for _, wa in ipairs(DB:WingsOf(DB:BaseArea(area)) or {}) do
              local W = DQA.WingAreas and DQA.WingAreas[wa]
              for id in pairs(W and W.npcs or {}) do cands[#cands + 1] = id end
            end
            local step = D.steps[q.qid] or D.quests[q.qid]
            for _, id in ipairs(step and step.t or {}) do cands[#cands + 1] = id end
            for _, id in ipairs(cands) do
              if DB:GetGiverName("npc", id):lower() == name then add(id) break end
            end
          end
        end
      end
    end
  end
  for _, st in ipairs(c.starters or {}) do
    if not st.talk then for _, id in ipairs(st.npcs) do add(id) end end
  end
  return out
end

-- The macro for the nearby givers (or the given NPCs, icons in the given order). Returns text ("" when there
-- is nothing to mark) and the marked { { id, icon, name } } list; also the number left out (already
-- marked, no icon left).
function Marker:BuildMacro(ids, order)
  local DB = DQA.Database
  ids = ids or self:Nearby()
  local near = {}
  for _, id in ipairs(ids) do near[id] = true end
  -- icons of givers no longer nearby become free again
  for id in pairs(self.wanted) do
    if not near[id] then self.wanted[id] = nil end
  end
  local used = {}
  for _, icon in pairs(self.wanted) do used[icon] = true end
  local seen = self:SeenMarked()
  local lines, list, skipped = {}, {}, 0
  local len = #"/cleartarget"
  for _, id in ipairs(ids) do
    local icon = self.wanted[id]
    if not icon then
      for k = 1, self.MAX do
        local i = order and order[k] or k
        if not used[i] then icon = i; break end
      end
    end
    if not icon or seen[id] then
      skipped = skipped + 1
    else
      local name = DB:GetGiverName("npc", id)
      local chunk = "/cleartarget\n/targetexact " .. name .. "\n/tm " .. icon .. "\n"
      if len + #chunk > self.MACRO_MAX then
        skipped = skipped + 1
      else
        len = len + #chunk
        used[icon] = true
        self.wanted[id] = icon
        self.byName[name:lower()] = id
        lines[#lines + 1] = chunk
        list[#list + 1] = { id = id, icon = icon, name = name }
      end
    end
  end
  if #list == 0 then return "", list, skipped end
  return table.concat(lines) .. "/cleartarget", list, skipped
end

------------------------------------------------------------------------
-- The secure button
------------------------------------------------------------------------

-- A mouse click fires PreClick on press and release (RegisterForClicks AnyDown + AnyUp: the macro runs on
-- one of them, by the ActionButtonUseKeyDown CVar). Build once per click: the release keeps the press's macro.
function Marker:PreClick(down, boss)
  if InCombat() then return end
  if not down and self.lastList then return end
  local text, list, skipped
  if boss then text, list, skipped = self:BuildMacro(self:BossTargets(), self.BOSS_ORDER)
  else text, list, skipped = self:BuildMacro() end
  self.lastList, self.lastSkipped = list, skipped
  local b = boss and self.bossButton or self.button
  b:SetAttribute("macrotext", text)
end

function Marker:PostClick(down, boss)
  if down or not self.lastList then return end
  local list, skipped = self.lastList, self.lastSkipped
  self.lastList = nil
  if boss then
    if #list == 0 then
      DQA:Print(skipped > 0 and "The quest bosses are already marked." or "No quest bosses to mark.")
      return
    end
    local parts = {}
    for _, e in ipairs(list) do parts[#parts + 1] = e.name .. " (" .. self.ICON_NAMES[e.icon] .. ")" end
    DQA:Print("Mark quest bosses: " .. table.concat(parts, ", ") .. ". A boss too far away to target is not " ..
      "marked: click again when you see it.")
    return
  end
  if #list == 0 then
    DQA:Print(skipped > 0 and "The nearby quest givers are already marked." or "No quest givers nearby to mark.")
    return
  end
  local parts = {}
  for _, e in ipairs(list) do parts[#parts + 1] = e.name .. " (" .. self.ICON_NAMES[e.icon] .. ")" end
  DQA:Print("Mark all: " .. table.concat(parts, ", ") .. ". A giver too far away to target is not marked: " ..
    "click again when you are closer.")
  if DQA.AlertManager.popup and DQA.AlertManager.popup:IsShown() then DQA.AlertManager:RefreshPopup() end
end

function Marker:CreateButton()
  if self.button then return self.button end
  local b = CreateFrame("Button", "DungeonQuestAlertMarkButton", UIParent,
    "SecureActionButtonTemplate,UIPanelButtonTemplate")
  b:Hide()
  b:SetFrameStrata("DIALOG")
  b:SetFrameLevel(50)
  b:SetText("Mark all")
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("type", "macro")
  b:SetAttribute("macrotext", "")
  b:SetScript("PreClick", function(_, _, down) Marker:PreClick(down) end)
  b:SetScript("PostClick", function(_, _, down) Marker:PostClick(down) end)
  DQA.UIKit.SetTooltip(b, "Mark all",
    "Put a raid target icon over every nearby quest giver with a dungeon quest (up to 8). Givers too far " ..
    "away to target are skipped: click again when closer. Your target is cleared. Not in combat.")
  self.button = b
  return b
end

-- Lays a secure button over its insecure slot (absolute position on UIParent), or hides it.
local function Overlay(b, slot, show)
  local l, bottom = show and slot:GetLeft(), show and slot:GetBottom()
  if show and l and bottom then
    local s = (slot:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    b:ClearAllPoints()
    b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * s, bottom * s)
    b:SetSize(slot:GetWidth() * s, slot:GetHeight() * s)
    b:Show()
  else
    b:Hide()
  end
end

-- Lays the secure buttons over the popup's "Mark all" slot and the tracker's boss slot, or hides them.
-- Never in combat.
function Marker:Sync()
  if InCombat() then return end
  local b = self.button
  if b then
    local f = DQA.AlertManager.popup
    local slot = f and f.mark
    Overlay(b, slot, slot ~= nil and f:IsShown() and not self.dragging and self:Blocked() == nil)
  end
  local bb = self.bossButton
  if bb then
    local t = DQA.Tracker.frame
    local slot = t and t.mark
    Overlay(bb, slot, slot ~= nil and t:IsShown() and slot:IsShown() and not t.moving and self:Blocked() == nil)
  end
end

-- The tracker's "Mark quest bosses" button (created with the tracker).
function Marker:CreateBossButton()
  if self.bossButton then return self.bossButton end
  local b = CreateFrame("Button", "DungeonQuestAlertBossMarkButton", UIParent, "SecureActionButtonTemplate")
  b:Hide()
  b:SetFrameStrata("HIGH")
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("type", "macro")
  b:SetAttribute("macrotext", "")
  b:SetScript("PreClick", function(_, _, down) Marker:PreClick(down, true) end)
  b:SetScript("PostClick", function(_, _, down) Marker:PostClick(down, true) end)
  DQA.UIKit.SetTooltip(b, "Mark quest bosses",
    "Put a raid target icon (skull first) over the bosses your open quests need. A boss too far away to " ..
    "target is skipped: click again when you see it. Your target is cleared. Not in combat.")
  self.bossButton = b
  return b
end

-- Called once the popup exists.
function Marker:Attach(popup)
  self:CreateButton()
  popup:HookScript("OnShow", function() Marker:Sync() end)
  popup:HookScript("OnHide", function() Marker:Sync() end)
  popup:HookScript("OnDragStart", function() Marker.dragging = true; Marker:Sync() end)
  popup:HookScript("OnDragStop", function() Marker.dragging = nil; Marker:Sync() end)
end

function Marker:Clear()
  wipe(self.wanted); wipe(self.byName)
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------

function Marker:OnZoneChanged() self:Clear() end

-- Lockdown starts after this event's handlers: the last moment to hide the overlay.
function Marker:OnCombatStart()
  self.inCombat = true
  self.lastList = nil
  if self.button then self.button:Hide() end
  if self.bossButton then self.bossButton:Hide() end
  local A = DQA.AlertManager
  if A.popup and A.popup:IsShown() then A:RefreshPopup() end
end

function Marker:OnCombatEnd()
  self.inCombat = nil
  local A = DQA.AlertManager
  if A.popup and A.popup:IsShown() then A:RefreshPopup() end
  if DQA.Tracker then DQA.Tracker:Refresh() end
  self:Sync()
end

function Marker:OnInitialize()
  DQA:RegisterEvent("ZONE_CHANGED_NEW_AREA", self, "OnZoneChanged")
  DQA:RegisterEvent("PLAYER_REGEN_DISABLED", self, "OnCombatStart")
  DQA:RegisterEvent("PLAYER_REGEN_ENABLED", self, "OnCombatEnd")
end

-- Before the secure button, Mark all turned friendly NPC nameplates on and saved the old values here: put them back.
function Marker:OnLogin()
  local s = DQA.settings
  if not (s and s.markerCVars) or InCombat() then return end
  local set = (C_CVar and C_CVar.SetCVar) or SetCVar
  if set then
    for name, v in pairs(s.markerCVars) do pcall(set, name, v) end
  end
  s.markerCVars = nil
end
