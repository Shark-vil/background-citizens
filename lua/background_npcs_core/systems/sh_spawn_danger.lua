local SpawnDanger = {}
bgNPC.SpawnDanger = SpawnDanger

local default_settings = {duration = 60, radius = 1500}
local group_settings = {
  medics = {
    duration_cvar = 'bgn_medic_danger_time',
    radius_cvar = 'bgn_medic_danger_radius',
  },
}

-- Resolve group membership from actor data and return its read-only settings and group name.
-- An explicit opt-out overrides the team fallback, even in an inherited config.
function SpawnDanger.GetSettings(data)
  if not data then return end
  local group = data.spawn_danger
  if group == nil and istable(data.team) and bgNPC.Table.HasValue(data.team, 'bandits') then group = 'bandits' end
  if not isstring(group) or group == '' then return end
  return group_settings[group] or default_settings, group
end
