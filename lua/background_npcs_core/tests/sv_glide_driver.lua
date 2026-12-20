bgNPC.Test.Add('glide.driver_seat_and_exit_brake', function(check)
  local hooks, pending, brakes, exits = {}, nil, 0, 0
  local driver = {IsAlive = function() return true end}
  local ai = {GetCurrentMaxSpeed = function() end}
  local function Seat()
    return {GetDriver = function(self) return self.occupant end}
  end
  local car = {
    IsGlideVehicle = true,
    seats = {Seat(), Seat(), Seat()},
    GetFreeSeat = function(self) return self.seats[1] end,
    IsVehicle = function() return true end,
    GetIsLocked = function() return false end,
    GetPos = function() return Vector() end
  }

  local phys = {
    velocity = Vector(500, 100, -20)
  }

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
    BGN_VEHICLE = {},
    BGN_VEHICLE_GARRYSMOD_METATABLE_OVERRIDE_SUCCESS = true,
    IsValid = istable,
    ents = {Create = function() return ai end},
    hook = {
      Add = function(event, _, fn) hooks[event] = fn end
    },
    timer = {
      Simple = function(_, fn) pending = fn end
    },
  }, {
    __index = _G
  })

  for _, path in ipairs({'sh_dv_vehicle.lua', 'sv_lock_service_cars.lua'}) do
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
end)
