bgNPC.Test.Add('traffic.signal_clearance_and_witness', function(check)
  local now, color, visible = 10, 2, true
  local phase = {Time = 14, Light = 2}
  local light = {
    GetPattern = function() return 1 end,
    GetNWInt = function() return color end
  }
  local from = {Target = Vector(-500, 0, 0), Neighbors = {2}}
  local line = {Target = Vector(), SpeedLimit = 300, TrafficLight = light, Neighbors = {3}}
  local exit = {Target = Vector(400, 0, 0), SpeedLimit = 300, Neighbors = {}}
  local car = {
    pos = Vector(-100, 0, 0),
    WorldSpaceCenter = function(self) return self.pos end,
    GetVelocity = function() return Vector(200, 0, 0) end,
    BoundingRadius = function() return 90 end
  }
  local ai = {
    v = car, PrevWaypoint = from, Waypoint = line, NextWaypoint = exit,
    Preference = {StopAtTL = true},
    GetCurrentMaxSpeed = function() return 300 end,
    AtTrafficLight = function() return false end
  }

  local driver = {IsPlayer = function() return true end}
  car.GetDriver = function() return driver end
  local patrol = {
    HasTeam = function(_, team) return team == 'police' end,
    GetNPC = function() return {} end,
    HasEnemy = function(self, target) return self.enemy == target end,
    AddEnemy = function(self, target) self.enemy = target end,
    EqualStateGroup = function() return false end
  }
  local provider = {
    GetDriver = function() return patrol end,
    GetVehicle = function() return {} end
  }
  local observe
  local env = setmetatable({
    bgNPC = {
      DVCars = {provider},
      Vision = {CarOf = function() return car end},
      Modes = {IsPeaceful = function() return false end, IsFriend = function() return false end},
      Combat = {}
    },
    DecentVehicleDestination = {Waypoints = {from, line, exit}, TrafficLights = {phase}},
    hook = {Add = function() end},
    timer = {Create = function(_, _, _, callback) observe = callback end},
    player = {GetHumans = function() return {driver} end},
    IsValid = istable,
    GetConVar = function() return {GetBool = function() return true end} end,
    CurTime = function() return now end
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/api/sv_combat.lua')), env)()
  env.bgNPC.Combat.CanWitness = function() return visible end
  setfenv(assert(CompileFile('background_npcs_core/modules/dv/sv_signals.lua')), env)()
  env.bgNPC.VehicleSignals.Attach(ai)
  check(not ai:AtTrafficLight(), 'enough yellow time to clear the junction')
  phase.Time = 11
  check(ai:AtTrafficLight(), 'stop on short yellow')
  car.pos = Vector(-300, 0, 0)
  check(ai:GetCurrentMaxSpeed() < 300, 'brake before reaching the light')
  ai.PrevWaypoint, ai.Waypoint, ai.NextWaypoint = line, exit, nil
  car.pos = Vector(-80, 0, 0)
  color = 3
  check(ai:AtTrafficLight(), 'DV advanced early but the stop line is ahead')
  car.pos = Vector(250, 0, 0)
  check(not ai:AtTrafficLight(), 'continue towards the nearer exit on red')
  ai.FormLine = true
  check(ai:AtTrafficLight(), 'respect a queue even beyond the light')

  local function Cross()
    car.pos = Vector(-20, 0, 0)
    observe()
    now = now + .1
    car.pos = Vector(20, 0, 0)
    observe()
  end

  visible = false
  Cross()
  check(not patrol.enemy, 'no report through a wall')
  visible, color = true, 2
  Cross()
  color = 3
  observe()
  check(not patrol.enemy, 'a legal crossing does not turn into a violation')
  provider.actor_type = 'tank_driver'
  Cross()
  check(not patrol.enemy, 'a red light alone does not give Rhino a combat target')
  provider.actor_type = 'police'
  Cross()
  check(patrol.enemy == driver, 'the witnessing patrol targets the driver')
end)
