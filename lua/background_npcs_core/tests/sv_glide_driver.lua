bgNPC.Test.Add('glide.driver_seat_and_exit_brake', function(check)
  local hooks, pending, brakes, exits = {}, nil, 0, 0
  local driver = {IsAlive = function() return true end}
  local ai = {
    EstimatedAccel = 6,
    Preference = {StopInfrontofPerson = false, DoTrace = true},
    GetVehicleForward = function(self, other) return (other or self.v):GetForward() end,
    GetTraceFilter = function() return {} end,
    ShouldStop = function() return false end,
    SetThrottle = function(self, input) self.Throttle = input end,
    GetCurrentMaxSpeed = function() return 600 end
  }
  local function Seat()
    return {GetDriver = function(self) return self.occupant end}
  end
  local car = {
    isBgnVehicle = true,
    WorldToLocalAngles = function(_, angles) return angles end,
    LocalToWorld = function(_, pos) return pos end,
    OBBMins = function() return Vector(-125, -48, -46) end,
    IsGlideVehicle = true,
    VehicleType = 1,
    OBBMaxs = function() return Vector(125, 48, 46) end,
    GetVelocity = function() return Vector(450, 0, 0) end,
    WorldSpaceCenter = function() return Vector() end,
    GetForward = function() return Vector(1, 0, 0) end,
    seats = {Seat(), Seat(), Seat()},
    GetFreeSeat = function(self) return self.seats[1] end,
    IsVehicle = function() return true end,
    GetIsLocked = function() return false end,
    GetPos = function() return Vector() end
  }

  local phys = {
    velocity = Vector(500, 100, -20)
  }

  function phys:GetAABB()
    return car:OBBMins(), car:OBBMaxs()
  end

  function phys:GetVelocity()
    return self.velocity
  end

  function phys:SetVelocity(velocity)
    self.velocity = velocity
  end

  function car:GetPhysicsObject()
    return phys
  end

  function car:GetDriver()
    return self.player
  end

  function car:EmitSound()
  end

  function car:SetInputBool(index, action, pressed)
    if index == 1 and action == 'handbrake' and pressed then brakes = brakes + 1 end
  end

  function ai:SetPos() end
  function ai:Spawn()
    self.v, car.DecentVehicle, car.seats[1].DecentVehicle = car, self, self
    self:SetLocked(true)
  end
  function ai:Activate() end
  function ai:CallOnRemove(_, fn) self.release = fn end
  function ai:SetLocked() car.lockChanged = true end
  function ai:Remove()
    self:SetLocked(false)
    car.DecentVehicle = nil
    self.release()
  end

  local ply = {
    GlideGetVehicle = function() return car end,
    ExitVehicle = function() exits = exits + 1 end
  }

  local env = setmetatable({
    bgNPC = {
      Assert = {
        Arg = function() end
      },
      Util = {},
      Table = {}
    },
    FrameTime = function() return .1 end,
    Glide = {VEHICLE_TYPE = {CAR = 1, TANK = 2}},
    BGN_VEHICLE = {},
    BGN_VEHICLE_GARRYSMOD_METATABLE_OVERRIDE_SUCCESS = true,
    IsValid = istable,
    ents = {Create = function() return ai end},
    hook = {
      Run = function() end,
      Add = function(event, _, fn) hooks[event] = fn end
    },
    timer = {
      Simple = function(_, fn) pending = fn end
    },
  }, {
    __index = _G
  })

  for _, path in ipairs({'sh_dv_vehicle.lua', 'sv_lock_service_cars.lua', 'sv_road_sensors.lua'}) do
    setfenv(assert(CompileFile('background_npcs_core/modules/dv/' .. path)), env)()
  end

  local provider = setmetatable({
    vehicle = car,
    driver = driver,
    ai_class = 'npc_decentvehicle',
    RemovePassenger = function() end
  }, env.BGN_VEHICLE.VehicleClass)
  setfenv(assert(CompileFile('background_npcs_core/modules/dv/sh_dv_vehicle.lua')), env)()
  check(getmetatable(provider) == env.BGN_VEHICLE.VehicleClass, 'live providers share the reloaded methods')
  provider.awaiting_driver = true
  provider:Initialize()
  env.bgNPC.RoadSensors.Attach(ai)
  check(10 / ai.EstimatedAccel < 0.1, 'small speed errors use partial pedal input')
  ai:SetThrottle(1)
  check(ai.Throttle > 0 and ai.Throttle < .2, 'ease into acceleration')
  ai:SetThrottle(-1)
  check(ai.Throttle == -1, 'brake immediately')
  ai.Waypoint = {Target = Vector(600, 0, 0)}
  ai.bgnProvider = {GetDriver = function() end}
  check(ai:GetCurrentMaxSpeed() == 600, 'straight road keeps the cruise cap')
  local now, fraction = 0, .5
  env.CurTime = function() return now end
  local bot = {IsNextBot = function() return true end, IsVehicle = function() return false end}
  local obstacle = bot
  env.util = {
    TraceHull = function()
      if fraction then return {Hit = true, Entity = obstacle, Fraction = fraction} end
      return {Hit = false, Fraction = 1}
    end
  }
  ai.Preference.StopInfrontofPerson = true
  check(ai:GetCurrentMaxSpeed() < 450 and not ai:ShouldStop(), 'brake before reaching the pedestrian')
  now, fraction = 1, .05
  check(ai:ShouldStop(), 'hold the car short of the pedestrian')
  now, fraction = 2, nil
  check(not ai:ShouldStop() and ai:GetCurrentMaxSpeed() == 600, 'resume when the road clears')
  obstacle = {
    IsGlideVehicle = true,
    DecentVehicle = {AtTrafficLight = function() return false end},
    GetForward = car.GetForward,
    GetVelocity = function() return Vector(200, 0, 0) end
  }
  now, fraction = 3, .2
  local following = ai:GetCurrentMaxSpeed()
  check(ai.bgnInQueue and following > 200 and following < 450, 'slow down behind a moving car')
  now, fraction = 4, .02
  check(ai:ShouldStop() and ai.bgnTrafficBlocker == obstacle, 'report the stopped vehicle to recovery')
  obstacle.GetForward = function() return -car:GetForward() end
  now = 4.5
  check(ai:ShouldStop() and not ai.bgnInQueue and ai.bgnTrafficBlocker == obstacle, 'oncoming cars permit recovery instead of queueing')
  now, fraction = 5, nil
  check(not ai:ShouldStop() and not ai.bgnInQueue and not ai.bgnTrafficBlocker, 'release the queue when the leader clears')
  ai.NextWaypoint = {Target = Vector(600, 500, 0)}
  check(ai:GetCurrentMaxSpeed() < 500, 'slow down before entering a right angle turn')
  ai.Waypoint, ai.NextWaypoint, ai.bgnProvider = nil, nil, provider
  check(not provider.awaiting_driver, 'first boarding cancels abandoned spawn cleanup')
  check(car:GetFreeSeat() == car.seats[2] and not car.lockChanged, 'ordinary use skips the AI without locking the chassis')
  car.seats[2].occupant = {}
  car.seats[2].BGN_DecentVehiclePassenger = car.seats[2].occupant
  check(hooks.Glide_CanSwitchSeat(ply, 2) == false and car:GetFreeSeat() == car.seats[3], 'respect an AI passenger')
  car.seats[3].occupant = ply
  check(car:GetFreeSeat() == nil, 'no fallback to driver on a full car')
  car.seats[2].occupant, car.seats[2].BGN_DecentVehiclePassenger, car.seats[3].occupant = nil, nil, nil
  check(hooks.Glide_CanEnterVehicle(ply, car, 1) == false and hooks.Glide_CanEnterVehicle(ply, car, 2) == nil, 'reserve only the driver seat')
  check(hooks.Glide_CanSwitchSeat(ply, 3) == nil, 'allow a switch to an empty passenger pod')
  check(hooks.Glide_CanSwitchSeat(ply, 1) == false, 'block switches into the DV driver seat')
  hooks.Glide_OnEnterVehicle(ply, car, 1)
  check(exits == 1, 'release a directly entered driver seat')
  provider.ai_class = 'npc_dvbgn_police'
  check(hooks.Glide_CanEnterVehicle(ply, car, 3) == false, 'service lock denies a free passenger seat')
  provider.passengers = {driver, {}}
  check(hooks.Glide_CanEnterVehicle(ply, car, 2) == false and hooks.Glide_CanSwitchSeat(ply, 3) == false, 'service lock covers all pods')
  hooks.Glide_OnEnterVehicle(ply, car, 2)
  check(exits == 2, 'direct service entry corrected')
  provider:SetDriver(nil, true)
  check(car:GetFreeSeat() == car.seats[1] and not car.lockChanged, 'restore selector and preserve external locks')
  check(hooks.Glide_CanEnterVehicle(ply, car, 2) == nil, 'a passenger does not retain the service lock')
  pending()
  check(brakes == 1 and hooks.Glide_CanEnterVehicle(ply, car, 1) == nil, 'live exit brakes and frees the seat')
  check(phys.velocity == Vector(100, 20, -20), 'live exit cuts horizontal momentum and retains vertical movement')
  provider.driver, provider.ai, pending = driver, ai, nil
  provider:SetDriver(nil)
  check(pending == nil, 'driver removal without a live exit allows coasting')
  env.bgNPC.DVCars = {provider}
  env.Glide = {CanEnterLockedVehicle = function() return false end}
  car.GetIsLocked = function() return true end
  check(hooks.Glide_CanSwitchSeat(ply, 3) == false, 'external lock prevents switching before the current seat is lost')
  car.DecentVehicle = {}
  check(hooks.Glide_CanEnterVehicle(ply, car, 1) == nil, 'standalone DV keeps its own policy')
  car.DecentVehicle = nil
  car.seats[1].occupant = ply
  check(provider:SetDriver(driver) == false, 'pod occupancy precedes the chassis driver update')
  car.player = ply
  check(provider:SetDriver(driver) == false, 'DV cannot take over a human driver seat')

  local delay = 15
  env.GetConVar = function() return {GetFloat = function() return delay end} end
  env.scripted_ents = {GetStored = function()
    return {t = {GetLocked = function(_, vehicle) return vehicle:GetIsLocked() end}}
  end}
  provider.type = 'residents'
  car.isBgnVehicle = true
  car.player, car.seats[1].occupant = nil, nil
  car.GetVelocity = function() return Vector() end
  driver.GetVehicleGroup = function() return 'residents' end
  check(not provider:CanReplaceDriver(driver), 'a voluntary exit does not open a civilian car')
  provider.driverDiedAt = now
  car.GetIsLocked = function() return false end
  check(not provider:CanReplaceDriver(driver), 'wait after the driver dies')
  now = now + delay
  check(provider:CanReplaceDriver(driver), 'an idle matching driver can claim the empty car')
  car.GetIsLocked = function() return true end
  check(not provider:CanReplaceDriver(driver), 'respect an external lock during the walk')
  car.GetIsLocked = function() return false end
  delay = 0
  check(not provider:CanReplaceDriver(driver), 'zero disables takeover')
end)
