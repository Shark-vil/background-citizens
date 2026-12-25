hook.Add('BGN_StealFinish', 'BGN_nMoney2_StealMoney', function(actor, target, success)
  if not success then return end
  local moneyCount = tonumber(target:GetNWString('WalletMoney', '0'))
  if not moneyCount or moneyCount <= 0 then return end
  local moneySteal = math.random(10, 100)
  if moneyCount < moneySteal then moneySteal = moneyCount end
  target:SetNWString('WalletMoney', tostring(moneyCount - moneySteal))
  local npc = actor:GetNPC()
  npc.bgn_nMoney2Steal = (npc.bgn_nMoney2Steal or 0) + moneySteal
end)

hook.Add('BGN_PreReactionTakeDamage', 'BGN_nMoney2_DropStealMoney', function(attacker, target)
  local loot = target.bgn_seated_loot or target
  if not loot.bgn_is_stealer then return end
  if attacker:IsNPC() or attacker:IsNextBot() then
    local actor = bgNPC.Actors.Get(attacker)
    if actor == nil or not actor:HasTeam('police') then return end
  elseif not attacker:IsPlayer() then
    return
  end

  local moneySteal = loot.bgn_nMoney2Steal or 0
  if moneySteal ~= 0 then
    local dropped_ent = ents.Create('ent_money')
    if not IsValid(dropped_ent) then return end
    dropped_ent:SetPos(target:GetPos() + target:GetUp() * 10 + target:GetForward() * 20)
    dropped_ent:Spawn()
    dropped_ent:SetNWString('DroppedMoneyAmount', tostring(moneySteal))
    loot.bgn_nMoney2Steal = 0
  end
end)
