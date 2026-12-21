-- DV picks the nearest node, which can be a whole block away on a long lane.
-- Project the cab and the sign onto directed road links once per dispatch or ride.
local function Project(pos, start, delta)
  local fraction = math.Clamp((pos - start):Dot(delta) / delta:LengthSqr(), 0, 1)
  return start + delta * fraction, fraction
end

-- A terminal crossing stays between two opposing road links. Check the
-- diagonal and the return to the original lane against map geometry.
local function ClearTaxiCrossing(from, to)
  local lift = Vector(0, 0, 24)
  local trace = util.TraceHull({
    start = from + lift,
    endpos = to + lift,
    mins = Vector(-38, -38, -6),
    maxs = Vector(38, 38, 48),
    mask = MASK_SOLID_BRUSHONLY
  })
  if trace.Hit or trace.StartSolid then return false end

  -- A clear sweep can still span a median, a ditch or a lower road.
  for _, fraction in ipairs({.25, .5, .75, 1}) do
    local point = from + (to - from) * fraction
    local ground = util.TraceLine({
      start = point + lift,
      endpos = point - lift,
      mask = MASK_SOLID_BRUSHONLY
    })
    if not ground.Hit or ground.HitNormal.z < .8 or math.abs(ground.HitPos.z - point.z) > 12 then return false end
  end
  return true
end

local function CrossingStop(lane, curb, start, nodes, goal)
  if lane.id == curb.id or lane.direction:Dot(curb.direction) > -.9 then return end
  local from, to = nodes[lane.id], nodes[lane.nextID]
  if from.TrafficLight or to.TrafficLight then return end

  local across, fraction = Project(curb.pos, from.Target, to.Target - from.Target)
  local lateral = (curb.pos - across):Length2D()
  if lateral < 96 or lateral > 320 or math.abs(curb.pos.z - across.z) > 16 then return end

  -- Leave enough road to steer across at a shallow angle and merge back
  -- before the next junction. This also keeps stops away from both ends.
  local lead = math.max(200, lateral * 1.4)
  local distance = lane.length * fraction
  local traveled = 0
  if start and start.id == lane.id and start.nextID == lane.nextID then
    traveled = start.fraction * lane.length
  end
  if distance - lead < traveled + 96 or distance + lead + 96 > lane.length then
    -- If both turns cannot fit, stop alongside the curb on level, clear roads.
    if distance < traveled then
      if traveled - distance > 96 or traveled + 32 > lane.length then return end
      distance = traveled
      fraction = start.fraction
      across = from.Target + (to.Target - from.Target) * fraction
    end
    if across:DistToSqr(goal) > 420 ^ 2 then return end
    if not ClearTaxiCrossing(across, curb.pos) then return end
    return {
      nextID = lane.nextID,
      fraction = fraction,
      pos = across,
      cost = distance + across:Distance(goal) * 2
    }
  end

  local departure = across - lane.direction * lead
  if not ClearTaxiCrossing(departure, curb.pos) or not ClearTaxiCrossing(curb.pos, to.Target) then return end
  return {
    nextID = lane.nextID,
    fraction = (distance - lead) / lane.length,
    pos = curb.pos,
    departure = departure,
    cost = from.Target:Distance(departure) + departure:Distance(curb.pos) + curb.pos:Distance(goal) * 2 + 96
  }
end

local function FindLanes(driver, goal)
  local dvd = DecentVehicleDestination
  local pos, forward = driver.v:WorldSpaceCenter(), driver:GetVehicleForward()
  local start, stops = nil, {}
  local best = 160 ^ 2
  local can_cross = driver.v.isBgnVehicle and driver.v.IsGlideVehicle
  local nearby, curbs = {}, {}
  for id, from in ipairs(dvd.Waypoints) do
    if not dvd.WaypointAvailable(id, driver.Group) then continue end
    for _, nextID in ipairs(from.Neighbors) do
      if not dvd.WaypointAvailable(nextID, driver.Group) then continue end
      local delta = dvd.Waypoints[nextID].Target - from.Target
      if delta:LengthSqr() < 1 then continue end
      local car, fraction = Project(pos, from.Target, delta)
      local distance = car:DistToSqr(pos)
      if distance < best and delta:GetNormalized():Dot(forward) > .5 then
        start = {id = id, nextID = nextID, fraction = fraction}
        best = distance
      end

      local curb, t = Project(goal, from.Target, delta)
      local walk = curb:Distance(goal)
      if math.abs(curb.z - goal.z) > 48 or walk > 420 then continue end
      local lane
      if can_cross then
        lane = {id = id, nextID = nextID, length = delta:Length(), direction = delta:GetNormalized()}
        nearby[#nearby + 1] = lane
      end
      if walk > 256 then continue end
      -- A nearby parallel street behind a wall is not a pickup lane.
      local lift = Vector(0, 0, 36)
      if util.TraceLine({start = curb + lift, endpos = goal + lift, mask = MASK_SOLID_BRUSHONLY}).Hit then continue end
      -- Authored taxi stops often sit at the join between two curb links.
      if lane and walk <= 160 then
        curbs[#curbs + 1] = {id = id, direction = lane.direction, pos = curb}
      end
      local cost = from.Target:Distance(curb) + walk * (can_cross and 2 or 1)
      if not stops[id] or cost < stops[id].cost then
        stops[id] = {pos = curb, nextID = nextID, fraction = t, cost = cost}
      end
    end
  end
  if can_cross then
    for _, lane in ipairs(nearby) do
      for _, curb in ipairs(curbs) do
        -- Preserve the close stop on the cab's own side of the road.
        local stop = stops[lane.id]
        if stop and not stop.departure and stop.pos:DistToSqr(goal) <= 96 ^ 2 then continue end
        local crossing = CrossingStop(lane, curb, start, dvd.Waypoints, goal)
        local behind = stop and start and start.id == lane.id and start.nextID == stop.nextID
          and stop.fraction < start.fraction and lane.nextID == start.nextID
        if crossing and (not stop or behind or crossing.cost < stop.cost) then stops[lane.id] = crossing end
      end
    end
  end
  return start, stops
end

-- Keep DV's original graph immutable. The private stop has a real continuation
-- because DV reports arrival when the last queued point becomes NextWaypoint.
function bgNPC.PlanTaxiPath(driver, goal)
  local start, stops = FindLanes(driver, goal)
  if not start or not next(stops) then return end
  local dvd = DecentVehicleDestination
  local nodes = dvd.Waypoints
  local stop = stops[start.id]
  local path = {}
  if not stop or stop.nextID ~= start.nextID or stop.fraction < start.fraction then
    local finish = {}
    path = bgNPC.AStar.Search({
      start = start.nextID,
      is_goal = function(id) return id == finish end,
      heuristic = function(id)
        if id == finish then return 0 end
        return nodes[id].Target:Distance(goal)
      end,
      neighbours = function(id, push)
        local from = nodes[id]
        if stops[id] then push(finish, stops[id].cost) end
        for _, other in ipairs(from.Neighbors) do
          if dvd.WaypointAvailable(other, driver.Group) then push(other, from.Target:Distance(nodes[other].Target)) end
        end
      end
    })
    if not path then return end
    table.remove(path)
    stop = stops[path[#path]]
  end

  local nextPoint = nodes[stop.nextID]
  local endpoint = table.Copy(nextPoint)
  if stop.pos:DistToSqr(nextPoint.Target) < 32 ^ 2 then
    -- Do not leave a zero-length segment when the passenger boards or exits.
    stop.pos = nextPoint.Target + (nodes[path[#path] or start.id].Target - nextPoint.Target):GetNormalized() * 32
  end
  endpoint.Target = stop.pos
  endpoint.TrafficLight = nil
  endpoint.SpeedLimit = math.min(endpoint.SpeedLimit, 160)
  local route = {nextPoint, endpoint}
  if stop.departure then
    endpoint.TaxiCrossingSpeed = 120
    local approach = table.Copy(endpoint)
    approach.Target = stop.departure
    endpoint.TaxiCrossingStop = true
    approach.SpeedLimit = endpoint.TaxiCrossingSpeed
    endpoint.SpeedLimit = endpoint.TaxiCrossingSpeed
    route[#route + 1] = approach
  end
  for i = #path, 1, -1 do
    local point = nodes[path[i]]
    if i == #path and point.Target:DistToSqr(stop.pos) < 32 ^ 2 then continue end
    route[#route + 1] = point
  end
  driver.PrevWaypoint = nodes[start.id]
  driver.Waypoint = table.remove(route)
  driver.NextWaypoint = table.remove(route)
  driver.WaypointList = route
  driver.Prependicular = 0
  return true
end

-- DV replaces the queue on both transitions. A changed queue during recovery
-- must not be mistaken for a new passenger request.
function bgNPC.UpdateTaxiPath(driver)
  if not IsValid(driver.Caller) or not (driver.Coming or driver.Transporting) then
    driver.bgnTaxiTrip = nil
    return
  end
  local trip = driver.bgnTaxiTrip
  if trip and trip.caller == driver.Caller and trip.pickup == driver.Coming then
    -- Retry once after a cab boarding mid-turn has had time to align.
    if trip.retryAt and CurTime() >= trip.retryAt and IsValid(trip.sign) and not driver.WaitForCaller then
      trip.retryAt = nil
      bgNPC.PlanTaxiPath(driver, trip.sign:GetPos())
    end
    return
  end
  local last = driver.WaypointList[1]
  if not last then return end
  local sign = bgNPC.FindTaxiStation(driver, last.Target)
  if not sign then return end
  driver.bgnTaxiTrip = {caller = driver.Caller, pickup = driver.Coming, sign = sign}
  if not bgNPC.PlanTaxiPath(driver, sign:GetPos()) then
    driver.bgnTaxiTrip.retryAt = CurTime() + 2
  end
end

-- The original destination is the head of DV's reversed path. Keep the actual
-- sign across replans so the opposite lane never changes the pickup name.
function bgNPC.FindTaxiStation(driver, goal)
  local best = math.huge
  local sign
  for station in pairs(DecentVehicleDestination.TaxiStations) do
    if not IsValid(station) then continue end
    if driver.Transporting and not table.HasValue(driver.Destinations, station:GetPos()) then continue end
    local distance = station:GetPos():DistToSqr(goal)
    if distance < best then sign, best = station, distance end
  end
  return sign
end

-- Only Glide has a known chassis orientation and a single movable physics body.
-- The remover has checked the old position. Test the new hull against every view.
local function HiddenLanding(car, pos, angles, players, separation)
  local mins, maxs = car:OBBMins(), car:OBBMaxs()
  local floor = util.TraceLine({
    start = pos + vector_up * 48, endpos = pos - vector_up * 48, mask = MASK_SOLID_BRUSHONLY
  })
  if not floor.Hit or floor.HitNormal.z < .98 then return end
  local origin = floor.HitPos + vector_up * (8 - mins.z)
  local low, high = Vector(), Vector()
  local samples = {origin + vector_up * car:OBBCenter().z}
  for _, x in ipairs({mins.x, maxs.x}) do
    for _, y in ipairs({mins.y, maxs.y}) do
      for _, z in ipairs({mins.z, maxs.z}) do
        local corner = Vector(x, y, z)
        corner:Rotate(angles)
        low = Vector(math.min(low.x, corner.x), math.min(low.y, corner.y), mins.z)
        high = Vector(math.max(high.x, corner.x), math.max(high.y, corner.y), maxs.z)
        samples[#samples + 1] = origin + corner
      end
    end
  end
  if util.TraceHull({start = origin, endpos = origin, mins = low, maxs = high, mask = MASK_SOLID}).Hit then return end
  for _, ply in ipairs(players) do
    if ply:GetPos():DistToSqr(origin) < separation ^ 2 then return end
    for _, point in ipairs(samples) do
      if not bgNPC.IsPointHiddenFrom(ply, point, 128 ^ 2) then return end
    end
  end
  return origin
end

-- Advance along the existing route, preserving DV's stop and continuation.
-- Stall recovery also works on shorter routes and does not assume the road
-- always gets closer to the stop in a straight line.
function bgNPC.AdvanceHiddenTaxi(ai, players, stalled)
  local car = ai.v
  if not car.isBgnVehicle or not car.IsGlideVehicle or ai.WaitForCaller or car:IsPlayerHolding() then return end
  if not ai.bgnProvider or #ai.bgnProvider.passengers > 1 then return end
  for _, seat in pairs(car.seats) do
    if IsValid(seat) and IsValid(seat:GetDriver()) then return end
  end
  local phys = car:GetPhysicsObject()
  if not IsValid(phys) or not phys:IsMotionEnabled() then return end
  local path = ai.WaypointList
  local goal = ai.bgnTaxiTrip.sign:GetPos()
  local pos = car:GetPos()
  local before = pos:Distance(goal)
  for i = stalled and 3 or 4, #path do
    local point = path[i]
    if point.TrafficLight then continue end
    local distance = point.Target:Distance(goal)
    if stalled then
      if pos:DistToSqr(point.Target) < 350 ^ 2 or distance < 320 then continue end
    elseif distance > before - 1000 or distance < 1200 or distance > 3000 then
      continue
    end
    local delta = path[i - 1].Target - point.Target
    if delta:Length2D() < car:BoundingRadius() * 2 then continue end
    local angles = Angle(0, delta:Angle().y, 0)
    local landing = HiddenLanding(car, point.Target, angles, players, stalled and 320 or 1000)
    if not landing then continue end
    phys:SetVelocity(vector_origin)
    phys:SetAngleVelocityInstantaneous(vector_origin)
    car:SetAngles(angles)
    car:SetPos(landing)
    phys:Wake()
    for j = #path, i, -1 do path[j] = nil end
    ai.PrevWaypoint = point
    ai.Waypoint = table.remove(path)
    ai.NextWaypoint = table.remove(path)
    ai.Prependicular = 0
    return true
  end
end
