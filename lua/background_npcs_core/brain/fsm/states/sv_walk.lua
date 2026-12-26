local Chance = bgNPC.Util.Chance
local table_RandomBySeq = bgNPC.Table.Random
local cvar_bgn_spawn_radius = GetConVar('bgn_spawn_radius')
local function GetRandomFoundPointDistance()
  local result = 0
  local chance = Chance(30)
  if Chance(30) then
    result = math.random(chance and 100 or 500, 2500)
  else
    result = math.random(chance and 500 or 1000, 2500)
  end
  return math.Clamp(result, 0, cvar_bgn_spawn_radius:GetInt())
end

local function GetRandomDelayForUpdateWalkTarget()
  return CurTime() + math.random(15, 60)
end

-- Only roaming uses patrol boundaries and the last failed waypoint.
function bgNPC.GetWalkFilter(actor)
  local patrol = bgNPC:GetPatrolFilter(actor:GetType(), actor:GetPos())
  local data = actor:GetStateData()
  if not data.failedWaypoint or data.avoidUntil <= CurTime() then return patrol end
  local failed = data.failedWaypoint
  return function(pos)
    if pos:DistToSqr(failed) < 1 then return false end
    return not patrol or patrol(pos)
  end
end

local function GetNextMovePosition(actor, accept)
  local npc_pos = actor:GetPos()
  local dist = GetRandomFoundPointDistance()
  local points = bgNPC.Points.GetInRadius(npc_pos, dist, 'walk', actor)
  if #points == 0 then points = bgNPC.Points.GetAll('walk', actor) end
  if #points == 0 then
    if bgNPC.Nav.GetActorRoute(actor):Count() > 0 then return end
    local dist_x = math.random(250, 1000)
    local dist_y = math.random(250, 1000)
    if Chance(50) then dist_x = -dist_x end
    if Chance(50) then dist_y = -dist_y end
    return Vector(npc_pos.x + dist_x, npc_pos.y + dist_y, npc_pos.z)
  end

  if not accept then return table_RandomBySeq(points).position end
  -- Sample without replacement so blocked clusters do not bias the next street node.
  while #points > 0 do
    local node, index = table_RandomBySeq(points)
    local pos = node.position
    points[index] = points[#points]
    points[#points] = nil
    if accept(pos) and npc_pos:DistToSqr(pos) > 30 ^ 2 then return pos end
  end
end

local function UpdateActorMovementType(actor, data)
  if data.updateMovementTypeDelay > CurTime() then return end
  if data.schedule == 'run' then
    if data.timeToResetRunMovementType < CurTime() then data.schedule = 'walk' end
  elseif Chance(5) then
    data.timeToResetRunMovementType = CurTime() + math.random(5, 30)
    data.schedule = 'run'
  end

  data.updateMovementTypeDelay = CurTime() + 1
end

local function UpdateActorTargetPointAsync(actor, data)
  local now = CurTime()
  local pedestrian = not actor:InVehicle()
  -- The engine can drop a schedule while the graph still has pending points.
  -- Release the quota and avoid the failed entry even when the new goal is elsewhere.
  if pedestrian and actor.walkPath[1] and actor.body and actor.body:IsThinkEnabled()
    and not actor:IsAnimationPlayed() and not actor.body:IsBusyInCombat() then
    local pos = actor:GetPos()
    if not data.progressPos or pos:DistToSqr(data.progressPos) >= 24 ^ 2 then
      data.progressPos = pos
      data.progressTime = now
    elseif now - data.progressTime >= 5 then
      data.failedWaypoint = actor.walkPath[1]
      data.avoidUntil = now + 15
      data.progressPos = nil
      actor:StopWalk()
      data.updateTargetPointDelay = now + math.Rand(0.25, 1)
      return
    end
  else
    data.progressPos = nil
  end

  if data.updateTargetPointDelay > now then return end
  local accept = pedestrian and bgNPC.GetWalkFilter(actor)
  local position = GetNextMovePosition(actor, accept)
  data.updateTargetPointDelay = now + 1
  if not position then return end
  local delay, schedule
  if bgNPC.GangPack then -- a gang walks as a pack
    position, delay, schedule = bgNPC.GangPack.Destination(actor, position)
  end

  if accept and not accept(position) then return end
  if schedule then data.schedule = schedule end
  actor:WalkToPos(position, data.schedule, 'walk')
  if pedestrian and #actor.walkPath == 0 then
    if actor.walkPos then actor:StopWalk() end
    return
  end
  data.updateTargetPointDelay = delay and now + delay or GetRandomDelayForUpdateWalkTarget()
end

-- Materialized pedestrians already have a destination. Keep it through a quota wait,
-- but give control back to roaming on a veto or an unreachable route.
local function StartInitialWalk(actor, data)
  local now = CurTime()
  actor:WalkToPos(data.initialGoal, data.schedule, 'walk')
  if not actor:IsAlive() or actor:GetStateData() ~= data then return end
  if actor.walk_quota_wait and not actor.walkPos then
    data.updateTargetPointDelay = now + 1
    return
  end
  data.initialGoal = nil
  if not actor.walkPath[1] then
    if actor.walkPos then actor:StopWalk() end
    return
  end
  local until_time = now + math.max(1, data.initialDuration)
  data.timeToResetRunMovementType = until_time
  data.updateMovementTypeDelay = until_time
  data.updateTargetPointDelay = until_time
  actor:UpdateMovement()
end

bgNPC.States.Register('walk', 'calm', {
  start = function(actor, _, data)
    if data.initialGoal then StartInitialWalk(actor, data) end
  end,
  update = function(actor)
    local data = actor:GetStateData()
    if data.initialGoal then
      if not actor.walkPos and not actor:InVehicle() then
        if data.updateTargetPointDelay <= CurTime() then StartInitialWalk(actor, data) end
        return
      end
      data.initialGoal = nil
    end
    data.schedule = data.schedule or 'walk'
    data.timeToResetRunMovementType = data.timeToResetRunMovementType or 0
    data.updateTargetPointDelay = data.updateTargetPointDelay or 0
    data.updateMovementTypeDelay = data.updateMovementTypeDelay or 0
    UpdateActorMovementType(actor, data)
    UpdateActorTargetPointAsync(actor, data)
  end
})

hook.Add('BGN_ActorFinishedWalk', 'BGN_WalkStateUpdatePoint', function(actor)
  if not actor or not actor:IsAlive() or actor:GetState() ~= 'walk' then return end
  local data = actor:GetStateData()
  data.updateMovementTypeDelay = 0
  data.updateTargetPointDelay = 0
end)
