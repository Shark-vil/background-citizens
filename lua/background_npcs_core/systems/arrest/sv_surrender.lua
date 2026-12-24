local ArrestModule = bgNPC.Modules.Get('player_arrest')
local cvar_mode = GetConVar('bgn_arrest_mode')
hook.Add('EntityTakeDamage', 'BGN_Surrender_LastAttack', function(target, dmginfo)
  local attacker = bgNPC.Combat.ResolveVehicleAttacker(dmginfo:GetAttacker(), dmginfo:GetInflictor())
  local actor = bgNPC.Actors.Get(target)
  if actor and (actor:HasTeam(attacker) or bgNPC.Combat.IsCrossfire(bgNPC.Actors.Get(attacker), actor)) then return end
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
  if ply:InVehicle() or not officer:IsAlive() or officer:InVehicle() or officer:IsStateLock() then return false end
  if officer:HasState('arrest') and not officer:HasTarget(ply) then return false end
  if officer:GetData().disable_states or not officer.mechanics.states_controller or not officer.mechanics.targets_controller or officer:HasTeam(ply) then return false end
  local npc = officer:GetNPC()
  if not IsValid(npc) then return false end
  local pos, target = npc:GetPos(), ply:GetPos()
  if pos:DistToSqr(target) > 200 ^ 2 or math.abs(pos.z - target.z) > 18 then return false end
  if not bgNPC.Util.CanSeeEntity(npc, ply) then return false end
  return not util.TraceHull({
    start = pos, endpos = target, filter = {npc, ply}, mask = MASK_NPCSOLID,
    mins = Vector(-16, -16, 18), maxs = Vector(16, 16, 72)
  }).Hit
end

local function ClosestOfficer(ply, exclude)
  local nearest, distance
  for _, officer in ipairs(bgNPC.Actors.GetByTeam('police')) do
    if officer ~= exclude and CanReach(officer, ply) then
      local d = officer:GetPos():DistToSqr(ply:GetPos())
      if not distance or d < distance then nearest, distance = officer, d end
    end
  end
  return nearest
end

local function TakeCharge(officer, ply)
  if not officer:HasState('arrest') then
    officer:RemoveAllTargets()
    officer:AddTarget(ply)
    officer:SetState('arrest', nil, true)
  end
  return officer:HasState('arrest') and officer:HasTarget(ply)
end

-- The officer can be moved, killed or interrupted after the ceasefire. Never leave a
-- player protected by a distant observer. A failed handoff refunds only a technical failure.
function ArrestModule:CheckSurrenderOfficer(ply, component)
  local current = component.policeActor
  if current and current:IsAlive() and current:HasState('arrest') and current:HasTarget(ply) then
    if IsValid(current:GetNPC()) then self:CheckCompliance(ply, current) end
    if not component.arrested or CanReach(current, ply) then return end
  end

  local replacement = ClosestOfficer(ply, current)
  if replacement then
    component.policeActor = replacement
    component.holders = {}
    component.detention = false
    component.notify_order_time = 0
    if TakeCharge(replacement, ply) then
      replacement:Voice('police_surrender')
      return
    end
  end

  self:RemoveTarget(ply)
  local wanted = bgNPC.Modules.Get('wanted'):GetWanted(ply)
  if not wanted then return end
  wanted.rearrest = nil
  for _, officer in ipairs(bgNPC.Actors.GetByTeam('police')) do
    if officer:IsAlive() then
      officer:AddEnemy(ply)
      local released = officer:HasState('arrest') and officer:TargetsCount() == 0
      if officer:HasEnemy(ply) and (officer:EqualStateGroup('calm') or released) then
        officer.arrest_release = true
        officer:SetState('defense')
        officer.arrest_release = nil
      end
    end
  end
end

local function Offer(wanted)
  local ply = wanted.target
  if wanted.rearrest or not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ply:InVehicle() then return end
  if ply.bgn_last_kill and CurTime() - ply.bgn_last_kill < 60 and ply:Health() >= ply:GetMaxHealth() * .3 then return end
  if bgNPC.Combat.IsIgnored(ply) or ArrestModule:CanArrest(ply) then return end
  if not bgNPC.Combat.IsSafeWeapon(ply:GetActiveWeapon()) then return end

  local officer = ClosestOfficer(ply)
  if not officer then return end
  ArrestModule:RemoveTarget(ply)
  if not ArrestModule:AddTarget(ply, officer) then return end
  local component = ArrestModule:GetTarget(ply)
  component.surrender = CurTime()
  component.close_police_pos = officer:GetPos()
  component.last_target_pos = ply:GetPos()
  if not TakeCharge(officer, ply) then
    ArrestModule:RemoveTarget(ply)
    return
  end

  wanted.rearrest = true
  ply:ChatPrint(bgNPC.cfg.arrest.GetText(ply, 'order_text'))
  component.notify_order_time = CurTime() + 3
  officer:Voice('police_surrender')
  hook.Run('BGN_PlayerSurrenderChance', ply, officer)
end

timer.Create('BGN_Surrender', 1, 0, function()
  if not cvar_mode:GetBool() then return end
  for _, wanted in ipairs(bgNPC.Modules.Get('wanted'):GetAllWanted()) do
    Offer(wanted)
  end
end)
