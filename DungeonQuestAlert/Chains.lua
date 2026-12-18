--[[
  DungeonQuestAlert - Chains.lua
  Expands the quest chains leading to a dungeon's quests into an ordered list of steps to route.
  Pure with respect to its context (no WoW API calls apart from bit.*), so it is testable offline.

  Chains:Expand(area, ctx) -> { plans = {StepPlan}, blocked = { {qid, reason} }, runs = { {qid, dungeon} } }
  ctx = { quests, steps, level, faction = "A"|"H", classID, isDone(qid), isActive(qid), isReady(qid),
          distanceTo(qid) -> yards [, dungeonName(area), questName(qid), isSkipped(qid), raceID, hasSkill(skillLine)] }
  A prerequisite missing from quests/steps blocks the quest with "needs <questName> first".
  isSkipped: quests the player skipped on this route (Route:Skip). A skipped quest is blocked with "skipped",
  everything that needs it with "needs <quest> (skipped)"; an "any one of" prerequisite takes another branch.
  isIgnored(qid): dungeon quests the player ignores (per character, Dungeons tab); left out of the route
  silently (not blocked, no chain) unless already in the quest log.
  needsInLog(qid) -> { qid... } | nil: quests that must be in the quest log for qid to start (QuestNotes `log`,
  e.g. the Damp Note drops only while The Essence of Aku'Mai is active). Their chains are routed first and the
  plan gets `needs` (the routed ones); one that can't be in the log blocks qid with "needs <quest> in your quest log".
]]

local _, ns = ...
local DQA = ns
local Chains = DQA:RegisterModule("Chains", {})

local function Rec(ctx, qid)
  return (ctx.quests and ctx.quests[qid]) or (ctx.steps and ctx.steps[qid])
end

local function Name(ctx, qid)
  local r = Rec(ctx, qid) or (ctx.steps and ctx.steps[qid])
  return (r and r.n) or ("Quest " .. tostring(qid))
end

-- Faction / class / race mismatch or a missing profession: the quest does not exist for this character.
local function Filtered(ctx, rec)
  if rec.f and rec.f ~= "N" and rec.f ~= ctx.faction then return true end
  if rec.c and rec.c > 0 and ctx.classID and bit and bit.band(rec.c, bit.lshift(1, ctx.classID - 1)) == 0 then
    return true
  end
  local id = ctx.raceID
  if rec.r and rec.r > 0 and id and id >= 1 and id <= 8 and bit and bit.band(rec.r, bit.lshift(1, id - 1)) == 0 then
    return true
  end
  if rec.sk and ctx.hasSkill and not ctx.hasSkill(rec.sk) then return true end
  return false
end

local function InsArea(ctx, qid)
  local s = ctx.steps and ctx.steps[qid]
  local q = ctx.quests and ctx.quests[qid]
  return (s and s.ins) or (q and q.ins)
end

-- Returns the quest from `chosen` (or a done/active quest) that `qid` is exclusive with.
local function Conflict(ctx, qid, rec, chosen)
  for _, other in ipairs(rec.x or {}) do
    if ctx.isDone(other) or ctx.isActive(other) or chosen[other] then return other end
  end
  for other in pairs(chosen) do
    local o = Rec(ctx, other)
    if o and o.x then
      for _, v in ipairs(o.x) do
        if v == qid then return other end
      end
    end
  end
  return nil
end

local function RunText(ctx, area)
  local name = ctx.dungeonName and ctx.dungeonName(area) or ("area " .. tostring(area))
  return "needs a " .. name .. " run"
end

-- Resolve the unfinished chain leading up to and including qid.
-- Returns { chain = {qid...}, run = {qid, area}|nil, blocked = {qid...} } or { fail = reason, failed = {qid...} } or nil (silent).
local function Resolve(ctx, qid, chosen, visiting)
  if ctx.isDone(qid) then return { chain = {}, blocked = {} } end
  if ctx.isSkipped and ctx.isSkipped(qid) then return { fail = "skipped", failed = { qid }, skipQ = qid } end
  local rec = Rec(ctx, qid)
  if not rec or Filtered(ctx, rec) then return nil end
  if visiting[qid] then return nil end

  local active = ctx.isActive(qid)
  local ins = InsArea(ctx, qid)
  if not active then
    local other = Conflict(ctx, qid, rec, chosen)
    if other then return { fail = "excludes " .. Name(ctx, other), failed = { qid } } end
    if rec.m and (ctx.level or 0) < rec.m then
      return { fail = "requires level " .. rec.m, failed = { qid } }
    end
  end

  local result
  if active then
    result = { chain = { qid }, blocked = {} }
  else
    local sub = { chain = {}, blocked = {} }
    local pres = rec.p
    local anyDone = false
    for _, p in ipairs(pres or {}) do
      if ctx.isDone(p) then anyDone = true break end
    end
    if pres and #pres > 0 and not anyDone then
      visiting[qid] = true
      local best, bestKey, firstFail
      for _, p in ipairs(pres) do
        local r
        if Rec(ctx, p) then
          r = Resolve(ctx, p, chosen, visiting)
        else
          -- a prerequisite the data does not know (e.g. an earlier step of a Forever-only chain): it can't be
          -- routed, so the quest waits until it is done
          r = { fail = "needs " .. (ctx.questName and ctx.questName(p) or Name(ctx, p)) .. " first", failed = {} }
        end
        if r and r.fail then
          firstFail = firstFail or r
        elseif r then
          local first = r.chain[1] or p
          local dist = ctx.distanceTo and ctx.distanceTo(first) or 0
          local key = { r.run and 1 or 0, #r.chain, dist or 0 }
          if not bestKey or key[1] < bestKey[1] or (key[1] == bestKey[1] and (key[2] < bestKey[2]
              or (key[2] == bestKey[2] and key[3] < bestKey[3]))) then
            best, bestKey = r, key
          end
        end
      end
      visiting[qid] = nil
      if not best then
        if firstFail then
          local failed = { qid }
          for _, q in ipairs(firstFail.failed) do failed[#failed + 1] = q end
          local reason = firstFail.fail
          if reason == "skipped" then reason = "needs " .. Name(ctx, firstFail.skipQ) .. " (skipped)" end
          return { fail = reason, failed = failed, skipQ = firstFail.skipQ }
        end
        -- prerequisites exist but none survives the faction/class/race/profession filter: say so instead of
        -- dropping silently
        return { fail = "not available for your faction, class, race or profession", failed = { qid } }
      end
      sub = best
    end
    if sub.run then
      -- an earlier step needs a dungeon run: this quest cannot be picked up yet
      local blocked = { qid }
      for _, q in ipairs(sub.blocked) do blocked[#blocked + 1] = q end
      return { chain = sub.chain, run = sub.run, blocked = blocked, needs = sub.needs, pre = sub.pre }
    end
    result = { chain = {}, blocked = {} }
    for i, q in ipairs(sub.chain) do result.chain[i] = q end
    -- quests that must be in the log when qid starts: picked up first (their chains in front of qid)
    for _, need in ipairs(ctx.needsInLog and ctx.needsInLog(qid) or {}) do
      if not ctx.isActive(need) then
        local reason = "needs " .. Name(ctx, need) .. " in your quest log"
        if ctx.isDone(need) then return { fail = reason .. " (already turned in)", failed = { qid } } end
        if ctx.isIgnored and ctx.isIgnored(need) then return { fail = reason .. " (ignored)", failed = { qid } } end
        local nrec = Rec(ctx, need)
        local r = nrec and not Filtered(ctx, nrec) and not visiting[need] and Resolve(ctx, need, chosen, visiting)
        if not r or r.fail or (r.run and r.run[1] ~= need) then return { fail = reason, failed = { qid } } end
        result.needs = result.needs or {}
        result.needs[qid] = result.needs[qid] or {}
        table.insert(result.needs[qid], need)
        result.pre = result.pre or {}
        result.pre[#result.pre + 1] = r.chain
      end
    end
    for k, v in pairs(sub.needs or {}) do result.needs = result.needs or {}; result.needs[k] = v end
    for _, c in ipairs(sub.pre or {}) do result.pre = result.pre or {}; result.pre[#result.pre + 1] = c end
    result.chain[#result.chain + 1] = qid
  end

  if ins and not (active and ctx.isReady(qid)) then
    result.run = { qid, ins }
  end
  return result
end

local function AddPlan(out, seen, ctx, qid, isTarget, after, breadcrumbFor, needs)
  if seen[qid] then
    -- planned already (e.g. as a quest another one needs in the log): only add what it needs
    if needs then
      for _, p in ipairs(out.plans) do if p.qid == qid then p.needs = needs end end
    end
    return
  end
  seen[qid] = true
  local active = ctx.isActive(qid) and true or false
  local ready = active and ctx.isReady(qid) and true or false
  local ins = InsArea(ctx, qid)
  local plan = { qid = qid, owner = out.area, pickup = not active, objective = false, handin = false,
    target = isTarget and true or false, after = after, breadcrumbFor = breadcrumbFor, needs = needs }
  if isTarget then
    plan.handin = ready
    -- a dungeon quest done outside the instance (Data/QuestNotes.lua): its objective is a route stop
    if ctx.isOutside and ctx.isOutside(qid) and not ready then
      plan.objective, plan.outside = true, true
    end
  elseif ins then
    plan.handin = ready
  else
    plan.objective = not ready
    plan.handin = true
  end
  out.plans[#out.plans + 1] = plan
end

-- The whole chain in front of a quest, for display (Dungeons tab), first step first and the quest itself last:
-- { { qid, state, unknown? } ... }. Finished steps are kept. An "any one of" prerequisite takes a done branch,
-- else an active one, else the one with the most done / active steps, else the shortest; branches the
-- character can't do (faction, class, race, profession)
-- are left out. A prerequisite missing from the data ends the walk (unknown = true).
-- state: "done" | "ready" (in the log, ready to turn in) | "active" | "next" (can be picked up now) |
--        "level" (next, but the level is too low) | "later" (an earlier step is not done) | "unknown"
-- ctx as for Expand (quests, steps, faction, classID, raceID, hasSkill, level, isDone, isActive, isReady).
function Chains:Lineage(qid, ctx)
  local memo = {}
  local function Path(q, visiting)
    if memo[q] then return memo[q] end
    local rec = Rec(ctx, q)
    if not rec then return { { qid = q, unknown = true } } end
    if visiting[q] then return { { qid = q } } end
    visiting[q] = true
    local best
    for _, p in ipairs(rec.p or {}) do
      local pr = Rec(ctx, p)
      if not (pr and Filtered(ctx, pr)) then
        local rank = ctx.isDone(p) and 0 or (ctx.isActive(p) and 1 or 2)
        local path = Path(p, visiting)
        local progress = 0
        for _, e in ipairs(path) do
          if ctx.isDone(e.qid) or ctx.isActive(e.qid) then progress = progress + 1 end
        end
        if not best or rank < best.rank or (rank == best.rank and (progress > best.progress
            or (progress == best.progress and #path < #best.path))) then
          best = { rank = rank, path = path, progress = progress }
        end
      end
    end
    visiting[q] = nil
    local out = {}
    for i, e in ipairs(best and best.path or {}) do out[i] = e end
    out[#out + 1] = { qid = q }
    memo[q] = out
    return out
  end

  local path = Path(qid, {})
  local result = {}
  for i, e in ipairs(path) do
    local q, state = e.qid, nil
    local prev = result[i - 1]
    if ctx.isDone(q) then
      state = "done"
    elseif e.unknown then
      state = "unknown"
    elseif ctx.isActive(q) then
      state = ctx.isReady(q) and "ready" or "active"
    elseif prev and prev.state ~= "done" then
      state = "later"
    else
      local rec = Rec(ctx, q)
      state = (rec and rec.m and (ctx.level or 0) < rec.m) and "level" or "next"
      for _, need in ipairs(state == "next" and ctx.needsInLog and ctx.needsInLog(q) or {}) do
        if not ctx.isActive(need) then state = "later" end
      end
    end
    result[i] = { qid = q, state = state, unknown = e.unknown }
  end
  return result
end

function Chains:Expand(area, ctx)
  local out = { plans = {}, blocked = {}, runs = {}, notWorth = {}, area = area }
  local seen, blockedSeen, runSeen, chosen = {}, {}, {}, {}

  local function Block(qid, reason)
    if blockedSeen[qid] then return end
    blockedSeen[qid] = true
    out.blocked[#out.blocked + 1] = { qid, reason, qid = qid, reason = reason }
  end

  local targets = {}
  for qid, q in pairs(ctx.quests or {}) do
    -- ignored dungeon quests (Dungeons tab) are left out silently, unless already in the quest log
    if q.d == area and not (ctx.isIgnored and ctx.isIgnored(qid) and not ctx.isActive(qid)) then
      -- quests not worth the effort (Data/QuestNotes.lua, option) are left out unless already in the log
      if ctx.isNotWorth and ctx.isNotWorth(qid) and not ctx.isActive(qid) then
        if not ctx.isDone(qid) then out.notWorth[#out.notWorth + 1] = qid end
      else
        targets[#targets + 1] = qid
      end
    end
  end
  table.sort(targets)
  table.sort(out.notWorth)

  for _, target in ipairs(targets) do
    if not ctx.isDone(target) then
      local res = Resolve(ctx, target, chosen, {})
      if res and res.fail then
        for _, q in ipairs(res.failed) do Block(q, q == res.skipQ and "skipped" or res.fail) end
      elseif res then
        -- chains of quests needed in the log come first (pickup only when it is a dungeon quest)
        for _, pre in ipairs(res.pre or {}) do
          for i, qid in ipairs(pre) do
            AddPlan(out, seen, ctx, qid, ctx.quests and ctx.quests[qid] ~= nil and i == #pre, pre[i - 1], nil,
              res.needs and res.needs[qid])
            chosen[qid] = true
          end
        end
        for i, qid in ipairs(res.chain) do
          -- breadcrumbs for this step come right before it
          for bq, b in pairs(ctx.steps or {}) do
            if b.bc == qid and not seen[bq] and not ctx.isDone(bq) and not ctx.isActive(bq) and not Filtered(ctx, b)
                and not (ctx.isSkipped and ctx.isSkipped(bq))
                and not (b.m and (ctx.level or 0) < b.m) then
              AddPlan(out, seen, ctx, bq, false, nil, qid)
            end
          end
          AddPlan(out, seen, ctx, qid, qid == target, res.chain[i - 1], nil, res.needs and res.needs[qid])
          chosen[qid] = true
        end
        if res.run and not runSeen[res.run[1]] then
          runSeen[res.run[1]] = true
          out.runs[#out.runs + 1] = { res.run[1], res.run[2], qid = res.run[1], dungeon = res.run[2] }
        end
        for _, q in ipairs(res.blocked) do
          Block(q, res.run and RunText(ctx, res.run[2]) or "blocked")
        end
      end
    end
  end

  out.area = nil
  return out
end
