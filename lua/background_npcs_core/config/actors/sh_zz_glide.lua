-- The config stage runs before entity registration. Custom vehicle packs load after it.
if not file.Exists('entities/base_glide_car/shared.lua', 'LUA') then return end
local defaults = {
  citizen = {'gtav_dukes', 'gtav_gauntlet_classic', 'gtav_jb700', 'gtav_speedo', 'gtav_airbus', 'gtav_hauler'},
  taxi_driver = {'gtav_dukes'},
  racer_driver = {'gtav_dukes', 'gtav_gauntlet_classic', 'gtav_infernus'},
  gangster = {'gtav_dukes', 'gtav_gauntlet_classic', 'gtav_speedo'},
  police = {'gtav_police_cruiser'},
  civil_defense = {'gtav_police_cruiser'},
  special_forces = {'gtav_insurgent'},
}

for role, classes in pairs(defaults) do
  local actor = bgNPC.cfg.actors[role]
  actor.vehicles = table.Add(actor.vehicles or {}, classes)
end

if not file.Exists('entities/gtav_rhino.lua', 'LUA') then return end
local names = {
  default = 'Tank Crew',
  russian = 'Экипаж танка'
}
bgNPC.cfg:SetActor('tank_driver', {
  enabled = true,
  inherit = 'police',
  class = 'npc_combine_s',
  persistent_weapon = 'weapon_ar2',
  name = bgNPC.Util.Lang(names),
  menu_names = names,
  limit = 1,
  wanted_level = 5,
  respawn_delay = 30,
  vehicles = {'gtav_rhino'},
  max_vehicle = 1,
  protected_vehicle_crew = true,
  weapons = {},
  vehicles_random_color = false,
  vehicles_random_skin = false,
  vehicles_random_bodygroups = false,
  validator = function(data) return Glide ~= nil and DecentVehicleDestination ~= nil and GetConVar('bgn_enable_dv_support'):GetBool() and bgNPC.Config.GetWantedLevel(data) ~= nil end,
})
