bgNPC.Test.Add('spawner.danger_groups', function(check)
  local world = setmetatable({}, {__index = _G})
  local hooks, now = {}, 0
  world.hook = {
    Add = function(event, _, fn) hooks[event] = fn end,
    Remove = function() end,
  }
  world.CurTime = function() return now end
  world.IsValid = function(ent) return ent ~= nil and ent.valid end
  world.bgNPC = {
    Combat = {
      ResolveVehicleAttacker = function(attacker) return attacker end,
    },
  }

  setfenv(assert(CompileFile('background_npcs_core/core/sh_util.lua')), world)()
  setfenv(assert(CompileFile('background_npcs_core/systems/sh_spawn_danger.lua')), world)()
  setfenv(assert(CompileFile('background_npcs_core/systems/sv_spawn_danger.lua')), world)()
  local npc = {valid = true, GetPos = function() return Vector() end}
  local killer = {valid = true, IsPlayer = function() return false end, Health = function() return 100 end}
  local function kill(data, attacker)
    hooks.BGN_OnKilledActor({
      GetNPC = function() return npc end,
      GetData = function() return data end,
    }, attacker)
  end

  local function blocked(data, pos)
    return hooks.BGN_OnValidSpawnActor(nil, data, nil, pos)
  end

  local bandit = {team = {'bandits'}}
  local civilian = {team = {'residents'}}
  local ranger = {spawn_danger = 'rangers', team = {'residents'}}
  local scout = {spawn_danger = 'rangers', team = {'scouts'}}
  local opt_out = {spawn_danger = false, team = {'bandits'}}
  kill(opt_out, killer)
  check(not blocked(bandit, Vector()), 'an opted-out bandit death creates no zone')
  kill(bandit, killer)
  check(blocked(bandit, Vector(1500, 0, 0)), 'bandit spawn blocked at radius')
  check(not blocked(bandit, Vector(1501, 0, 0)), 'bandit spawn allowed outside radius')
  check(not blocked(opt_out, Vector()), 'false overrides the team default')
  check(not blocked(ranger, Vector()), 'custom group is independent of bandits')
  kill(ranger)
  check(blocked(scout, Vector()), 'different actor types share the configured group')
  check(not blocked(civilian, Vector()), 'the same team alone does not join a custom group')
  hooks.PlayerDeath(killer)
  check(not blocked(bandit, Vector()) and blocked(scout, Vector()), 'killer death only clears its own areas')
  now = 60
  check(not blocked(scout, Vector()), 'area expires after 60 seconds')
  kill(ranger)
  hooks.PostCleanupMap()
  check(not blocked(scout, Vector()), 'map cleanup clears active areas')

  local player = {valid = true, alive = true, hp = 100}
  function player:IsPlayer() return true end
  function player:Alive() return self.alive end
  function player:Health() return self.hp end
  kill(bandit, player)
  player.hp = 0
  check(blocked(bandit, Vector()), 'zero HP alone does not clear a living attacker')
  kill(ranger, player)
  player.alive, player.hp = false, 100
  check(not blocked(scout, Vector()), 'an area created at zero HP still tracks attacker death')

  local medic = {spawn_danger = 'medics'}
  local settings = {bgn_medic_danger_time = 5, bgn_medic_danger_radius = 250}
  world.GetConVar = function(name) return {GetFloat = function() return settings[name] end} end
  kill(medic, killer)
  check(blocked(medic, Vector(250, 0, 0)) and not blocked(medic, Vector(251, 0, 0)), 'medics use the configured radius')
  now = now + 5
  check(not blocked(medic, Vector()), 'medics use the configured duration')
  settings.bgn_medic_danger_time = 0
  kill(medic, killer)
  settings.bgn_medic_danger_time = 5
  check(not blocked(medic, Vector()), 'a disabled medic restriction does not create an area')
end)
