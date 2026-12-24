local table_HasValueBySeq = bgNPC.Table.HasValue
local cvar_bgn_shot_sound_mode = GetConVar('bgn_shot_sound_mode')
local Combat, Modes = bgNPC.Combat, bgNPC.Modes

local function ReactToShot(actor, shooter)
  if not actor:IsAlive() or actor:HasTeam(shooter) then return end
  local npc = actor:GetNPC()
  if npc == shooter or not bgNPC.Vision.HasLineOfSight(npc, shooter, 'shot', true) then return end
  local reaction = actor:GetReactionForProtect(shooter)
  actor:SetReaction(reaction)
  if hook.Run('BGN_PreDamageToAnotherActor', actor, shooter, npc, reaction) then return end
  reaction = actor:GetLastReaction()
  if reaction == 'ignore' or reaction == 'none' or actor.protect_blocked_enemy == shooter then return end
  actor:AddEnemy(shooter, reaction)
  -- The enemy controller or an arrest hook may reject the shooter.
  if not actor:HasEnemy(shooter) then return end
  Combat.RememberPoliceArmedThreat(actor, shooter)
  if actor:EqualStateGroup('calm') then actor:SetState(reaction) end
  hook.Run('BGN_PostDamageToAnotherActor', actor, shooter, npc, reaction)
end

hook.Add('EntityEmitSound', 'BGN_WeaponShotSoundReaction', function(t)
  if not cvar_bgn_shot_sound_mode:GetBool() or Modes.IsPeaceful() or Modes.IsFriend() then return end
  local sound_name = t.SoundName
  local attacker = t.Entity
  if not IsValid(attacker) or not attacker:IsPlayer() or not attacker:Alive() or Combat.IsIgnored(attacker) then return end
  local wep = attacker:GetActiveWeapon()
  if not IsValid(wep) then return end
  if table_HasValueBySeq(bgNPC.cfg.shotsound.whitelist_weapons, wep:GetClass()) then return end
  local IsFound = false
  local sounds_name_found = bgNPC.cfg.shotsound.sound_name_found
  for i = 1, #sounds_name_found do
    local name = sounds_name_found[i]
    if string.find(sound_name, name) then
      IsFound = true
      break
    end
  end

  if not IsFound then return end
  local actors = bgNPC.Actors.GetInRadius(attacker:GetPos(), 2500)
  for i = 1, #actors do
    ReactToShot(actors[i], attacker)
  end
end)
