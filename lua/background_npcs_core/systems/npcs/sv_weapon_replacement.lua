local arc9 = GetConVar('bgn_module_arc9_weapon_replacement')
local arccw = GetConVar('bgn_module_arccw_weapon_replacement')
local tfa = GetConVar('bgn_module_tfa_weapon_replacement')

local function PickTFA()
  local classes = {}
  for _, weapon in ipairs(weapons.GetList()) do
    local class = weapon.ClassName
    if weapon.Spawnable and not weapon.AdminOnly and class and class ~= 'tfa_projecthl2_crossbow'
      and weapons.IsBasedOn(class, 'tfa_gun_base') then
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
    if replacement then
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
