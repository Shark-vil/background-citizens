local Combat, Actors = bgNPC.Combat, bgNPC.Actors
local suspects = setmetatable({}, {
  __mode = "k"
})

-- Rebuild the lookup on reload without discarding officers' gameplay memory.
for _, officer in ipairs(Actors.GetAll() or {}) do
  for suspect in pairs(officer.police_harm or {}) do
    suspects[suspect] = true
  end
end

local RANGED_DIST_SQR = 500 ^ 2
-- Witness-local memory: one entry per suspect, one count per distinct allied actor.
-- Never with an enemy that has hit anyone from farther than 500 units: a stunstick does not reach a shooter.
function Combat.CanPoliceUseStunstick(officer, suspect)
  if officer.persistent_weapon then return false end
  if not IsValid(suspect) then return false end
  if bgNPC.Modes.IsAggressive() and suspect:IsPlayer() then return false end
  for _, enemy in ipairs(officer.enemies or {}) do
    if IsValid(enemy) and enemy.bgn_ranged_attack then return false end
  end

  if suspect.bgn_evaded_arrest or suspect.bgn_ranged_attack then return false end
  if bgNPC.Modules.Get('wanted'):HasWanted(suspect) or suspect.bgn_has_killed or bgNPC.Statistics.GetSum(suspect) > 0 then return false end
  local harm = officer.police_harm and officer.police_harm[suspect]
  return not harm or (not harm.armed and not harm.critical and harm.count <= 5)
end

local function PoliceThreatRecord(officer, suspect)
  suspects[suspect] = true
  officer.police_harm = officer.police_harm or {}
  local record = officer.police_harm[suspect]
  if not record then
    record = {victims = {}, count = 0, critical = false}
    officer.police_harm[suspect] = record
  end
  return record
end

-- Perception justifies a firearm for the witnessing officer without recording damage or wanted status.
function Combat.RememberPoliceArmedThreat(officer, suspect)
  if not officer:HasTeam('police') or not officer:HasEnemy(suspect) then return end
  local record = PoliceThreatRecord(officer, suspect)
  record.armed = true
end

function Combat.ResetPoliceThreat(suspect)
  if suspect == nil then return end
  -- A synthetic death can refer to a DV visual already removed by its provider.
  if IsValid(suspect) then
    suspect.bgn_evaded_arrest = nil
    suspect.bgn_traffic_hit = nil
    suspect.bgn_has_killed, suspect.bgn_last_attack, suspect.bgn_wanted_module_impunity, suspect.bgn_ranged_attack = nil, nil, nil, nil
  end
  local remembered = suspects[suspect]
  suspects[suspect] = nil
  bgNPC.Statistics.Reset(suspect)
  if not remembered then return end
  for _, officer in ipairs(Actors.GetAll()) do
    if officer.police_harm then officer.police_harm[suspect] = nil end
  end
end

local function WitnessedHarm(victim, attacker, amount, fallen)
  if amount <= 0 or not IsValid(victim) then return end
  local allied = Actors.Get(victim) or victim.BGN_ACTOR_OBJECT
  if fallen then allied = fallen.actor end
  local suspect = Combat.ResolveVehicleAttacker(attacker)
  if not allied or not IsValid(suspect) or suspect == victim or not Combat.IsAttacker(suspect) then return end
  if bgNPC.Util.IsLivingEntity(victim) and Combat.IsCrossfire(Actors.Get(suspect), allied) then return end
  for _, officer in ipairs(Actors.GetInRadius(victim:GetPos(), 2500)) do
    if officer:IsAlive() and officer:HasTeam('police') and officer:HasTeam(allied) and not officer:HasTeam(suspect) and not Combat.IsAttackingEnemy(officer, victim, suspect) then
      local npc = officer:GetNPC()
      if npc == victim or Combat.CanWitness(officer, suspect) then
        local harm = PoliceThreatRecord(officer, suspect)
        if not harm.victims[allied.uid] then
          harm.victims[allied.uid] = true
          harm.count = harm.count + 1
        end

        local max_health = fallen and victim:GetMaxHealth() or allied:GetMaxHealth()
        if (fallen and fallen.fatal) or (max_health > 0 and victim:Health() <= max_health * .3) then harm.critical = true end
      end
    end
  end
end

-- any victim counts: a shooter is remembered until its threat is reset (Combat.ResetPoliceThreat)
local function MarkRangedAttack(victim, attacker)
  local suspect = Combat.ResolveVehicleAttacker(attacker)
  if not IsValid(victim) or not IsValid(suspect) or suspect == victim or not Combat.IsAttacker(suspect) then return end
  local allied = Actors.Get(victim) or victim.BGN_ACTOR_OBJECT
  if allied and allied:HasTeam(suspect) then return end
  if suspect:GetPos():DistToSqr(victim:GetPos()) <= RANGED_DIST_SQR then return end
  suspect.bgn_ranged_attack, suspects[suspect] = true, true
end

Combat.MarkRangedAttack = MarkRangedAttack
-- A ragdoll has no registered actor. Only confirmed Artagdoll hits carry its identity.
hook.Add('BGN_ConfirmedDamage', 'BGN_PoliceFallenHarm', function(attacker, victim, amount, fallen)
  if not fallen then return end
  WitnessedHarm(victim, attacker, amount, fallen)
  MarkRangedAttack(victim, attacker)
end)

hook.Add('PostEntityTakeDamage', 'BGN_PoliceWitnessedHarm', function(victim, dmg, took)
  if not took then return end
  local attacker = Combat.ResolveVehicleAttacker(dmg:GetAttacker(), dmg:GetInflictor())
  WitnessedHarm(victim, attacker, dmg:GetDamage())
  if victim:IsPlayer() or victim:IsNPC() or victim:IsNextBot() then MarkRangedAttack(victim, attacker) end
end)

hook.Add('BGN_PostVehicleDamage', 'BGN_PoliceWitnessedHarm', function(actor, attacker, amount)
  WitnessedHarm(actor:GetNPC(), attacker, amount)
  if amount > 0 then MarkRangedAttack(actor:GetNPC(), attacker) end
end)

hook.Add('PlayerDeath', 'BGN_PoliceThreatReset', Combat.ResetPoliceThreat)
hook.Add('PlayerSilentDeath', 'BGN_PoliceThreatReset', Combat.ResetPoliceThreat)
hook.Add('OnNPCKilled', 'BGN_PoliceThreatReset', Combat.ResetPoliceThreat)
hook.Add('EntityRemoved', 'BGN_PoliceThreatReset', function(ent) if suspects[ent] or ent.bgn_has_killed or ent.bgn_last_attack or bgNPC.Statistics.GetSum(ent) > 0 then Combat.ResetPoliceThreat(ent) end end)
hook.Add('BGN_RemoveWantedTarget', 'BGN_PoliceThreatReset', Combat.ResetPoliceThreat)
hook.Add('BGN_ActorEntityChanged', 'BGN_PoliceThreatRebind', function(_, old, npc)
  if IsValid(old) then npc.bgn_evaded_arrest = old.bgn_evaded_arrest end
  if suspects[old] then suspects[npc], suspects[old] = true, nil end
  for _, officer in ipairs(Actors.GetAll()) do
    local memory = officer.police_harm
    if memory and memory[old] then memory[npc], memory[old] = memory[old], nil end
  end
end)

hook.Add('BGN_ResetAllKillingStatistic', 'BGN_PoliceThreatCleanup', function()
  suspects = setmetatable({}, {
    __mode = 'k'
  })

  for _, officer in ipairs(Actors.GetAll()) do
    officer.police_harm = nil
  end

  for _, ent in ipairs(ents.GetAll()) do
    ent.bgn_evaded_arrest = nil
    ent.bgn_has_killed, ent.bgn_last_attack, ent.bgn_ranged_attack = nil, nil, nil
  end
end)
