-- Real team/enemy/damage/wanted code in an isolated world; no live actors or timers.
local function World()
  local w = setmetatable({
    now = 100,
    SERVER = true,
    CLIENT = false,
    BGN_VEHICLE = false
  }, {
    __index = _G
  })

  local actors, modules, hooks = {}, {}, {}
  w.values = {
    bgn_actor_fov = 1,
    bgn_actor_fov_memory = 5,
    bgn_team_damage = 0,
    bgn_enable_wanted_mode = 1,
    bgn_wanted_time = 30
  }

  w.IsValid = function(ent) return type(ent) == 'table' and ent.valid == true end
  w.isentity = function(ent) return type(ent) == 'table' and ent.entity == true end
  w.istable = function(value) return type(value) == 'table' and not w.isentity(value) end
  w.CurTime = function() return w.now end
  w.DamageInfo = function()
    local damage = {}
    function damage:SetDamage(value)
      self.amount = value
    end

    function damage:GetDamage()
      return self.amount
    end

    -- TakeVehicleDamage creates a fresh DamageInfo with no damage flags.
    function damage:IsDamageType()
      return false
    end

    function damage:SetAttacker(value)
      self.attacker = value
    end

    function damage:GetAttacker()
      return self.attacker
    end

    function damage:SetInflictor(value)
      self.inflictor = value
    end

    function damage:GetInflictor()
      return self.inflictor
    end
    return damage
  end

  w.GetConVar = function(name)
    return {
      GetString = function() return 'weapon_fists,weapon_physgun' end,
      GetBool = function() return (w.values[name] or 0) ~= 0 end,
      GetFloat = function() return w.values[name] or 0 end,
      GetInt = function() return w.values[name] or 0 end
    }
  end

  w.hook = {
    Add = function(name, id, fn)
      hooks[name] = hooks[name] or {}
      hooks[name][id] = fn
    end
  }

  w.hook.Remove = function(name, id) if hooks[name] then hooks[name][id] = nil end end
  w.hook.Run = function(name, ...)
    for _, fn in pairs(hooks[name] or {}) do
      local result = fn(...)
      if result ~= nil then return result end
    end
  end

  w.timer = {
    Create = function(id, _, _, fn)
      if id == 'BGN_ConflictAllies' then w.check_allies = fn end
      if id == 'BGN_ArrestCompliance' then w.compliance = fn end
      if id == 'BGN_Timer_CheckingTheWantesStatusOfTargets' then w.update_wanted = fn end
    end,
    Simple = function() end
  }

  w.list = {
    Set = function(_, name, module) modules[name] = module end
  }

  w.cvars = {
    AddChangeCallback = function() end
  }

  w.Sound, w.EmitSound, w.SoundDuration = function(s) return s end, function() end, function() return 2 end
  w.player = {
    GetHumans = function() return {} end
  }

  w.bgNPC = {
    Actor = {
      Helpers = {}
    },
    Assert = {
      Arg = function() end,
      NonEmptyString = function() end
    },
    cfg = {
      melee_weapons = {'weapon_stunstick', 'weapon_crowbar', 'none'},
      wanted = {
        levels = {5}
      }
    },
    Modules = {
      Get = function(name) return modules[name] end
    },
    Net = {
      Send = function() end
    },
    CVars = {
      OnChange = function() end
    },
    Combat = {
      IsIgnored = function() return false end
    },
    Modes = {
      IsAggressive = function() return (w.values.bgn_agressive_mode or 0) ~= 0 end,
      IsPeaceful = function() return false end,
      IsFriend = function() return false end
    },
    Util = {
      Log = function() end
    },
    Vision = {
      SeesPlayer = function() return true end,
      HasLineOfSight = function() return true end,
      AnyActorSees = function() return true end
    },
    Statistics = {
      GetSum = function() return 0 end,
      Reset = function() end
    },
    Actors = {
      Get = function(ent) return ent and ent.actor end,
      GetAll = function() return actors end,
      GetInRadius = function() return actors end
    }
  }

  w.bgNPC.Actors.GetByTeam = function(team)
    local found = {}
    for _, a in ipairs(actors) do
      if a:HasTeam(team) then found[#found + 1] = a end
    end
    return found
  end

  w.states = {}
  w.bgNPC.States = {
    Register = function(name, _, def) w.states[name] = def end
  }

  modules.team_parent = {
    HasParent = function() return false end
  }

  function w.Load(path)
    setfenv(assert(CompileFile('background_npcs_core/' .. path)), w)()
  end

  function w.Entity(kind, x)
    local ent = {
      valid = true,
      entity = true,
      kind = kind or 'npc',
      pos = Vector(x or 0, 0, 0),
      health = 100
    }

    function ent:GetPos()
      return self.pos
    end

    function ent:GetClass()
      return self.kind
    end

    function ent:Health()
      return self.health
    end

    function ent:Alive()
      return self.health > 0
    end

    function ent:GetMaxHealth()
      return 100
    end

    function ent:IsPlayer()
      return self.kind == 'player'
    end

    function ent:IsNPC()
      return self.kind == 'npc'
    end

    function ent:IsNextBot()
      return self.kind == 'nextbot'
    end

    function ent:IsVehicle()
      return self.kind == 'vehicle'
    end

    function ent:EntIndex()
      return 1
    end

    function ent:EmitSound()
    end
    return ent
  end

  w.Load('core/sh_util.lua')
  w.bgNPC.Util.Chance = function() return true end
  w.bgNPC.Util.CanSeeEntity = function() return true end
  w.bgNPC.Table.IsArray = function(t) return #t > 0 end
  w.bgNPC.Table.Random = function(t) return t[1] end
  w.Load('actor/components/sh_team.lua')
  w.Load('actor/components/sh_enemies.lua')
  w.Load('actor/components/sh_combat.lua')
  w.Load('api/sv_combat.lua')
  w.Load('api/sv_police_force.lua')
  w.Load('systems/arrest/sv_arrest.lua')
  w.Load('systems/wanted/sh_wanted_class.lua')
  w.Load('systems/sv_first_attacker_found.lua')
  w.Load('actor/events/sv_damage_reaction.lua')
  w.Load('actor/events/sv_self_damage.lua')
  w.Load('brain/fsm/states/sv_calling_police.lua')
  w.Load('systems/wanted/sv_wanted_actions.lua')
  function w.Actor(team, kind, x)
    local a = setmetatable({
      npc = w.Entity(kind, x),
      isBgnClass = true,
      uid = #actors + 1,
      data = {
        team = team
      },
      state = 'idle',
      state_data = {},
      enemies = {},
      enemies_count = 0,
      enemies_always_visible = {},
      enemies_always_visible_count = 0,
      mechanics = {
        enemies_controller = true,
        call_for_help = true
      }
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

    function a:GetData()
      return self.data
    end

    function a:IsAlive()
      return self.npc.health > 0
    end

    function a:GetMaxHealth()
      return 100
    end

    function a:IsCivilian()
      return self:HasTeam('residents') and not self:HasTeam('police')
    end

    function a:HasActiveWeapon()
      return self.armed == true
    end

    function a:InVehicle()
      return self.car ~= nil
    end

    function a:GetVehicle()
      return self.car
    end

    function a:GetVehicleAI()
      return NULL
    end

    function a:IsStateLock() return false end

    function a:HasState(state)
      return self.state == state
    end

    function a:EqualStateGroup(group)
      return group == 'calm' and self.state == 'idle' or group == 'danger' and self.state ~= 'idle'
    end

    function a:SetState(state)
      self.state = state
    end

    function a:RandomState()
      self.state = 'idle'
    end

    function a:GetStateData()
      return self.state_data
    end

    function a:GetReactionForProtect()
      return 'calling_police'
    end

    function a:GetReactionForDamage()
      return 'fear'
    end

    function a:SetReaction(state)
      self.reaction = state
    end

    function a:GetLastReaction()
      return self.reaction
    end

    function a:RemoveAllTargets()
    end

    function a:RemoveTarget()
    end

    function a:StayOutOfFight()
      self.stayed_out = true
    end

    function a:GetNearEnemy()
      return self.enemies[1] or NULL
    end

    a.body = {
      GetActiveWeapon = function() return NULL end,
      GetEnemy = function(body) return body.enemy or NULL end,
      SetEnemy = function(body, enemy) body.enemy = enemy end,
      SetDisposition = function() end,
      SetAlertLevel = function() end
    }

    actors[#actors + 1] = a
    return a
  end

  function w.Damage(attacker, kind, inflictor)
    return {
      GetAttacker = function() return attacker end,
      GetInflictor = function() return inflictor or attacker end,
      GetDamage = function() return 10 end,
      GetDamagePosition = function() return Vector() end,
      IsDamageType = function(_, flag) return kind == flag end
    }
  end

  function w.Car(driver)
    local car = w.Entity('vehicle')
    function car:GetDriver()
      return driver.npc
    end

    driver.car = car
    return car
  end

  w.modules = modules
  return w
end

bgNPC.Test.Add('police.push_requires_contact_and_animation', function(check)
  local w = World()
  w.Load('actor/events/sv_police_luggage.lua')
  local actor, player = w.Actor({'police'}, 'nextbot'), w.Entity('player', 45)
  local sequences = {LuggagePush = true, LuggageWarn = true}
  local veto, visible = false, true
  function w.bgNPC.Vision.HasLineOfSight() return visible end
  function player:InVehicle() return false end
  function player:ViewPunch() end
  function player:SetVelocity(velocity) self.push = velocity.x end
  function actor.npc:GetForward() return Vector(1, 0, 0) end
  function actor:IsMeleeWeapon() return false end
  function actor:IsSequenceFinished() return true end
  function actor:IsValidSequence(name) return sequences[name] end
  function actor:Voice() end
  function actor:ResetSequence() end
  function actor:PlayStaticSequence(name)
    if veto or not self:IsValidSequence(name) then return false end
    self.sequence = name
    return true
  end

  local function Scan(angle)
    player.push, actor.sequence = nil, nil
    w.hook.Run('BGN_ActorVisibleAtObject', actor, player, 45, angle or 0)
    return player.push
  end

  actor.state = 'defense'
  check(Scan() == 600 and actor.sequence == 'LuggagePush', 'a metrocop pushes a player in reach')
  check(not Scan(180), 'a NextBot cannot shove a player behind it')
  visible = false
  check(not Scan(), 'a wall prevents contact even within the view cone')
  visible, veto = true, true
  check(not Scan(), 'an animation veto prevents the impulse')
  veto, actor.hold_fire = false, true
  check(not Scan(), 'negotiators hold fire and do not strike')
  actor.hold_fire, actor.state = nil, 'siege'
  check(not Scan(), 'a push cannot take over a room assault')

  actor.state = 'defense'
  sequences = {}
  check(not Scan(), 'a model without an attack sequence cannot push')
  sequences.melee_gunhit = true
  check(Scan() == 600 and actor.sequence == 'melee_gunhit', 'the stock Combine sequence uses an underscore')
  sequences = {MeleeGunhit = true}
  check(Scan() == 600 and actor.sequence == 'MeleeGunhit', 'custom gun hits remain supported')

  actor.state = 'idle'
  sequences = {LuggagePush = true}
  for i = 1, 3 do
    check(not Scan(), 'missing warning animations cannot count toward a calm push')
  end
  sequences.LuggageWarn = true
  check(not Scan() and actor.sequence == 'LuggageWarn', 'first warning')
  check(not Scan() and actor.sequence == 'LuggageWarn', 'second warning')
  veto = true
  check(not Scan(), 'a vetoed calm push applies no force')
  veto = false
  check(Scan() == 250 and actor.sequence == 'LuggagePush', 'a successful calm push applies the smaller impulse')
end)

bgNPC.Test.Add('teams.friendly_damage_has_no_combat_reaction', function(check)
  for _, kind in ipairs({'npc', 'nextbot'}) do
    for _, allow in ipairs({0, 1}) do
      local w = World()
      w.values.bgn_team_damage = allow
      local police, citizen = w.Actor({'residents', 'police'}, kind), w.Actor({'residents'}, kind)
      police:AddEnemy(w.Entity())
      local notifications = 0
      w.hook.Add('BGN_ConfirmedDamage', 'test', function() notifications = notifications + 1 end)
      local damage = w.Damage(police.npc, DMG_BULLET)
      local blocked = w.hook.Run('EntityTakeDamage', citizen.npc, damage)
      if blocked ~= true then w.hook.Run('PostEntityTakeDamage', citizen.npc, damage, true) end
      check(citizen.state == 'idle' and citizen:HasNoEnemies(), 'a friendly police bullet never starts civilian fear or adds another enemy')
      check(citizen.last_attacker == nil and citizen.last_attacked_at == nil, 'a friendly hit does not become a direct combat attacker')
      check(police.npc.bgn_last_attack == nil and not police.npc.bgn_ranged_attack, 'friendly damage does not record a combat attack')
      check(notifications == 0, 'allowed friendly health damage does not notify arrest or conflict witnesses')
      check((blocked == true) == (allow == 0), 'the team-damage switch controls health only')
    end
  end
end)

bgNPC.Test.Add('teams.team_change_clears_mutual_targets_and_wanted', function(check)
  local w = World()
  local police, suspect = w.Actor({'residents', 'police'}), w.Actor({'offenders'})
  police:AddEnemy(suspect.npc)
  suspect:AddEnemy(police.npc)
  w.modules.wanted:AddWanted(suspect.npc)
  suspect:SetTeam({'residents'})
  check(police:HasNoEnemies() and suspect:HasNoEnemies() and not w.IsValid(police.body:GetEnemy()) and not w.IsValid(suspect.body:GetEnemy()), 'SetTeam clears both enemy lists and body targets immediately')
  check(not w.modules.wanted:HasWanted(suspect.npc), 'SetTeam clears resident wanted status immediately')
  suspect:SetTeam({'offenders'})
  w.modules.player_arrest:AddTarget(suspect.npc, police)
  police:AddEnemy(suspect.npc)
  suspect:AddTeam('residents')
  check(police:HasNoEnemies(), 'AddTeam applies the same reconciliation')
  check(not w.modules.player_arrest:HasTarget(suspect.npc), 'newly allied suspects leave an existing arrest')
end)

bgNPC.Test.Add('teams.help_cannot_spread_an_allied_enemy', function(check)
  local w = World()
  local caller, bystander, police = w.Actor({'residents'}), w.Actor({'residents'}), w.Actor({'residents', 'police'})
  caller:CallForHelp(police.npc)
  check(bystander.state == 'idle' and police.state == 'idle' and bystander:HasNoEnemies(), 'help cannot start a reaction against a shared teammate')
  w = World()
  caller, bystander, police = w.Actor({'residents'}), w.Actor({'residents', 'police'}), w.Actor({'police'})
  caller:CallForHelp(police.npc)
  check(bystander.state == 'idle' and bystander:HasNoEnemies(), 'the recipient also checks its own teams before changing state')
end)

bgNPC.Test.Add('teams.phone_rejects_residents', function(check)
  local w = World()
  local caller, suspect = w.Actor({'residents'}), w.Actor({'offenders'}, 'npc', 600)
  caller:AddEnemy(suspect.npc)
  caller.state, caller.state_data = 'calling_police', {
    calling_time = 110
  }

  suspect:SetTeam({'residents'})
  local threat = w.Entity('npc', 700)
  caller:AddEnemy(threat)
  caller.enemies[#caller.enemies + 1] = suspect.npc -- model a stale snapshot from before the team change
  caller.enemies_count = #caller.enemies
  local reports, add_wanted = 0, w.modules.wanted.AddWanted
  w.modules.wanted.AddWanted = function(self, ent, ...)
    if ent == suspect.npc then reports = reports + 1 end
    return add_wanted(self, ent, ...)
  end

  w.now = 111
  w.states.calling_police.update(caller)
  check(reports == 0 and not w.modules.wanted:HasWanted(suspect.npc), 'a phone call cannot report an enemy that became a teammate during the call')
  check(w.modules.wanted:HasWanted(threat), 'a valid non-teammate is still reported by the same completed call')
  local police = w.Actor({'residents', 'police'})
  w.modules.wanted:AddWanted(police.npc)
  w.modules.wanted:AddWanted(suspect.npc)
  check(w.modules.wanted:HasWanted(police.npc) and w.modules.wanted:HasWanted(suspect.npc), 'explicit wanted entries bypass phone filtering until cleanup')
  w.hook.Run('BGN_AddWantedTarget', suspect.npc)
  check(police.state == 'idle' and police:HasNoEnemies(), 'even an explicit wanted notification cannot start police combat against an ally')
end)

bgNPC.Test.Add('teams.stale_resident_wanted_is_removed', function(check)
  local w = World()
  local citizen = w.Actor({'residents'})
  table.insert(w.modules.wanted:GetAllWanted(), w.modules.wanted:Instance(citizen.npc))
  local police = w.Actor({'residents', 'police'})
  w.hook.Run('BGN_InitActor', police)
  check(police.state == 'idle' and police:HasNoEnemies(), 'a stale resident wanted entry cannot start combat in a new officer')
  w.modules.wanted:ClearDeath()
  check(not w.modules.wanted:HasWanted(citizen.npc), 'the regular cleanup removes a stale resident wanted entry')
end)

bgNPC.Test.Add('wanted.window_sill', function(check)
  local w = World()
  w.Load('api/sh_vision.lua')
  local officer = w.Actor({'police', 'residents'}).npc
  officer.EyePos = officer.GetPos
  officer.GetForward = function() return Vector(1, 0, 0) end
  local ply = w.Entity('player', 500)
  function ply:WorldSpaceCenter() return self.pos + Vector(0, 0, 36) end
  function ply:EyePos() return self.pos + Vector(0, 0, 64) end
  function ply:InVehicle() return false end
  function ply:GetVehicle() return NULL end
  local eye_trace = {Hit = true, Entity = ply}
  w.util = {
    TraceLine = function(ray)
      if ray.mask == MASK_VISIBLE_AND_NPCS and ray.endpos == ply:EyePos() then
        return eye_trace
      end
      return {Hit = true, HitWorld = true}
    end
  }

  local vision = w.bgNPC.Vision
  check(vision.SeesPlayer(officer, ply, 'wanted'), 'the head above a sill is visible through a window')
  check(not vision.HasLineOfSight(officer, ply, 'combat'), 'visual mask does not leak into physical traces')
  eye_trace = {Hit = false, Fraction = 1, Entity = NULL}
  w.now = w.now + 1
  check(vision.SeesPlayer(officer, ply, 'wanted'), 'a clear ray can reach the eyes without hitting the player hull')
  eye_trace = {Hit = true, HitWorld = true}
  w.now = w.now + 1
  check(not vision.SeesPlayer(officer, ply, 'wanted'), 'a wall still blocks both samples')
end)

bgNPC.Test.Add('wanted.zero_health_living_player', function(check)
  local w = World()
  w.values.bgn_wanted_detection_radius = 1500
  w.Load('api/sh_vision.lua')
  local officer = w.Actor({'police', 'residents'})
  officer.npc.EyePos = officer.npc.GetPos
  officer.npc.GetForward = function() return Vector(1, 0, 0) end
  w.ents = {FindInBox = function() return {officer.npc} end}
  w.bgNPC.Tasks = {
    Exists = function() return false end,
    Add = function(_, fn) fn(nil, nil, function() end) end
  }
  officer.body.IsValid = function() return true end
  officer.Voice = function() end
  local suspect = w.Entity('player', 1000)
  suspect.health = 0
  suspect.WorldSpaceCenter = suspect.GetPos
  function suspect:Alive() return self.alive end
  function suspect:GetVehicle() return NULL end
  suspect.alive = true
  local traces = 0
  w.util = {
    TraceLine = function()
      traces = traces + 1
      return {Hit = true, Entity = suspect}
    end
  }

  local wanted = w.modules.wanted
  local record = wanted:AddWanted(suspect)
  w.now = record.time_reset + 1
  w.update_wanted()
  check(wanted:GetWanted(suspect) == record, 'sighting a living player at zero HP renews wanted')
  officer:EnemiesRecalculate()
  check(traces == 2, 'wanted detection and enemy memory reuse a sight sample within each frame')
  officer.npc.GetForward = function() return Vector(-1, 0, 0) end
  check(w.bgNPC.Vision.SeesPlayer(officer.npc, suspect) and traces == 2, 'recent contact permits reuse after turning away')
  w.values.bgn_actor_fov_memory = 0
  check(not w.bgNPC.Vision.SeesPlayer(officer.npc, suspect) and traces == 2, 'strict facing rejects cached sightings before tracing')
  check(officer:GetEnemy() == suspect, 'a living player at zero HP remains a pursuit target')
  officer.npc.bgn_last_attack = w.now
  check(w.bgNPC.Combat.IsInCombatRadius(officer), 'a nearby living suspect counts for combat')
  local conflict = w.modules.first_attacker
  conflict:RecordDamage(suspect, officer.npc)
  check(conflict:IsFirstAttacker(suspect, officer.npc), 'a living suspect can initiate a conflict')

  suspect.alive = false
  suspect.health = 100
  check(not w.bgNPC.Combat.IsInCombatRadius(officer), 'positive health after death does not sustain combat')
  conflict:ClearDeath()
  check(not conflict:IsFirstAttacker(suspect, officer.npc), 'death ends the conflict even with health remaining')
  wanted:ClearDeath()
  officer:EnemiesRecalculate()
  check(not wanted:HasWanted(suspect) and not officer:HasEnemy(suspect), 'death clears wanted and pursuit')
  check(not officer.player_last_sighted[suspect] and not officer:GetThreatContactTime(suspect), 'death clears player attention')
end)

bgNPC.Test.Add('arrest.disarm_before_hostility', function(check)
  local w = World()
  local officer, ply = w.Actor({'police'}), w.Entity('player')
  local baton = w.Entity('weapon_stunstick')
  function baton:Remove() self.valid = false end
  function officer.body:GetActiveWeapon() return baton end
  function officer:PrepareWeapon() self.prepared = true end
  function officer.body:SetEnemy()
    check(not baton.valid and officer.prepared, 'switch before the engine receives its enemy')
  end
  ply.bgn_has_killed = true
  officer:AddEnemy(ply)
  check(officer.prepared and officer:HasEnemy(ply), 'a killer never faces an idle baton')
end)

bgNPC.Test.Add('witness.artagdoll', function(check)
  for _, hit in ipairs({'wound', 'kill', 'headshot', 'bled_out', 'disabled', 'arrest'}) do
    local w = World()
    local victim, witness = w.Actor({'residents'}), w.Actor({'residents'})
    local ply, rag = w.Entity('player'), w.Entity('prop_ragdoll')
    if hit == 'arrest' then
      w.values.bgn_arrest_mode = 1
      w.Load('brain/fsm/states/sv_arrest.lua')
      local officer = w.Actor({'police', 'residents'})
      function officer:AddTarget(target) check(target == ply, 'arrest the shooter') end
    end
    w.values.bgn_module_artagdoll = hit == 'disabled' and 0 or 1
    w.values.ar_FatalHeadshot = 1
    victim.npc.BGN_ACTOR_OBJECT = victim
    victim.npc.actor, victim.npc.health = nil, 0
    w.hook.Run('CreateEntityRagdoll', victim.npc, rag)

    local dead = hit == 'kill' or hit == 'bled_out'
    rag.health = dead and 0 or 90
    rag.DMS_IsHeadshot = hit == 'headshot'
    w.ActiveRagdoll = {Get = function() if not dead then return {} end end}
    w.DMS_Health = {Active = {[rag] = {
      dead = dead, currentHP = rag.health, nextBleedTick = hit == 'bled_out' and 101 or 0
    }}}
    local count = 0
    w.hook.Add('BGN_ConfirmedDamage', 'count', function() count = count + 1 end)
    w.hook.Run('PostEntityTakeDamage', rag, w.Damage(ply), false)
    local expected = hit ~= 'bled_out' and hit ~= 'disabled'
    if hit == 'arrest' then
      check(w.modules.player_arrest:HasTarget(ply), 'a witnessed attack starts an arrest')
    else
      check(witness:HasState('calling_police') == expected, hit)
      if expected then check(witness:HasEnemy(ply), hit) end
    end
    check((ply.bgn_has_killed == true) == (hit == 'kill' or hit == 'headshot'), 'lethal threat: ' .. hit)
    if dead or rag.DMS_IsHeadshot then w.hook.Run('PostEntityTakeDamage', rag, w.Damage(ply), true) end
    check(count == (expected and 1 or 0), 'no repeated crime on a corpse: ' .. hit)
  end
end)

bgNPC.Test.Add('witness.first_activity_and_call', function(check)
  local w = World()
  local victim, witness = w.Actor({'residents'}), w.Actor({'residents'})
  local ply = w.Entity('player')
  witness.state = 'none'
  function witness:SetState(state)
    check(self:HasEnemy(ply), 'the call needs its suspect on entry')
    self.state = state
  end
  w.hook.Run('BGN_ConfirmedDamage', ply, victim.npc, 10)
  check(witness:HasState('calling_police'), 'a new pedestrian reacts before choosing a random activity')
end)

bgNPC.Test.Add('arrest.civilian_witnesses', function(check)
  for _, arrest_first in ipairs({true, false}) do
    local w = World()
    w.Load('brain/fsm/states/sv_fear.lua')
    w.Load('actor/events/sv_enemy_events.lua')
    w.values.bgn_arrest_mode, w.values.bgn_arrest_time_limit = 1, 20
    local arrest, ply = w.modules.player_arrest, w.Entity('player')
    local victim, witness = w.Actor({'residents'}), w.Actor({'residents'})
    local hidden, lead = w.Actor({'residents'}), w.Actor({'police', 'residents'})
    victim.npc.health = 0
    function w.bgNPC.Combat.CanWitness(actor) return actor == witness end
    function witness:SetState(state, data)
      self.state, self.state_data = state, data or {}
    end
    function witness:PlayStaticSequence() self.cowered = true end
    function witness:FoldWeapon() end
    function witness:ClearSchedule() end
    function lead:GetFirstTarget() return ply end
    function lead:HasTarget(ent) return ent == ply end
    function w.bgNPC.Actor:GetBody() return self.body end
    function w.bgNPC.Actor:StateLock(locked) self.state_lock = locked end
    local pending
    function w.timer.Simple(_, callback) pending = callback end
    local function StartArrest()
      arrest:AddTarget(ply, lead)
      lead.state = 'arrest'
      w.hook.Run('BGN_SetState', lead, 'arrest')
    end

    if arrest_first then StartArrest() end
    w.hook.Run('BGN_ConfirmedDamage', ply, victim.npc, 100)
    if not arrest_first then StartArrest() end
    if pending then pending() end
    check(witness:HasState('fear') and not witness:HasEnemy(ply), 'a protected killer frightens a witness without becoming a combat target')
    check(hidden:HasState('idle'), 'the arrest itself cannot frighten a bystander behind a wall')
    w.states.fear.update(witness)
    check(witness.cowered, 'the next update still shows the witness reaction')
    w.now = w.now + 6
    w.states.fear.update(witness)
    check(witness:HasState('idle'), 'an unthreatened witness recovers')
  end
end)

bgNPC.Test.Add('arrest.observer_handoff', function(check)
  local w = World()
  w.values.bgn_arrest_mode, w.values.bgn_arrest_time_limit = 1, 20
  local arrest, ply = w.modules.player_arrest, w.Entity('player')
  local lead, guard, busy = w.Actor({'police'}), w.Actor({'police'}), w.Actor({'police'})
  for _, officer in ipairs({lead, guard, busy}) do
    officer.mechanics.states_controller, officer.mechanics.targets_controller = true, true
    function officer:IsStateLock() return false end
    function officer:AddTarget(target) self.target = target end
    function officer:HasTarget(target) return self.target == target end
    function officer:RemoveTarget(target) if self.target == target then self.target = nil end end
  end
  busy.enemies_count = 1
  arrest:AddTarget(ply, lead)
  local record = arrest:GetTarget(ply)
  lead.state, lead.target, record.officers = 'arrest', ply, {[lead] = true}
  w.compliance()
  check(guard:HasState('arrest') and guard:HasTarget(ply) and not busy.target, 'only available officers watch')
  check(record.policeActor == lead and not record.detention, 'watching cannot take over or begin detention')
  record.officers[guard] = true
  lead.npc.health = 0
  w.compliance()
  check(record.policeActor == guard, 'observer takes over from dead lead')
  arrest:RemoveTarget(ply)
  check(not guard.target and not lead.target, 'removal releases both officers')
end)

bgNPC.Test.Add('arrest.evading_requires_firearm', function(check)
  local w = World()
  w.values.bgn_arrest_mode, w.values.bgn_enable_wanted_mode = 1, 0
  local ply, officer = w.Entity('player'), w.Actor({'police'})
  local arrest, combat = w.modules.player_arrest, w.bgNPC.Combat
  check(combat.CanPoliceUseStunstick(officer, ply), 'first offense allows a baton')
  w.values.bgn_agressive_mode = 1
  check(not combat.CanPoliceUseStunstick(officer, ply), 'aggressive mode requires a firearm against players')
  check(combat.CanPoliceUseStunstick(officer, w.Entity('npc')), 'aggressive mode preserves force rules against NPCs')
  w.values.bgn_agressive_mode = 0
  check(combat.CanPoliceUseStunstick(officer, ply), 'turning aggressive mode off restores first-offense rules')
  arrest:AddTarget(ply, officer)
  arrest:Escalate(ply)
  check(not combat.CanPoliceUseStunstick(officer, ply), 'escape forbids melee even with wanted disabled')
  combat.ResetPoliceThreat(ply)
  check(combat.CanPoliceUseStunstick(officer, ply), 'reset releases the escalation')
end)

bgNPC.Test.Add('conflict.fatal_player_hit_after_death_cleanup', function(check)
  local w = World()
  local ply = w.Entity('player')
  local officer = w.Actor({'police', 'residents'})
  local witness = w.Actor({'police', 'residents'})
  local events = 0
  w.hook.Add('BGN_ConfirmedDamage', 'count', function() events = events + 1 end)
  ply.health = 0
  w.hook.Run('PlayerDeath', ply)
  w.hook.Run('PostEntityTakeDamage', ply, w.Damage(officer.npc), true)
  ply.health = 100
  check(events == 0 and not witness:HasEnemy(ply), 'a fatal shot cannot recreate hostility after cleanup')
end)

bgNPC.Test.Add('wanted.vehicle_states_forget_previous_player_life', function(check)
  for _, scenario in ipairs({{'go_to_police_car', 'PlayerDeath'}, {'police_car_breakin', 'PlayerSilentDeath'}}) do
    local state, event = unpack(scenario)
    local w = World()
    w.Load('actor/events/sv_enemy_events.lua')
    local prefix = state == 'go_to_police_car' and 'sh_' or 'sv_'
    w.Load('brain/fsm/states/' .. prefix .. state .. '.lua')
    local wanted = w.modules.wanted
    local officer, player, other = w.Actor({'police', 'residents'}), w.Entity('player'), w.Entity('player')
    officer.state = state
    officer.state_data = {enemies = {player, other}, target = player}
    officer.last_attacker = player
    officer.mechanics.enemies_controller = false
    function officer:GetBody() return self.body end
    function officer:WalkToTarget() end
    wanted:AddWanted(player)
    player.health = 0
    w.hook.Run(event, player)
    local resurrected_wanted = wanted:AddWanted(player)
    check(not resurrected_wanted and not wanted:HasWanted(player), 'dead players cannot become wanted again')
    check(officer.last_attacker == nil, 'previous damage evidence was cleared')

    player.health = 100
    w.now = w.now + 4
    w.states[state].stop(officer, state, officer:GetStateData())
    check(not officer:HasEnemy(player) and officer:HasEnemy(other), 'restore only enemies from the current life')
    officer:AddEnemy(player)
    check(officer:HasEnemy(player), 'a new offense can make the respawned player an enemy')
  end
end)

local function ReturningPatrol()
  local w = World()
  w.Load('actor/events/sv_enemy_events.lua')
  w.Load('actor/components/sh_vehicle.lua')
  w.Load('brain/fsm/states/sh_go_to_police_car.lua')
  local officer = w.Actor({'police', 'residents'})
  local car = w.Entity('vehicle', 140)
  local provider = {available = true}
  function provider:GetVehicle() return car end
  function provider:CanBoard() return self.available end
  function car:NearestPoint() return Vector(90, 0, 0) end
  w.bgNPC.DVCars = {provider}
  w.BGN_VEHICLE = {GetVehicleProvider = function() return provider end}
  function officer:GetBody() return self.body end
  function officer:WalkToPos(pos) self.walkPos = pos end
  function officer:WalkToTarget(target) self.walkPos = target and target:GetPos() end
  return w, officer, provider
end

bgNPC.Test.Add('police.return_interrupted_by_new_offense', function(check)
  local w, officer = ReturningPatrol()
  local ply = w.Entity('player', 200)
  function ply:GetVehicle() return NULL end
  local wanted = w.modules.wanted
  wanted:AddWanted(ply)
  ply.health = 0
  w.hook.Run('PlayerDeath', ply)
  check(officer:HasNoEnemies(), 'death ends the first pursuit')

  local state = 'go_to_police_car'
  local actions = w.states[state]
  officer.state, officer.state_data = actions.pre_start(officer, state, {})
  actions.update(officer, state, officer.state_data)
  ply.health = 100
  wanted:AddWanted(ply)
  check(officer:HasEnemy(ply), 'the returning officer accepts a new offense after respawn')
  actions.update(officer, state, officer.state_data)
  check(officer:HasState('defense'), 'a nearby threat interrupts the return before the next movement check')
  actions.stop(officer, state, officer.state_data)
  check(not officer.walkPos and officer:HasEnemy(ply), 'cancel the route without losing the new target')
end)

bgNPC.Test.Add('police.stop_following_departing_car', function(check)
  local w, officer, provider = ReturningPatrol()
  local state = 'go_to_police_car'
  local actions = w.states[state]
  officer.state, officer.state_data = actions.pre_start(officer, state, {})
  actions.update(officer, state, officer.state_data)
  check(officer.walkPos == Vector(90, 0, 0), 'close the gap to the door even within normal follow distance')
  provider.available = false
  w.now = w.now + .5
  actions.update(officer, state, officer.state_data)
  check(officer:HasState('walk'), 'abandon the car as soon as the driver leaves')
end)

bgNPC.Test.Add('vision.death_does_not_skip_living_witness', function(check)
  local w = World()
  w.Load('api/sh_vision.lua')
  local victim, dying, witness = w.Actor({'residents'}), w.Actor({'residents'}), w.Actor({'residents'})
  local actors = w.bgNPC.Actors.GetAll()
  function dying:IsAlive()
    table.RemoveByValue(actors, self)
    return false
  end

  local seen, witnesses = w.bgNPC.Vision.ActorsThatSee(victim.npc)
  check(seen and #witnesses == 1 and witnesses[1] == witness, 'an observer removed during the scan must not skip the next witness')
end)

bgNPC.Test.Add('conflict.player_priority_and_local_cover', function(check)
  local w = World()
  w.Load('systems/sv_police_cover.lua')
  local ply, shooter = w.Entity('player', 500), w.Actor({'bandits'})
  local officers = {}
  for i = 1, 8 do
    local officer = w.Actor({'police', 'residents'}, 'npc', i * 10)
    officer.state = 'defense'
    officer:AddEnemy(shooter.npc)
    officer:AddEnemy(ply)
    officer.last_attacker, officer.last_attacked_at = shooter.npc, w.now
    officer.squad = {enemy = shooter.npc}
    check(officer:GetEnemy() == ply, 'player outranks a recent attacker and NPC squad target')
    officers[i] = officer
  end
  local function CountCover()
    local count = 0
    for _, officer in ipairs(officers) do
      if officer:GetEnemy() == shooter.npc then count = count + 1 end
    end
    return count
  end
  shooter:AddEnemy(officers[1].npc)
  w.hook.Run('BGN_ConfirmedDamage', shooter.npc, officers[1].npc, 3)
  check(CountCover() == 0, 'one hit cannot divert a patrol')
  w.now = w.now + 1
  w.hook.Run('BGN_ConfirmedDamage', shooter.npc, officers[1].npc, 3)
  check(CountCover() == 2, 'two of eight officers answer sustained fire')
  w.now = w.now + 5
  check(CountCover() == 0, 'officers return to the pursuit after five seconds')
end)

bgNPC.Test.Add('conflict.crossfire_and_temporary_membership', function(check)
  local w = World()
  local combat = w.bgNPC.Combat
  w.Load('systems/sv_conflict_allies.lua')
  function w.modules.team_parent:HasParent(ply, actor) return combat.IsTemporaryAlly(ply, actor) end
  local ply = w.Entity('player')
  local officer, gang = w.Actor({'police', 'residents'}), w.Actor({'bandits', 'gang_crows'})
  local ally, rival = w.Actor({'bandits', 'gang_crows'}), w.Actor({'bandits', 'gang_wolves'})
  gang.data.gang, ally.data.gang, rival.data.gang = 'crows', 'crows', 'wolves'
  officer:AddEnemy(ply)
  local damage = w.Damage(officer.npc)
  check(not w.hook.Run('EntityTakeDamage', gang.npc, damage), 'a stray shot still hurts')
  w.hook.Run('PostEntityTakeDamage', gang.npc, damage, true)
  check(not gang:HasEnemy(officer.npc) and not ally:HasEnemy(officer.npc), 'crossfire does not start a war')
  gang:AddEnemy(officer.npc)
  combat.CanWitness = function() return true end
  local thanks = 0
  function gang:GetType() return 'gangster_crows' end
  w.bgNPC.Conversation = {
    Say = function(actor, id)
      check(actor == gang and id == 'gangster_thanks', 'the participant uses a gang line')
      thanks = thanks + 1
    end
  }
  combat.RecordAssistance(officer, ply)
  check(thanks == 1 and gang:HasTeam(ply) and ally:HasTeam(ply) and not rival:HasTeam(ply), 'only the helped gang joins')
  combat.RecordAssistance(ally, ply)
  check(not gang:HasTeam(ply), 'killing a member ends the pact')
  combat.RecordAssistance(officer, ply)
  gang:RemoveAllEnemies()
  w.now = w.now + 6
  w.check_allies()
  check(ally:HasTeam(ply), 'the player is still hunted')
  check(not ally:HasTeam(w.Entity('player')), 'another player does not inherit the alliance')
  officer:RemoveAllEnemies()
  w.now = w.now + 6
  w.check_allies()
  check(not ally:HasTeam(ply), 'quiet on both sides ends the pact')
end)

bgNPC.Test.Add('conflict.civilians_ignore_unarmed_police_suspect', function(check)
  local w = World()
  w.bgNPC.Combat.CanWitness = function() return true end
  local officer, witness = w.Actor({'police', 'residents'}), w.Actor({'residents'})
  local suspect = w.Actor({'bandits'}, 'nextbot')
  officer:AddEnemy(suspect.npc)
  w.hook.Run('BGN_ConfirmedDamage', officer.npc, suspect.npc, 3)
  check(not witness:HasEnemy(suspect.npc) and witness:HasState('idle'), 'a police blow alone does not make an unarmed suspect a threat to a bystander')

  suspect.armed = true
  w.hook.Run('BGN_ConfirmedDamage', officer.npc, suspect.npc, 3)
  check(witness:HasEnemy(suspect.npc), 'an active weapon permits a response to a police fight')

  suspect.armed = false
  witness:RemoveAllEnemies()
  witness:SetState('idle')
  w.hook.Run('EntityTakeDamage', witness.npc, w.Damage(suspect.npc))
  check(witness:HasEnemy(suspect.npc) and witness:HasState('fear'), 'a directly attacked civilian still reacts to an unarmed actor')
end)

bgNPC.Test.Add('wanted.one_rearrest_per_wanted_record', function(check)
  local w = World()
  w.values.bgn_arrest_mode = 1
  local ply, officer = w.Entity('player'), w.Actor({'police'}, 'npc', 100)
  local safe, lethal = w.Entity('weapon_fists'), w.Entity('weapon_pistol')
  local weapons, active, blocked, tick = {safe, lethal}, lethal, false
  function ply:Alive() return true end
  function ply:InVehicle() return false end
  w.Load('config/states/sh_arrest.lua')
  function ply:GetInfo() return 'ru' end
  function ply:ChatPrint(text) self.order = text end
  function ply:GetWeapons() return weapons end
  function ply:GetActiveWeapon() return active end
  officer.mechanics.states_controller, officer.mechanics.targets_controller = true, true
  function officer:IsStateLock() return false end
  function officer:Voice() end
  function officer:AddTarget(target) self.target = target end
  function officer:HasTarget(target) return self.target == target end
  w.util = {TraceHull = function() return {Hit = blocked} end}
  w.timer.Create = function(id, _, _, fn) if id == 'BGN_Surrender' then tick = fn end end
  w.Load('systems/arrest/sv_surrender.lua')
  local wanted, arrest = w.modules.wanted, w.modules.player_arrest
  local record = wanted:AddWanted(ply)
  tick()
  check(not record.rearrest, 'an equipped firearm blocks the offer')
  active, blocked = safe, true
  tick()
  check(not record.rearrest, 'a blocked path does not spend the attempt')
  blocked = false
  ply.bgn_last_kill, ply.health = w.now - 59, 30
  tick()
  check(not record.rearrest, 'exactly 30 percent still waits for the kill window')
  w.now = w.now + 1
  tick()
  check(record.rearrest and arrest:CanArrest(ply), '60 seconds qualifies with a holstered firearm')
  check(ply.order == 'Опусти свою голову!', 'the offer gives an immediate order in the recipient language')
  w.bgNPC.cfg.arrest.order_text = 'Custom order'
  check(w.bgNPC.cfg.arrest.GetText(ply, 'order_text') == 'Custom order', 'server overrides take precedence')
  w.hook.Run('PlayerTick', ply)
  check(arrest:CanArrest(ply), 'holding a safe weapon preserves the attempt')
  arrest:GetTarget(ply).officers = {[officer] = true}
  check(not arrest:AddTarget(w.Entity('player'), officer), 'a second offense cannot take the processing officer')
  active = lethal
  w.hook.Run('PlayerTick', ply)
  check(ply.bgn_evaded_arrest and not arrest:CanArrest(ply), 'drawing a lethal weapon ends the attempt before the next compliance timer')
  active, ply.health = safe, 29
  tick()
  check(not arrest:CanArrest(ply), 'no third chance')
  wanted:RemoveWanted(ply)
  wanted:AddWanted(ply)
  ply.bgn_last_kill, weapons = w.now, {}
  w.Load('actor/events/sv_enemy_events.lua')
  local observer = w.Actor({'police'})
  observer.persistent_weapon = 'weapon_ar2'
  local rifle = w.Entity('weapon_ar2')
  function rifle:Remove() self.valid = false end
  function observer.body:GetActiveWeapon() return rifle end
  function observer:GetBody() return self.body end
  function officer:GetBody() return self.body end
  function observer:ClearSchedule() end
  function officer:ClearSchedule() end
  function observer:IsStateLock() return false end
  function observer:StateLock() end
  function officer:StateLock() end
  function officer:GetFirstTarget() return self.target end
  observer:AddEnemy(ply)
  check(observer:HasEnemy(ply), 'the soldier is pursuing the wanted player')
  tick()
  check(arrest:CanArrest(ply), 'fresh wanted record and low health allow an immediate unarmed offer')
  -- The isolated SetState only records the state, so dispatch the real ceasefire hook here.
  w.hook.Run('BGN_SetState', officer, 'arrest')
  check(not observer:HasEnemy(ply) and rifle.valid, 'ceasefire clears hostility and preserves the rifle')
  w.hook.Run('PlayerEnteredVehicle', ply)
  check(rifle.valid, 'the soldier stays armed when pursuit resumes')
  check(not arrest:HasTarget(ply) and wanted:GetWanted(ply).rearrest, 'boarding ends the arrest and spends the attempt')
  check(observer:HasEnemy(ply) and observer:HasState('defense'), 'the existing wanted record resumes police pursuit')
  w.hook.Run('PlayerSilentDeath', ply)
  check(not wanted:HasWanted(ply) and not arrest:HasTarget(ply) and not ply.bgn_last_kill, 'silent death clears the entire attempt')
end)

bgNPC.Test.Add('combat.combine_primary_on_foot', function(check)
  local w = World()
  local officer = w.Actor({'police'})
  local npc = officer:GetNPC()
  officer.persistent_weapon = 'weapon_ar2'
  function officer:IsNPC() return true end
  function officer:GetType() return 'special_forces' end
  function npc:GetWeapon() return NULL end
  function npc:GetActiveWeapon() return self.active end
  function npc:Give(class)
    if class == 'missing_rifle' then return NULL end
    self.active = w.Entity(class)
    return self.active
  end
  w.bgNPC.Util.GetCVar = w.GetConVar
  w.list = {GetForEdit = function() return {} end}
  w.values.bgn_disable_weapon_special_forces = 1
  officer:PrepareWeapon()
  check(not npc.active, 'explicit weapon disable wins')
  w.values.bgn_disable_weapon_special_forces = 0
  officer.car = w.Entity('vehicle')
  officer:PrepareWeapon()
  check(not npc.active, 'seated crew do not receive a rifle')
  officer.car = nil
  officer.class = 'npc_combine_s'
  officer.persistent_weapon = false
  officer:PrepareWeapon()
  check(not npc.active, 'class alone does not force a weapon')
  officer.persistent_weapon = 'weapon_smg1'
  w.hook.Add('BGN_PreGiveWeapon', 'block', function(_, _, class) return class == 'weapon_shotgun' end)
  officer.weapon = 'weapon_shotgun'
  officer:PrepareWeapon()
  check(not npc.active and officer.weapon == 'weapon_shotgun', 'a veto prevents fallback')
  w.hook.Remove('BGN_PreGiveWeapon', 'block')
  officer.weapon = nil
  officer:PrepareWeapon()
  check(npc.active and npc.active:GetClass() == 'weapon_smg1', 'empty loadout gets a rifle on foot')

  npc.active = nil
  officer.weapon = 'missing_rifle'
  officer:PrepareWeapon()
  check(npc.active and npc.active:GetClass() == 'weapon_smg1' and officer:GetActorWeapon() == 'weapon_smg1',
    'failed issuance assigns the fallback for subsequent arrests')
  officer.weapon = 'weapon_shotgun'
  local suspect = w.Entity('player')
  function officer:GetFirstTarget() return suspect end
  officer:SetState('arrest')
  officer:PrepareWeapon('weapon_stunstick', true)
  check(npc.active:GetClass() == 'weapon_shotgun', 'arrest switches to the configured firearm')
end)

bgNPC.Test.Add('combat.combine_keeps_weapon_when_ceasefire_clears_last_enemy', function(check)
  local w = World()
  w.Load('actor/events/sv_enemy_events.lua')
  local officer, ply = w.Actor({'police'}), w.Entity('player')
  officer.persistent_weapon = 'weapon_ar2'
  local weapon = w.Entity('weapon_ar2')
  function weapon:Remove() self.valid = false end
  function officer.body:GetActiveWeapon() return weapon end
  officer:AddEnemy(ply)
  officer:RemoveEnemy(ply)
  check(weapon.valid and officer:HasNoEnemies(), 'Combine soldiers keep their weapon when the last enemy is cleared')
  check(not w.bgNPC.Combat.CanPoliceUseStunstick(officer, ply), 'Combine soldiers use their primary weapon during arrests')
end)

bgNPC.Test.Add('teams.ramming_police_on_foot_keeps_the_driver_allied', function(check)
  local w = World()
  local driver, police = w.Actor({'residents'}), w.Actor({'residents', 'police'})
  local car = w.Car(driver)
  for now = 100, 103 do
    w.now = now
    w.hook.Run('EntityTakeDamage', police.npc, w.Damage(car, DMG_VEHICLE, car))
  end

  check(driver:HasTeam('residents') and not driver:HasTeam('offenders') and police:HasNoEnemies(), 'repeated vehicle ramming of an officer never makes the driver hostile')
end)

bgNPC.Test.Add('teams.traffic_witness_enforces_friendly_impact_locally', function(check)
  local w = World()
  local driver, victim, witness = w.Actor({'residents'}), w.Actor({'residents'}), w.Actor({'residents'})
  local officer, hidden = w.Actor({'residents', 'police'}), w.Actor({'residents', 'police'})
  w.bgNPC.Vision.HasLineOfSight = function(observer) return observer ~= hidden.npc end
  local car = w.Car(driver)
  local blocked = w.hook.Run('EntityTakeDamage', victim.npc, w.Damage(car, DMG_VEHICLE, car))
  check(blocked == true and victim:HasNoEnemies(), 'team protection still prevents damage and retaliation')
  check(officer:HasEnemy(driver.npc) and officer.traffic_offenders[driver.npc], 'the officer can pursue an allied driver after witnessing the impact')
  check(hidden:HasNoEnemies() and witness:HasNoEnemies(), 'obstructed officers and civilian witnesses stay out of the incident')
  check(driver:HasTeam('residents') and not w.modules.wanted:HasWanted(driver.npc), 'the pursuit remains local to the officer')
end)

bgNPC.Test.Add('teams.traffic_witness_spares_medics', function(check)
  local w = World()
  local medic = w.Actor({'residents', 'medics'})
  local victim = w.Actor({'residents'})
  local officer = w.Actor({'residents', 'police'})
  local ambulance = w.Car(medic)
  w.hook.Run('EntityTakeDamage', victim.npc, w.Damage(ambulance, DMG_VEHICLE, ambulance))
  check(officer:HasTeam(medic.npc), 'an ambulance impact keeps the medic allied')
  check(officer:HasNoEnemies() and officer.state == 'idle', 'the patrol does not pursue the medic')
end)

bgNPC.Test.Add('teams.friendly_police_hits_do_not_execute_a_seated_citizen', function(check)
  local w = World()
  w.values.bgn_team_damage, w.values.bgn_police_car_kill_time = 1, 30
  w.Load('actor/components/sh_vehicle.lua')
  local citizen, police = w.Actor({'residents'}), w.Actor({'residents', 'police'})
  citizen.vehicle_body = {
    health = 100,
    police_hit_since = 0,
    police_hit_last = w.now
  }

  function citizen:Health()
    return self.vehicle_body.health
  end

  function citizen.npc:SetHealth(value)
    self.health = value
  end

  citizen:TakeVehicleDamage(1, police.npc, police.npc)
  check(citizen:Health() == 99 and citizen.state == 'idle' and citizen:HasNoEnemies(), 'allowed friendly health damage never activates the police driver-execution timer')
end)

bgNPC.Test.Add('teams.police_dismount_near_rooftop_enemy', function(check)
  local w = World()
  w.Load('actor/components/sh_vehicle.lua')
  local officer = w.Actor({'police'})
  local car = w.Car(officer)
  officer.vehicle = {
    IsValid = function() return true end,
    GetVehicle = function() return car end
  }
  local enemy = w.Entity('npc')
  officer.enemies = {enemy}
  enemy.pos = Vector(801, 0, 1000)
  check(not officer:ShouldExitVehicle(), 'police remain seated outside horizontal dismount range')
  enemy.pos = Vector(800, 0, 1000)
  check(officer:ShouldExitVehicle(), 'police dismount within horizontal range of a rooftop enemy')
end)

bgNPC.Test.Add('teams.glide_shell_cannot_damage_its_own_vehicle_or_crew', function(check)
  local w = World()
  w.Load('actor/components/sh_vehicle.lua')
  w.Load('modules/dv/sv_car_damage_reaction.lua')
  local crew = w.Actor({'police'})
  local tank = w.Car(crew)
  local enemy = w.Entity('player')
  local shell = w.Entity('glide_projectile')
  function shell:GetOwner()
    return tank
  end

  function crew:Health()
    return self.vehicle_body.health
  end

  function crew.npc:SetHealth(hp)
    self.health = hp
  end

  function crew:ExitVehicle()
  end

  crew.vehicle_body = {
    health = 100
  }

  w.bgNPC.DVCars = {
    {
      GetVehicle = function() return tank end,
      GetPassengers = function() return {crew} end
    }
  }

  local blocked = w.hook.Run('EntityTakeDamage', tank, w.Damage(crew.npc, DMG_BLAST, shell))
  check(blocked == true and crew:Health() == 100, 'an own shell cannot damage the hull or be forwarded to the crew')
  crew:TakeVehicleDamage(10, crew.npc, shell)
  check(crew:Health() == 100, 'a direct splash hit also protects the seated crew')
  function shell:GetOwner()
    return enemy
  end

  crew:TakeVehicleDamage(10, enemy, shell)
  check(crew:Health() == 90, 'a shell from elsewhere still damages the crew')
  function tank:GetChassisHealth()
    return self.chassis_health
  end

  crew.data.protected_vehicle_crew = true
  tank.chassis_health = 100
  local result = w.hook.Run('EntityTakeDamage', tank, w.Damage(enemy, DMG_BULLET, enemy))
  crew:TakeVehicleDamage(10, enemy, enemy)
  check(result ~= true and crew:Health() == 90, 'an intact Rhino protects its crew without blocking hull damage')
  check(not crew:ShouldExitVehicle(), 'protected crew stays inside an intact vehicle')
  tank.chassis_health = 0
  crew:TakeVehicleDamage(10, enemy, enemy)
  check(crew:Health() == 80, 'crew can take damage after the Rhino is destroyed')
end)

bgNPC.Test.Add('teams.ordinary_kill_does_not_remove_civilian_team', function(check)
  local w = World()
  local citizen, victim = w.Actor({'residents'}), w.Actor({'residents'})
  w.hook.Run('BGN_OnKilledActor', victim, citizen.npc)
  check(citizen:HasTeam('residents') and not citizen:HasTeam('offenders') and not w.modules.wanted:HasWanted(citizen.npc), 'ordinary friendly kills keep the killer allied')
end)

bgNPC.Test.Add('teams.police_cannot_arrest_a_teammate', function(check)
  local w = World()
  local citizen, police = w.Actor({'residents'}), w.Actor({'residents', 'police'})
  check(w.modules.player_arrest:AddTarget(citizen.npc, police) == false, 'arrest registration rejects a teammate')
end)

bgNPC.Test.Add('vehicles.chassis_bullet_hits_one_occupant', function(check)
  local w = World()
  local car = w.Entity('vehicle')
  local shooter = w.Actor({'residents'})
  local far = w.Actor({'residents'}, 'npc', 80)
  local near = w.Actor({'residents'}, 'npc', 10)
  local passengers = {far, near}
  w.bgNPC.DVCars = {{
    GetVehicle = function() return car end,
    GetPassengers = function() return passengers end
  }}

  for _, actor in ipairs(passengers) do
    actor.car = car
    actor.damage = 0
    function actor:HasProtectedVehicle() return false end
    function actor:TakeVehicleDamage(amount)
      self.damage = self.damage + amount
    end
  end

  w.Load('modules/dv/sv_car_damage_reaction.lua')
  w.hook.Run('EntityTakeDamage', car, w.Damage(shooter.npc, DMG_BULLET))
  check(near.damage == 10 and far.damage == 0, 'only the nearest occupant takes the bullet')
  w.hook.Run('EntityTakeDamage', car, w.Damage(shooter.npc, DMG_BLAST))
  check(near.damage == 20 and far.damage == 10, 'a blast still affects both occupants')
end)

bgNPC.Test.Add('teams.vehicle_collisions_keep_the_driver_allied', function(check)
  local w = World()
  local driver, police = w.Actor({'residents'}), w.Actor({'residents', 'police'})
  local car, police_car = w.Car(driver), w.Entity('vehicle')
  local provider = {
    GetVehicle = function() return police_car end,
    GetPassengers = function() return {police} end
  }

  w.bgNPC.DVCars = {provider}
  police.car = police_car
  function police:HasProtectedVehicle()
    return false
  end

  function police:TakeVehicleDamage()
  end

  function police:ExitVehicle()
  end

  w.Load('modules/dv/sv_car_damage_reaction.lua')
  w.hook.Run('EntityTakeDamage', police_car, w.Damage(driver.npc, DMG_BULLET))
  check(driver:HasTeam('residents') and not w.modules.wanted:HasWanted(driver.npc), 'shooting the car keeps the driver allied')
  for now = 100, 103 do
    w.now = now
    w.hook.Run('EntityTakeDamage', police_car, w.Damage(car, DMG_CRUSH, car))
  end

  check(driver:HasTeam('residents') and not driver:HasTeam('offenders'), 'repeated ramming of a police car keeps the driver allied')
  local pedestrian = w.Actor({'residents'})
  local other_driver = w.Actor({'residents'})
  local other_car = w.Car(other_driver)
  w.hook.Run('EntityTakeDamage', pedestrian.npc, w.Damage(other_car, DMG_VEHICLE, other_car))
  check(other_driver:HasTeam('residents') and not other_driver:HasTeam('offenders'), 'running over a civilian keeps the driver allied')
end)

bgNPC.Test.Add('combat.auto_selected_replacement', function(check)
  local w = World()
  local officer = w.Actor({'police'})
  local npc = officer:GetNPC()
  function officer:IsNPC() return true end
  function officer:GetType() return 'police' end
  function npc:GetWeapon() return NULL end
  function npc:GetActiveWeapon() return self.active end
  local original, replacement = w.Entity('weapon_pistol'), w.Entity('tfa_test')
  function original:Remove() self.valid = false end
  function npc:Give() self.active = original return original end
  function npc:GetWeapons() return {original, replacement} end
  w.bgNPC.Util.GetCVar = function() end
  local selections = 0
  w.hook.Add('BGN_PostSelectWeapon', 'replace', function(_, ent, class)
    selections = selections + 1
    replacement.bgn_replaces = class
    ent.active = replacement
  end)
  w.bgNPC.Combat.EquipActor(officer, 'weapon_pistol', true)
  w.bgNPC.Combat.EquipActor(officer, 'weapon_pistol', true)
  check(selections == 1 and not original.valid and npc.active == replacement, 'implicit equip runs once and cleanup retains the replacement')

  w.hook.Remove('BGN_PostSelectWeapon', 'replace')
  local rifle = w.Entity('weapon_ar2')
  function npc:GetWeapon() return rifle end
  function npc:SelectWeapon() end
  function npc:GetWeapons() return {rifle, replacement} end
  function replacement:Remove() self.valid = false end
  w.bgNPC.Combat.EquipActor(officer, 'weapon_ar2', true)
  check(replacement.valid and npc.active == replacement, 'failed engine selection keeps the previous weapon')
end)
