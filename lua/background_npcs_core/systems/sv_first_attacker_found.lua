--
local ASSET = {}
local first_attackers = {}
local FORGET_TIME = 60
function ASSET:RecordDamage(attacker, target)
  if not bgNPC.Combat.IsAttacker(attacker) or not bgNPC.Combat.IsAttacker(target) or attacker == target or bgNPC.Combat.IsIgnored(attacker) then return end
  if not bgNPC.Util.IsLivingEntity(attacker) or not bgNPC.Util.IsLivingEntity(target) then return end
  local a, t = hook.Run('BGN_Module_FirstAttackerValidator', attacker, target)
  if IsValid(a) then attacker = a end
  if IsValid(t) then target = t end
  local attacker_actor, target_actor = bgNPC.Actors.Get(attacker), bgNPC.Actors.Get(target)
  if attacker_actor and target_actor and attacker_actor:HasTeam(target_actor) then return end
  local now = CurTime()
  for _, data in ipairs(first_attackers) do
    if (data.attacker == attacker and data.victim == target) or (data.attacker == target and data.victim == attacker) then
      data.last_damage = now
      return
    end
  end

  first_attackers[#first_attackers + 1] = {
    attacker = attacker,
    victim = target,
    last_damage = now,
    last_contact = now
  }
end

function ASSET:IsFirstAttacker(attacker, victim)
  for i = 1, #first_attackers do
    local data = first_attackers[i]
    if data and data.attacker == attacker and data.victim == victim then return true end
  end
  return false
end

function ASSET:ClearDeath()
  local now = CurTime()
  for i = #first_attackers, 1, -1 do
    local data = first_attackers[i]
    if not bgNPC.Util.IsLivingEntity(data.attacker) or not bgNPC.Util.IsLivingEntity(data.victim) then
      table.remove(first_attackers, i)
    else
      if bgNPC.Vision.HasLineOfSight(data.attacker, data.victim, 'conflict') or bgNPC.Vision.HasLineOfSight(data.victim, data.attacker, 'conflict') then data.last_contact = now end
      if now - math.max(data.last_damage, data.last_contact) >= FORGET_TIME then table.remove(first_attackers, i) end
    end
  end
end

function ASSET:RemoveAttacker(ent)
  for i = #first_attackers, 1, -1 do
    if first_attackers[i].attacker == ent or first_attackers[i].victim == ent then table.remove(first_attackers, i) end
  end
end

function ASSET:GetData()
  return first_attackers
end

-- The NPC can already be unregistered. Keep the team identity on this body
-- without registering it as a combatant or requiring a medic call.
hook.Add('CreateEntityRagdoll', 'BGN_FallenActor', function(owner, rag)
  if not owner.BGN_ACTOR_OBJECT or not GetConVar('bgn_module_artagdoll'):GetBool() then return end
  local fatal = GetConVar('ar_FatalHeadshot')
  if not owner.DMS_IsHeadshot or not fatal or not fatal:GetBool() then
    rag.bgn_fallen_actor = owner.BGN_ACTOR_OBJECT
  end
end)

-- Artagdoll applies damage inside EntityTakeDamage regardless of the engine's
-- took flag. ApplyDamage resets nextBleedTick, while bleeding advances it
-- before death. A lethal hit destroys the controller before the post hook.
local function FallenVictim(rag, damage)
  local actor = rag.bgn_fallen_actor
  if not actor or not DMS_Health or not DMS_Health.Active then return end
  local health = DMS_Health.Active[rag]
  if not health then return end
  if health.dead then
    rag.bgn_fallen_actor = nil
    if health.currentHP > 0 or health.nextBleedTick ~= 0 then return end
  elseif not ActiveRagdoll or not ActiveRagdoll.Get or not ActiveRagdoll.Get(rag) then
    return
  elseif rag.DMS_IsHeadshot then
    local fatal = GetConVar('ar_FatalHeadshot')
    if not fatal or not fatal:GetBool() then return end
    rag.bgn_fallen_actor = nil
  elseif health.nextBleedTick ~= 0 then
    return
  end

  if not GetConVar('bgn_module_artagdoll'):GetBool() then return end
  -- Artagdoll ignores slow physics contacts even within the same bleed tick.
  if damage:IsDamageType(DMG_CRUSH) then
    local phys = rag:GetPhysicsObject()
    if IsValid(phys) and phys:GetVelocity():LengthSqr() < 22500 then return end
  end
  return {actor = actor, fatal = rag.bgn_fallen_actor == nil}
end

local function ConfirmDamage(target, attacker, amount, inflictor, damage, fallen)
  if amount <= 0 or (not fallen and not bgNPC.Combat.IsAttacker(target)) then return end
  attacker = bgNPC.Combat.ResolveVehicleAttacker(attacker, inflictor)
  if not bgNPC.Combat.IsAttacker(attacker) or attacker == target or bgNPC.Combat.IsIgnored(attacker) then return end
  -- PostEntityTakeDamage follows PlayerDeath. Never recreate the dead victim's arrest or hostility.
  if target:IsPlayer() and not target:Alive() then return end
  local actor = bgNPC.Actors.Get(target) or target.BGN_ACTOR_OBJECT
  if fallen then actor = fallen.actor end
  if actor and actor:HasTeam(attacker) then return end
  if not fallen and actor and actor:HasState('brawl') and actor:GetStateData().enemy == attacker then return end
  if actor and bgNPC.Util.IsLivingEntity(target) and bgNPC.Combat.IsCrossfire(bgNPC.Actors.Get(attacker), actor) then return end
  if not fallen then ASSET:RecordDamage(attacker, target) end
  if bgNPC.Modes.IsFriend() and (attacker:IsPlayer() or target:IsPlayer()) then return end
  -- Later help calls and police reports must follow the same rule as direct witnesses.
  local combat = bgNPC.Combat
  attacker.bgn_traffic_hit = not attacker:IsPlayer() and damage and combat.IsTrafficHit(target, damage) or nil
  if not attacker.bgn_traffic_hit or not combat.IsOrdinaryDriver(attacker) then
    bgNPC.Modules.Get('player_arrest'):RecordDamage(attacker, target, fallen)
  end
  if fallen then
    hook.Run('BGN_ConfirmedDamage', attacker, target, amount, fallen)
  else
    hook.Run('BGN_ConfirmedDamage', attacker, target, amount)
  end
end

hook.Add('PostEntityTakeDamage', 'BGN_FoundFirstAttacker', function(target, damage, took)
  local fallen = FallenVictim(target, damage)
  if took or fallen then
    ConfirmDamage(target, damage:GetAttacker(), damage:GetDamage(), damage:GetInflictor(), damage, fallen)
  end
end)
hook.Add('BGN_PostVehicleDamage', 'BGN_FoundFirstAttacker', function(actor, attacker, amount) ConfirmDamage(actor:GetNPC(), attacker, amount) end)
hook.Add('BGN_ActorEntityChanged', 'BGN_FirstAttackerRebind', function(_, old, ent)
  ent.bgn_wanted_module_impunity, old.bgn_wanted_module_impunity = old.bgn_wanted_module_impunity, nil
  for _, data in ipairs(first_attackers) do
    if data.attacker == old then data.attacker = ent end
    if data.victim == old then data.victim = ent end
  end
end)

hook.Add('PostCleanupMap', 'BGN_FirstAttackerModule_ClearAttackersList', function() first_attackers = {} end)
for _, event in ipairs({'PlayerDeath', 'PlayerSilentDeath', 'OnNPCKilled', 'EntityRemoved', 'BGN_PlayerArrest', 'BGN_RemoveWantedTarget'}) do
  hook.Add(event, 'BGN_FirstAttackerReset', function(ent) ASSET:RemoveAttacker(ent) end)
end

timer.Create('BGN_ModuleTimer_FirstAttacker', 1, 0, function() ASSET:ClearDeath() end)
list.Set('BGN_Modules', 'first_attacker', ASSET)
