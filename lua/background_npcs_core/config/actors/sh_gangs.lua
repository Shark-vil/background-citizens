--[[
	Two street gangs, both built on the "gangster" actor: they help visible members of their own gang (systems/sv_enemy_sharing.lua),
	and each has a light member (a pistol, citizen clothes) and a heavy one (an SMG or a rifle, rebel gear),
	see systems/npcs/sv_gang_models.lua. They share the bandits spawn danger group while keeping their own teams.
--]]
local crows = {
  ['default'] = 'Black Raven',
  ['russian'] = 'Чёрный Ворон'
}

local wolves = {
  ['default'] = 'Red Wolf',
  ['russian'] = 'Красный Волк'
}

local function Gang(actor_type, names, gang)
  bgNPC.cfg:SetActor(actor_type, {
    enabled = true,
    inherit = 'gangster',
    class = 'npc_citizen',
    name = bgNPC.Util.Lang(names),
    menu_names = names,
    gang = gang,
    fullness = 5, -- percent of bgn_max_npc per gang; Config.GetFullness does not read the inherited one
    team = {'gang_' .. gang},
    spawn_danger = 'bandits',
    heavy_chance = 35, -- percent of the gang that are heavy members
    heavy_weapons = {'weapon_smg1', 'weapon_ar2'},
    light_weapons = {'weapon_pistol'},
  })
end

Gang('gangster_crows', crows, 'crows')
Gang('gangster_wolves', wolves, 'wolves')
