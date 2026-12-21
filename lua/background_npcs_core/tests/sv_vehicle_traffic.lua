bgNPC.Test.Add('traffic.prolonged_queue_escape', function(check)
  local now, run
  local function Zero() return Vector(0, 0, 0) end
  local function Center() return Vector(0, 0, 32) end
  local car = {
    isBgnVehicle = true, GetPos = Center, WorldSpaceCenter = Center, GetVelocity = Zero,
    OBBCenter = Zero, OBBMins = function() return Vector(-100, -45, -30) end,
    OBBMaxs = function() return Vector(100, 45, 30) end,
    WorldToLocalAngles = function(_, angles) return angles end,
    GetAngles = function() return Angle(0, 0, 0) end
  }
  local blocker = {
    isBgnVehicle = true, IsGlideVehicle = true, GetVelocity = Zero,
    GetChildren = function() return {} end
  }
  blocker.DecentVehicle = {v = blocker, bgnTraffic = {}, Preference = {}, Emergency = 0, WaitUntilNext = 0}
  local ai = {
    v = car, bgnTrafficAttached = true, bgnInQueue = true, bgnTrafficCheck = 100,
    Preference = {StopInfrontofPerson = true}, Emergency = 0, WaitUntilNext = 0,
    Waypoint = {Target = Vector(600, 0, 0)}, Trace = {Hit = true, Entity = blocker},
    GetTraceFilter = function() return {} end, GetVehicleForward = function() return Vector(1, 0, 0) end,
    GetMaxSteeringAngle = function() return 35 end, IsValidVehicle = function() return true end,
    SetHorn = function() end
  }
  local provider = {
    GetVehicleAI = function() return ai end, GetVehicle = function() return car end,
    GetDriver = function() end
  }
  local env = setmetatable({
    bgNPC = {DVCars = {provider}, Tasks = {Add = function(_, callback) run = callback end}},
    hook = {Add = function() end}, IsValid = istable, CurTime = function() return now end,
    ErrorNoHalt = error,
    util = {
      TraceHull = function() return {} end,
      TraceLine = function(trace)
        return {Hit = true, HitPos = Vector(trace.start.x, trace.start.y, 0), HitNormal = vector_up}
      end
    }
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/modules/dv/sv_vehicle_traffic.lua')), env)()
  local tick = coroutine.wrap(function() run(nil, coroutine.yield, function() end) end)
  for i = 0, 29 do
    now = i
    tick()
    check(not ai.bgnTraffic.mode, 'ordinary queues must wait')
  end
  now = 30
  tick()
  check(ai.bgnTraffic.ram == blocker and #ai.bgnTraffic.path == 3, 'one short push toward the target')
  now = 37
  tick()
  check(not ai.bgnTraffic.mode and not ai.bgnTraffic.ram, 'expire the stalled push')
  now = 38
  tick()
  check(ai.bgnTraffic.mode == 'escape' and not ai.bgnTraffic.ram and #ai.bgnTraffic.path == 5,
    'use open ground instead of repeatedly pushing')
end)
