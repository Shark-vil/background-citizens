-- Enemy bookkeeping on deaths and when an actor has no enemies left.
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

hook.Add('PlayerDeath', 'BGN_ActorEnemyPlayerDeathRemove', function(victim)
  bgNPC.Statistics.Reset(victim)
  local actors = bgNPC.Actors.GetAll()
  for i = 1, #actors do
    local actor = actors[i]
    if actor and actor:HasEnemy(victim) then actor:RemoveEnemy(victim) end
  end
end)

hook.Add('OnNPCKilled', 'BGN_ActorEnemyNPCDeathRemove', function(victim)
  local actors = bgNPC.Actors.GetAll()
  for i = 1, #actors do
    local actor = actors[i]
    if actor and actor:HasEnemy(victim) then actor:RemoveEnemy(victim) end
  end
end)
