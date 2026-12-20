local Signals = {}
bgNPC.VehicleSignals = Signals
local approaches = {}

-- DV can advance a waypoint by a full vehicle radius before reaching its target.
-- Keep the incoming lane direction so both waypoint states use the same stop line.
local function IndexSignals()
  approaches = {}
  local dvd = DecentVehicleDestination
  if not dvd then return end
  for _, from in pairs(dvd.Waypoints) do
    for _, id in ipairs(from.Neighbors) do
      local point = dvd.Waypoints[id]
      if point and IsValid(point.TrafficLight) then
        local direction = point.Target - from.Target
        direction.z = 0
        if direction:LengthSqr() > 0 then approaches[point] = direction:GetNormalized() end
      end
    end
  end
end

hook.Add('Decent Vehicle: OnLoadWaypoints', 'BGN_IndexSignals', IndexSignals)
IndexSignals()

-- Return the available braking distance, or nil when the car should clear the junction.
function Signals.StopDistance(ai)
  local point, following = ai.PrevWaypoint, ai.Waypoint
  if not approaches[point] then point, following = ai.Waypoint, ai.NextWaypoint end
  -- Short DV links can be shorter than the braking distance.
  if not approaches[point] then point, following = ai.NextWaypoint, nil end
  local direction = approaches[point]
  if not direction or not IsValid(point.TrafficLight) then return end
  local light = point.TrafficLight
  local color = light:GetNWInt('DVTL_LightColor')
  if color ~= 2 and color ~= 3 then return end

  local car = ai.v
  local pos = car:WorldSpaceCenter()
  local distance = (point.Target - pos):Dot(direction)
  if point == ai.NextWaypoint and ai.Waypoint then
    distance = pos:Distance(ai.Waypoint.Target) + ai.Waypoint.Target:Distance(point.Target)
  end
  if distance < 0 or following and pos:DistToSqr(following.Target) < pos:DistToSqr(point.Target) then return end

  local radius = car:BoundingRadius()
  if color == 2 and following and light.GetPattern then
    local phase = DecentVehicleDestination.TrafficLights[light:GetPattern()]
    local speed = math.min(car:GetVelocity():Dot(direction), point.SpeedLimit, following.SpeedLimit)
    local clearance = distance + point.Target:Distance(following.Target) + radius
    if phase and phase.Light == 2 and speed * (phase.Time - CurTime()) >= clearance then return end
  end

  -- Some bundled DV nodes are inside the crosswalk. Stop behind the near-side pole.
  local setback = 0
  if IsValid(light.bgnPole) then
    setback = math.Clamp((point.Target - light:GetPos()):Dot(direction), 0, 160)
  end
  return distance - setback - radius - 24
end

function Signals.Attach(ai)
  local atLight = ai.AtTrafficLight
  function ai:AtTrafficLight()
    if self.FormLine then return true end
    if not approaches[self.PrevWaypoint] and not approaches[self.Waypoint] and not approaches[self.NextWaypoint] then
      return atLight(self)
    end
    local remaining = Signals.StopDistance(self)
    return remaining ~= nil and remaining <= 8
  end

  local maxSpeed = ai.GetCurrentMaxSpeed
  function ai:GetCurrentMaxSpeed()
    local speed = maxSpeed(self)
    if not self.Preference.StopAtTL then return speed end
    local remaining = Signals.StopDistance(self)
    if remaining then return math.min(speed, math.sqrt(300 * math.max(remaining, 1))) end
    return speed
  end
end

-- Only a patrol that actually sees the crossing responds. Broadcasting a wanted
-- event here would alert officers on foot and invent a victim for a traffic offense.
local function Report(driver)
  if bgNPC.Modes.IsPeaceful() or not IsValid(driver) then return end
  if driver:IsPlayer() and bgNPC.Modes.IsFriend() then return end
  for _, provider in ipairs(bgNPC.DVCars) do
    local officer = provider:GetDriver()
    if not officer or not officer:HasTeam('police') or officer:GetNPC() == driver then continue end
    if officer:HasEnemy(driver) or not bgNPC.Combat.CanWitness(officer, driver, true) then continue end
    if driver:IsPlayer() and officer:HasTeam(driver) then continue end
    officer.traffic_offenders = officer.traffic_offenders or {}
    officer.traffic_offenders[driver] = true
    officer:AddEnemy(driver)
    if not officer:HasEnemy(driver) then
      officer.traffic_offenders[driver] = nil
    elseif officer:EqualStateGroup('calm') then
      officer:SetState('defense')
    end
  end
end

-- Sample the centre crossing once, ignoring passengers, teleports and cross traffic.
local previous = setmetatable({}, {__mode = 'k'})
local function Observe(car, driver, now)
  local pos = car:WorldSpaceCenter()
  local last = previous[car]
  previous[car] = {pos = pos, driver = driver, time = now}
  if not last or last.driver ~= driver or now - last.time > .25 then return end
  local movement = pos - last.pos
  local length = movement:Length()
  if length < .01 or length > 320 then return end
  for point, direction in pairs(approaches) do
    if pos:DistToSqr(point.Target) > 400 ^ 2 then continue end
    local advance = movement:Dot(direction)
    if advance < length * .75 then continue end
    local before = (point.Target - last.pos):Dot(direction)
    if before <= 0 or before > advance then continue end
    local crossing = last.pos + movement * (before / advance)
    local offset = crossing - point.Target
    if math.abs(offset.z) > 100 or offset:Length2D() > 75 then continue end
    local light = point.TrafficLight
    if IsValid(light) and light:GetNWInt('DVTL_LightColor') == 3 then Report(driver) end
    return
  end
end

timer.Create('BGN_WatchSignals', .1, 0, function()
  if not next(approaches) or not GetConVar('bgn_enable_dv_support'):GetBool() then return end
  local now = CurTime()
  for _, provider in ipairs(bgNPC.DVCars) do
    local driver = provider:GetDriver()
    local car = provider:GetVehicle()
    if driver and IsValid(car) and not driver:HasTeam('police') then Observe(car, driver:GetNPC(), now) end
  end
  for _, ply in ipairs(player.GetHumans()) do
    local seat, parent = bgNPC.Vision.CarOf(ply)
    local car = parent or seat
    if IsValid(car) and car.GetDriver and car:GetDriver() == ply then Observe(car, ply, now) end
  end
end)
