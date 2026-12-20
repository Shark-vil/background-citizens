local arc9 = GetConVar('bgn_module_arc9_weapon_replacement')
local arccw = GetConVar('bgn_module_arccw_weapon_replacement')
local tfa = GetConVar('bgn_module_tfa_weapon_replacement')

-- TFA knives and grenades also inherit tfa_gun_base. Require a magazine firearm.
local firearm_ammo = {pistol = true, smg1 = true, ar2 = true, buckshot = true, ['357'] = true, sniperround = true}
local function IsTFAFirearm(class, weapon)
  local primary = weapon.Primary
  if not class or not weapon.Spawnable or weapon.AdminOnly or weapon.NPCSpawnable == false then return false end
  if weapon.IsMelee or weapon.IsGrenade or weapon.Throwing or class == 'tfa_projecthl2_crossbow' then return false end
  if type(primary) ~= 'table' or type(primary.Ammo) ~= 'string' then return false end
  if not firearm_ammo[string.lower(primary.Ammo)] or (tonumber(primary.ClipSize) or 0) <= 0 then return false end
  return not weapons.IsBasedOn(class, 'tfa_melee_base')
    and not weapons.IsBasedOn(class, 'tfa_nade_base')
    and not weapons.IsBasedOn(class, 'tfa_knife_base')
    and not weapons.IsBasedOn(class, 'tfa_sword_advanced_base')
end

function bgNPC.Combat.CanEquipWeapon(class)
  local weapon = weapons.GetStored(class)
  if not weapon then return true end -- Native HL2 weapons have no SWEP table.
  if weapons.IsBasedOn(class, 'tfa_gun_base') then return IsTFAFirearm(class, weapon) end
  if weapon.ARC9 or weapon.ArcCW then
    return not weapon.AdminOnly and not weapon.NotForNPCs and not weapon.NoNPC and not weapon.Melee and not weapon.PrimaryBash and not weapon.Throwable
  end
  return true
end

hook.Add('BGN_PreGiveWeapon', 'BGN_NPCWeaponEligibility', function(_, _, class)
  if not bgNPC.Combat.CanEquipWeapon(class) then return true end
end)

local function PickTFA()
  local classes = {}
  for _, weapon in ipairs(weapons.GetList()) do
    local class = weapon.ClassName
    if class and weapon.Spawnable and weapons.IsBasedOn(class, 'tfa_gun_base') and IsTFAFirearm(class, weapon) then
      classes[#classes + 1] = class
    end
  end

  return bgNPC.Table.Random(classes)
end

-- Use the same class pools as the addons, synchronously, before police discard spare weapons.
local function PickARC9(class)
  local categories = ARC9.HL2Replacements[class]
  if not categories or #categories == 0 then return end
  local category = bgNPC.Table.Random(categories)
  local pool = ARC9.GetWeaponListForHL2Gun(class, category, true)
  if pool and #pool > 0 then return bgNPC.Table.Random(pool) end
  -- GS:R uses the singular class key. This ARC9 build files those pistols under MISC.
  if category ~= ARC9.WEAPON_PISTOL or not ARC9.WEAPON_MISC or not ARC9.GetPhrase then return end
  local pistol = ARC9:GetPhrase('csgo_class_weapon_pistol')
  if not pistol then return end
  local matches = {}
  for _, name in ipairs(ARC9.GetWeaponListForHL2Gun(class, ARC9.WEAPON_MISC, true) or {}) do
    local gun = weapons.GetStored(name)
    if gun and gun.Class == pistol then matches[#matches + 1] = name end
  end
  return bgNPC.Table.Random(matches)
end

local function PickArcCW(class)
  return ArcCW:GetRandomWeapon(class)
end

hook.Add('BGN_PostSelectWeapon', 'BGN_Arc9WeaponReplacment', function(_, npc, class)
  if not arc9:GetBool() and not arccw:GetBool() and not tfa:GetBool() then return end
  if not npc:IsNPC() or class == 'weapon_stunstick' or class == 'weapon_crowbar' then return end
  if bit.band(npc:CapabilitiesGet(), CAP_USE_WEAPONS) == 0 then return end

  local choices = {}
  if arc9:GetBool() and ARC9 and ARC9.HL2Replacements and ARC9.GetWeaponListForHL2Gun then
    local auto = GetConVar('arc9_npc_autoreplace')
    if auto and auto:GetBool() then choices[1] = PickARC9 end
  end
  if arccw:GetBool() and ArcCW and ArcCW.ConVars and ArcCW.GetRandomWeapon then
    local auto = ArcCW.ConVars.npc_replace
    if auto and auto:GetBool() then choices[#choices + 1] = PickArcCW end
  end
  if tfa:GetBool() and weapons.GetStored('tfa_gun_base') then choices[#choices + 1] = PickTFA end

  -- A registered base can have no matching guns. Only scan TFA if it wins a draw.
  while #choices > 0 do
    local pick, index = bgNPC.Table.Random(choices)
    local replacement = pick(class)
    if replacement and bgNPC.Combat.CanEquipWeapon(replacement) then
      local weapon = npc:Give(replacement)
      if IsValid(weapon) then
        weapon.bgn_replaces = class
        npc:SelectWeapon(replacement)
        return
      end
    end
    table.remove(choices, index)
  end
end)
