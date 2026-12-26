bgNPC.Test.Add('glide.rhino_keeps_turn_direction_when_target_crosses_behind', function(check)
  local env = setmetatable({
    ENT = {},
    DecentVehicleDestination = {},
    hook = {Add = function() end},
    SERVER = false,
    CLIENT = false,
    AddCSLuaFile = function() end,
  }, {
    __index = _G
  })

  setfenv(assert(CompileFile('entities/npc_dvbgn_police.lua')), env)()
  local ai = setmetatable({
    bgnRhino = true,
    IsTargetExists = true,
    Waypoint = {
      Target = Vector(-500, 2, 0)
    },
    v = {
      WorldToLocal = function(_, pos) return pos end,
      OBBCenter = function() return vector_origin end,
    },
    BaseClass = {
      DriveToWaypoint = function() return true end
    },
    SetThrottle = function(self, value) self.throttle = value end,
    SetHandbrake = function(self, value) self.brake = value end,
    SetSteering = function(self, value) self.steer = value end,
  }, {
    __index = env.ENT
  })

  ai:DriveToWaypoint()
  local steer = ai.steer
  check(math.abs(steer) == 1 and ai.throttle == 0 and ai.brake == false, 'a target behind triggers a track pivot')
  ai.Waypoint.Target = Vector(-500, -2, 0)
  ai:DriveToWaypoint()
  check(ai.steer == steer, 'crossing the rear centerline keeps the current pivot direction')
  ai.Waypoint.Target = Vector(500, -2, 0)
  check(ai:DriveToWaypoint() and not ai.bgnRhinoTurning, 'normal DV driving resumes when aligned')
end)

bgNPC.Test.Add('glide.rhino_reengages_without_wanted', function(check)
  local control
  local now = 100
  local player_pos = Vector(500, 0, 0)
  local player = {
    alive = true,
    IsPlayer = function() return true end,
    Health = function() return 100 end,
    GetVehicle = function() return NULL end,
    GetPos = function() return player_pos end,
    WorldSpaceCenter = function() return player_pos end
  }
  local driver = {enemies = {player}, IsAlive = function() return true end}
  function driver:GetData() return {wanted_level = 5} end
  local ally = {alive = true}
  local distant = {alive = true, GetPos = function() return Vector(900, 0, 0) end}
  function driver:HasTeam(target) return target == ally or target == 'police' end
  function driver:HasEnemy(enemy) return table.HasValue(self.enemies, enemy) end
  function driver:AddEnemy(enemy) table.insert(self.enemies, enemy) end
  function driver:GetNPC() return self end
  function driver:EqualStateGroup() return false end
  function driver:HasState() return false end
  function driver:GetReactionForProtect() return 'defense' end
  function driver:SetReaction(reaction) self.reaction = reaction end
  function driver:GetLastReaction() return self.reaction end
  local tank = {
    isBgnVehicle = true,
    GetDriver = function() return NULL end,
    GetInputBool = function(self) return self.firing end,
    SetInputBool = function(self, _, _, value) self.firing = value end,
    WaterLevel = function() return 0 end,
    GetChassisHealth = function() return 100 end,
    GetTurretOrigin = function() return vector_origin end,
    GetTurretAngle = function() return angle_zero end,
    GetProjectileStartPos = function() return vector_origin end,
    UpdateTurret = function() return angle_zero, true end,
    SetTurretAngle = function() end,
    ManipulateTurretBones = function() end,
    GetTraceData = function() return {} end,
    SetCreator = function() end
  }
  local ai
  local provider = {
    actor_type = 'tank_driver',
    GetDriver = function() return driver end,
    GetVehicleAI = function() return ai end
  }
  local wanted = {{target = player, level = 5}}
  local damage
  local env = setmetatable({
    ENT = {}, SERVER = false, CLIENT = false,
    AddCSLuaFile = function() end,
    GetConVar = function() return {GetBool = function() return false end} end,
    IsValid = function(ent) return ent == player end,
    CurTime = function() return now end,
    DecentVehicleDestination = {}, Glide = {},
    hook = {
      Add = function(event, _, callback)
        if event == 'BGN_ConfirmedDamage' then damage = callback end
      end,
      Run = function() end
    },
    timer = {Create = function(_, _, _, fn) control = fn end},
    ents = {FindByClass = function() return {tank} end},
    util = {TraceLine = function() return {Hit = false} end},
    BGN_VEHICLE = {GetVehicleProvider = function() return provider end},
    bgNPC = {
      Actors = {Get = function() end, GetInRadius = function() return {driver} end},
      Combat = {CanWitness = function() return true end},
      Util = {IsLivingEntity = function(ent) return ent ~= NULL and ent.alive end},
      Config = {GetWantedLevel = function() return 5 end, GetActor = function() return driver:GetData() end},
      Modules = {Get = function() return {GetAllWanted = function() return wanted end} end},
      GetWantedSpawnCenter = function() return wanted[1] and player_pos end
    }
  }, {__index = _G})
  setfenv(assert(CompileFile('entities/npc_dvbgn_police.lua')), env)()
  setfenv(assert(CompileFile('background_npcs_core/modules/dv/sv_glide_tank.lua')), env)()
  setfenv(assert(CompileFile('background_npcs_core/actor/events/sv_damage_reaction.lua')), env)()
  ai = setmetatable({
    bgnRhino = true,
    v = tank,
    Preference = {},
    BaseClass = {Think = function() end},
    GetPos = function() return vector_origin end,
    LocalToWorld = function(_, pos) return pos end,
    OBBCenter = function() return vector_origin end,
    SetELS = function() end,
    SetELSSound = function() end
  }, {__index = env.ENT})

  ai:Think()
  control()
  check(ai.EnemyTarget == player and ai.Waypoint.Target == player_pos and tank.firing, 'the tank pursues and fires at its original target')

  player.alive, wanted, driver.enemies, now = false, {}, {}, now + 4
  control()
  check(not tank.firing, 'the turret ceases fire before the next pursuit update')
  ai:Think()
  control()
  check(ai.EnemyTarget == NULL and not ai.IsTargetExists and not tank.firing, 'the tank drops the old pursuit and ceases fire')

  player.alive = true
  ai:Think()
  control()
  check(ai.EnemyTarget == NULL and not tank.firing, 'respawning alone does not make the player an enemy')

  damage(player, ally)
  check(driver:HasEnemy(player), 'the crew recognizes an attack on an ally after respawn')
  ai:Think()
  control()
  check(ai.EnemyTarget == player and ai.IsTargetExists and tank.firing, 'a newly recognized enemy is pursued and fired on without wanted status')

  table.insert(driver.enemies, 1, distant)
  ai:Think()
  check(ai.EnemyTarget == player, 'the nearest enemy wins regardless of list order')

  driver.hold_fire = true
  control()
  check(not tank.firing, 'the crew honors ceasefire with an active target')
end)

bgNPC.Test.Add('dv.pursuit_route_reload', function(check)
  local reload
  local points = {
    {Target = Vector(), Neighbors = {2}},
    {Target = Vector(1000, 0, 0)},
    {Target = Vector(2000, 0, 0)}
  }
  local env = setmetatable({
    ENT = {}, SERVER = false, CLIENT = false,
    AddCSLuaFile = function() end,
    GetConVar = function() return {GetBool = function() return false end} end,
    util = {TraceLine = function() return {Hit = true} end},
    hook = {Add = function(event, _, fn)
      if event == 'Decent Vehicle: OnLoadWaypoints' then reload = fn end
    end},
    DecentVehicleDestination = {
      Waypoints = points,
      GetNearestWaypoint = function(pos)
        local id = pos.x / 1000 + 1
        return points[id], id
      end
    }
  }, {__index = _G})
  setfenv(assert(CompileFile('entities/npc_dvbgn_police.lua')), env)()
  local driver = {IsAlive = function() return true end, drive_target_pos = points[2].Target}
  local ai = setmetatable({
    IsTargetExists = true,
    bgnProvider = {GetDriver = function() return driver end},
    BaseClass = {Think = function() end},
    GetPos = function() return vector_origin end,
    LocalToWorld = function(_, pos) return pos end,
    OBBCenter = function() return vector_origin end
  }, {__index = env.ENT})
  ai:Think()
  check(ai.Waypoint and ai.Waypoint.Target == points[2].Target, 'original destination')
  points[1].Neighbors = {3}
  driver.drive_target_pos = points[3].Target
  ai.Waypoint = nil
  reload()
  ai:Think()
  check(ai.Waypoint and ai.Waypoint.Target == points[3].Target, 'same-size replacement changes pursuit links')
end)
