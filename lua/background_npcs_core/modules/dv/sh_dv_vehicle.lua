local Assert = bgNPC.Assert
local NextId = bgNPC.Util.NextId
local table_HasValueBySeq = bgNPC.Table.HasValue
--
-- Existing DVCars retain this metatable across bgn_scripts_reload.
BGN_VEHICLE = BGN_VEHICLE or {}
local VEHICLE = BGN_VEHICLE.VehicleClass or {}
VEHICLE.__index = VEHICLE
BGN_VEHICLE.VehicleClass = VEHICLE
local DEFAULT_PASSENGERS_MIN = 1
local DEFAULT_PASSENGERS_MAX = 4
local function RandomPassengersLimit()
  return math.random(DEFAULT_PASSENGERS_MIN, DEFAULT_PASSENGERS_MAX)
end

-- Parses the "passengers" part of a custom vehicle group: "3" or "1-4".
local function ParsePassengersLimit(value)
  if not value or value == 'nil' then return RandomPassengersLimit() end
  local range = string.Explode('-', value)
  local min_value, max_value = tonumber(range[1]), tonumber(range[2])
  if min_value and max_value then
    if min_value > max_value then min_value, max_value = max_value, min_value end
    return math.random(min_value, max_value)
  end
  return min_value or RandomPassengersLimit()
end

local function OptionalArg(value, default)
  if not value or value == 'nil' or value == '' then return default end
  return value
end

-- Fills the AI settings of a vehicle from its group.
-- Custom groups are written as "type|ai_class|ai_type|passengers", e.g. "residents|npc_decentvehicle|default|1-3".
local function SetupVehicleGroup(obj, vehicle_type)
  if vehicle_type == 'police' then
    obj.ai_class = 'npc_dvbgn_police'
    obj.ai_type = 'police'
    obj.passengers_limit = RandomPassengersLimit()
    return
  end

  if vehicle_type == 'taxi' then
    obj.ai_class = 'npc_dvtaxi'
    obj.ai_type = 'taxi'
    obj.passengers_limit = 1
    return
  end

  local args = isstring(vehicle_type) and string.Explode('|', vehicle_type) or {}
  if #args > 1 then
    obj.type = OptionalArg(args[1], 'residents')
    obj.ai_class = OptionalArg(args[2], 'npc_decentvehicle')
    obj.ai_type = OptionalArg(args[3], 'default')
    obj.passengers_limit = ParsePassengersLimit(args[4])
  else
    obj.ai_class = 'npc_decentvehicle'
    obj.ai_type = 'default'
    obj.passengers_limit = RandomPassengersLimit()
  end
end

-- Glide polls the physical driver pod for player input. Reserve it in seat selection instead.
local function GlidePassengerSeat(car, pos)
  local closest, index, distance
  for i, seat in pairs(car.seats) do
    if i ~= 1 and IsValid(seat) and not IsValid(seat:GetDriver()) then
      local score = pos and pos:DistToSqr(seat:GetPos()) or i
      if not distance or score < distance then closest, index, distance = seat, i, score end
    end
  end
  return closest, index
end

local function ReserveGlideDriver(car, ai)
  local seat = car.seats[1]
  if seat.DecentVehicle == ai then seat.DecentVehicle = nil end
  local free, closest = car.GetFreeSeat, car.GetClosestAvailableSeat
  car.GetFreeSeat, car.GetClosestAvailableSeat = GlidePassengerSeat, GlidePassengerSeat
  ai:CallOnRemove('BGN_ReleaseDriver', function()
    if not IsValid(car) then return end
    if car.GetFreeSeat == GlidePassengerSeat then car.GetFreeSeat = free end
    if car.GetClosestAvailableSeat == GlidePassengerSeat then car.GetClosestAvailableSeat = closest end
  end)
end

-- DV looks ahead for 0.8 seconds. Glide needs more than that to stop from cruising speed.
local function TrafficLimit(ai, car)
  local now = CurTime()
  if now < (ai.bgnTrafficCheck or 0) then return ai.bgnTrafficLimit end
  ai.bgnTrafficCheck = now + .1
  ai.bgnTrafficLimit = nil
  ai.bgnInQueue = nil
  ai.bgnTrafficBlocker = nil
  local forward = car:GetForward()
  local speed = car:GetVelocity():Dot(forward)
  if speed < -10 then return end
  local bounds = car:OBBMaxs()
  local start = car:GetPos() + forward * bounds.x
  local distance = 220 + speed * speed / 300
  local width = bounds.y
  local tr = util.TraceHull({
    start = start,
    endpos = start + forward * distance,
    mins = Vector(-width, -width, -12),
    maxs = Vector(width, width, 24),
    filter = {car, ai},
    mask = MASK_NPCSOLID
  })
  local ent = tr.Entity
  if not IsValid(ent) then return end
  local gap = tr.Fraction * distance
  local lead_speed = 0
  if ent.IsGlideVehicle or ent.IsSimfphyscar or ent:IsVehicle() then
    -- Cross traffic must clear the lane. Follow a moving leader at its projected speed.
    local aligned = ent:GetForward():Dot(forward) > .75
    if aligned then
      lead_speed = math.max(0, ent:GetVelocity():Dot(forward))
      ai.bgnInQueue = IsValid(ent.DecentVehicle)
    end
    gap = gap - 60
    if gap <= 0 then ai.bgnTrafficBlocker = ent end
  elseif ent:IsNextBot() or ent:IsNPC() or ent:IsPlayer() then
    gap = gap - 100
  else
    return
  end

  -- Allow for both vehicles braking at 150 units/s². Hold position inside the gap.
  ai.bgnTrafficLimit = 0
  if gap > 0 then ai.bgnTrafficLimit = math.sqrt(lead_speed * lead_speed + 300 * gap) end
  return ai.bgnTrafficLimit
end

-- Glide applies DV's pedal commands directly. Ease into acceleration after stops and gear changes.
local function TuneGlideCar(ai)
  ai.EstimatedAccel = math.max(ai.EstimatedAccel, 180)
  -- Keep the parking brake engaged at the gap instead of alternating between first and reverse.
  local should_stop = ai.ShouldStop
  function ai:ShouldStop()
    if should_stop(self) then return true end
    if self.Preference.StopInfrontofPerson and TrafficLimit(self, self.v) == 0 then return true end
  end

  if ai.IsDVTaxiDriver then
    local drive_to_waypoint = ai.DriveToWaypoint
    function ai:DriveToWaypoint()
      local waypoint = self.Waypoint
      if not waypoint or not waypoint.TaxiCrossingStop then return drive_to_waypoint(self) end

      -- DV normally steers toward the next link and accepts arrival at a
      -- chassis radius. Aim at the curb until the cab has crossed the lane.
      local previous = self.PrevWaypoint
      self.PrevWaypoint = nil
      local ok, reached = pcall(drive_to_waypoint, self)
      self.PrevWaypoint = previous
      if not ok then error(reached, 0) end
      if not reached then return reached end
      local offset = waypoint.Target - self.v:WorldSpaceCenter()
      offset.z = 0
      return offset:LengthSqr() <= 56 ^ 2
    end
  end

  local set_throttle = ai.SetThrottle
  function ai:SetThrottle(input)
    if input > 0 then
      local previous = math.max(self.Throttle or 0, 0)
      input = math.min(input, previous + FrameTime() * 1.5)
    end
    set_throttle(self, input)
  end
end

-- Spawns the Decent Vehicle AI that drives the car.
function VEHICLE:Initialize()
  if IsValid(self.ai) then return end
  local vehicle = self.vehicle
  if not IsValid(vehicle) then return end
  local decentvehicle = ents.Create(self.ai_class)
  if not IsValid(decentvehicle) then
    bgNPC.Util.Log('Failed to create vehicle AI "' .. tostring(self.ai_class) .. '"', 'VEHICLE:Initialize')
    return
  end

  local provider = self
  decentvehicle.bgnProvider = provider
  decentvehicle:SetPos(vehicle:GetPos())
  decentvehicle.DontUseSpawnEffect = true
  decentvehicle.DoNotDuplicate = true -- runtime driver AI, not a second actor
  decentvehicle.bgn_type = self.ai_type
  decentvehicle.isBgnActor = true
  function decentvehicle:GetActor()
    return provider:GetDriver()
  end

  -- DV also unlocks unconditionally on removal. Only the entry hooks own BGN access.
  function decentvehicle:SetLocked() end

  BGN_VEHICLE:OverrideVehicle(decentvehicle)
  decentvehicle:Spawn()
  if not IsValid(decentvehicle) then return end
  if decentvehicle.v ~= vehicle then
    decentvehicle:Remove()
    return
  end
  decentvehicle:Activate()
  if self.actor_type == 'tank_driver' and vehicle:GetClass() == 'gtav_rhino' then
    decentvehicle.bgnRhino = true
    decentvehicle.Preference.StopInfrontofPerson = false
    decentvehicle.Preference.GobackTime = 2
  end

  if vehicle.IsGlideVehicle then
    ReserveGlideDriver(vehicle, decentvehicle)
    if vehicle.VehicleType == Glide.VEHICLE_TYPE.CAR and decentvehicle.EstimatedAccel then TuneGlideCar(decentvehicle) end
  end
  if vehicle.isBgnVehicle and bgNPC.VehicleTraffic then bgNPC.VehicleTraffic.Attach(decentvehicle) end
  self.ai = decentvehicle
  self.awaiting_driver = nil
end

function VEHICLE:GetDriver()
  if not IsValid(self.ai) then return end
  local driver = self.driver
  if not driver or not driver:IsAlive() then return end
  return driver
end

function VEHICLE:CanUse(actor)
  if self.actor_type == 'tank_driver' then return IsValid(self.vehicle) and actor:GetType() == 'tank_driver' end
  return IsValid(self.vehicle) and (not self.vehicle.bgnPoliceVehicle or actor:HasTeam('police'))
end

-- Sets the driver actor. nil removes the driver and the AI.
function VEHICLE:SetDriver(actor, brake_on_exit)
  Assert.Arg(1, actor, 'actor|nil', 'VEHICLE:SetDriver')
  if not actor then
    if IsValid(self.ai) then self.ai:Remove() end
    if self.driver then self:RemovePassenger(self.driver) end
    self.ai = nil
    self.driver = nil
    local car = self.vehicle
    if brake_on_exit and IsValid(car) and car.IsGlideVehicle then
      -- DV clears its inputs when its controller is removed.
      timer.Simple(.1, function()
        if not IsValid(car) or IsValid(car.DecentVehicle) or IsValid(car:GetDriver()) then return end
        car:SetInputBool(1, 'handbrake', true)
        local phys = car:GetPhysicsObject()
        if not IsValid(phys) then return end
        local velocity = phys:GetVelocity()
        -- Glide's parking brake needs tire contact to slow the chassis.
        phys:SetVelocity(Vector(velocity.x * .2, velocity.y * .2, velocity.z))
      end)
    end
    return
  end

  if self.driver == actor then return IsValid(self.ai) end
  if not self:CanUse(actor) then return false end
  local car = self.vehicle
  if IsValid(car:GetDriver()) or IsValid(car.DecentVehicle) then return false end
  -- Chassis GetDriver can lag a player entering the pod by one tick.
  local seat = car.IsGlideVehicle and car.seats and car.seats[1] or car.DriverSeat
  if car.IsGlideVehicle and not IsValid(seat) then return false end
  if IsValid(seat) and IsValid(seat:GetDriver()) then return false end
  if self.driver then self:RemovePassenger(self.driver) end
  self:RemovePassenger(actor)
  self.driver = actor
  table.insert(self.passengers, actor)
  if IsValid(self.ai) then self.ai:Remove() end
  self.ai = nil
  self:Initialize()
  if not IsValid(self.ai) then
    table.RemoveByValue(self.passengers, actor)
    self.driver = nil
    return false
  end
  self.lastDriverUID = actor.uid
  self.driverDiedAt, self.replacement = nil, nil
  return true
end

function VEHICLE:FindPassengerSeat()
  if self.passengers_limit ~= -1 and #self.passengers >= self.passengers_limit then return end
  local vehicle = self.vehicle
  if vehicle.IsGlideVehicle then return GlidePassengerSeat(vehicle) end
  for index, ent in ipairs(vehicle:GetChildren()) do
    if ent ~= vehicle.DriverSeat and ent:GetClass() == 'prop_vehicle_prisoner_pod' and not IsValid(ent:GetDriver()) then return ent, index end
  end
end

-- Seats a passenger actor in a free seat.
-- @return boolean true on success
function VEHICLE:AddPassenger(actor)
  Assert.Arg(1, actor, 'actor', 'VEHICLE:AddPassenger')
  if not self:CanUse(actor) then return false end
  -- an officer rides only with its own, never beside a civilian or an offender at the wheel
  if actor:HasTeam('police') and actor.last_vehicle ~= self and string.Explode('|', self.type)[1] ~= 'police' then return false end
  if table_HasValueBySeq(self.passengers, actor) then return false end
  local vehicle = self.vehicle
  local seat, seat_index = self:FindPassengerSeat()
  if not seat then return false end
  local passenger = ents.Create('npc_decentvehicle_passenger')
  if not IsValid(passenger) then return false end
  passenger.Seat = seat
  passenger.DoNotDuplicate = true
  passenger.SeatIndex = seat_index
  passenger.actor = actor
  passenger.vehicle_provider = self
  passenger.v = vehicle
  passenger:SetPos(vehicle:GetPos())
  passenger:Spawn()
  passenger:Activate()
  if not IsValid(passenger) then return false end
  table.insert(self.passengers_models, passenger)
  table.insert(self.passengers, actor)
  return true, passenger
end

function VEHICLE:RemovePassengerModel(actor)
  for i = #self.passengers_models, 1, -1 do
    local model = self.passengers_models[i]
    if not IsValid(model) then
      table.remove(self.passengers_models, i)
    elseif model.actor == actor then
      model:Remove()
      table.remove(self.passengers_models, i)
    end
  end
end

function VEHICLE:RemovePassenger(actor)
  self:RemovePassengerModel(actor)
  table.RemoveByValue(self.passengers, actor)
end

function VEHICLE:GetPassengers()
  self:PassengersRecalculate()
  return self.passengers
end

function VEHICLE:PassengersRecalculate()
  for i = #self.passengers, 1, -1 do
    local actor = self.passengers[i]
    if not actor or not actor:IsAlive() then
      -- IsAlive may already detach a dead occupant.
      if self.passengers[i] == actor then table.remove(self.passengers, i) end
    end
  end
end

function VEHICLE:GetVehicle()
  return self.vehicle
end

-- Recheck the delay and seat at the door and after the boarding animation.
function VEHICLE:CanReplaceDriver(actor)
  if not self.driverDiedAt or self.driver or self.removing then return false end
  local delay = GetConVar('bgn_vehicle_takeover_delay'):GetFloat()
  if delay <= 0 or CurTime() < self.driverDiedAt + delay then return false end
  local car = self.vehicle
  if not self:CanUse(actor) or not car.isBgnVehicle or IsValid(car.DecentVehicle) then return false end
  if IsValid(car:GetDriver()) or car:GetVelocity():LengthSqr() > 25 ^ 2 then return false end
  if actor:GetVehicleGroup() ~= self.type then return false end
  local base = scripted_ents.GetStored('npc_decentvehicle')
  if not base or base.t:GetLocked(car) then return false end
  if car.IsPlayerHolding and car:IsPlayerHolding() then return false end
  if car.GetChassisHealth and car:GetChassisHealth() <= 0 then return false end
  if car.GetEngineHealth and car:GetEngineHealth() <= 0 then return false end
  if car.GetCurHealth and car:GetCurHealth() <= 0 then return false end
  return true
end

-- An empty car it may take back, or a free passenger seat after its former driver returned.
-- Not someone else's residents car: police and medics are residents too, and citizens keep to their own.
function VEHICLE:CanBoard(actor)
  local vehicle = self.vehicle
  if not self:CanUse(actor) then return false end
  if not IsValid(vehicle) then return false end
  if actor:HasTeam('police') and vehicle:GetMaxHealth() > 0 then
    local health = vehicle.GetCurHealth and vehicle:GetCurHealth() or vehicle:Health()
    if health <= vehicle:GetMaxHealth() * .2 then return false end
  end

  local seated = vehicle:GetDriver()
  if IsValid(seated) and seated ~= self.ai then return false end
  if self:GetDriver() then return actor.last_vehicle == self and self:FindPassengerSeat() ~= nil end
  if actor.last_vehicle == self then return true end
  local group = string.Explode('|', self.type)[1]
  return group ~= 'residents' and actor:HasTeam(group)
end

-- A car of another group the actor may take by force (police confiscation, a gangster carjacking):
-- empty or driven by an actor, never by a player.
function VEHICLE:CanSeize(actor)
  local vehicle = self.vehicle
  if not self:CanUse(actor) then return false end
  if not IsValid(vehicle) or IsValid(vehicle:GetDriver()) then return false end
  local group = string.Explode('|', self.type)[1]
  if group == actor:GetVehicleGroup() then return false end
  -- ambulances are untouchable: no confiscation, no carjacking
  if group == 'medics' then return false end
  -- not from its own people (everyone shares 'residents', so that team doesn't count)
  local driver = self:GetDriver()
  return not (driver and group ~= 'residents' and driver:HasTeam(actor))
end

-- The car now belongs to another group: its AI (police chase, plain driving) follows on the next driver.
function VEHICLE:SetGroup(vehicle_type)
  self.type = vehicle_type or 'residents'
  SetupVehicleGroup(self, vehicle_type)
  if self.type == 'police' then self.vehicle.bgnPoliceVehicle = true end
end

-- Throws everyone out; they are scared of the one who did it.
function VEHICLE:Eject(by_actor)
  local npc = by_actor:GetNPC()
  local passengers = {}
  for i, actor in ipairs(self:GetPassengers()) do
    passengers[i] = actor
  end

  for _, actor in ipairs(passengers) do
    if actor ~= by_actor and actor:InVehicle() then
      actor:ExitVehicle(true)
      if not actor:HasTeam(by_actor) then
        actor:AddEnemy(npc, 'fear')
        actor:SetState('fear')
      end
    end
  end
end

function VEHICLE:GetVehicleAI()
  return self.ai
end

function VEHICLE:IsValid()
  return IsValid(self.vehicle)
end

function VEHICLE:IsValidAI()
  return IsValid(self.ai)
end

function VEHICLE:IsDestroyed()
  return not self:IsValid()
end

-- Vehicle deletion removes its logical crew; it must never spawn bodies during cleanup.
function VEHICLE:RemoveActors()
  if self.removing then return end
  self.removing = true
  local passengers = {}
  for i = 1, #self.passengers do
    passengers[i] = self.passengers[i]
  end

  for i = 1, #passengers do
    passengers[i]:Remove()
  end

  if self.driver then self.driver:Remove() end
end

function VEHICLE:Remove()
  self:RemoveActors()
  local vehicle = self.vehicle
  if IsValid(vehicle) then
    for _, child in ipairs(vehicle:GetChildren()) do
      if IsValid(child) then child:Remove() end
    end

    local parent = vehicle:GetParent()
    if IsValid(parent) then parent:Remove() end
    vehicle:Remove()
  end

  if IsValid(self.ai) then self.ai:Remove() end
end

-- Creates a vehicle provider that connects a car, its AI and the actors inside.
-- @param vehicle_entity entity
-- @param vehicle_type string|nil 'police', 'taxi', a custom group or nil for residents
-- @param actor_type string|nil type of actors that drive this car
-- @return table|nil vehicle provider
function BGN_VEHICLE:Instance(vehicle_entity, vehicle_type, actor_type)
  Assert.Arg(1, vehicle_entity, 'entity', 'BGN_VEHICLE:Instance')
  Assert.Arg(2, vehicle_type, 'string|nil', 'BGN_VEHICLE:Instance')
  Assert.Arg(3, actor_type, 'string|nil', 'BGN_VEHICLE:Instance')
  if not DecentVehicleDestination then return nil end
  if not IsValid(vehicle_entity) then return nil end
  local obj = setmetatable({}, VEHICLE)
  obj.uid = NextId()
  obj.vehicle = vehicle_entity
  obj.type = vehicle_type or 'residents'
  obj.actor_type = actor_type
  obj.ai = nil
  obj.passengers = {}
  obj.passengers_models = {}
  obj.driver = nil
  obj.passengers_limit = -1
  SetupVehicleGroup(obj, vehicle_type)
  -- Keep police ownership even if a later driver changes the provider's group.
  if string.Explode('|', obj.type)[1] == 'police' then vehicle_entity.bgnPoliceVehicle = true end
  if SERVER then vehicle_entity:CallOnRemove('BGN_RemoveCrew', function() obj:RemoveActors() end) end
  return obj
end

-- Makes the AI respect per-state speed limits of the driving actor.
function BGN_VEHICLE:OverrideVehicle(decentvehicle)
  local original_GetCurrentMaxSpeed = decentvehicle.GetCurrentMaxSpeed
  if not original_GetCurrentMaxSpeed then return end
  function decentvehicle:GetCurrentMaxSpeed()
    local limit = self.Waypoint and self.Waypoint.SpeedLimit
    local provider = self.bgnProvider or BGN_VEHICLE:GetVehicleProvider(self)
    local actor = provider and provider:GetDriver()
    local state_group = actor and actor:GetStateGroupName()
    local speed = original_GetCurrentMaxSpeed(self)
    if limit and isstring(state_group) then
      local new_limit = actor.vehicle_speed and actor.vehicle_speed[state_group] or limit
      local multiplier = actor.vehicle_multiply_speed and actor.vehicle_multiply_speed[state_group] or 1
      new_limit = new_limit * multiplier
      if new_limit ~= limit then speed = speed * new_limit / math.max(limit, 1) end
    end

    local car = self.v
    if not IsValid(car) or not car.IsGlideVehicle or not self.Waypoint then return speed end
    -- DV blends into the continuation's speed limit. Keep the low approach
    -- speed until the taxi has actually reached the stop across the street.
    if self.IsDVTaxiDriver and self.Waypoint.TaxiCrossingSpeed then
      speed = math.min(speed, self.Waypoint.TaxiCrossingSpeed)
    end
    local road_car = car.VehicleType == Glide.VEHICLE_TYPE.CAR
    if road_car and self.Preference.StopInfrontofPerson then
      local limit = TrafficLimit(self, car)
      if limit then speed = math.min(speed, limit) end
    end
    local cap = car.VehicleType == Glide.VEHICLE_TYPE.TANK and 340 or 600
    local pos = car:WorldSpaceCenter()
    local approach = self.Waypoint.Target - pos
    approach.z = 0
    local heading = car:GetForward():Dot(approach:GetNormalized())
    -- City corners often span several short links, each turning only 30–45 degrees.
    local turn = math.Clamp((1 - heading) * (road_car and 4 or 1.6), 0, 1)
    if self.NextWaypoint then
      local incoming = self.PrevWaypoint and (self.Waypoint.Target - self.PrevWaypoint.Target) or approach
      local outgoing = self.NextWaypoint.Target - self.Waypoint.Target
      incoming.z, outgoing.z = 0, 0
      local corner = (1 - incoming:GetNormalized():Dot(outgoing:GetNormalized())) * (road_car and 4 or .9)
      -- Give road cars time to shed speed before steering into the corner.
      local slowdown_distance = road_car and 750 or 450
      local proximity = 1 - math.Clamp((approach:Length() - 150) / slowdown_distance, 0, 1)
      turn = math.max(turn, math.Clamp(corner, 0, 1) * proximity)
    end
    return math.Clamp(speed, 1, Lerp(turn, cap, road_car and 170 or 220))
  end
end

function BGN_VEHICLE:AddToList(vehicle_provider)
  if not vehicle_provider then return -1 end
  local vehicle = vehicle_provider:GetVehicle()
  for i = 1, #bgNPC.DVCars do
    if bgNPC.DVCars[i]:GetVehicle() == vehicle then return -1 end
  end
  return table.insert(bgNPC.DVCars, vehicle_provider)
end

function BGN_VEHICLE:RemoveFromList(vehicle_provider)
  table.RemoveByValue(bgNPC.DVCars, vehicle_provider)
end

-- Finds a provider by its car or by its AI entity.
function BGN_VEHICLE:GetVehicleProvider(vehicle)
  if not IsValid(vehicle) then return nil end
  for i = 1, #bgNPC.DVCars do
    local vehicle_provider = bgNPC.DVCars[i]
    if vehicle_provider.vehicle == vehicle or vehicle_provider.ai == vehicle then return vehicle_provider end
  end
  return nil
end

if SERVER and not BGN_VEHICLE_GARRYSMOD_METATABLE_OVERRIDE_SUCCESS then
  local VehicleBase = FindMetaTable('Vehicle')
  local original_GetDriver = VehicleBase.GetDriver
  function VehicleBase:GetDriver(...)
    local passenger = self.BGN_DecentVehiclePassenger
    if passenger and IsValid(passenger) then return passenger end
    return original_GetDriver(self, ...)
  end

  BGN_VEHICLE_GARRYSMOD_METATABLE_OVERRIDE_SUCCESS = true
end
