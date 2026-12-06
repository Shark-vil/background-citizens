bgNPC.Test.Add('bandits.spawn_danger', function(check)
  local w = setmetatable({}, {
    __index = _G
  })

  local hooks, now = {}, 0
  w.hook = {
    Add = function(event, _, fn) hooks[event] = fn end
  }

  w.CurTime = function() return now end
  w.IsValid = function(ent) return ent ~= nil and ent.valid end
  w.bgNPC = {
    Combat = {
      ResolveVehicleAttacker = function(attacker) return attacker end
    }
  }

  setfenv(assert(CompileFile('background_npcs_core/systems/sv_bandit_spawn_danger.lua')), w)()
  local npc = {
    valid = true,
    GetPos = function() return Vector() end
  }

  local killer = {
    valid = true,
    Health = function() return 100 end
  }

  local actor = {
    GetNPC = function() return npc end,
    HasTeam = function(_, team) return team == 'bandits' end
  }

  local bandit, citizen = {
    team = {'bandits'}
  }, {
    team = {'residents'}
  }

  local function blocked(data, pos)
    return hooks.BGN_OnValidSpawnActor(nil, data, nil, pos)
  end

  hooks.BGN_OnKilledActor(actor, killer)
  check(blocked(bandit, Vector(1500, 0, 0)), 'bandit spawn blocked at radius')
  check(not blocked(bandit, Vector(1501, 0, 0)), 'bandit spawn allowed outside radius')
  check(not blocked(citizen, Vector()), 'other teams unaffected')
  hooks.PlayerDeath(killer)
  check(not blocked(bandit, Vector()), 'killer death clears the area')
  hooks.BGN_OnKilledActor(actor, nil)
  now = 60
  check(not blocked(bandit, Vector()), 'area expires after 60 seconds')
end)
