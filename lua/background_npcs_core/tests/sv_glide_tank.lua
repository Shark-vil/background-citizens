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
