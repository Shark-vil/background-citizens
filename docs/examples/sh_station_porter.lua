bgNPC.cfg:SetActor('doc_porter', {
  inherit = 'citizen',
  class = 'npc_citizen',
  name = 'Station porter',
  enabled = true,
  limit = 0,
  weapons = {},
  carry_items = { chance = 100, items = { 'suitcase' } },
  at_random = { walk = 3, idle = 1 },
})
