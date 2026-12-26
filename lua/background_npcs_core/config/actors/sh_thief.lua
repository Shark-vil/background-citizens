local names = {
  ['default'] = 'Thief',
  ['russian'] = 'Воришка'
}

bgNPC.cfg:SetActor('thief', {
  enabled = true,
  inherit = 'citizen',
  carry_items = false,
  class = 'npc_citizen',
  name = bgNPC.Util.Lang(names),
  menu_names = names,
  fullness = 8,
  team = {'bandits'},
  spawn_danger = 'bandits',
  getting_weapon_chance = 10,
  money = {0, 100},
  health = 35,
  enter_to_exist_vehicle_chance = 10,
  at_random_range = 120, -- Obsolete (not in use)
  at_random = {
    ['walk'] = 70,
    ['idle'] = 10,
    ['steal'] = 20,
    ['dialogue'] = 10,
    ['sit_to_chair'] = 10,
    ['random_gesture'] = 10,
  },
  at_damage_range = 100, -- Obsolete (not in use)
  at_damage = {
    ['fear'] = 100,
  },
  at_protect_range = 100, -- Obsolete (not in use)
  at_protect = {
    ['ignore'] = 100,
  }
})
