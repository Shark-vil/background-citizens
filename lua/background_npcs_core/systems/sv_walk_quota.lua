--[[
	Walk quota: on maps with expensive collision only a few actors of the calm "walk" state walk at once.
	A walking HL2 NPC or NextBot does dozens of hull traces per think; on maps built from large models
	(gm_exper_10) every one costs up to 100x more than on gm_construct, while a standing actor is almost free.

	"bgn_walk_quota" 1/0 switches it (Behavior page). "bgn_walk_limit": -1 auto (measured from the map
	collision once per navigation load), 0 no limit, N actors.
	Only the start of a new "walk" destination is held back: a started walk is never interrupted, the brain,
	senses and combat keep running, and every other state (fear, defense, chase, dialogue, ...) is not limited.
	Waiting actors get a slot by priority: seen by a player first, then the longest waiting.
--]]
local Actors = bgNPC.Actors
local cvar_enabled = CreateConVar('bgn_walk_quota', '1', {FCVAR_ARCHIVE}, 'Background NPCs: idle walkers take turns walking so only a few walk at once. 1 - enabled, 0 - disabled.', 0, 1)
local cvar_limit = CreateConVar('bgn_walk_limit', '-1', {FCVAR_ARCHIVE}, 'Background NPCs: actors of the walk state that walk at once (-1 auto by map collision cost, 0 no limit)', -1)
local PROBE_POINTS = 200
local CHEAP_TRACE_MS = 0.02 -- gm_construct: ~0.003 ms, gm_exper_10: 0.02-0.35 ms
local TRACE_BUDGET_MS = 0.8 -- shortcut: calibrated on gm_exper_10 only (~6 walkers for 60 FPS), retune with more maps
local MIN_AUTO_LIMIT, MAX_AUTO_LIMIT = 4, 64
local GRANT_TIME = 3
local VIEW_COS = math.cos(math.rad(60))
local VIEW_DIST_SQR = 5000 ^ 2
local EYE_OFFSET = Vector(0, 0, 60)
local probe_hull = {
  mins = Vector(-13, -13, 0),
  maxs = Vector(13, 13, 52),
  mask = MASK_NPCSOLID_BRUSHONLY
}

local auto_limit
local WalkQuota = {}
bgNPC.WalkQuota = WalkQuota
function WalkQuota.GetLimit()
  if not cvar_enabled:GetBool() then return 0 end
  local limit = cvar_limit:GetInt()
  if limit >= 0 then return limit end
  return auto_limit or 0
end

-- @return number|nil the auto limit, 0 for cheap collision, nil without points
function WalkQuota.MeasureMapCost(budget)
  local points = bgNPC.Points.GetAll()
  if not points or #points == 0 then return nil end
  local spent, count = 0, 0
  for _ = 1, math.min(PROBE_POINTS, #points) do
    local pos = points[math.random(#points)].position
    probe_hull.start = pos + Vector(0, 0, 20)
    probe_hull.endpos = pos + Vector(60, 0, 20)
    local start = SysTime()
    util.TraceHull(probe_hull)
    spent, count = spent + SysTime() - start, count + 1
    if budget then budget() end
  end

  local avg_ms = spent / count * 1000
  bgNPC.Util.Log(string.format('Hull trace %.4f ms on average', avg_ms), 'WalkQuota')
  if avg_ms < CHEAP_TRACE_MS then return 0 end
  return math.Clamp(math.floor(TRACE_BUDGET_MS / avg_ms), MIN_AUTO_LIMIT, MAX_AUTO_LIMIT)
end

local function ScheduleProbe()
  auto_limit = nil
  bgNPC.Tasks.Add('BGN_WalkQuotaProbe', function(_, wait, budget)
    while not auto_limit do
      auto_limit = WalkQuota.MeasureMapCost(budget)
      if not auto_limit then wait(5) end
    end
  end)
end

local function IsWalker(actor)
  return actor:GetState() == 'walk' and actor.walkPos ~= nil
end

local function IsSeen(pos, players)
  for i = 1, #players do
    local ply = players[i]
    local eye = ply:EyePos()
    local diff = pos - eye
    local dist_sqr = diff:LengthSqr()
    if dist_sqr <= VIEW_DIST_SQR and ply:GetAimVector():Dot(diff) >= VIEW_COS * math.sqrt(dist_sqr) and not util.TraceLine({
      start = eye,
      endpos = pos,
      mask = MASK_VISIBLE,
      filter = ply
    }).Hit then
      return true
    end
  end
  return false
end

hook.Add('BGN_PreSetWalkPos', 'BGN_WalkQuota', function(actor, _, _, path_type)
  if path_type ~= 'walk' or actor:GetState() ~= 'walk' or actor:InVehicle() then return end
  if WalkQuota.GetLimit() == 0 or actor.walkPos ~= nil then return end
  if (actor.walk_quota_grant or 0) >= CurTime() then
    actor.walk_quota_grant = nil
    return
  end

  actor.walk_quota_wait = actor.walk_quota_wait or CurTime()
  return false
end)

timer.Create('BGN_WalkQuota', 1, 0, function()
  local limit = WalkQuota.GetLimit()
  -- for the admin greeting in chat (ui/cl_version_checker.lua): -1 while the map is being measured
  local auto_mode = cvar_enabled:GetBool() and cvar_limit:GetInt() < 0
  SetGlobal2Int('bgn_walk_auto_limit', auto_mode and (auto_limit or -1) or 0)
  if limit == 0 then return end
  local now = CurTime()
  local actors = Actors.GetAll()
  local busy = 0
  local waiting = {}
  for i = 1, #actors do
    local actor = actors[i]
    if actor:IsAlive() then
      if IsWalker(actor) then
        busy = busy + 1
        actor.walk_quota_wait = nil
      elseif (actor.walk_quota_grant or 0) >= now then
        busy = busy + 1
      elseif actor.walk_quota_wait and actor:GetState() == 'walk' then
        waiting[#waiting + 1] = actor
      end
    end
  end

  local free = limit - busy
  if free <= 0 or #waiting == 0 then return end
  local players = player.GetAll()
  local seen = {}
  for i = 1, #waiting do
    local actor = waiting[i]
    seen[actor] = IsSeen(actor:GetPos() + EYE_OFFSET, players)
  end

  table.sort(waiting, function(a, b)
    if seen[a] ~= seen[b] then return seen[a] end
    return a.walk_quota_wait < b.walk_quota_wait
  end)

  for i = 1, math.min(free, #waiting) do
    local actor = waiting[i]
    actor.walk_quota_grant = now + GRANT_TIME
    actor.walk_quota_wait = nil
    actor:GetStateData().updateTargetPointDelay = 0 -- the walk state picks a destination on its next update
  end
end)

hook.Add('BGN_NavProviderChanged', 'BGN_WalkQuota', ScheduleProbe)
ScheduleProbe()
