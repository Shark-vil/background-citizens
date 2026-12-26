local weapon_ignore = {'gmod_camera', 'weapon_fists', 'weapon_medkit', 'gmod_tool', 'hands_obs', 'hand', 'hands', 'blank', 'weaponholster', 'weapon_physgun', 'weapon_physcannon',}
hook.Add('BGN_StealFinish', 'BGN_Sandbox_StealMoney', function(actor, target, success)
  if not success then return end
  if engine.ActiveGamemode() ~= 'sandbox' then return end
  local npc = actor:GetNPC()
  if not IsValid(npc) or npc.bgn_weaponStealData or actor.vehicle_body then return end
  -- A NextBot only exposes its active weapon, which theft must leave equipped.
  if not target.GetWeapons then return end
  local stealWeapon
  local activeWeapon = target:GetActiveWeapon()
  for _, weapon in ipairs(target:GetWeapons()) do
    if activeWeapon ~= weapon and not bgNPC.Table.HasValue(weapon_ignore, weapon:GetClass()) then
      stealWeapon = weapon
      break
    end
  end

  if not stealWeapon then return end
  local weapon_class = stealWeapon:GetClass()
  npc.bgn_weaponStealData = {
    class = weapon_class,
    clip1 = stealWeapon:Clip1(),
    clip2 = stealWeapon:Clip2()
  }

  if target:IsPlayer() then
    target:StripWeapon(weapon_class)
  elseif IsValid(stealWeapon) and target:IsNPC() then
    stealWeapon:Remove()
  end
end)

hook.Add('BGN_PreReactionTakeDamage', 'BGN_Sandbox_DropStealMoney', function(attacker, target)
  if engine.ActiveGamemode() ~= 'sandbox' then return end
  local loot = target.bgn_seated_loot or target
  if not loot.bgn_is_stealer then return end
  if attacker:IsNPC() or attacker:IsNextBot() then
    local actor = bgNPC.Actors.Get(attacker)
    if actor == nil or not actor:HasTeam('police') then return end
  elseif not attacker:IsPlayer() then
    return
  end

  local weaponStealData = loot.bgn_weaponStealData
  if weaponStealData then
    local weapon = ents.Create(weaponStealData.class)
    if not IsValid(weapon) then return end
    weapon:SetPos(target:GetPos() + target:GetUp() * 10 + target:GetForward() * 20)
    -- Spawn initializes the default magazines. Restore the stolen rounds afterwards.
    weapon:Spawn()
    if not IsValid(weapon) then return end
    weapon:SetClip1(weaponStealData.clip1)
    weapon:SetClip2(weaponStealData.clip2)
    loot.bgn_weaponStealData = nil
  end
end)
