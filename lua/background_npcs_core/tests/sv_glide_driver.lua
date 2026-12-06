bgNPC.Test.Add('glide.driver_seat_and_exit_brake', function(check)
  local hooks, pending, brakes, exits = {}, nil, 0, 0
  local driver, ai = {}, {}
  local car = {
    IsGlideVehicle = true,
    DecentVehicle = ai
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

  function ai:Remove()
    car.DecentVehicle = nil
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
    BGN_VEHICLE_GARRYSMOD_METATABLE_OVERRIDE_SUCCESS = true,
    IsValid = istable,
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

  check(hooks.Glide_CanEnterVehicle(ply, car, 1) == false and hooks.Glide_CanEnterVehicle(ply, car, 2) == nil, 'reserve only the driver seat')
  check(hooks.Glide_CanSwitchSeat(ply, 1) == false, 'block switches into the DV driver seat')
  hooks.Glide_OnEnterVehicle(ply, car, 1)
  check(exits == 1, 'release a directly entered driver seat')
  local provider = setmetatable({
    vehicle = car,
    driver = driver,
    ai = ai,
    RemovePassenger = function() end
  }, env.BGN_VEHICLE.VehicleClass)

  provider:SetDriver(nil, true)
  pending()
  check(brakes == 1 and hooks.Glide_CanEnterVehicle(ply, car, 1) == nil, 'live exit brakes and frees the seat')
  check(phys.velocity == Vector(100, 20, -20), 'live exit cuts horizontal momentum and retains vertical movement')
  provider.driver, provider.ai, pending = driver, ai, nil
  provider:SetDriver(nil)
  check(pending == nil, 'driver removal without a live exit allows coasting')
  car.player = ply
  check(provider:SetDriver(driver) == false, 'DV cannot take over a human driver seat')
end)
