local EntityRemovedLock = false
-- Only bridge the damage/removal sequence for bases without OnNPCKilled.
local REMOVAL_CREDIT_WINDOW = 1
--
local none_name = 'Gabe Newell'
local function GetEntityName(ent)
  if not IsValid(ent) or not isfunction(ent.GetName) then return none_name end
  local name = ent:GetName()
  local actor = bgNPC.Actors.Get(ent)
  if actor then
    name = actor:GetName()
  elseif name == '' and isfunction(ent.GetClass) then
    name = ent:GetClass()
  end

  if not name or name == '' then name = none_name end
  return name
end

local function GetEntityInflictorName(ent)
  local class
  if IsValid(ent) and isfunction(ent.GetActiveWeapon) then
    local weapon = ent:GetActiveWeapon()
    if IsValid(weapon) and isfunction(weapon.IsWeapon) and weapon:IsWeapon() and isfunction(weapon.GetClass) then class = weapon:GetClass() end
  end

  if not class and IsValid(ent) and isfunction(ent.GetClass) then class = ent:GetClass() end
  if not class or class == '' then class = none_name end
  return class
end

-- Retire the old unordered listener on reload. Seated deaths must stay seated for every listener.
hook.Remove('BGN_OnKilledActor', 'BGN_ActorRemoveFromData')
local function ForgetVictim(npc)
  local actors = bgNPC.Actors.GetAll()
  for i = #actors, 1, -1 do
    local observer = actors[i]
    if observer:HasEnemy(npc) then observer:RemoveEnemy(npc) end
  end
end

local function Call_BGN_OnKilledActor(actor, attacker)
  actor.OnNPCKilled = true
  if IsValid(attacker) then actor.assisted_law = bgNPC.Combat.RecordAssistance(actor, attacker) end
  local provider = actor.vehicle or actor.last_vehicle
  if provider and provider.lastDriverUID == actor.uid then provider.driverDiedAt = CurTime() end
  bgNPC.Util.Log(tostring(attacker) .. ' killed ' .. actor:GetName(), 'OnNPCKilled')
  if IsValid(attacker) then bgNPC.Statistics.AddKill(attacker, actor) end
  hook.Run('BGN_OnKilledActor', actor, attacker or NULL)
  actor:RemoveActor()
end

hook.Add('PlayerDeath', 'BGN_OnPlayerDeath', function(victim, inflictor, attacker)
  attacker = bgNPC.Combat.ResolveVehicleAttacker(attacker, inflictor)
  if not attacker then return end
  local actor = bgNPC.Actors.Get(attacker)
  if not actor then return end
  local killed_data = {
    attacker = GetEntityName(attacker),
    team = -1,
    inflictor = GetEntityInflictorName(inflictor),
    victim = GetEntityName(victim),
    victimTeam = victim:Team(),
  }

  bgNPC.Net.Send('bgn_base_on_npc_killed_player', nil, killed_data)
end)

local function ProcessDeath(npc, attacker, inflictor, actor)
  attacker = bgNPC.Combat.ResolveVehicleAttacker(attacker, inflictor)
  if actor and actor.OnNPCKilled then return end
  if IsValid(attacker) and (actor or bgNPC.Actors.Get(attacker)) then
    bgNPC.Net.Send('bgn_base_on_npc_killed', nil, {
      attacker = GetEntityName(attacker),
      team = attacker:IsPlayer() and attacker:Team() or -1,
      inflictor = GetEntityInflictorName(inflictor),
      victim = GetEntityName(npc),
      victimTeam = -1,
    })
  end

  -- Both assistance and medic eligibility need the original, possibly one-sided hostility.
  if actor and not EntityRemovedLock then Call_BGN_OnKilledActor(actor, attacker) end
  ForgetVictim(npc)
end

hook.Add('OnNPCKilled', 'BGN_OnKilledActor', function(npc, attacker, inflictor)
  if not IsValid(npc) then return end
  -- IsAlive can retire an on-foot actor before the engine delivers its death.
  -- Rebind clears the old pointer, and explicit removals must never gain credit.
  local actor = bgNPC.Actors.Get(npc) or npc.BGN_ACTOR_OBJECT
  if actor and (actor:GetNPC() ~= npc or actor.removing_entity) then return end
  ProcessDeath(npc, attacker, inflictor, actor)
end)

-- A missing visual or a third-party hook return can skip the engine listener.
-- Complete the same actor transaction without broadcasting OnNPCKilled again.
function bgNPC.Actors.FinishVehicleDeath(actor, attacker)
  if actor.OnNPCKilled or actor.is_removed then return end
  local ok, err = pcall(ProcessDeath, actor:GetNPC(), attacker, attacker, actor)
  if not ok then ErrorNoHaltWithStack('[Background NPCs] Vehicle death fallback: ' .. tostring(err) .. '\n') end
end

hook.Add('EntityRemoved', 'BGN_OnKilledActorByRemoved', function(npc)
  -- The registry remover may have run first. Only a still-bound, dying body
  -- can confirm the last hit for bases that do not emit OnNPCKilled.
  if EntityRemovedLock or not IsValid(npc) or npc.bgn_arrested or npc.bgn_fade_remove then return end
  local actor = bgNPC.Actors.Get(npc) or npc.BGN_ACTOR_OBJECT
  if not actor or actor:GetNPC() ~= npc or actor.removing_entity or actor.vehicle_body or actor.OnNPCKilled then return end
  if not actor.removal_credit_until or CurTime() > actor.removal_credit_until then return end
  if npc:Health() > 0 and not (actor.body and actor.body:IsDead()) then return end
  local attacker = actor._onKilledActorLastDamageAttacker
  if not IsValid(attacker) then return end
  Call_BGN_OnKilledActor(actor, attacker)
  ForgetVictim(npc)
end)

hook.Add('EntityTakeDamage', 'BGN_OnKilledActorByRemoved', function(target, dmginfo)
  local actor = bgNPC.Actors.Get(target)
  if not actor then return end
  local attacker = bgNPC.Combat.ResolveVehicleAttacker(dmginfo:GetAttacker(), dmginfo:GetInflictor())
  if not IsValid(attacker) or attacker == target then
    actor._onKilledActorLastDamageAttacker, actor.last_damage_was_traffic = nil, nil
    return
  end
  actor.removal_credit_until = CurTime() + REMOVAL_CREDIT_WINDOW
  actor._onKilledActorLastDamageAttacker = attacker
  actor.last_damage_was_traffic = bgNPC.Combat.IsTrafficHit(target, dmginfo)
end)

hook.Add('PreCleanupMap', 'BGN_OnKilledActorLock', function(npc) EntityRemovedLock = true end)
hook.Add('PostCleanupMap', 'BGN_OnKilledActorUnlock', function(npc) EntityRemovedLock = false end)
hook.Add('BGN_OnKilledActor', 'BGN_DelayActorRespawn', function(actor)
  local data = actor:GetData()
  if data.respawn_delay ~= nil then
    local actor_type = actor:GetType()
    bgNPC.respawn_actors_delay[actor_type] = bgNPC.respawn_actors_delay[actor_type] or {
      count = 0,
      time = 0,
    }

    local count = bgNPC.respawn_actors_delay[actor_type].count
    bgNPC.respawn_actors_delay[actor_type].count = count + 1
    if bgNPC.respawn_actors_delay[actor_type].time < CurTime() then bgNPC.respawn_actors_delay[actor_type].time = CurTime() + data.respawn_delay end
  end
end)
