bgNPC.Test.Add('vehicles.visible_seated_body', function(check)
  local task
  local npc = {
    InVehicle = function() return false end,
    GetPos = function() return Vector() end,
    GetNW2Bool = function(_, key) return key == 'bgn_vehicle_entered' end,
    GetNoDraw = function(self) return self.hidden end,
    SetNoDraw = function(self, hidden) self.hidden = hidden end
  }
  local actor = {
    IsAlive = function() return true end,
    InVehicle = function() return true end,
    GetNPC = function() return npc end
  }
  local env = setmetatable({
    bgNPC = {
      Tasks = {Add = function(_, fn) task = fn end},
      Actors = {GetAll = function() return {actor} end},
      Animator = {IsPlaying = function() return false end}
    },
    GetConVar = function() return {GetBool = function() return true end, GetFloat = function() return 500 end} end,
    cvars = {AddChangeCallback = function() end},
    LocalPlayer = function() return npc end
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/systems/cl_render_optimization.lua')), env)()
  local pass = coroutine.wrap(function() task(coroutine.yield, nil, function() end) end)
  pass()
  check(not npc.hidden, 'DV controller is the visible body')
  npc.hidden, npc.bgn_render_optimization = true, true
  pass()
  check(not npc.hidden, 'release a previous culling decision after rebind')

  npc.InVehicle = function() return true end
  actor.InVehicle = function() return false end
  npc.hidden, npc.bgn_render_optimization = true, true
  pass()
  check(not npc.hidden, 'seated viewer releases pedestrian culling based on player aim')
end)
