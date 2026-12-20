-- SERVER. Share a single braking corridor between DV steering, speed and recovery.
local Sensors = {}
bgNPC.RoadSensors = Sensors

-- A short lease prevents two approaches from entering the same DV node.
-- Only moving drivers renew it. Removed drivers and replaced graphs cannot
-- retain priority, even when a vehicle disappears mid-turn.
local crossings = setmetatable({}, {__mode = 'k'})
local function YieldAtNode(ai, now, distance, speed)
  local node = ai.Waypoint
  local claim = crossings[node]
  if claim and claim.untilTime > now and IsValid(claim.owner) and claim.owner ~= ai then
    return true
  end
  if speed > 25 and distance < 180 + speed * .5 and not ai.WaitForCaller
    and not (ai.bgnTraffic and ai.bgnTraffic.mode) then
    if not claim then
      claim = {}
      crossings[node] = claim
    end
    claim.owner, claim.untilTime = ai, now + .8
  end
  return false
end

-- LVS model bounds include animated parts. The local physics box describes the
-- chassis, and DV supplies the driving axis for sideways simfphys models.
local function Chassis(ai)
  local car = ai.v
  local low, high = car:OBBMins(), car:OBBMaxs()
  local phys = car:GetPhysicsObject()
  if IsValid(phys) then low, high = phys:GetAABB() end
  local half = (high - low) * .5
  local axis = car:WorldToLocalAngles(ai:GetVehicleForward():Angle()):Forward()
  local x, y = math.abs(axis.x), math.abs(axis.y)
  return {
    low = low, high = high, center = (low + high) * .5,
    length = x * half.x + y * half.y,
    width = y * half.x + x * half.y,
    bottom = math.min(-half.z + 12, 0), top = half.z
  }
end

-- Two adjoining strips cover the bumper. Compensate for Source's world-axis
-- trace boxes so a diagonal road does not enlarge the pedestrian stop zone.
local function Sweep(query, hull, start, direction, distance)
  local side = direction:Cross(vector_up)
  local radius = hull.width * .5 / (math.abs(side.x) + math.abs(side.y))
  local offset = side * (hull.width * .5)
  query.mins = Vector(-radius, -radius, hull.bottom)
  query.maxs = Vector(radius, radius, hull.top)
  local delta = direction * distance
  query.start = start + offset
  query.endpos = query.start + delta
  local first = util.TraceHull(query)
  query.start = start - offset
  query.endpos = query.start + delta
  local second = util.TraceHull(query)
  if second.Fraction < first.Fraction then return second end
  return first
end

-- Use DV's own steering offset when an opposing vehicle is still far enough
-- away to share a long straight link. Tight encounters use the maneuver planner.
local function TryParallelLane(ai, driver, query, center, forward, target, now)
  if ai.bgnPass or now < (ai.bgnNextPass or 0) then return end
  if not IsValid(driver) or not driver.bgnRoadHull or not ai.PrevWaypoint then return end
  if target:LengthSqr() < 800 ^ 2 or ai.Waypoint.TrafficLight or now < ai.IsGivingWay then return end
  if ai.bgnTraffic and ai.bgnTraffic.mode then return end
  local lane = (ai.Waypoint.Target - ai.PrevWaypoint.Target):GetNormalized()
  if lane:Dot(forward) < .98 then return end

  ai.bgnNextPass = now + 1
  local hull = ai.bgnRoadHull
  local right = forward:Cross(vector_up)
  local shift = hull.width + driver.bgnRoadHull.width + 32
  local beside = center + right * shift
  if Sweep(query, hull, center, right, shift).Hit or Sweep(query, hull, beside, forward, 750).Hit then return end
  for i = 1, 3 do
    local point = beside + forward * (i * 240)
    local ground = util.TraceLine({
      start = point, endpos = point - vector_up * 90, mask = MASK_SOLID_BRUSHONLY
    })
    if not ground.Hit or ground.HitNormal.z < .8 then return end
  end
  ai.bgnPass = {node = ai.Waypoint, offset = -shift, expires = now + 10}
end

local function Scan(ai)
  local now = CurTime()
  if now < (ai.bgnTrafficCheck or 0) or not ai.Waypoint or not IsValid(ai.v) then return end
  local car, hull = ai.v, ai.bgnRoadHull
  local forward = ai:GetVehicleForward()
  forward.z = 0
  if forward:LengthSqr() < .25 then return end
  forward:Normalize()
  local speed = math.max(0, car:GetVelocity():Dot(forward))
  local interval = ai.bgnFarLOD and .25 or .1
  local range = math.min(1550, 610 + speed * interval + speed * speed / 300)
  local center = car:LocalToWorld(hull.center)
  local start = center + forward * hull.length
  local target = ai.Waypoint.Target - start
  target.z = 0
  local distance = math.Clamp(target:Dot(forward), 100, range)
  if not ai.NextWaypoint then distance = range end
  local query = {filter = ai:GetTraceFilter(), mask = MASK_NPCSOLID}
  local trace = Sweep(query, hull, start, forward, distance)
  local gap = trace.Fraction * distance
  ai.TraceWaypoint = {}
  -- Check the exit before entering a bend. A stopped queue on the outgoing
  -- link needs room for the entire car beyond the shared node.
  local exit = false
  if not trace.Hit and ai.NextWaypoint and distance < range then
    local join = start + forward * distance
    local direction = ai.NextWaypoint.Target - join
    direction.z = 0
    local length = math.min(direction:Length(), math.max(range - distance, hull.length * 2))
    direction:Normalize()
    if length > 1 and direction:Dot(forward) > -.5 then
      local ahead = Sweep(query, hull, join, direction, length)
      ai.TraceWaypoint = ahead
      if ahead.Hit then
        trace = ahead
        gap = distance + ahead.Fraction * length
        exit = ahead.Fraction * length < hull.length * 2 and direction:Dot(forward) < .9
      end
    end
  end

  ai.bgnTrafficCheck = now + interval
  ai.bgnTrafficLimit, ai.bgnTrafficBlocker, ai.bgnInQueue = nil, nil, nil
  ai.bgnQueueGap = nil
  ai.Trace, ai.TraceLength = trace, range
  ai.FormLine = false
  local ent = trace.Entity
  if trace.Hit then
    -- LVS wheels are separate physical entities, not parented seats.
    if IsValid(ent) and ent.GetBase and ent:GetClass() == 'lvs_wheeldrive_wheel' then
      local base = ent:GetBase()
      if IsValid(base) then
        ent = base
        trace.Entity = base
      end
    end
    local lead = 0
    if IsValid(ent) and (ent.LVS or ent.IsGlideVehicle or ent.IsSimfphyscar or ent:IsVehicle()) then
      local alignment = ai:GetVehicleForward(ent):Dot(forward)
      if alignment > .75 then
        lead = math.max(0, ent:GetVelocity():Dot(forward))
        ai.bgnInQueue = IsValid(ent.DecentVehicle)
        ai.FormLine = ai.bgnInQueue and ent.DecentVehicle:AtTrafficLight()
        ai.bgnQueueGap = gap
        -- Follow the queue leader's passing line before its departure exposes
        -- the next car to oncoming traffic. Each follower checks its own width.
        if ai.bgnInQueue and ent.DecentVehicle.bgnPass and trace ~= ai.TraceWaypoint then
          TryParallelLane(ai, ent.DecentVehicle, query, center, forward, target, now)
        end
        if ai.bgnInQueue and now < (ent.DecentVehicle.bgnNeedSpace or 0) then
          gap = gap - 400
        elseif lead < 25 then
          gap = gap - 60
        end
      elseif alignment < -.7 and trace ~= ai.TraceWaypoint then
        -- Leave enough road to steer aside before opposing bumpers meet.
        gap = gap - 440
        if gap > -210 then
          TryParallelLane(ai, ent.DecentVehicle, query, center, forward, target, now)
        end
      end
      if exit and lead < 25 then gap = distance end
      if gap <= 60 then ai.bgnTrafficBlocker = ent end
    elseif IsValid(ent) and (ent:IsNextBot() or ent:IsPlayer() or ent:IsNPC()) then
      gap = gap - 40
    end
    gap = gap - 60 - speed * interval
    ai.bgnTrafficLimit = gap <= 0 and 0 or math.sqrt(lead * lead + 300 * gap)
  end
  local pass = ai.bgnPass
  if pass then
    if now < ai.IsGivingWay then
      ai.bgnPass = nil
    elseif pass.node ~= ai.Waypoint or now >= pass.expires or (ai.bgnTraffic and ai.bgnTraffic.mode) then
      ai.bgnPass, ai.WaypointOffset = nil, 0
    else
      -- Merge gradually before the next bend or the end of the passing window.
      local blend = math.Clamp(math.min((target:Length() - 230) / 340, (pass.expires - now) / 1.5), 0, 1)
      ai.WaypointOffset = math.Approach(ai.WaypointOffset, pass.offset * blend, interval * 95)
      ai.bgnTrafficLimit = math.min(ai.bgnTrafficLimit or math.huge, 220)
      -- Native steering follows the offset. Keep the actual bumper stop active.
      if blend > .9 and IsValid(ent) and IsValid(ent.DecentVehicle) and ai:GetVehicleForward(ent):Dot(forward) < -.7
        and trace ~= ai.TraceWaypoint and trace.Fraction * distance > 180 then
        ai.bgnTrafficLimit = 145
      end
    end
  end
  if target:Dot(forward) > 0 and target:LengthSqr() < range * range
    and YieldAtNode(ai, now, distance, speed) then
    local approach = math.max(0, distance - 120 - speed * interval)
    ai.bgnTrafficLimit = math.min(ai.bgnTrafficLimit or math.huge, math.sqrt(300 * approach))
  end
  -- DV's reverse timer otherwise competes with the recovery planner.
  ai.StopByTrace = now + interval
  hook.Run('Decent Vehicle: Trace', ai, ent)
end

function Sensors.Attach(ai)
  local car = ai.v
  if not (car.LVS or car.IsSimfphyscar or (car.IsGlideVehicle and car.VehicleType == Glide.VEHICLE_TYPE.CAR)) then return end
  ai.bgnRoadHull = Chassis(ai)
  local native, stop, speed = ai.DoTrace, ai.ShouldStop, ai.GetCurrentMaxSpeed
  function ai:DoTrace()
    if not self.v.isBgnVehicle or not self.Preference.StopInfrontofPerson or not self.Preference.DoTrace then
      return native(self)
    end
    Scan(self)
  end

  function ai:ShouldStop()
    if self.v.isBgnVehicle and self.Preference.DoTrace and self.Preference.StopInfrontofPerson then
      Scan(self)
      if self.bgnTrafficLimit == 0 then return true end
    end
    return stop(self)
  end

  function ai:GetCurrentMaxSpeed()
    local limit = speed(self)
    if self.v.isBgnVehicle and self.Preference.StopInfrontofPerson and self.Preference.DoTrace then
      Scan(self)
      if self.bgnTrafficLimit then return math.min(limit, self.bgnTrafficLimit) end
    end
    return limit
  end
end
