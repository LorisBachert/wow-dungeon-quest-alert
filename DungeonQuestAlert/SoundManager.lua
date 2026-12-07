--[[
  DungeonQuestAlert - SoundManager.lua
  Plays the alert sound via PlaySound(soundKitID, channel).
]]

local _, ns = ...
local DQA = ns
local Sound = DQA:RegisterModule("SoundManager", {})

local K = SOUNDKIT or {}

-- Selectable sounds; numeric fallbacks are the standard sound kit IDs.
Sound.SOUNDS = {
  { key = "RaidWarning", label = "Raid Warning",   kit = K.RAID_WARNING or 8959 },
  { key = "ReadyCheck",  label = "Ready Check",    kit = K.READY_CHECK or 8960 },
  { key = "Alarm",       label = "Alarm Clock",    kit = K.ALARM_CLOCK_WARNING_3 or 12889 },
  { key = "QuestAdded",  label = "Quest Accepted", kit = K.IG_QUEST_LIST_OPEN or 875 },
  { key = "MapPing",     label = "Map Ping",       kit = K.MAP_PING or 3175 },
  { key = "Whisper",     label = "Whisper",        kit = K.TELL_MESSAGE or 3081 },
}

Sound.MIN_GAP = 2       -- seconds: several givers at once produce one sound
Sound.lastPlayed = 0

function Sound:GetSound(key)
  for _, snd in ipairs(self.SOUNDS) do
    if snd.key == key then return snd end
  end
  return self.SOUNDS[1]
end

function Sound:Cycle(key, step)
  local n, index = #self.SOUNDS, 1
  for i, snd in ipairs(self.SOUNDS) do
    if snd.key == key then index = i end
  end
  return self.SOUNDS[(index - 1 + step) % n + 1].key
end

-- force = true ignores the enabled flags and the throttle (test / preview).
function Sound:Play(force)
  local s = DQA.settings
  if not force and (not s.enabled or not s.sound) then return end
  local now = GetTime()
  if not force and now - self.lastPlayed < self.MIN_GAP then return end
  self.lastPlayed = now
  -- The "Master" channel stays audible when sound effects are muted.
  PlaySound(self:GetSound(s.soundKey).kit, s.soundMaster and "Master" or "SFX")
end
