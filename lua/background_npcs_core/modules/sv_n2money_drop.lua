local n2_money_exists = nil
local money_model = 'models/props/cs_assault/money.mdl'
local cvar_bgn_module_n2money = GetConVar('bgn_module_n2money')
hook.Add('BGN_DropMoney', 'BGN_n2MoneyNPCDropMoney', function(_, pos, money)
  -- DarkRP already creates its own bag for this kill.
  if not cvar_bgn_module_n2money:GetBool() or engine.ActiveGamemode() == 'darkrp' then return end
  if not n2_money_exists then
    n2_money_exists = scripted_ents.GetStored('ent_money') ~= nil
    -- A model lookup can load CSS resources on the first kill, even without nMoney2.
    local clipboard = nMoneyServerSettings and nMoneyServerSettings.NO_CSS_MODE == 1
    if n2_money_exists and not clipboard and not util.IsValidModel(money_model) then
      n2_money_exists = false
      bgNPC.Util.Warning('"nMoney2" will not work without CSS content!')
    end

    if not n2_money_exists then
      hook.Remove('BGN_DropMoney', 'BGN_n2MoneyNPCDropMoney')
      return
    end
  end

  local dropped_ent = ents.Create('ent_money')
  if not IsValid(dropped_ent) then return end
  dropped_ent:SetPos(pos)
  dropped_ent:Spawn()
  dropped_ent:SetNWString('DroppedMoneyAmount', tostring(money))
  bgNPC.Util.EntityTimer(dropped_ent, 'auto_destroy', 30, 1, function(ent) if IsValid(ent) then ent:Remove() end end)
end)
