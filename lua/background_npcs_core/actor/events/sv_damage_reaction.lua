--
local Combat = bgNPC.Combat

-- Nearby officers must see the driver themselves. A wanted victim already has a separate pursuit.
function Combat.ReactToTrafficHit(driver, victim)
  if bgNPC.Modes.IsPeaceful() or Combat.IsIgnored(victim) or bgNPC.Modules.Get('wanted'):HasWanted(victim) then return end
  for _, officer in ipairs(bgNPC.Actors.GetInRadius(driver:GetPos(), 2500)) do
    local npc = officer:GetNPC()
    if npc ~= driver and npc ~= victim and officer:IsAlive() and officer:HasTeam('police') and not officer:HasEnemy(driver)
      and bgNPC.Vision.HasLineOfSight(npc, driver, 'witness', true) then
      officer:SetReaction('defense')
      if not hook.Run('BGN_PreDamageToAnotherActor', officer, driver, victim, 'defense') then
        local reaction = officer:GetLastReaction()
        if reaction ~= 'ignore' and reaction ~= 'none' then
          Combat.PursueTrafficOffender(officer, driver, reaction)
          if officer:HasEnemy(driver) then hook.Run('BGN_PostDamageToAnotherActor', officer, driver, victim, reaction) end
        end
      end
    end
  end
end

local function CanStartReaction(actor)
  -- Newly spawned pedestrians may still be waiting for their first activity.
  return actor:EqualStateGroup('calm') or (actor:HasState('none') and not actor:InVehicle())
end

-- An arrest can start before or after the witnesses react to the same hit.
-- Once the ceasefire has cleared their enemies, let the eyewitnesses cower
-- briefly without adding the suspect back or reporting a second crime.
local function FrightenWitnessesDuringArrest(killer, witnesses)
  if not bgNPC.Modules.Get('player_arrest'):IsProtected(killer) then return end
  local until_time = CurTime() + 5
  for actor, npc in pairs(witnesses) do
    if not actor:IsAlive() or actor:GetNPC() ~= npc or not actor:HasNoEnemies() then continue end
    if actor:HasState('fear') then
      actor:GetStateData().cower_until = until_time
    elseif CanStartReaction(actor) then
      actor:SetState('fear', {cower_until = until_time})
    end
  end
end

hook.Add('BGN_ConfirmedDamage', 'BGN_ActorsReactionToDamageAnotherActor', function(hit_attacker, hit_target, _, fallen)
  if hit_attacker.bgn_traffic_hit and Combat.IsOrdinaryDriver(hit_attacker) then
    Combat.ReactToTrafficHit(hit_attacker, hit_target)
    return
  end

  -- The spawner can unregister the victim before the fatal hit reaches witnesses.
  local victim = hit_target.BGN_ACTOR_OBJECT or hit_target
  local fatal = not bgNPC.Util.IsLivingEntity(hit_target)
  if fallen then victim, fatal = fallen.actor, fallen.fatal end
  local shooter = bgNPC.Actors.Get(hit_attacker)
  local from_police = shooter and shooter:HasTeam('police')
  local police_kill = fatal and from_police
  local witnesses
  if fatal and hit_attacker:IsPlayer() and GetConVar('bgn_arrest_mode'):GetBool() then witnesses = {} end
  local police_hit_unarmed = not fatal and from_police and Combat.IsUnarmedPedestrian(hit_target)
  local actors = bgNPC.Actors.GetInRadius(hit_attacker:GetPos(), 2500)
  for i = 1, #actors do
    local actor = actors[i]
    -- per witness: the swap below must not leak into the next iteration
    local attacker, target = hit_attacker, hit_target
    local npc = actor:GetNPC()
    if npc == target or npc == attacker then continue end
    local is_team_target = actor:HasTeam(victim)
    local is_team_attacker = actor:HasTeam(attacker)
    if is_team_target and is_team_attacker then continue end
    if is_team_attacker and (fatal or fallen) then continue end
    if is_team_attacker and police_hit_unarmed and actor:IsCivilian() then continue end
    if not is_team_target and not is_team_attacker and not actor:HasTeam('residents') and not actor:HasTeam('police') then continue end
    local calm = CanStartReaction(actor)
    local civilian_loss = witnesses and is_team_target and actor:IsCivilian() and not actor:HasTeam('medics') and not actor:InVehicle()
    -- A previous shot may already have frightened this witness. Only a
    -- witnessed death needs the ceasefire fallback, never a second reaction roll.
    if is_team_target and not calm and actor:HasEnemy(attacker) then
      if civilian_loss and Combat.CanWitness(actor, attacker) then witnesses[actor] = npc end
      continue
    end
    if not bgNPC.Combat.CanWitness(actor, attacker) then continue end
    if not is_team_target and is_team_attacker then
      local save_attacker = attacker
      attacker = target
      target = save_attacker
    end

    local enemy
    -- A fallen victim cannot fight back or become a witness's enemy.
    if is_team_target or fallen then
      enemy = attacker
    else
      enemy = bgNPC.Combat.ResolveEnemy(actor, target, attacker)
    end
    if not IsValid(enemy) then continue end
    if not calm and actor:HasEnemy(enemy) then continue end
    -- picked after the witness check: a planning brain plans per pick
    local reaction
    if is_team_target and police_kill and actor:HasTeam('bandits') then
      -- Losing a gang member to police triggers self-defence, even during the fight cooldown.
      actor.protect_blocked_enemy = nil
      reaction = actor:GetReactionForDamage(enemy)
    else
      reaction = actor:GetReactionForProtect(enemy)
    end
    actor:SetReaction(reaction)
    local hook_result = hook.Run('BGN_PreDamageToAnotherActor', actor, attacker, target, reaction)
    if hook_result then continue end
    reaction = actor:GetLastReaction()
    -- blocked by the fight delay (Actor:GetReactionForProtect): no enemy, busy or not, like the other callers
    if actor.protect_blocked_enemy == enemy then continue end
    if calm and (reaction == 'ignore' or reaction == 'none') then continue end
    if civilian_loss then witnesses[actor] = npc end

    -- Fear and phone calls inspect the selected enemy on entry.
    actor:AddEnemy(enemy, reaction)
    if calm and actor:HasEnemy(enemy) and CanStartReaction(actor) then
      actor:RemoveAllTargets()
      actor:SetState(reaction)
    end
    hook.Run('BGN_PostDamageToAnotherActor', actor, attacker, target, reaction)
  end

  if witnesses and next(witnesses) then
    timer.Simple(0, function() FrightenWitnessesDuringArrest(hit_attacker, witnesses) end)
  end
end)
