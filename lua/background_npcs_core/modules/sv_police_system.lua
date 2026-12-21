-- Police System Integration
-- https://steamcommunity.com/sharedfiles/filedetails/?id=2849384648
local function MakeFakePlayer(position)
  local fakePlayer = ents.Create('bgn_fakeplayer')
  if not IsValid(fakePlayer) then return end
  fakePlayer.PrintName = 'Police'
  fakePlayer:SetPos(position)
  fakePlayer:Spawn()
  fakePlayer:SetHealth(100)
  fakePlayer:SetNWBool('PoliceOn', true)
  return fakePlayer
end

hook.Add('BGN_PlayerArrestStop', 'BGN_PoliceSystemIntegration_Animation', function(actor, state, data)
  if not GetConVar('bgn_enable_police_system_support'):GetBool() then return end
  local npc = actor:GetNPC()
  if not data.ps_arrest_target_pos or not IsValid(npc) then return end
  local facing = (data.ps_arrest_target_pos - npc:GetPos()):Angle()
  local angles = npc:GetAngles()
  npc:SetAngles(Angle(angles.x, facing.y, angles.z))

  actor:PlayStaticSequence('Shoot_To_Crouchpistol', false, nil, function() actor:PlayStaticSequence('Crouch_Idle_Pistol', true, 3, function() actor:PlayStaticSequence('Crouch_To_Shootpistol') end) end)
end)

hook.Add('BGN_PlayerArrest', 'BGN_PoliceSystemIntegration_PlayerArrest', function(target, actor)
  if not GetConVar('bgn_enable_police_system_support'):GetBool() then return end
  local police_system_hook = bgNPC.Util.GetHook('PlayerButtonDown', 'PoliceSysButton')
  local system = HPZ_PoliceSystem
  if not police_system_hook or not system or not system.CreateArrestEntity or not system.DownArrestEntity then return end
  if not actor or not actor:IsAlive() or not IsValid(target) then return end
  local disabled = GetConVar('ps_disable_system')
  if disabled and disabled:GetBool() then return end
  local target_pos = target:GetPos()
  if target:IsPlayer() then
    -- Police System's CreateArrestEntity removes its argument and reconstructs an NPC.
    -- Use its player surrender path so the addon owns the detention and respawn.
    if engine.ActiveGamemode() == 'darkrp' or target:GetNWBool('PoliceOn') or not target:Alive() then return end
    target:SetNWBool('surrender', true)
    target:SetNWBool('surrenderNPC', true)
    police_system_hook(target, KEY_G)
    if not target:GetNWBool('surrender2') then
      target:SetNWBool('surrender', false)
      target:SetNWBool('surrenderNPC', false)
      return
    end
    actor:GetStateData().ps_arrest_target_pos = target_pos
    return true
  end

  local fakePlayer = MakeFakePlayer(target_pos)
  if not IsValid(fakePlayer) then return end
  local arrestEntity = system:CreateArrestEntity(target)
  if not IsValid(arrestEntity) then
    fakePlayer:Remove()
    return
  end
  actor:GetStateData().ps_arrest_target_pos = target_pos
  -- v1.3's timeout callbacks assume their arrest entity still exists.
  arrestEntity:CallOnRemove('BGN_CancelArrest', function(ent)
    if not ent.ID then return end
    timer.Remove('CancelArrest' .. ent.ID)
    timer.Remove('CancelArrest2' .. ent.ID)
    timer.Remove('CancelArrest3' .. ent.ID)
  end)

  function fakePlayer:GetActiveWeapon()
    local Weapon = {}
    function Weapon:GetClass()
    end
    return Weapon
  end

  timer.Create('police_system_stage_2_' .. bgNPC.Util.UUID(), 1.5, 1, function()
    if not actor:IsAlive() or not IsValid(fakePlayer) or not IsValid(arrestEntity) then return end
    system:DownArrestEntity(arrestEntity)
    bgNPC.Util.EntityTimer(fakePlayer, 'police_system_stage_3', 2, 1, function()
      if actor:IsAlive() and IsValid(arrestEntity) then arrestEntity:Use(fakePlayer) end
    end)
  end)

  SafeRemoveEntityDelayed(fakePlayer, 5)
  return true
end)
