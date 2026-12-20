bgNPC.Test.Add('taxi.long_lane_pickup', function(check)
  local function Node(x, y, nextID)
    return {Target = Vector(x, y, 0), Neighbors = {nextID}, SpeedLimit = 360}
  end
  local nodes = {
    Node(0, 900, 2), Node(0, -1000, 3), Node(150, -1000, 4),
    Node(150, 0, 5), Node(150, 900, 1)
  }
  local goal = Vector(240, 0, 0)
  local sign = {GetPos = function() return goal end}
  local car = {WorldSpaceCenter = function() return Vector(0, 600, 32) end}
  local driver = {
    Caller = {}, Coming = true, v = car, WaypointList = {nodes[4]},
    GetVehicleForward = function() return Vector(0, -1, 0) end
  }
  local env = setmetatable({
    bgNPC = {AStar = bgNPC.AStar},
    DecentVehicleDestination = {
      Waypoints = nodes, TaxiStations = {[sign] = true},
      WaypointAvailable = function(id) return nodes[id] ~= nil end
    },
    util = {TraceLine = function() return {Hit = false} end},
    IsValid = istable
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/modules/dv/sv_taxi_path.lua')), env)()
  env.bgNPC.UpdateTaxiPath(driver)
  check(driver.Waypoint.Target:Length() < 1 and #driver.WaypointList == 0, 'stop alongside the sign without circling the block')
  check(driver.NextWaypoint == nodes[2] and nodes[2].SpeedLimit == 360, 'retain the continuation and the shared graph')
  local stop = driver.Waypoint
  env.bgNPC.UpdateTaxiPath(driver)
  check(driver.Waypoint == stop, 'no replanning on subsequent thinks')
  car.WorldSpaceCenter = function() return Vector(0, -600, 32) end
  env.bgNPC.PlanTaxiPath(driver, goal)
  check(driver.Waypoint == nodes[2] and driver.NextWaypoint == nodes[3], 'follow legal links when the sign is behind the cab')
end)

bgNPC.Test.Add('taxi.nearby_opposite_curb', function(check)
  local function Lane(x, y, nextID)
    return {Target = Vector(x, y, 0), Neighbors = {nextID}, SpeedLimit = 360}
  end
  local nodes = {
    Lane(0, 0, 2), Lane(1800, 0, 3), Lane(1800, 230, 4),
    Lane(850, 230, 5), Lane(0, 230, 1)
  }
  local center = Vector(300, 0, 32)
  local goal = Vector(850, 300, 0)
  local driver = {
    v = {
      isBgnVehicle = true,
      IsGlideVehicle = true,
      WorldSpaceCenter = function() return center end
    },
    GetVehicleForward = function() return Vector(1, 0, 0) end
  }
  local barrier, uneven = false, false
  local env = setmetatable({
    bgNPC = {AStar = bgNPC.AStar},
    DecentVehicleDestination = {
      Waypoints = nodes,
      WaypointAvailable = function(id) return nodes[id] ~= nil end
    },
    util = {
      TraceHull = function() return {Hit = barrier} end,
      TraceLine = function(trace)
        if trace.start.z == trace.endpos.z then return {Hit = false} end
        local height = uneven and -20 or 0
        return {Hit = true, HitPos = Vector(trace.start.x, trace.start.y, height), HitNormal = vector_up}
      end
    }
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/modules/dv/sv_taxi_path.lua')), env)()

  local function Plan()
    env.bgNPC.PlanTaxiPath(driver, goal)
  end

  Plan()
  check(driver.Waypoint.Target.y == 0 and driver.NextWaypoint.Target == Vector(850, 230, 0),
    'cross from the current lane to the nearby curb instead of driving around the block')
  check(driver.NextWaypoint.TaxiCrossingStop and driver.NextWaypoint.SpeedLimit == 120 and driver.WaypointList[1] == nodes[2],
    'slow down for the crossing and retain a continuation on the original lane')
  check(nodes[2].SpeedLimit == 360 and nodes[1].Neighbors[1] == 2, 'leave shared road waypoints unchanged')

  barrier = true
  Plan()
  check(driver.Waypoint == nodes[2], 'use the legal route when the crossing is blocked by map geometry')
  barrier, uneven = false, true
  Plan()
  check(driver.Waypoint == nodes[2], 'use the legal route when the crossing has a change in road level')
  uneven = false
  nodes[1].TrafficLight = {}
  Plan()
  check(driver.Waypoint == nodes[2], 'do not introduce a crossing on a signal-controlled link')
  nodes[1].TrafficLight = nil
  center = Vector(720, 0, 32)
  Plan()
  check(driver.Waypoint.Target == Vector(850, 0, 0) and driver.NextWaypoint == nodes[2],
    'stop alongside the destination when there is too little room to steer across')
  center = Vector(300, 0, 32)
  nodes[2].Target = Vector(980, 0, 0)
  Plan()
  check(driver.Waypoint.Target == Vector(850, 0, 0) and #driver.WaypointList == 0,
    'avoid the block detour on a short link with no room to merge back')
  center = Vector(900, 0, 32)
  Plan()
  check(driver.Waypoint.Target == Vector(900, 0, 0) and driver.NextWaypoint == nodes[2],
    'stop alongside a recently passed curb without steering backwards')
end)

bgNPC.Test.Add('taxi.stalled_dispatch_relocation', function(check)
  local now, attempts = 0, 0
  local visible, red = false, false
  local position = Vector()
  local caller = {}
  local vehicle = {
    GetPos = function() return position end,
    GetVelocity = function() return vector_origin end,
    OBBMins = function() return Vector(-100, -40, 0) end,
    OBBMaxs = function() return Vector(100, 40, 60) end,
    OBBCenter = function() return Vector(0, 0, 30) end,
    LocalToWorld = function(_, point) return position + point end,
    NearestPoint = function() return position end
  }
  caller.GetPos = function() return vector_origin end
  caller.GetVehicle = function() end
  caller.GetViewEntity = function() return caller end
  caller.InVehicle = function() return false end
  caller.EyePos = function() return Vector(0, 0, 64) end

  local ai = {
    IsDVTaxiDriver = true, Coming = true, Caller = caller,
    Preference = {StopAtTL = true}, WaitUntilNext = 0,
    AtTrafficLight = function() return red end,
    bgnTaxiTrip = {pickup = true, sign = {}}
  }
  local provider = {
    GetDriver = function() return {} end,
    GetVehicleAI = function() return ai end,
    GetVehicle = function() return vehicle end
  }
  local tick
  local env = setmetatable({
    bgNPC = {
      DVCars = {provider},
      InSpawnView = function() return visible end,
      AdvanceHiddenTaxi = function(_, _, stalled)
        check(stalled == true, 'uses stall criteria even within normal spawn range')
        attempts = attempts + 1
        if attempts == 1 then return end
        position = Vector(500, 0, 0)
        return true
      end
    },
    hook = {Add = function() end},
    timer = {Create = function(_, _, _, callback) tick = callback end},
    player = {GetAll = function() return {caller} end, GetCount = function() return 1 end},
    util = {TraceLine = function() return {Hit = true} end},
    GetConVar = function()
      return {GetFloat = function() return 1500 end, GetBool = function() return true end}
    end,
    CurTime = function() return now end,
    IsValid = istable
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/spawner/sv_dv_remover.lua')), env)()

  local function TickAt(time)
    now = time
    tick()
  end

  TickAt(0)
  position = Vector(100, 0, 0)
  TickAt(24)
  TickAt(25)
  check(attempts == 0, 'real movement restarts the stall timer')
  red = true
  TickAt(51)
  check(attempts == 0, 'a red light restarts the stall timer')
  red, visible = false, true
  TickAt(76)
  check(attempts == 0, 'a visible taxi stays in place')
  visible = false
  TickAt(81)
  TickAt(82)
  check(attempts == 1, 'a failed landing check is retried on cooldown')
  TickAt(86)
  TickAt(91)
  check(attempts == 2, 'successful relocation starts a fresh observation window')
end)
