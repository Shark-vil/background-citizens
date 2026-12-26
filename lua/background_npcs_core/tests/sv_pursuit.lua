-- Engine-free worlds: these tests do not modify live actors, cvars or timers.
local function World()
  local w = setmetatable({
    now = 100
  }, {
    __index = _G
  })

  local actors, callbacks = {}, {}
  w.values = {
    bgn_actor_fov = 1,
    bgn_actor_fov_memory = 5,
    bgn_module_tactical_groups = 1
  }

  w.IsValid = function(ent) return istable(ent) and ent.valid == true end
  w.istable = function(value) return type(value) == 'table' and value.valid ~= true end
  w.CurTime = function() return w.now end
  w.GetConVar = function(name)
    return {
      GetBool = function() return (w.values[name] or 0) ~= 0 end,
      GetFloat = function() return w.values[name] or 0 end
    }
  end

  w.hook = {
    Add = function() end,
    Run = function() end
  }

  w.timer = {
    Create = function(id, _, _, fn) callbacks[id] = fn end,
    Simple = function() end,
    Remove = function() end
  }

  w.cvars = {
    AddChangeCallback = function() end
  }

  w.navmesh = {
    IsLoaded = function() return false end
  }

  w.ErrorNoHalt = error
  w.states = {}
  w.bgNPC = {
    Actor = {
      Helpers = {}
    },
    Assert = {
      Arg = function() end
    },
    Table = {
      HasValue = table.HasValue
    },
    Util = {},
    Combat = {
      IsIgnored = function() return false end,
      IsAttacker = w.IsValid,
      IsFighting = function() return false end
    },
    Modes = {
      IsPeaceful = function() return false end
    },
    Modules = {
      Get = function()
        return {
          HasWanted = function() return false end
        }
      end
    },
    Actors = {
      Get = function(ent) return ent and ent.actor end,
      GetAll = function() return actors end
    },
    Vision = {
      HasLineOfSight = function(_, enemy) return enemy.visible ~= false end
    },
    States = {
      Register = function(name, _, def) w.states[name] = def end
    }
  }

  function w.Load(path)
    local fn = assert(CompileFile('background_npcs_core/' .. path))
    setfenv(fn, w)()
  end

  function w.Entity(x)
    local ent = {
      valid = true,
      health = 100,
      pos = Vector(x or 0, 0, 0)
    }

    function ent:Health()
      return self.health
    end

    function ent:GetMaxHealth()
      return 100
    end

    function ent:GetPos()
      return self.pos
    end

    function ent:IsPlayer()
      return false
    end

    function ent:IsNPC()
      return true
    end

    function ent:IsNextBot()
      return false
    end

    function ent:IsVehicle()
      return false
    end

    function ent:GetForward()
      return Vector(1, 0, 0)
    end
    return ent
  end

  local sight = w.bgNPC.Vision.HasLineOfSight
  w.Load('core/sh_util.lua')
  w.Load('api/sh_vision.lua')
  w.bgNPC.Vision.HasLineOfSight = sight
  w.Load('actor/components/sh_enemies.lua')
  function w.Actor()
    local a = setmetatable({
      npc = w.Entity(),
      enemies = {},
      enemies_count = 0,
      enemies_always_visible = {},
      mechanics = {
        enemies_controller = true
      },
      state = 'defense',
      state_data = {},
      data = {},
      weapon = 'weapon_pistol',
      walkPath = {}
    }, {
      __index = w.bgNPC.Actor
    })

    a.npc.actor = a
    function a:GetNPC()
      return self.npc
    end

    function a:GetPos()
      return self.npc:GetPos()
    end

    function a:IsAlive()
      return self.npc.valid and self.npc.health > 0
    end

    function a:GetState()
      return self.state
    end

    function a:GetStateData()
      return self.state_data
    end

    function a:HasState(state)
      return istable(state) and table.HasValue(state, self.state) or state == self.state
    end

    function a:HasTeam(other)
      return not isstring(other) and other ~= nil and other.npc ~= nil
    end

    function a:GetVehicle()
      return self.car
    end

    function a:InVehicle()
      return false
    end

    function a:IsCivilian()
      return false
    end

    function a:IsWanted()
      return false
    end

    function a:IsMeleeWeapon()
      return false
    end

    function a:PrepareWeapon()
    end

    function a:Voice()
    end

    function a:WalkDestinationExists()
      return false
    end

    function a:StopWalk()
      self.walkPath = {}
    end

    function a:WalkToPos(pos)
      self.destination = pos
    end

    function a:WalkToTarget(target)
      self.followed = target
    end

    function a:SetState(state)
      self.state = state
    end

    function a:GetBody()
      return self.body
    end

    a.body = {
      away = 0
    }

    function a.body:IsValid()
      return true
    end

    function a.body:GetEnemy()
      return self.enemy
    end

    function a.body:SetEnemy(enemy, pos)
      self.enemy, self.memory = enemy, pos
    end

    function a.body:GetEnemyLastTimeSeen()
      return 0
    end

    function a.body:SetDisposition()
    end

    function a.body:SetAlertLevel()
    end

    function a.body:IsMoving()
      return false
    end

    function a.body:StopMoving()
      self.stopped = true
    end

    function a.body:MoveAwayFromEnemy()
      self.away = self.away + 1
    end

    function a.body:MoveTo(pos)
      a.destination = pos
    end

    actors[#actors + 1] = a
    return a
  end

  w.callbacks = callbacks
  return w
end

bgNPC.Test.Add('pursuit.seated_actor', function(check)
  local w = World()
  local shooter, driver, car = w.Actor(), w.Actor(), w.Entity()
  function car:GetParent()
    return NULL
  end

  local dispositions = {}
  function shooter.body:SetDisposition(ent, disposition)
    dispositions[ent] = disposition
  end

  driver.car = car
  shooter:AddEnemy(driver.npc)
  shooter:EnemiesRecalculate()
  check(shooter:GetEnemy() == driver.npc, 'planner retains the occupant')
  check(shooter.body.enemy == car and dispositions[car] == D_HT, 'body targets the car')
  driver.car = nil
  shooter:EnemiesRecalculate()
  check(shooter.body.enemy == driver.npc and dispositions[car] == D_NU, 'exit releases the car')
  driver.car = car
  shooter:EnemiesRecalculate()
  shooter:RemoveEnemy(driver.npc)
  check(not w.IsValid(shooter.body.enemy) and dispositions[car] == D_NU, 'forgetting the driver releases the car')
end)

bgNPC.Test.Add('pursuit.stable_target_and_perception', function(check)
  local w = World()
  local actor, near, far = w.Actor(), w.Entity(100), w.Entity(200)
  actor:AddEnemy(near)
  actor:AddEnemy(far)
  check(actor:GetEnemy() == near, 'initial target is the nearest living enemy')
  far.pos = Vector(10, 0, 0)
  check(actor:GetEnemy() == near, 'a distance change does not steal the active target')
  actor.last_attacker, actor.last_attacked_at = far, w.now
  actor.squad = {
    enemy = near
  }

  check(actor:GetEnemy() == far, 'an immediate attacker takes priority over the formation target')
  w.now = 106
  check(actor:GetEnemy() == near, 'the group target resumes after the immediate attack window')
  near.visible, far.visible = false, true
  actor.enemy_last_position = nil
  actor:EnemiesRecalculate()
  check(actor.body.enemy == near, 'the body and planner keep the same selected enemy without LOS')
  check(not actor.enemy_last_position[near] and actor.enemy_last_position[far] == far.pos, 'all visible known enemies are observed, even with a nearer hidden enemy')
  local remembered = Vector(actor.enemy_last_position[far])
  far.visible, far.pos = false, Vector(300, 0, 0)
  w.now = 107
  actor:EnemiesRecalculate()
  check(actor.enemy_last_position[far] == remembered, 'hidden movement does not update enemy memory')
  local ally = w.Actor()
  ally:AddEnemy(far)
  check(ally:ShareEnemyMemory(actor, far) and ally.enemy_last_seen[far] == 106, 'a reported enemy receives the original observation time, not a fresh timestamp')
  check(ally.enemy_last_position[far] == remembered, 'allied memory contains the observed position, not the live hidden position')
  w.now = 200
  check(not ally:ShareEnemyMemory(actor, far), 'stale observations are not forwarded')
  near.health = 0
  check(actor:GetEnemy() == far, 'a dead target is replaced')
  actor:RemoveEnemy(far)
  check(actor:GetEnemy() == NULL, 'no dead or removed enemy remains selected')
  check(bgNPC.NextBotBody.GetEnemyLastTimeSeen({
    ent = NULL,
    enemy_seen = 100
  }, NULL) == 0, 'script reload discards the old global NextBot sighting timestamp')
end)

bgNPC.Test.Add('pursuit.combat_radius', function(check)
  local w = World()
  w.Load('api/sv_combat.lua')
  local actor, first, second = w.Actor(), w.Entity(1000), w.Entity(1500)
  actor:AddEnemy(first)
  actor:AddEnemy(second)
  check(w.bgNPC.Combat.IsInCombatRadius(actor), 'the radius boundary is protected')
  first.pos = Vector(1000.1, 0, 0)
  check(not w.bgNPC.Combat.IsInCombatRadius(actor), 'leaving every enemy radius releases the protection')
  second.pos = Vector(500, 0, 0)
  check(w.bgNPC.Combat.IsInCombatRadius(actor), 'any nearby enemy protects the actor, not only its selected target')
  second.health = 0
  check(not w.bgNPC.Combat.IsInCombatRadius(actor), 'dead enemies do not prevent cleanup')
  first.pos, actor.state = Vector(100, 0, 0), 'siege'
  check(w.bgNPC.Combat.IsInCombatRadius(actor), 'quiet siege waiting is still combat')
  actor.state = 'walk'
  check(not w.bgNPC.Combat.IsInCombatRadius(actor), 'a calm actor with a stale list is not permanently protected')
end)

bgNPC.Test.Add('pursuit.hidden_enemy_approach', function(check)
  local w = World()
  w.Load('brain/fsm/states/sv_defense.lua')
  w.Load('brain/fsm/states/sv_take_cover.lua')
  local actor, enemy = w.Actor(), w.Entity(300)
  actor:AddEnemy(enemy)
  local known = Vector(200, 0, 0)
  actor.enemy_last_position = {
    [enemy] = known
  }

  enemy.visible, enemy.pos = false, Vector(600, 0, 0)
  w.states.defense.update(actor)
  check(actor.destination == known and not actor.followed and actor.body.away == 0, 'a nearby hidden target is pursued at its last observed position without retreating or tracking through walls')
  check(w.states.take_cover.pre_start(actor, nil, {}) == 'defense', 'a hidden enemy cannot start another cover action')
  actor.state = 'take_cover'
  w.states.take_cover.update(actor, nil, {})
  check(actor.state == 'defense', 'losing sight ends an existing cover pause')
  actor.state = 'take_cover'
  w.states.take_cover.update(actor, nil, {cover = Vector(100, 0, 0), give_up = w.now + 8})
  check(actor.state == 'defense', 'losing sight on the way to cover ends the approach')
end)

bgNPC.Test.Add('pursuit.cover_arrival', function(check)
  local w = World()
  w.Load('brain/fsm/states/sv_take_cover.lua')
  local actor, enemy = w.Actor(), w.Entity(600)
  function actor.npc:SetAngles(angles) self.angles = angles end
  actor:AddEnemy(enemy)
  enemy.visible, actor.state = false, 'take_cover'
  local data = {cover = Vector(45, 0, 0), give_up = w.now + 8}
  w.states.take_cover.update(actor, nil, data)
  check(actor.state == 'take_cover' and actor.body.stopped and data.hide_until == w.now + 3, 'a corner that hides the actor on arrival is successful cover')
  w.now = w.now + 3.1
  w.states.take_cover.update(actor, nil, data)
  check(actor.state == 'defense' and actor.cover_until == w.now + 10, 'the completed crouch grants the fight interval')
end)

bgNPC.Test.Add('pursuit.cover_no_enemies', function(check)
  local w = World()
  w.Load('brain/fsm/states/sv_take_cover.lua')
  local actor = w.Actor()
  function actor:RandomState() return self.state end
  actor.state = 'take_cover'
  w.states.take_cover.update(actor, nil, {hide_until = w.now + 3})
  check(actor.state == 'none', 'without enemies or a random state a crouching actor still leaves cover')
end)

bgNPC.Test.Add('pursuit.hidden_group_approach', function(check)
  local w = World()
  local leader, member, enemy = w.Actor(), w.Actor(), w.Entity(-200)
  leader:AddEnemy(enemy)
  member:AddEnemy(enemy)
  local known = Vector(enemy.pos)
  leader.enemy_last_position, leader.enemy_last_seen = {
    [enemy] = known
  }, {
    [enemy] = w.now
  }

  member.enemy_last_position, member.enemy_last_seen = nil, nil
  enemy.visible, enemy.pos = false, Vector(-900, 0, 0)
  w.Load('systems/sv_tactical_groups.lua')
  w.callbacks.BGN_TacticalGroupUpdate()
  check(leader.squad and leader.squad.squad.formation == 'column', 'a hidden target uses a pursuit column')
  check(leader.squad and leader.squad.slot == known, 'the column approaches the known position without a 550-unit standoff')
  check(member.enemy_last_position[enemy] == known, 'the group passes its observed position to a member that never saw the target')
  check(member:GetEnemy() == enemy and leader:GetEnemy() == enemy, 'group motion, body selection and planning resolve the same enemy')
end)

local function PlayerTarget(w, x)
  local ply = w.Entity(x)
  function ply:IsPlayer() return true end
  function ply:Alive() return self.health > 0 end
  function ply:GetVehicle() return NULL end
  ply.WorldSpaceCenter = ply.GetPos
  return ply
end

bgNPC.Test.Add('pursuit.fov_flight', function(check)
  local w = World()
  local actor, ply = w.Actor(), PlayerTarget(w, 75)
  actor.npc.EyePos = actor.npc.GetPos
  actor.state = 'run_from_danger'
  w.Load('brain/fsm/states/sv_run_from_danger.lua')
  actor.state_data.next_path_update = 200
  actor:AddEnemy(ply)
  ply.pos = Vector(-75, 0, 0)
  for second = 101, 166 do
    w.now = second
    actor:EnemiesRecalculate()
  end
  w.states.run_from_danger.update(actor)
  check(actor.state == 'run_from_danger' and actor:GetFearThreat() == ply, 'turning away during flight must not end an open pursuit')
  ply.visible = false
  w.now = 167
  actor:EnemiesRecalculate()
  check(actor.enemy_last_seen[ply] == 166, 'cover blocks rear sight')
  ply.visible = true
  w.now = 171
  actor:EnemiesRecalculate()
  check(actor.enemy_last_seen[ply] == 171, 'attention includes the fifth second')
  w.now = 177
  actor:EnemiesRecalculate()
  w.states.run_from_danger.update(actor)
  check(actor.state == 'dyspnea_danger', 'after six seconds a rear approach goes unnoticed')
end)

bgNPC.Test.Add('pursuit.fov_settings', function(check)
  local w = World()
  local actor, suspect, other = w.Actor(), PlayerTarget(w, -300), PlayerTarget(w, -100)
  local npc = actor.npc
  npc.EyePos = npc.GetPos
  local wanted = suspect
  w.bgNPC.Modules.Get = function() return {HasWanted = function(_, target) return target == wanted end} end
  local sees = w.bgNPC.Vision.SeesPlayer
  actor:AddEnemy(suspect)
  check(not actor:GetThreatContactTime(suspect) and not sees(npc, suspect), 'adding a target gives no rear sight')
  w.values.bgn_wanted_ignore_fov = 1
  check(sees(npc, suspect) and not sees(npc, other), 'only this wanted player bypasses facing')
  wanted = nil
  check(not sees(npc, suspect), 'ending wanted status invalidates permission even with a cached trace')
  w.values.bgn_actor_fov = 0
  check(sees(npc, other), 'global switch applies immediately')
  w.values.bgn_actor_fov = 1
  actor.enemy_damage_at = {[suspect] = w.now}
  check(sees(npc, suspect) and not sees(npc, other), 'damage grants attention only to the attacker')
  w.values.bgn_actor_fov_memory = 0
  check(not sees(npc, suspect), 'zero disables even same-tick attention')
  w.values.bgn_actor_fov_memory = 60
  actor.state = 'fear'
  suspect.visible = false
  w.now = 120
  actor:EnemiesRecalculate()
  check(actor:HasEnemy(suspect) and not actor:GetFearThreat(), 'flight expires before the inclusive forgetting boundary')
  w.now = 121
  actor:EnemiesRecalculate()
  check(not actor:HasEnemy(suspect) and not actor:GetThreatContactTime(suspect), 'forgetting clears longer attention')
end)

bgNPC.Test.Add('pursuit.fov_help', function(check)
  local w = World()
  w.Load('actor/components/sh_combat.lua')
  local caller, ally, ply = w.Actor(), w.Actor(), PlayerTarget(w, 100)
  caller.npc.EyePos, ally.npc.EyePos = caller.npc.GetPos, ally.npc.GetPos
  ally.npc.pos = Vector(200, 0, 0)
  caller.mechanics.call_for_help = true
  w.bgNPC.Actors.GetInRadius = w.bgNPC.Actors.GetAll
  function ally:GetReactionForProtect() return 'defense' end
  caller:AddEnemy(ply)
  caller:CallForHelp(ply)
  local sees = w.bgNPC.Vision.SeesPlayer
  check(not ally.player_last_sighted, 'a report is not a personal sighting')
  w.now = 103
  check(ally:HasEnemy(ply) and sees(ally.npc, ply), 'a fresh call permits rear detection')
  w.now = 110
  ply.pos = Vector(-100, 0, 0)
  caller:CallForHelp(ply)
  check(not ally:ShareEnemyMemory(caller, ply) and not sees(ally.npc, ply), 'a stale call or relay cannot renew attention')
end)

bgNPC.Test.Add('pursuit.resident_report', function(check)
  local w = World()
  w.Load('brain/fsm/states/sv_defense.lua')
  local officer, ply = w.Actor(), w.Entity(600)
  function ply:IsPlayer() return true end
  function ply:Alive() return true end
  function ply:InVehicle() return false end
  function officer:HasTeam(team) return team == 'police' end
  local record = {resident_position = Vector(300, 0, 0)}
  w.bgNPC.Modules.Get = function() return {GetWanted = function() return record end} end
  ply.visible = false
  officer.enemies, officer.enemies_count = {ply}, 1
  local known = Vector(150, 0, 0)
  officer.enemy_last_position = {[ply] = known}
  w.values.bgn_wanted_share_position = 1
  w.states.defense.update(officer)
  check(officer.destination == record.resident_position, 'police approach the report instead of tracking a hidden player')
  w.now = w.now + 4
  w.values.bgn_wanted_share_position = 0
  w.states.defense.update(officer)
  check(officer.destination == known, 'disabling reports restores personal memory')
end)

bgNPC.Test.Add('pursuit.hidden_wanted_player', function(check)
  local w = World()
  local civilian, officer, ply = w.Actor(), w.Actor(), w.Entity(300)
  function ply:IsPlayer() return true end
  function ply:Alive() return true end
  function ply:GetVehicle() return NULL end
  ply.WorldSpaceCenter = ply.GetPos
  civilian.npc.EyePos = civilian.npc.GetPos
  officer.npc.EyePos = officer.npc.GetPos
  function officer:HasTeam(team) return team == 'police' end
  w.bgNPC.Modules.Get = function() return {HasWanted = function() return true end} end
  civilian.state = 'run_from_danger'
  civilian:AddEnemy(ply)
  local seen = Vector(ply.pos)
  w.now = 102
  ply.visible, ply.pos = false, Vector(50, 0, 0)
  officer:AddEnemy(ply)
  check(not officer.enemy_last_position, 'reinforcements cannot locate a hidden player from wanted status alone')
  check(officer:ShareEnemyMemory(civilian, ply) and officer.enemy_last_seen[ply] == 100, 'radio preserves observation age')
  civilian:EnemiesRecalculate()
  local threat, position = civilian:GetFearThreat()
  check(threat == ply and position == seen, 'flight uses the observed position')

  w.now = 106
  check(not civilian:GetFearThreat(), 'losing sight allows a rest')
  local other = w.Entity(400)
  civilian:AddEnemy(other)
  check(civilian:GetFearThreat() == other, 'the hidden player cannot mask another threat')
  w.now = 121
  civilian:EnemiesRecalculate()
  officer:EnemiesRecalculate()
  check(not civilian:HasEnemy(ply) and civilian:HasEnemy(other), 'only the hidden player is forgotten')
  check(officer:HasEnemy(ply) and officer.enemy_last_position[ply] == seen, 'police retain the search without tracking through cover')
end)

bgNPC.Test.Add('pursuit.wanted_target_is_known', function(check)
  local w = World()
  local actor, target = w.Actor(), w.Entity(900)
  target.visible = false
  w.bgNPC.Modules.Get = function()
    return {
      HasWanted = function(_, ent) return ent == target end
    }
  end

  actor:AddEnemy(target)
  check(actor.enemy_last_position and actor.enemy_last_position[target] == target.pos, 'a wanted target out of sight is still a known position')
  local other = w.Entity(950)
  other.visible = false
  actor:AddEnemy(other)
  check(not actor.enemy_last_position[other], 'an unseen non-wanted enemy has no known position')

  w.hook.Add = function(event, _, fn) w.callbacks[event] = fn end
  w.Load('actor/events/sv_enemy_events.lua')
  actor.walkTarget, actor.combat_enemy = other, other
  actor.body:SetEnemy(other)
  w.callbacks.BGN_RespawnActor(actor)
  check(not actor:HasEnemy(other) and actor.walkTarget == NULL and actor.body:GetEnemy() == NULL, 'teleport clears ordinary movement and combat targets')
  check(actor:GetEnemy() == target and actor.enemy_last_position[target] == target.pos, 'teleport preserves the wanted pursuit and its memory')
end)

bgNPC.Test.Add('pursuit.npc_memory_does_not_extend_search', function(check)
  local w = World()
  local actor, enemy = w.Actor(), w.Entity(300)
  local npc = actor:GetNPC()
  function npc:SetEnemy(ent)
    actor.body.enemy = ent
  end

  function npc:SetTarget()
  end

  function npc:UpdateEnemyMemory()
    self.engine_seen = w.now
  end

  function npc:GetEnemyLastTimeSeen()
    return self.engine_seen or 0
  end

  -- Use the real adapter while modelling UpdateEnemyMemory's native last-seen side effect.
  w.bgNPC.Class = function() return {} end
  w.Load('actor/body/sv_npc_body.lua')
  actor.body.SetEnemy = w.bgNPC.NPCBody.SetEnemy
  actor.body.GetEnemyLastTimeSeen = w.bgNPC.NPCBody.GetEnemyLastTimeSeen
  actor.body.ent = npc
  actor:AddEnemy(enemy)
  enemy.visible = false
  for t = 101, 160 do
    w.now = t
    actor:EnemiesRecalculate()
  end

  check(actor:HasEnemy(enemy) and npc.engine_seen == 160, 'engine pursuit writes do not represent new observations')
  w.now = 161
  actor:EnemiesRecalculate()
  check(not actor:HasEnemy(enemy), 'a hidden ordinary enemy expires after sixty seconds despite engine memory writes')
  enemy.visible = true
  actor:AddEnemy(enemy)
  w.now = 200
  actor:EnemiesRecalculate()
  enemy.visible = false
  w.now = 250
  actor:EnemiesRecalculate()
  check(actor:HasEnemy(enemy) and actor.enemy_last_seen[enemy] == 200, 'a real new sighting renews the search')
end)

bgNPC.Test.Add('pursuit.rebind_preserves_hidden_target', function(check)
  for _, server in ipairs({false, true}) do
    local w = World()
    w.SERVER = server
    local observer, suspect = w.Actor(), w.Actor()
    local old, replacement, nearer = suspect:GetNPC(), w.Entity(700), w.Entity(50)
    old.pos, suspect.uid = Vector(500, 0, 0), 2
    observer:AddEnemy(old)
    observer:AddEnemy(nearer)
    local known, seen = observer.enemy_last_position[old], observer.enemy_last_seen[old]
    observer.combat_enemy, observer.last_attacker, observer.last_attacked_at = old, old, w.now
    observer.targets, suspect.targets = {}, {}
    function suspect:GetType()
      return 'citizen'
    end

    function old:SetNW2Bool()
    end

    function replacement:SetNW2Bool()
    end

    function replacement:EntIndex()
      return 42
    end

    w.bgNPC.Net = {
      Send = function() end
    }

    w.bgNPC.Body = {
      For = function()
        return {
          GetEnemy = function() return NULL end
        }
      end
    }

    w.Load('api/sh_actors.lua')
    w.bgNPC.actors, w.bgNPC.npcs = {observer, suspect}, {observer:GetNPC(), old}
    w.bgNPC.actors_by_uid[suspect.uid] = suspect
    w.bgNPC.Actors.Rebind(suspect, replacement)
    replacement.visible = false
    check(w.bgNPC.actors_by_uid[2] == suspect and suspect:GetNPC() == replacement, 'body replacement preserves the registered actor and UID')
    check(observer.enemy_last_position[replacement] == known and observer.enemy_last_position[old] == nil, 'body replacement transfers position and releases the old key in both realms')
    check(observer.enemy_last_seen[replacement] == seen and observer.enemy_last_seen[old] == nil, 'replacement preserves the original observation age')
    check(observer.last_attacker == replacement and observer.combat_enemy == replacement and observer:GetEnemy() == replacement, 'recent-attacker and stable-target priorities survive replacement')
    check(observer.body.enemy == replacement and observer.body.memory == known, 'the body receives the transferred known position')
    w.Load('brain/fsm/states/sv_defense.lua')
    observer.enemy_last_position[nearer] = nil
    w.states.defense.update(observer)
    check(observer.destination == known, 'a replaced hidden target remains pursuable')
  end
end)

bgNPC.Test.Add('pursuit.equipment_uses_selected_enemy', function(check)
  local w = World()
  w.Load('api/sv_combat.lua')
  w.bgNPC.cfg = {melee_weapons = {'weapon_stunstick', 'weapon_crowbar'}}
  local actor, near, selected = w.Actor(), w.Entity(50), w.Entity(500)
  actor.class = 'npc_metropolice'
  function actor:IsNPC()
    return true
  end

  function actor:GetType()
    return 'police'
  end

  function actor:HasTeam(team)
    return team == 'police'
  end

  function actor:GetActorWeapon()
    return 'weapon_pistol'
  end

  function actor:GetEnemy()
    return selected
  end

  function actor:GetNearEnemy()
    return near
  end

  function actor:GetFirstTarget()
    return selected
  end

  w.bgNPC.Util.GetCVar = function() end
  local held = {
    valid = true,
    GetClass = function() return 'weapon_pistol' end
  }

  function actor.npc:GetActiveWeapon()
    return held
  end

  function actor.npc:GetWeapon()
    return held
  end

  w.bgNPC.Combat.CanPoliceUseStunstick = function(_, enemy) return enemy == near end
  w.bgNPC.Combat.EquipActor(actor)
  check(actor.state_data.police_firearm == true, 'a nearer minor threat cannot select a baton for the active firearm target')
  selected = NULL
  function actor:GetFirstTarget()
    return near
  end

  function held:GetClass()
    return 'weapon_stunstick'
  end

  w.bgNPC.Combat.EquipActor(actor)
  check(actor.state_data.police_firearm == false, 'arrest-target fallback still works without a combat enemy')
end)

bgNPC.Test.Add('pursuit.nextbot_unstuck_combat_guard', function(check)
  local w = World()
  w.Load('api/sv_combat.lua')
  w.ENT, w.CLIENT, w.AddCSLuaFile = {}, false, function() end
  w.util = {
    TraceHull = function()
      return {
        Hit = false,
        StartSolid = false
      }
    end
  }

  w.navmesh.Find = function()
    return {
      {
        GetRandomPoint = function() return Vector(100, 0, 0) end
      }
    }
  end

  w.bgNPC.IsHiddenSpawnPosition = function() return true end
  setfenv(assert(CompileFile('entities/bgn_nextbot.lua')), w)()
  local actor, enemy = w.Actor(), w.Entity(1000)
  actor:AddEnemy(enemy)
  local bot = setmetatable({
    BGN_ACTOR_OBJECT = actor,
    loco = {
      ClearStuck = function() end
    }
  }, {
    __index = w.ENT
  })

  function bot:GetPos()
    return Vector()
  end

  function bot:SetPos()
    self.teleports = (self.teleports or 0) + 1
  end

  local path = {
    GetCurrentGoal = function()
      return {
        pos = Vector(200, 0, 0)
      }
    end
  }

  for _, distance in ipairs({1000, 1000.1}) do
    enemy.pos, bot.teleports, bot.stuck_since = Vector(distance, 0, 0), 0, 90
    bot:HandleStuck(path)
    bot:PullOut()
    check(bot.teleports == (distance == 1000 and 0 or 2), 'both teleport paths respect the inclusive combat boundary')
  end

  actor.siege, enemy.pos, bot.teleports, bot.stuck_since = {}, Vector(2000, 0, 0), 0, 90
  bot:HandleStuck(path)
  bot:PullOut()
  check(bot.teleports == 0, 'siege protection remains independent of distance')
end)

bgNPC.Test.Add('pursuit.team_enemy_player_life', function(check)
  local w = World()
  w.Load('api/sv_combat.lua')
  local actor, ply = w.Actor(), PlayerTarget(w, 100)
  actor.npc.EyePos = actor.npc.GetPos
  actor:AddEnemy(ply)
  function ply:Alive() return self.alive end
  ply.alive, ply.health = true, 0
  check(w.bgNPC.Combat.IsEnemyOfTeam(actor, ply), 'a living player at zero HP remains an enemy')
  ply.alive, ply.health = false, 100
  check(not w.bgNPC.Combat.IsEnemyOfTeam(actor, ply), 'health alone cannot revive a dead player')
end)
