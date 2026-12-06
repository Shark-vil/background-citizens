bgNPC.Test.Add('glide.rhino_keeps_turn_direction_when_target_crosses_behind', function(check)
  local env = setmetatable({
    ENT = {},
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
