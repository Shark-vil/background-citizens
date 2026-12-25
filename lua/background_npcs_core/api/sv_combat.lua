local Assert = bgNPC.Assert
local Util = bgNPC.Util
local Actors = bgNPC.Actors
local Modules = bgNPC.Modules
local Combat = bgNPC.Combat
--
local FirstAttackerModule, WantedModule
local POLICE_ATTACK_WINDOW = 10
function Combat.IsSafeWeapon(weapon)
  if not IsValid(weapon) then return true end
  local class = weapon:GetClass()
  for safe in GetConVar('bgn_arrest_safe_weapons'):GetString():gmatch('[^,%s]+') do
    if class == safe then return true end
  end
  return false
end

local function HasRangedWeapon(enemy)
  local weapon = enemy.GetActiveWeapon and enemy:GetActiveWeapon()
  if not IsValid(weapon) or weapon.bgn_carried_item then return false end
  local class = weapon:GetClass()
  if bgNPC.Table.HasValue(bgNPC.cfg.melee_weapons, class) then return false end
  return not Combat.IsSafeWeapon(weapon)
end

-- A player in a vehicle, or an actor seated in a car (a baton cannot reach it)
local function IsInVehicle(enemy)
  if enemy:IsPlayer() then return enemy:InVehicle() end
  if enemy:IsVehicle() then return true end
  local actor = Actors.Get(enemy)
  return actor ~= nil and actor:InVehicle()
end

function Combat.CanPoliceShoot(enemy)
  if not IsValid(enemy) then return false end
  return (HasRangedWeapon(enemy) or enemy.bgn_has_killed or bgNPC.Statistics.GetSum(enemy) >= 1) and enemy.bgn_last_attack ~= nil and CurTime() - enemy.bgn_last_attack < POLICE_ATTACK_WINDOW and not Modules.Get('player_arrest'):IsProtected(enemy)
end

-- A car can be the inflictor even when Source credits its driver directly.
local function IsCar(ent)
  return IsValid(ent) and (ent:IsVehicle() or ent.IsGlideVehicle or ent.IsSimfphyscar)
end

function Combat.IsTrafficHit(target, damage)
  if not target:IsNPC() and not target:IsNextBot() then return false end
  if damage:IsDamageType(DMG_VEHICLE) then return true end
  if not damage:IsDamageType(DMG_CRUSH) then return false end
  return IsCar(damage:GetAttacker()) or IsCar(damage:GetInflictor())
end

-- Recheck on delayed reports because a killing hit can change the driver's wanted status.
function Combat.IsOrdinaryDriver(driver)
  return not driver:IsPlayer() and not Modules.Get('wanted'):HasWanted(driver)
end

-- A witnessed traffic offense can make the driver hostile to this officer alone.
function Combat.PursueTrafficOffender(officer, driver, reaction)
  if officer:HasEnemy(driver) then return end
  -- Both collisions and red lights reach this point before the patrol overrides team protection.
  if not driver:IsPlayer() then
    local actor = Actors.Get(driver)
    if actor and actor:HasTeam('medics') then return end
  end

  officer.traffic_offenders = officer.traffic_offenders or {}
  officer.traffic_offenders[driver] = true
  officer:AddEnemy(driver, reaction)
  if not officer:HasEnemy(driver) then
    officer.traffic_offenders[driver] = nil
  elseif officer:EqualStateGroup('calm') then
    officer:SetState(reaction or 'defense')
  end
end

local function RecordKill(victim, attacker, inflictor)
  attacker = Combat.ResolveVehicleAttacker(attacker, inflictor)
  -- Wanted statistics reset on escalation; that must not erase the first kill for weapon selection.
  if not IsValid(attacker) or attacker == victim then return end
  attacker.bgn_has_killed = true
  if attacker:IsPlayer() then attacker.bgn_last_kill = CurTime() end
end

hook.Add('OnNPCKilled', 'BGN_PoliceLethalThreat', RecordKill)
hook.Add('BGN_OnKilledActor', 'BGN_PoliceLethalThreat', function(actor, attacker) RecordKill(actor:GetNPC(), attacker) end)
hook.Add('BGN_ConfirmedDamage', 'BGN_FallenLethalThreat', function(attacker, target, _, fallen)
  if fallen and fallen.fatal then RecordKill(target, attacker) end
end)
hook.Add('PlayerDeath', 'BGN_PoliceLethalThreat', function(victim, inflictor, attacker)
  victim.bgn_last_kill = nil
  victim.bgn_has_killed = nil
  victim.bgn_last_attack = nil
  victim.bgn_traffic_hit = nil
  RecordKill(victim, attacker, inflictor)
end)

-- Is the entity in a real fight: it shot or hurt someone lately, or an actor shoots back at an enemy.
local FIGHT_WINDOW = 10
local FIGHT_STATES = {'defense', 'killer', 'take_cover', 'retreat', 'siege', 'hold_door', 'breach_door', 'call_backup'}
function Combat.IsFighting(ent)
  if not IsValid(ent) then return false end
  if CurTime() - (ent.bgn_last_attack or -FIGHT_WINDOW) < FIGHT_WINDOW then return true end
  local actor = Actors.Get(ent)
  return actor ~= nil and actor:EnemiesCount() > 0 and actor:HasState(FIGHT_STATES)
end

local COMBAT_RADIUS = 1000
function Combat.IsInCombatRadius(actor)
  if not actor or not actor:IsAlive() or not Combat.IsFighting(actor:GetNPC()) then return false end
  local origin = actor:GetPos()
  for _, enemy in ipairs(actor.enemies) do
    if Util.IsLivingEntity(enemy) and origin:DistToSqr(enemy:GetPos()) <= COMBAT_RADIUS ^ 2 then return true end
  end
  return false
end

hook.Add('EntityTakeDamage', 'BGN_LastAttackOnDamage', function(target, dmginfo)
  local attacker = Combat.ResolveVehicleAttacker(dmginfo:GetAttacker(), dmginfo:GetInflictor())
  local actor = Actors.Get(target)
  if actor and actor:HasTeam(attacker) then return end
  if dmginfo:GetDamage() > 0 and Combat.IsAttacker(attacker) then attacker.bgn_last_attack = CurTime() end
end)

hook.Add('EntityFireBullets', 'BGN_PoliceLastAttack', function(shooter)
  shooter = Combat.ResolveVehicleAttacker(shooter)
  if Combat.IsAttacker(shooter) then
    shooter.bgn_last_attack = CurTime()
    shooter.bgn_traffic_hit = nil
  end
end)

local function GetFirstAttackerModule()
  FirstAttackerModule = FirstAttackerModule or Modules.Get('first_attacker')
  return FirstAttackerModule
end

local function GetWantedModule()
  WantedModule = WantedModule or Modules.Get('wanted')
  return WantedModule
end

-- ---------------------------------------------------------------------------
-- Weapons
-- ---------------------------------------------------------------------------
-- VJ Base NPCs define their own weapon list, prefer it over the actor config.
local function GetVJBaseWeapon(npc)
  local vj_npcs = list.GetForEdit('VJBASE_SPAWNABLE_NPC')
  local vj_data = vj_npcs and vj_npcs[npc:GetClass()]
  if vj_data and istable(vj_data.Weapons) and #vj_data.Weapons ~= 0 then return bgNPC.Table.Random(vj_data.Weapons) end
end

-- Returns true on success, false on engine failure and nil on an addon veto.
local function EquipWeapon(actor, npc, weapon_class)
  local weapon = npc:GetWeapon(weapon_class)
  if not IsValid(weapon) then
    if hook.Run('BGN_PreGiveWeapon', actor, npc, weapon_class) then return nil end
    weapon = npc:Give(weapon_class)
    hook.Run('BGN_PostGiveWeapon', actor, npc, weapon_class)
    if not IsValid(weapon) then return false end
  end

  -- Give can already have selected the first gun. Both paths need the post-selection hook.
  if npc:GetActiveWeapon() ~= weapon then
    if hook.Run('BGN_PreSelectWeapon', actor, npc, weapon_class) then return nil end
    npc:SelectWeapon(weapon_class)
  end
  hook.Run('BGN_PostSelectWeapon', actor, npc, weapon_class)
  local selected = npc:GetActiveWeapon()
  -- A failed selection must leave the previous weapon in place.
  if not IsValid(selected) or (selected ~= weapon and selected.bgn_replaces ~= weapon_class) then return false end
  -- A police actor with the stunstick (idle state) and the pistol shows both in its hands: keep only the selected one.
  -- By team, not by NPC class: the config may give the police another class.
  if actor:HasTeam('police') and npc.GetWeapons then
    for _, other in ipairs(npc:GetWeapons()) do
      if other ~= selected then other:Remove() end
    end
  end
  return true
end

-- Arms the actor.
-- @param actor table
-- @param weapon_class string|nil weapon to give, nil - the actor's own weapon
-- @param switching boolean|nil with a class: true - replace another active weapon,
--   false - only give the weapon if the NPC holds nothing else
function Combat.EquipActor(actor, weapon_class, switching)
  Assert.Arg(1, actor, 'actor', 'bgNPC.Combat.EquipActor')
  Assert.Arg(2, weapon_class, 'string|nil', 'bgNPC.Combat.EquipActor')
  Assert.Arg(3, switching, 'boolean|nil', 'bgNPC.Combat.EquipActor')
  if not actor:IsAlive() or not (actor:IsNPC() or actor:IsNextBot()) then return end
  local fallback = actor.persistent_weapon
  if fallback and actor:InVehicle() then return end
  if actor.carry_item and bgNPC.CarryItems and (weapon_class or actor.weapon) then bgNPC.CarryItems.Suspend(actor) end
  local cvar_disable_weapon = Util.GetCVar('bgn_disable_weapon_' .. actor:GetType())
  if cvar_disable_weapon and cvar_disable_weapon:GetBool() then return end
  local npc = actor:GetNPC()
  local active_weapon = npc:GetActiveWeapon()
  if fallback then
    local primary = actor:GetActorWeapon()
    if not primary or primary == '' or bgNPC.Table.HasValue(bgNPC.cfg.melee_weapons, primary) then
      actor:GiveWeapon(fallback)
    end
  end
  if actor:HasTeam('police') then
    local suspect = actor:GetEnemy()
    if actor.GetFirstTarget and (not IsValid(suspect) or actor:HasState('arrest')) then suspect = actor:GetFirstTarget() end
    if IsValid(suspect) then
      local firearm = not Combat.CanPoliceUseStunstick(actor, suspect) or IsInVehicle(suspect)
      if not weapon_class and actor.class == 'npc_metropolice' then
        actor:GetStateData().police_firearm = firearm
        weapon_class = firearm and actor:GetActorWeapon() or 'weapon_stunstick'
        switching = true
      end
      if firearm then
        local selected = weapon_class or (IsValid(active_weapon) and active_weapon:GetClass()) or actor:GetActorWeapon()
        if not selected or bgNPC.Table.HasValue(bgNPC.cfg.melee_weapons, selected) then
          local primary = actor:GetActorWeapon()
          if not primary or bgNPC.Table.HasValue(bgNPC.cfg.melee_weapons, primary) then primary = 'weapon_pistol' end
          weapon_class, switching = primary, true
        end
      end
    end
  end

  if weapon_class then
    if IsValid(active_weapon) then
      local is_same = active_weapon:GetClass() == weapon_class or active_weapon.bgn_replaces == weapon_class
      if is_same or not switching then return end
    end
  else
    weapon_class = actor:GetActorWeapon()
    if not weapon_class or #weapon_class == 0 then return end
    if IsValid(active_weapon) then return end
    weapon_class = GetVJBaseWeapon(npc) or weapon_class
  end

  local equipped = EquipWeapon(actor, npc, weapon_class)
  -- Try once for an unarmed soldier. Respect hook vetoes and keep any working weapon.
  if equipped == false and fallback and weapon_class ~= fallback then
    if not IsValid(npc) or actor:GetNPC() ~= npc or IsValid(npc:GetActiveWeapon()) then return end
    equipped = EquipWeapon(actor, npc, fallback)
    if equipped then actor:GiveWeapon(fallback) end
  end
  if not equipped then return end
  Combat.ApplyWeaponSkill(actor)
  hook.Run('BGN_OnSetActorWeapon', actor)
end

-- Sets the shooting skill (HL2 NPC or NextBot): the config weapon_skill, or poor for an actor that was spawned
-- unarmed and picked a weapon up (actor.novice_shooter).
function Combat.ApplyWeaponSkill(actor)
  local npc = actor:GetNPC()
  if not IsValid(npc) or not npc.SetCurrentWeaponProficiency then return end
  local data = actor:GetData()
  -- weaponSkill: backward compatibility with the old version of the config
  local weapon_skill = actor.novice_shooter and WEAPON_PROFICIENCY_POOR or data.weapon_skill or data.weaponSkill
  if isnumber(weapon_skill) then npc:SetCurrentWeaponProficiency(weapon_skill) end
end

-- ---------------------------------------------------------------------------
-- Enemy resolving
-- ---------------------------------------------------------------------------
-- Resolve payload ownership before team checks, then the vehicle driver (nil when empty).
function Combat.ResolveVehicleAttacker(attacker, inflictor)
  local owner = IsValid(attacker) and attacker.bgn_siege_owner
  if not IsValid(owner) then owner = IsValid(inflictor) and inflictor.bgn_siege_owner end
  if IsValid(owner) then attacker = owner end
  -- an actor's Decent Vehicle car (or its AI): the driving actor, so the team rules apply to its hits
  local provider = BGN_VEHICLE and IsValid(attacker) and BGN_VEHICLE:GetVehicleProvider(attacker)
  local driver = provider and provider:GetDriver()
  if driver and IsValid(driver:GetNPC()) then return driver:GetNPC() end
  if IsCar(attacker) and attacker.GetDriver then
    attacker = attacker:GetDriver()
    if not IsValid(attacker) then return end
  end
  return attacker
end

-- A player, an NPC/NextBot or an actor in a Decent Vehicle seat (its DV entity is none of the former).
function Combat.IsAttacker(ent)
  return IsValid(ent) and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot() or Actors.Get(ent) ~= nil)
end

-- Is the attacker an enemy of the target actor or of any of its teammates.
function Combat.IsEnemyOfTeam(target_actor, attacker)
  Assert.Arg(1, target_actor, 'actor', 'bgNPC.Combat.IsEnemyOfTeam')
  if not IsValid(attacker) or attacker:Health() <= 0 then return false end
  if target_actor:HasTeam(attacker) then return false end
  if target_actor:HasEnemy(attacker) then return true end
  local first_attacker = GetFirstAttackerModule()
  local attacker_actor = Actors.Get(attacker)
  if attacker_actor and attacker_actor:HasEnemy(target_actor) then return true end
  if first_attacker:IsFirstAttacker(attacker, target_actor:GetNPC()) then return true end
  local actors = Actors.GetAll()
  for i = #actors, 1, -1 do
    local actor = actors[i]
    if actor ~= target_actor and actor:IsAlive() and actor:HasTeam(target_actor) then
      if attacker_actor and not actor:HasTeam(attacker_actor) and attacker_actor:HasEnemy(actor) then return true end
      if actor:HasEnemy(attacker) or first_attacker:IsFirstAttacker(attacker, actor:GetNPC()) then return true end
    end
  end
  return false
end

function Combat.HasPlayerEnemy(actor)
  for _, enemy in ipairs(actor.enemies) do
    if IsValid(enemy) and enemy:IsPlayer() and enemy:Alive() and not actor:HasTeam(enemy) then return true end
  end
  return false
end

-- Used when civilians learn of a police suspect without seeing the suspect attack.
-- Vehicles and zombies can threaten bystanders without a weapon entity.
function Combat.IsUnarmedPedestrian(ent)
  local actor = bgNPC.Actors.Get(ent)
  return actor ~= nil and not actor:InVehicle() and not actor:HasTeam('zombies') and not actor:HasActiveWeapon()
end

-- Incidental hits still hurt. Leave team damage, deliberate attacks and ordinary NPC fights alone.
function Combat.IsCrossfire(shooter, victim)
  if not shooter or not victim or shooter:HasTeam(victim) or shooter:HasEnemy(victim:GetNPC()) then return false end
  return Combat.HasPlayerEnemy(shooter)
end

-- A shared target excuses this hit only; it never clears hostility between its observers.
function Combat.IsAttackingEnemy(actor, target, attacker)
  if not IsValid(target) or not IsValid(attacker) or target == actor:GetNPC() or not actor:HasEnemy(target) or actor:HasEnemy(attacker) then return false end
  local npc = actor:GetNPC()
  local attacker_actor = Actors.Get(attacker)
  if attacker_actor and attacker_actor:HasEnemy(npc) then return false end
  if actor:GetRelationship(attacker) == D_HT then return false end
  local body = actor:GetBody()
  if body and body:GetDisposition(attacker) == D_HT then return false end
  if isfunction(npc.Disposition) and npc:Disposition(attacker) == D_HT then return false end
  if attacker_actor then
    if attacker_actor:GetRelationship(npc) == D_HT then return false end
    local attacker_body = attacker_actor:GetBody()
    if attacker_body and attacker_body:GetDisposition(npc) == D_HT then return false end
  end

  if isfunction(attacker.Disposition) and attacker:Disposition(npc) == D_HT then return false end
  return true
end

local function GetEntityType(ent)
  if not IsValid(ent) then return nil end
  if ent:IsNextBot() then return 'nextbot' end
  if ent:IsNPC() then return 'npc' end
  if ent:IsPlayer() then return 'player' end
  -- a seated actor's body is a Decent Vehicle entity, neither NPC nor NextBot
  if Actors.Get(ent) then return 'npc' end
  return nil
end

-- A witness must identify the attacker; actor attacks additionally require the view cone.
function Combat.CanWitness(actor, attacker, check_view)
  if not actor:IsAlive() or not IsValid(attacker) then return false end
  local npc = actor:GetNPC()
  if npc:GetPos():DistToSqr(attacker:GetPos()) > 2500 ^ 2 then return false end
  if check_view or Actors.Get(attacker) then
    local eye = npc.BGN_EyePos and npc:BGN_EyePos() or npc:EyePos()
    local forward = npc.GetAimVector and npc:GetAimVector() or npc:GetForward()
    if forward:Dot(attacker:WorldSpaceCenter() - eye) <= 0 then return false end
  end
  return bgNPC.Vision.HasLineOfSight(npc, attacker, 'witness', true)
end

-- Decides which side of a fight (target or attacker) the actor should treat as an enemy.
-- @return entity|nil enemy, nil if the actor should stay out of it
function Combat.ResolveEnemy(actor, target, attacker)
  Assert.Arg(1, actor, 'actor', 'bgNPC.Combat.ResolveEnemy')
  local target_type = GetEntityType(target)
  local attacker_type = GetEntityType(attacker)
  if not target_type or not attacker_type then return end
  local attacker_actor = Actors.Get(attacker)
  if attacker_actor and attacker_actor:HasTeam(target) then return end
  local is_attacker_team = actor:HasTeam(attacker)
  local is_target_team = actor:HasTeam(target)
  if is_attacker_team and is_target_team then return end
  -- A hostile gang can help against a common player without erasing its own crimes.
  if target:IsPlayer() and attacker_actor and actor:HasEnemy(target) and attacker_actor:HasEnemy(target) then return end
  -- Whoever hit a teammate is always the enemy, regardless of who started the conflict.
  if is_attacker_team then return target end
  if is_target_team then return attacker end
  if Combat.IsAttackingEnemy(actor, target, attacker) then return end
  local first_attacker = GetFirstAttackerModule()
  local law = actor:HasTeam('residents') or actor:HasTeam('police')
  -- Retaliation is justified unless the defender is already a threat to the team.
  if law and first_attacker:IsFirstAttacker(target, attacker) then
    if Combat.IsEnemyOfTeam(actor, attacker) then return attacker end
    return target
  end

  local wanted = GetWantedModule()
  local target_actor = Actors.Get(target)
  -- A player attacks an NPC that is not an actor
  if not target_actor and target_type ~= 'player' and attacker_type == 'player' then
    if isfunction(target.Disposition) and target:Disposition(attacker) == D_HT then return target end
    return attacker
  end

  -- A player is attacked by an NPC that is not an actor
  if not attacker_actor and attacker_type ~= 'player' and target_type == 'player' then return attacker end
  if wanted:HasWanted(attacker) then return attacker end
  if wanted:HasWanted(target) then return target end
  if law then if first_attacker:IsFirstAttacker(attacker, target) then return attacker end end
  -- Someone from the actor's team is already fighting the target
  if Combat.IsEnemyOfTeam(actor, target) then return target end
  -- Someone from the actor's team is already fighting the attacker
  if Combat.IsEnemyOfTeam(actor, attacker) then return attacker end
  if attacker_actor and not attacker_actor:HasEnemy(target) then return target end
  if target_actor and not target_actor:HasEnemy(attacker) then return attacker end
  if target_type == 'player' or attacker_type == 'player' then
    -- The player is attacked by the actor who was the first victim
    if first_attacker:IsFirstAttacker(target, attacker) then return target end
    -- The player is attacked by the actor who started the fight
    if first_attacker:IsFirstAttacker(attacker, target) then return attacker end
  end
end
