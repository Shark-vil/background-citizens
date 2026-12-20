local ArrestModule = bgNPC.Modules.Get('player_arrest')
local cvar_mode = GetConVar('bgn_arrest_mode')
hook.Add('EntityTakeDamage', 'BGN_Surrender_LastAttack', function(target, dmginfo)
  local attacker = bgNPC.Combat.ResolveVehicleAttacker(dmginfo:GetAttacker(), dmginfo:GetInflictor())
  local actor = bgNPC.Actors.Get(target)
  if actor and actor:HasTeam(attacker) then return end
  if IsValid(attacker) and attacker ~= target and dmginfo:GetDamage() > 0 and (attacker:IsPlayer() or attacker:IsNPC() or attacker:IsNextBot()) and (target:IsPlayer() or target:IsNPC() or target:IsNextBot()) then attacker.bgn_last_attack = CurTime() end
end)

-- An actor on foot the police hit (and hunt: a stray bullet never arrests a bystander) while it holds no weapon and is not fighting gives up with this chance
local UNARMED_SURRENDER_CHANCE = 30
local COMBAT_STATES = {
  defense = true,
  killer = true,
  zombie = true,
  take_cover = true,
  pick_up_weapon = true,
  brawl = true
}

hook.Add('EntityTakeDamage', 'BGN_Surrender_Unarmed', function(target, dmginfo)
  if not cvar_mode:GetBool() or dmginfo:GetDamage() <= 0 or dmginfo:GetDamage() >= target:Health() then return end
  local suspect = bgNPC.Actors.Get(target)
  local police = bgNPC.Actors.Get(bgNPC.Combat.ResolveVehicleAttacker(dmginfo:GetAttacker(), dmginfo:GetInflictor()))
  if not suspect or not police or not police:HasTeam('police') or not police:HasEnemy(target) or suspect:HasTeam('police') or not suspect:IsAlive() or suspect:InVehicle() or IsValid(suspect:GetActiveWeapon()) or COMBAT_STATES[suspect:GetState()] or not bgNPC.Util.Chance(UNARMED_SURRENDER_CHANCE) then return end
  ArrestModule:Surrender(suspect, police)
end)

-- Already within the detention radius. Test the officer's path as well as eye contact.
local function CanReach(officer, ply)
  if not officer:IsAlive() or officer:InVehicle() or officer:IsStateLock() or officer:HasState('arrest') then return false end
  if officer:GetData().disable_states or not officer.mechanics.states_controller or not officer.mechanics.targets_controller or officer:HasTeam(ply) then return false end
  local npc = officer:GetNPC()
  local pos, target = npc:GetPos(), ply:GetPos()
  if pos:DistToSqr(target) > 200 ^ 2 or math.abs(pos.z - target.z) > 18 then return false end
  if not bgNPC.Util.CanSeeEntity(npc, ply) then return false end
  return not util.TraceHull({
    start = pos, endpos = target, filter = {npc, ply}, mask = MASK_NPCSOLID,
    mins = Vector(-16, -16, 18), maxs = Vector(16, 16, 72)
  }).Hit
end

local function Offer(wanted)
  local ply = wanted.target
  if wanted.rearrest or not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ply:InVehicle() then return end
  if ply.bgn_last_kill and CurTime() - ply.bgn_last_kill < 60 and ply:Health() >= ply:GetMaxHealth() * .3 then return end
  if bgNPC.Combat.IsIgnored(ply) or ArrestModule:CanArrest(ply) then return end
  for _, weapon in ipairs(ply:GetWeapons()) do
    if not bgNPC.Combat.IsSafeWeapon(weapon) then return end
  end

  for _, officer in ipairs(bgNPC.Actors.GetByTeam('police')) do
    if CanReach(officer, ply) then
      ArrestModule:RemoveTarget(ply)
      if not ArrestModule:AddTarget(ply, officer) then return end
      ArrestModule:GetTarget(ply).surrender = CurTime()
      officer:RemoveAllTargets()
      officer:AddTarget(ply)
      officer:SetState('arrest', nil, true)
      -- A state hook can refuse the transition. Only an actual offer spends the attempt.
      if officer:HasState('arrest') and officer:HasTarget(ply) then
        wanted.rearrest = true
        officer:Voice('police_surrender')
        hook.Run('BGN_PlayerSurrenderChance', ply, officer)
        return
      end
      ArrestModule:RemoveTarget(ply)
    end
  end
end

timer.Create('BGN_Surrender', 1, 0, function()
  if not cvar_mode:GetBool() then return end
  for _, wanted in ipairs(bgNPC.Modules.Get('wanted'):GetAllWanted()) do
    Offer(wanted)
  end
end)
