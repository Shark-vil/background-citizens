-- Isolated copy of systems/sv_medics.lua: stub actors, no live calls, timers or receivers are changed.
local function World()
  local w = setmetatable({}, {
    __index = _G
  })

  local hooks, actors = {}, {}
  w.IsValid = function(ent) return istable(ent) and ent.valid == true end
  w.GetConVar = function()
    return {
      GetBool = function() return w.enabled end,
      GetInt = function() return 0 end,
      GetFloat = function() return 0 end
    }
  end

  w.hook = {
    Add = function(event, id, fn) hooks[event .. ':' .. id] = fn end,
    Remove = function(event, id) hooks[event .. ':' .. id] = nil end
  }

  w.hooks = hooks
  w.timer = {
    Create = function(_, _, _, fn) w.dispatch = fn end
  }

  w.Actor = function(teams)
    local actor = {
      teams = teams,
      enemies = {},
      fighting = false,
      npc = {
        valid = true
      }
    }

    function actor.npc:GetPos()
      return Vector()
    end

    function actor.npc:GetModel()
      return 'models/test.mdl'
    end

    function actor.npc:GetSkin()
      return 0
    end

    function actor:GetNPC()
      return self.npc
    end

    function actor:GetType()
      return 'test'
    end

    function actor:InVehicle()
      return false
    end

    function actor:IsAlive()
      return true
    end

    function actor:HasTeam(value)
      if isstring(value) then return self.teams[value] == true end
      for team in pairs(self.teams) do
        if value.teams[team] then return true end
      end
      return false
    end

    function actor:HasEnemy(ent)
      return self.enemies[ent] == true
    end

    actors[#actors + 1] = actor
    return actor
  end

  w.bgNPC = {
    Util = {CanSeeEntity = function(_, target) return not target.hidden end},
    cfg = {spawn_danger_groups = bgNPC.cfg.spawn_danger_groups, spawn_danger_teams = {}},
    CVars = bgNPC.CVars,
    Net = {
      Receive = function() end
    },
    Config = {
      GetActor = function() return {spawn_danger = 'medics'} end,
      IsTypeActive = function() return true end
    },
    Actors = {
      Get = function() end,
      GetAll = function() return actors end,
      GetInRadius = function(center, radius)
        local nearby = {}
        for _, actor in ipairs(actors) do
          if actor:GetNPC():GetPos():DistToSqr(center) <= radius ^ 2 then
            nearby[#nearby + 1] = actor
          end
        end
        return nearby
      end,
      GetByTeam = function(team)
        local list = {}
        for _, actor in ipairs(actors) do
          if actor:HasTeam(team) then list[#list + 1] = actor end
        end
        return list
      end
    },
    Combat = {
      IsFighting = function(ent)
        for _, actor in ipairs(actors) do
          if actor.npc == ent then return actor.fighting end
        end
        return false
      end
    },
    Vision = {
      -- every death is seen by everyone
      ActorsThatSee = function() return nil, actors end
    }
  }

  setfenv(assert(CompileFile('background_npcs_core/systems/sh_spawn_danger.lua')), w)()
  setfenv(assert(CompileFile('background_npcs_core/systems/sv_spawn_danger.lua')), w)()
  setfenv(assert(CompileFile('background_npcs_core/systems/sv_medics.lua')), w)()
  -- @return boolean a call was created for the victim
  w.Kill = function(victim)
    table.Empty(w.bgNPC.Medics.calls)
    hooks['BGN_OnKilledActor:BGN_Medics_Call'](victim, NULL)
    local calls = w.bgNPC.Medics.calls
    return calls[#calls] ~= nil and calls[#calls].npc == victim.npc
  end
  return w
end

bgNPC.Test.Add('medics.only_innocent', function(check)
  local w = World()
  local citizen = w.Actor({
    residents = true
  })

  local officer = w.Actor({
    residents = true,
    police = true
  })

  officer.fighting = true
  w.Actor({
    residents = true
  })

  check(w.Kill(citizen), 'a resident is saved')
  w = World()
  local resident = w.Actor({
    residents = true
  })

  local bandit, mate = w.Actor({
    gang_a = true
  }), w.Actor({
    gang_a = true
  })

  check(w.Kill(bandit), 'a bandit at peace with the residents is saved')
  resident.enemies[bandit.npc] = true
  check(not w.Kill(bandit), 'an enemy of a resident is not')
  resident.enemies[bandit.npc] = nil
  bandit.enemies[resident.npc] = true
  check(not w.Kill(bandit), 'nor one who took a resident for an enemy')
  bandit.enemies[resident.npc] = nil
  mate.enemies[resident.npc] = true
  check(w.Kill(bandit), 'a teammate hostile to the residents but not fighting does not count')
  mate.fighting = true
  check(not w.Kill(bandit), 'nor one whose teammate is fighting the residents')
end)

bgNPC.Test.Add('medics.automatic_spawns_share_limit', function(check)
  local w = World()
  local enabled, count, limit = true, 3, 4
  local reached_spawn_hook = false
  w.bgNPC.Table = bgNPC.Table
  w.bgNPC.Util = {IsVectorInWater = function() return false end}
  w.bgNPC.Config.GetActor = function() return {class = 'npc_citizen'} end
  w.bgNPC.Config.IsTypeActive = function() return enabled end
  w.bgNPC.Config.GetTypeLimit = function() return limit end
  w.bgNPC.Actors.Count = function() return count end
  w.bgNPC.Actors.GetNPCsByType = function() return {} end
  w.player = {GetCount = function() return 1 end}
  w.GetConVar = function() return {GetFloat = function() return 0 end} end
  w.hook.Run = function(event)
    if event == 'BGN_OnValidSpawnActor' then
      reached_spawn_hook = true
      return true
    end
  end

  w.bgNPC.IsValidSpawnArea = function() return true end
  setfenv(assert(CompileFile('background_npcs_core/spawner/sv_spawner.lua')), w)()
  local function CanReachSpawn(kind, owner)
    reached_spawn_hook = false
    w.bgNPC:SpawnActor(kind, Vector(), false, true, owner)
    return reached_spawn_hook
  end

  check(CanReachSpawn('medic'), 'the final free slot can be used')
  local pending = w.Actor({medics = true})
  w.bgNPC.Actors.GetByUid = function() return count == 4 and pending or nil end
  w.bgNPC.Medics.pending[pending] = true
  check(not CanReachSpawn('medic'), 'another dispatch in the same tick sees the pending partner')
  pending.npc.valid = false
  check(CanReachSpawn('medic'), 'removal before initialization releases the reservation')
  pending.npc.valid = true
  w.bgNPC.Medics.pending[pending] = true
  count = 4
  check(not CanReachSpawn('medic'), 'a partner or scene cannot spawn at the limit, even without NPC bodies in the list')
  check(not w.bgNPC.Medics.pending[pending], 'registration consumes the reservation')
  check(CanReachSpawn('medic', {}), 'manual spawn still goes through its existing checks')
  check(CanReachSpawn('citizen'), 'other actor types keep their existing spawn rules')
  local ragdoll = {valid = true, Remove = function(self) self.removed = true end}
  w.bgNPC.Medics.Revive({type = 'medic', pos = Vector(), ragdoll = ragdoll})
  check(not ragdoll.removed, 'refusing a revive at the limit preserves the body')
  count, limit = 0, 0
  check(not CanReachSpawn('medic'), 'zero slots disables automatic spawn')
  enabled, limit = false, 4
  check(not CanReachSpawn('medic'), 'disabled medics do not spawn through scenes')
end)

bgNPC.Test.Add('medics.artagdoll_lifetime', function(check)
  local w = World()
  local wanted, blocked, spawned = false, false, false
  local rag = {valid = true}
  local body = {health = {currentHP = 100}, controller = {valid = true}}
  local ply = {valid = true}
  function rag:GetPos() return Vector(10, 0, 0) end
  function rag:GetPhysicsObjectCount() return 2 end
  function rag:GetPhysicsObjectNum(i)
    return {valid = true, GetVelocity = function() return Vector() end}
  end
  function rag:Remove() self.valid = false end
  function ply:GetRagdollEntity() return rag end
  function ply:Alive() return spawned end
  function ply:Spawn() spawned = true end
  function ply:SetPos(pos) self.pos = pos end
  function ply:GetHull() return Vector(), Vector(16, 16, 72) end
  function ply:EmitSound() end
  w.ActiveRagdoll = {Get = function() return body end}
  w.util = {TraceHull = function() return {Hit = blocked} end}
  w.bgNPC.Modules = {Get = function() return {
    HasWanted = function() return wanted end, HasTarget = function() return false end
  } end}
  local calls = w.bgNPC.Medics.calls
  local function Death()
    w.hooks['DoPlayerDeath:BGN_Medics_Player'](ply)
    w.hooks['PlayerDeath:BGN_Medics_Player'](ply)
    return calls[1]
  end
  check(not Death(), 'disabled by default')
  w.enabled, wanted = true, true
  check(not Death(), 'capture wanted before death clears it')
  wanted = false
  local call = Death()
  body.health.dead = true
  local revive = w.bgNPC.Medics.Revive
  check(not revive(call), 'a dead ragdoll cannot be revived')
  body.health.dead, blocked = false, true
  check(not revive(call) and rag.valid, 'a blocked spawn leaves the original intact')
  blocked, spawned = false, true
  check(not revive(call) and rag.valid, 'respect an independent respawn')
  spawned = false
  check(revive(call) and spawned and ply.pos and not rag.valid, 'a stationary living player casualty can be revived')
end)

bgNPC.Test.Add('medics.artagdoll_late_discovery', function(check)
  for _, role in ipairs({'ally', 'medic'}) do
    local w = World()
    w.enabled = true
    local patient = w.Actor({police = true, residents = true})
    function patient.npc:SetShouldServerRagdoll(value) self.server = value end
    local witness = w.Actor({unrelated = true})
    local rag = {valid = true, GetPos = function() return Vector(1700, 0, 0) end}
    local body = {health = {currentHP = 30}, controller = {valid = true}}
    w.ActiveRagdoll = {Get = function() return body end}
    local requests = 0
    w.bgNPC.Actors.GetByType = function()
      requests = requests + 1
      return {}
    end
    w.bgNPC.Actors.Count = function() return 0 end
    w.bgNPC.Config.GetTypeLimit = function() return 0 end
    check(w.Kill(patient) and patient.npc.server, 'unseen patient gets a server body')
    w.hooks['CreateEntityRagdoll:BGN_Medics_Ragdoll'](patient.npc, rag)
    function witness.npc:GetPos() return Vector(1700, 10, 0) end
    w.dispatch()
    check(requests == 0, 'an unrelated bystander cannot report the casualty')
    if role == 'ally' then
      witness.teams.residents = true
    else
      function witness:GetType() return 'medic' end
    end
    function witness.npc:GetPos() return Vector() end
    w.dispatch()
    check(requests == 0, 'range follows the ragdoll, not the death position')
    function witness.npc:GetPos() return Vector(200, 0, 0) end
    rag.hidden = true
    w.dispatch()
    check(requests == 0, 'occluded patient waits')
    rag.hidden = false
    w.dispatch()
    check(requests == 1, role .. ' can report a visible patient at 1500 units')
    rag.hidden = true
    w.dispatch()
    check(requests == 2, 'a reported patient remains in the queue')
  end
end)

-- Run the real corpse and dispatch timers independently against one NPC body.
local function Casualty(cleanup)
  local w = World()
  w.enabled, w.now = true, 100
  w.CurTime = function() return w.now end
  w.timer.Create = function(_, _, _, fn) w.cleanup = fn end
  local get_cvar = w.GetConVar
  w.GetConVar = function(name)
    if name == 'bgn_corpse_cleanup' then return {GetBool = function() return cleanup end} end
    if name == 'bgn_corpse_cleanup_time' then return {GetFloat = function() return 60 end} end
    return get_cvar(name)
  end
  w.bgNPC.Util.FadeRemove = function(ent) w.faded = ent end
  setfenv(assert(CompileFile('background_npcs_core/systems/sv_corpses.lua')), w)()
  local patient = w.Actor({police = true, residents = true})
  function patient.npc:SetShouldServerRagdoll() end
  local rag = {valid = true, GetPos = function() return Vector(40, 0, 0) end}
  local body = {health = {currentHP = 54}, controller = {valid = true}}
  w.ActiveRagdoll = {Get = function() return body end}
  w.DMS_Health = {Die = function(_, ent)
    w.killed = ent
    body.health.dead = true
    body.controller.valid = false
  end}
  w.SoundManager = {ActiveSounds = {[rag] = {}}, Stop = function(_, ent) w.stopped = ent end}
  w.hooks['BGN_OnKilledActor:BGN_Corpses'](patient)
  w.Kill(patient)
  table.remove(w.bgNPC.Actors.GetAll(), 1) -- the dead officer leaves the live registry
  w.hooks['CreateEntityRagdoll:BGN_Corpses'](patient.npc, rag)
  w.hooks['CreateEntityRagdoll:BGN_Medics_Ragdoll'](patient.npc, rag)
  return w, w.bgNPC.Medics.calls[1], rag, body
end

bgNPC.Test.Add('medics.artagdoll_unseen_deadline_and_cleanup', function(check)
  for _, cleanup in ipairs({true, false}) do
    local w, call, rag = Casualty(cleanup)
    w.now = 189
    w.dispatch()
    w.cleanup()
    check(not w.faded and not w.killed and not call.closed, 'cleanup waits for an unseen living patient')
    w.now = 190
    w.dispatch()
    check(call.closed and w.killed == rag and w.stopped == rag, 'timeout ends the patient and any lingering sound')
    w.cleanup()
    check((w.faded == rag) == cleanup, 'only enabled cleanup fades the expired body')
  end
  local w, call, rag, body = Casualty(true)
  body.health.dead = true
  w.now = 120
  w.dispatch()
  w.cleanup()
  check(call.closed and not w.faded and not w.killed, 'natural death preserves the cleanup delay')
  w.now = 161
  w.cleanup()
  check(w.faded == rag, 'natural death also releases the correct body')
end)

bgNPC.Test.Add('medics.artagdoll_treatment_grace', function(check)
  local w, call, rag = Casualty(true)
  local medic = w.Actor({medics = true, residents = true})
  local data = {call = call, revive_end = 194}
  function medic:HasState(state) return state == 'medic_revive' end
  function medic:GetStateData() return data end
  function medic:EqualStateGroup() return false end
  call.undiscovered = nil
  call.medic, medic.medic_call = medic, call
  w.now = 190
  w.dispatch()
  check(not call.closed and not w.killed, 'a treatment begun at 88 seconds may finish')
  w.now = 195
  w.dispatch()
  check(call.closed and not medic.medic_call and w.killed == rag, 'a stalled treatment cannot keep the patient alive')
end)

bgNPC.Test.Add('medics.artagdoll_deadline_fallback', function(check)
  local w, call, rag, body = Casualty(true)
  function w.DMS_Health:Die() error('interrupted death') end
  function body:Destroy() self.controller.valid = false end
  w.ErrorNoHalt = function(message) w.failure = message end
  w.now = 191
  w.dispatch()
  w.cleanup()
  check(w.failure and not body.controller.valid and w.stopped == rag, 'report failed death and stop the active controller and sound')
  check(call.closed and w.faded == rag, 'an addon failure cannot block cleanup')
end)

bgNPC.Test.Add('medics.artagdoll_temporary_route_exclusion', function(check)
  local w, call = Casualty(true)
  local medic = w.Actor({medics = true, residents = true})
  function medic:GetPos() return self.npc:GetPos() end
  function medic:EqualStateGroup() return false end
  function medic:HasState() return false end
  w.bgNPC.Actors.GetByType = function() return {medic} end
  w.bgNPC.Actors.Count = function() return 1 end
  w.bgNPC.Config.GetTypeLimit = function() return 1 end
  w.dispatch()
  check(call.medic == medic, 'a nearby medic takes the call')
  w.now = 140
  w.bgNPC.Medics.ReleaseResponder(medic, true)
  w.dispatch()
  check(not call.medic, 'a timed-out responder yields to other crews')
  w.now = 150
  w.dispatch()
  check(call.medic == medic, 'the same responder can retry after ten seconds')
end)

bgNPC.Test.Add('medics.artagdoll_npc_verdict', function(check)
  local w = World()
  local victim = w.Actor({residents = true})
  w.Actor({residents = true})
  victim.npc.bgn_last_damage_point_blank = true
  function victim.npc:SetShouldServerRagdoll() end
  local calls = w.bgNPC.Medics.calls
  check(w.Kill(victim) and calls[1].hopeless, 'ordinary point-blank deaths keep their verdict')

  local body = {health = {currentHP = 100}, controller = {valid = true}}
  local rag = {valid = true, GetPos = function() return Vector(10, 0, 0) end}
  w.enabled = true
  w.ActiveRagdoll = {Get = function() return body end}
  check(w.Kill(victim) and not calls[1].hopeless, 'the ordinary verdict does not apply to Artagdoll')
  w.hooks['CreateEntityRagdoll:BGN_Medics_Ragdoll'](victim.npc, rag)
  local call = calls[1]
  call.time = call.time - 1
  w.bgNPC.Actors.GetByType = function() return {} end
  w.bgNPC.Actors.Count = function() return 0 end
  w.bgNPC.Config.GetTypeLimit = function() return 0 end
  w.dispatch()
  check(not call.closed and call.pos == rag:GetPos(), 'a living ragdoll stays eligible and the call follows it')
  body.health.currentHP = 0
  w.dispatch()
  check(call.closed, 'bleeding out without a responder closes the call')
end)

bgNPC.Test.Add('medics.assigned_responder_announces_artagdoll_death', function(check)
  local w = World()
  local medic = w.Actor({medics = true})
  local rag = {valid = true, GetPos = function() return Vector(10, 0, 0) end}
  local call = {artagdoll = true, ragdoll = rag, time = CurTime(), pos = Vector(), medic = medic}
  local data = {call = call, give_up = CurTime() + 40}
  local state, verdicts = nil, 0
  w.enabled = true
  w.ActiveRagdoll = {Get = function() end}
  w.DMS_Health = {Active = {[rag] = {dead = true, currentHP = 0}}}
  w.bgNPC.cfg.replics = {medic_cannot_save = {'No pulse.'}}
  w.bgNPC.States = {Register = function(_, _, definition) state = definition end}
  setfenv(assert(CompileFile('background_npcs_core/brain/fsm/states/sv_medic_revive.lua')), w)()
  function medic:GetPos() return Vector() end
  function medic:GetStateData() return data end
  function medic:HasState() return true end
  function medic:EqualStateGroup() return false end
  function medic:StopWalk() end
  function medic:StopStaticSequence() end
  function medic:RandomState() end
  function medic:SayReplic(id) if id == 'medic_cannot_save' then verdicts = verdicts + 1 end end
  medic.medic_call = call
  table.insert(w.bgNPC.Medics.calls, call)

  w.dispatch()
  check(not call.closed and medic.medic_call == call, 'the assigned medic keeps the call after the controller is removed')
  state.update(medic)
  w.dispatch()
  state.update(medic)
  check(verdicts == 1 and call.verdict and call.closed and rag.valid, 'one verdict precedes closing the call and leaves the body intact')
end)

bgNPC.Test.Add('medics.artagdoll_waits_and_retries_blocked_revival', function(check)
  local w = World()
  local now = 100
  w.CurTime = function() return now end
  local patient, medic = w.Actor({residents = true}), w.Actor({medics = true})
  w.Actor({residents = true})
  function patient.npc:SetShouldServerRagdoll() end
  local rag = {valid = true, GetPos = function() return Vector() end, Remove = function(self) self.valid = false end}
  local body, state
  w.enabled = true
  w.ActiveRagdoll = {Get = function() return body end}
  w.bgNPC.States = {Register = function(_, _, definition) state = definition end}
  w.hook.Run = function() end
  setfenv(assert(CompileFile('background_npcs_core/brain/fsm/states/sv_medic_revive.lua')), w)()
  check(w.Kill(patient), 'the witnessed actor creates a call')
  local call = w.bgNPC.Medics.calls[1]
  w.hooks['CreateEntityRagdoll:BGN_Medics_Ragdoll'](patient.npc, rag)
  now = now + 1
  w.dispatch()
  check(not call.closed and w.bgNPC.Medics.ArtagdollStatus(call) == 'pending', 'delayed controller attachment leaves the call queued')
  body = {controller = {valid = true}, health = {currentHP = 37}}
  check(w.bgNPC.Medics.ArtagdollStatus(call) == 'alive', 'stationary patient is eligible once attached')

  call.medic, medic.medic_call = medic, call
  local data = {call = call, give_up = now + 40, revive_end = now, next_sound = now + 20}
  function medic:GetStateData() return data end
  function medic:GetPos() return Vector() end
  function medic:StopStaticSequence() end
  function medic:VoiceSay() end
  local blocked, attempts = true, 0
  function w.bgNPC:SpawnActor()
    attempts = attempts + 1
    if blocked then return end
    return {GetNPC = function() return {valid = true, SetModel = function() end, SetSkin = function() end, EmitSound = function() end} end}
  end

  state.update(medic)
  check(attempts == 9 and not call.done and rag.valid, 'blocked revival keeps the living patient and call')
  blocked, now = false, now + 1
  state.update(medic)
  check(attempts == 9, 'retry waits before testing spawn positions again')
  now = now + 1
  state.update(medic)
  check(attempts == 10 and call.done and not rag.valid, 'a successful retry completes the call and removes the treated body')
end)

bgNPC.Test.Add('medics.unreachable_call_can_change_responder', function(check)
  local w = World()
  local patient = w.Actor({residents = true})
  local first, second = w.Actor({residents = true}), w.Actor({residents = true})
  for _, medic in ipairs({first, second}) do
    function medic:EqualStateGroup() return false end
    function medic:HasState() return false end
    function medic:GetPos() return self.npc:GetPos() end
  end

  function second.npc:GetPos() return Vector(20, 0, 0) end
  w.bgNPC.Actors.GetByType = function() return {first, second} end
  check(w.Kill(patient), 'the witnessed death creates a call')
  local call = w.bgNPC.Medics.calls[1]
  w.dispatch()
  check(call.medic == first, 'nearest responder takes the call')
  w.bgNPC.Medics.ReleaseResponder(first, true)
  w.dispatch()
  check(not first.medic_call and call.medic == second and second.medic_call == call, 'dispatch hands the call to another medic after a route timeout')
end)

bgNPC.Test.Add('medics.death_before_enemy_cleanup', function(check)
  local w = World()
  local resident = w.Actor({residents = true})
  local victim = w.Actor({gang = true})
  w.Actor({gang = true}) -- allied witness
  resident.enemies[victim.npc] = true
  function resident:RemoveEnemy(ent) self.enemies[ent] = nil end
  function victim:GetName() return 'victim' end
  function victim:GetData() return {} end
  function victim:RemoveActor() self.removed = true end
  function w.bgNPC.Actors.Get(ent)
    if ent == victim.npc and not victim.removed then return victim end
  end
  w.bgNPC.Combat.ResolveVehicleAttacker = function(a) return a end
  w.bgNPC.Combat.RecordAssistance = function()
    check(resident:HasEnemy(victim.npc), 'assistance still sees hostility')
  end
  w.bgNPC.Statistics = {AddKill = function() end}
  w.bgNPC.Util.Log = function() end
  w.bgNPC.Net.Send = function() end
  function w.hook.Run(event, ...)
    if event == 'BGN_OnKilledActor' then w.hooks[event .. ':BGN_Medics_Call'](...) end
  end
  setfenv(assert(CompileFile('background_npcs_core/actor/events/sv_killed_actor.lua')), w)()
  local attacker = {valid = true, IsPlayer = function() return false end}
  w.hooks['OnNPCKilled:BGN_OnKilledActor'](victim.npc, attacker)
  check(#w.bgNPC.Medics.calls == 0, 'resident-only hostility vetoes rescue through OnNPCKilled')
  check(victim.removed and not resident:HasEnemy(victim.npc), 'death still releases the actor and hostility')
end)
