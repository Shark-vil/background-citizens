local names = {
  ['default'] = 'Assault Helicopter',
  ['russian'] = 'Штурмовой вертолет'
}

bgNPC.cfg:SetActor('police_helicopter', {
  enabled = true,
  class = 'npc_apache_scp_sb',
  name = bgNPC.Util.Lang(names),
  menu_names = names,
  disable_states = true,
  respawn_delay = 15,
  limit = 1,
  wanted_level = 5,
  team = {'residents', 'police'},
  money = {0, 500},
  at_damage_range = 100, -- Obsolete (not in use)
  at_damage = {
    ['defense'] = 100
  },
  at_protect_range = 100, -- Obsolete (not in use)
  at_protect = {
    ['defense'] = 100
  },
  validator = function(self, npc_type) if not list.Get('NPC')[self.class] then return false end end,
})
