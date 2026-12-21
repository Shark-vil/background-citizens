local Actor = bgNPC.Actor
local Assert = bgNPC.Assert
--
local MOVEMENT_FINISHED_DIST_SQR = 150 ^ 2
local WAYPOINT_REACHED_DIST_SQR = 30 ^ 2
local MOVEMENT_UPDATE_PERIOD = .5
local FOLLOW_PATH_REBUILD_PERIOD = 10
-- ---------------------------------------------------------------------------
-- Schedules
-- ---------------------------------------------------------------------------
-- OUTDATED: engine schedules are body specific, prefer the body / movement methods.
function Actor:ClearSchedule()
  if self.body then self.body:ClearSchedule() end
end

-- OUTDATED: runs an engine schedule id through the body (NextBots map the common ones).
function Actor:SetSchedule(schedule)
  Assert.Arg(1, schedule, 'number', 'ACTOR:SetSchedule')
  if not self.body or not self:IsAlive() then return end
  if not self:IsSequenceFinished() then return end
  self.body:RunSchedule(schedule)
end

-- True while the body is shooting/reloading and must not be interrupted.
function Actor:IsExecutingCombatSchedule()
  return self.body ~= nil and self.body:IsBusyInCombat()
end

-- ---------------------------------------------------------------------------
-- Movement
-- ---------------------------------------------------------------------------
-- @param move_type string|number|nil 'walk', 'run' or a schedule id
function Actor:SetWalkType(move_type)
  Assert.Arg(1, move_type, 'string|number|nil', 'ACTOR:SetWalkType')
  if isnumber(move_type) then
    self.walkType = move_type
  elseif move_type == 'run' then
    self.walkType = SCHED_FORCED_GO_RUN
  else
    self.walkType = SCHED_FORCED_GO
  end
end

function Actor:StopWalk()
  if self.walkPos or IsValid(self.walkTarget) or self.walkProvider or self.dvDetour then self:ClearSchedule() end
  self.walkTarget = NULL
  self.walkPath = {}
  self.walkPos = nil
  self.walkUpdatePathDelay = 0
  self.pathType = nil
  self.walkProvider, self.walkGraph, self.walkLinkFilter, self.walkFallback = nil, nil, nil, nil
  self.walkUsesNavMesh = nil
  self.isChase = false
  self.dvDetour, self.dvAvoidActive = nil, nil
  self:SetWalkType()
end

function Actor:WalkDestinationExists()
  return self.walkPos ~= nil or IsValid(self.walkTarget)
end

local function FinishWalk(actor, pos, move_type)
  return hook.Run('BGN_ActorFinishedWalk', actor, pos, move_type or 'walk')
end

local function RebuildWalkPath(actor, pos, provider, filter, fallback)
  local path, use_navmesh = bgNPC.Points.FindPath(actor:GetPos(), pos, nil, actor.pathType, actor)
  actor.walkPath = path
  actor.walkUsesNavMesh = use_navmesh
  actor.walkProvider, actor.walkLinkFilter, actor.walkFallback = provider, filter, fallback
  actor.walkGraph = provider:Count() > 0 and provider.graph or nil
  actor.walkUpdatePathDelay = CurTime() + FOLLOW_PATH_REBUILD_PERIOD
  actor.waitUpdateMovementDelay = 0
  if #path == 0 and actor.body:IsMoving() and not actor.body:IsBusyInCombat() then actor.body:StopMoving() end
end

-- Starts following an entity. The path is rebuilt periodically by the movement service.
-- @param target entity|nil target to follow, nil stops walking
function Actor:WalkToTarget(target, move_type, path_type)
  Assert.Arg(1, target, 'entity|nil', 'ACTOR:WalkToTarget')
  Assert.Arg(3, path_type, 'string|nil', 'ACTOR:WalkToTarget')
  if not self.mechanics.movement_controller then return end
  if not IsValid(self.npc) then return end
  if not IsValid(target) then
    self:StopWalk()
    return
  end

  local target_pos = target:GetPos()
  if self.npc:GetPos():DistToSqr(target_pos) <= MOVEMENT_FINISHED_DIST_SQR then
    FinishWalk(self, target_pos, move_type)
    return
  end

  self:SetWalkType(move_type)
  if self.walkTarget == target and self.pathType == path_type then return end
  self.pathType = path_type
  self.walkUpdatePathDelay = 0
  self.walkPos = nil
  self.walkPath = {}
  self.walkTarget = target
  if IsValid(self:GetVehicleAI()) then
    self.isChase = true
    self:WalkToPos(target_pos, move_type, path_type)
  end
end

-- Builds a path to the position and starts walking.
-- @param pos vector|node|nil destination, nil stops walking
function Actor:WalkToPos(pos, move_type, path_type)
  Assert.Arg(1, pos, 'vector|node|nil', 'ACTOR:WalkToPos')
  Assert.Arg(3, path_type, 'string|nil', 'ACTOR:WalkToPos')
  if istable(pos) then pos = pos:GetPos() end
  if not self.mechanics.movement_controller then return end
  if pos == nil then
    self:StopWalk()
    return
  end

  local npc = self.npc
  if not IsValid(npc) or not self.body then return end
  if self.walkPos == pos and self.pathType == path_type then
    self:SetWalkType(move_type)
    return
  end
  local pre_set_result = hook.Run('BGN_PreSetWalkPos', self, pos, move_type, path_type)
  if pre_set_result == false then return end
  if isvector(pre_set_result) then pos = pre_set_result end
  local in_vehicle = self:InVehicle()
  local finish_distance = in_vehicle and MOVEMENT_FINISHED_DIST_SQR or WAYPOINT_REACHED_DIST_SQR
  if npc:GetPos():DistToSqr(pos) <= finish_distance then
    FinishWalk(self, pos, move_type)
    return
  end

  if not in_vehicle then
    if not self.body:IsThinkEnabled() then return end
    self.walkTarget = NULL
    self.walkPos = pos
    self.pathType = path_type
    self:SetWalkType(move_type)
    RebuildWalkPath(self, pos, bgNPC.Nav.GetActorRoute(self, path_type))
    hook.Run('BGN_ActorSetWalkPath', self, self.walkPath, pos)
    return
  end

  local decentvehicle = self:GetVehicleAI()
  if not IsValid(decentvehicle) then
    bgNPC.Util.Log('Trying to build a path for a vehicle that doesn\'t exist', 'ACTOR:WalkToPos')
    return
  end

  -- A wandering driver's next walk must not replace the passenger's route.
  if decentvehicle.IsDVTaxiDriver and (decentvehicle.Coming or decentvehicle.Transporting) then return end
  local route = DecentVehicleDestination.GetRouteVector(decentvehicle:GetPos(), pos)
  if not route then return end
  decentvehicle.WaypointList = route
  decentvehicle.Waypoint = nil
  decentvehicle.NextWaypoint = nil
  local walk_path = {}
  for i = 1, #route do
    walk_path[i] = route[i].Target
  end
  if not self.isChase then self.walkTarget = NULL end
  self.walkPos = pos
  self.walkPath = walk_path
  hook.Run('BGN_ActorSetWalkPath', self, walk_path, pos)
end

-- Returns true once per period for the given tag (false on the first call). Throttles state logic.
function Actor:CheckMoveUpdate(tag, time)
  Assert.Arg(1, tag, 'string', 'ACTOR:CheckMoveUpdate')
  Assert.Arg(2, time, 'number|nil', 'ACTOR:CheckMoveUpdate')
  local timers = self.checkMoveUpdateData or {}
  self.checkMoveUpdateData = timers
  local now = CurTime()
  local next_time = timers[tag]
  if next_time and next_time > now then return false end
  timers[tag] = now + (time or 0)
  return next_time ~= nil
end

function Actor:GetWalkTarget()
  return self.walkTarget
end

function Actor:GetWalkPos()
  return self.walkPos
end

function Actor:Walking()
  return self.body ~= nil and self.body:IsMoving()
end

local function UpdateVehicleMovement(actor, walk_pos)
  local vehicle = actor:GetVehicle()
  if not IsValid(vehicle) then return end
  if vehicle:GetPos():DistToSqr(walk_pos) > MOVEMENT_FINISHED_DIST_SQR then return end
  if not FinishWalk(actor, walk_pos, actor.walkType) then actor:WalkToPos(nil) end
end

-- Local traffic navigation preserves the actor's state and original destination.
local cvar_dv_support
function Actor:AvoidDVVehicle(goal)
  cvar_dv_support = cvar_dv_support or GetConVar('bgn_enable_dv_support')
  if not istable(DecentVehicleDestination) or not cvar_dv_support:GetBool() or self:InVehicle() or self:GetState() == 'go_to_police_car' then
    self.dvDetour = nil
    return false
  end

  if not self.body or not self.body:IsThinkEnabled() or self.body:IsBusyInCombat() or self:IsAnimationPlayed() or not self:IsSequenceFinished() then return false end
  return bgNPC.PedestrianTraffic and bgNPC.PedestrianTraffic.Update(self, goal) or false
end

-- Moves the NPC along the current path. Called by the movement service.
function Actor:UpdateMovement()
  if not self.mechanics.movement_controller then return end
  if self.is_animated or not self:IsAlive() then return end
  local walk_target = self.walkTarget
  local has_target = IsValid(walk_target)
  local walk_pos = has_target and walk_target:GetPos() or self.walkPos
  local in_vehicle = self:InVehicle()
  local body = self.body
  local npc_pos = self.npc:GetPos()
  if not in_vehicle and body then
    if walk_pos then
      local provider, filter, fallback = bgNPC.Nav.GetActorRoute(self, self.pathType)
      local graph = provider:Count() > 0 and provider.graph or nil
      -- A source switch or runtime graph replacement invalidates fixed destinations too.
      if provider ~= self.walkProvider or graph ~= self.walkGraph or filter ~= self.walkLinkFilter or fallback ~= self.walkFallback
          or (has_target and self.walkUpdatePathDelay <= CurTime()) then
        RebuildWalkPath(self, walk_pos, provider, filter, fallback)
      end
    elseif self.walkProvider or #self.walkPath > 0 then
      self:StopWalk()
    end
  end

  local goal = in_vehicle and walk_pos or nil
  if has_target and self.walkUsesNavMesh then goal = walk_pos end
  if not goal then
    for _, point in ipairs(self.walkPath) do
      if npc_pos:DistToSqr(point) > WAYPOINT_REACHED_DIST_SQR then
        goal = point
        break
      end
    end
  end

  local avoiding = self:AvoidDVVehicle(goal)
  if self.dvAvoidActive and not avoiding and body and not in_vehicle and not self:IsAnimationPlayed() and self:IsSequenceFinished() and not body:IsBusyInCombat() then body:StopMoving() end
  self.dvAvoidActive = avoiding
  if avoiding then return end
  if not walk_pos or self:IsAnimationPlayed() then return end
  if in_vehicle then
    UpdateVehicleMovement(self, walk_pos)
    return
  end

  if not body then return end
  local walk_path = self.walkPath
  local next_position = walk_path[1]
  if has_target and self.walkUsesNavMesh then next_position = walk_pos end
  if not next_position then return end
  local reached_node = npc_pos:DistToSqr(next_position) <= WAYPOINT_REACHED_DIST_SQR
  if reached_node then
    table.remove(walk_path, 1)
    if #walk_path == 0 and not has_target then
      if not FinishWalk(self, next_position, self.walkType) then self:StopWalk() end
      return
    end
    next_position = walk_path[1]
  end

  if has_target and #walk_path <= 1 and npc_pos:DistToSqr(walk_pos) <= MOVEMENT_FINISHED_DIST_SQR then
    if body:IsMoving() and not body:IsBusyInCombat() then body:StopMoving() end
    return
  end

  if not reached_node then
    if not body:IsThinkEnabled() then return end
    if self.waitUpdateMovementDelay > CurTime() then return end
    self.waitUpdateMovementDelay = CurTime() + MOVEMENT_UPDATE_PERIOD
  end

  if body:IsBusyInCombat() or not next_position then return end
  if not self:IsSequenceFinished() then return end
  body:MoveTo(next_position, self.walkType == SCHED_FORCED_GO_RUN, self.walkUsesNavMesh)
end

-- ---------------------------------------------------------------------------
-- Movement points
-- ---------------------------------------------------------------------------
local function FindPointByDistanceTo(actor, pos, radius, want_far)
  if not actor:IsAlive() then return nil end
  local points = bgNPC.Points.GetInRadius(actor.npc:GetPos(), radius or 500)
  local result, result_dist
  for i = 1, #points do
    local position = points[i].position
    local dist = position:DistToSqr(pos)
    if not result_dist or (want_far and dist > result_dist) or (not want_far and dist < result_dist) then
      result = position
      result_dist = dist
    end
  end
  return result
end

-- Returns the movement point within the radius that is farthest from pos.
function Actor:GetDistantPointToPoint(pos, radius)
  Assert.Arg(1, pos, 'vector', 'ACTOR:GetDistantPointToPoint')
  Assert.Arg(2, radius, 'number|nil', 'ACTOR:GetDistantPointToPoint')
  return FindPointByDistanceTo(self, pos, radius, true)
end

-- Returns the movement point within the radius that is closest to pos.
function Actor:GetClosestPointToPoint(pos, radius)
  Assert.Arg(1, pos, 'vector', 'ACTOR:GetClosestPointToPoint')
  Assert.Arg(2, radius, 'number|nil', 'ACTOR:GetClosestPointToPoint')
  return FindPointByDistanceTo(self, pos, radius, false)
end

function Actor:GetDistantPointInRadius(radius)
  Assert.Arg(1, radius, 'number|nil', 'ACTOR:GetDistantPointInRadius')
  if not self:IsAlive() then return nil end
  return bgNPC.Points.GetDistantInRadius(self.npc:GetPos(), radius)
end

function Actor:GetClosestPointInRadius(radius)
  Assert.Arg(1, radius, 'number|nil', 'ACTOR:GetClosestPointInRadius')
  if not self:IsAlive() then return nil end
  return bgNPC.Points.GetClosestInRadius(self.npc:GetPos(), radius)
end
