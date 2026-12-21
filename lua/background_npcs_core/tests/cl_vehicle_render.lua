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
      Animator = {IsPlaying = function() return false end},
      Util = {IsInView = function() return false end}
    },
    IsValid = function(entity) return entity ~= nil end,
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

  local function Weapon()
    return {
      GetOwner = function() return actor.body end,
      GetNoDraw = npc.GetNoDraw,
      SetNoDraw = npc.SetNoDraw
    }
  end

  npc.InVehicle = function() return false end
  local pos = Vector(1000, 0, 0)
  actor.GetNPC = function(self) return self.body end
  actor.body = {
    GetPos = function() return pos end,
    GetActiveWeapon = function(self) return self.weapon end,
    GetNW2Bool = function() return false end,
    GetNoDraw = npc.GetNoDraw,
    SetNoDraw = npc.SetNoDraw
  }
  local body = actor.body
  pass()
  check(body.hidden, 'the dismounted body can be culled before its weapon arrives')
  local baton, firearm = Weapon(), Weapon()
  body.weapon = baton
  pass()
  check(baton.hidden, 'the weapon that arrives after dismount is culled with its body')
  body.weapon = firearm
  pass()
  check(baton.hidden and firearm.hidden, 'culling hides the replacement and leaves the holstered weapon alone')
  body.hidden, firearm.hidden = false, false
  pass()
  check(body.hidden and firearm.hidden, 'culling survives visibility flags refreshed by the server')
  pos = Vector(0, 0, 0)
  pass()
  check(not body.hidden and not firearm.hidden, 'the dismounted body and its active weapon become visible together')
end)
