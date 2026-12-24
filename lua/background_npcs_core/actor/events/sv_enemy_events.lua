-- Player deaths and cleanup when an actor has no enemies left.
-- Respawn fires only after the teleport succeeds. Local fights end, wanted pursuits continue.
hook.Add('BGN_RespawnActor', 'BGN_ForgetLocalEnemies', function(actor)
  local wanted = bgNPC.Modules.Get('wanted')
  for i = actor:EnemiesCount(), 1, -1 do
    if not wanted:HasWanted(actor.enemies[i]) then actor:RemoveEnemy(nil, i) end
  end
end)

hook.Add('BGN_ResetEnemiesForActor', 'BGN_SetDefaultStateIfEnemiesDeath', function(actor)
  if not actor:IsAlive() or actor:HasState('arrest') then return end
  actor:FoldWeapon()
  actor:RandomState()
end)

local function ForgetPlayer(victim)
  bgNPC.Statistics.Reset(victim)
  local actors = bgNPC.Actors.GetAll()
  for i = 1, #actors do
    local actor = actors[i]
    if not actor then continue end
    -- Vehicle states restore their saved enemies when they stop, even after a respawn.
    if actor:HasState('go_to_police_car') or actor:HasState('police_car_breakin') then
      local enemies = actor:GetStateData().enemies
      if enemies then table.RemoveByValue(enemies, victim) end
    end

    if actor.enemy_damage_at then actor.enemy_damage_at[victim] = nil end
    if actor.last_attacker == victim then actor.last_attacker, actor.last_attacked_at = nil, nil end
    local body = actor:GetBody()
    if bgNPC.Table.HasValue(actor.enemies, victim) or (body and body:GetEnemy() == victim) then
      actor:RemoveEnemy(victim)
    end
  end
end

hook.Add('PlayerDeath', 'BGN_ActorEnemyPlayerDeathRemove', ForgetPlayer)
hook.Add('PlayerSilentDeath', 'BGN_ActorEnemyPlayerDeathRemove', ForgetPlayer)
