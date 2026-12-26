-- Keep server methods and hook references intact on shared-only reloads.
bgNPC.SpawnDanger = bgNPC.SpawnDanger or {}
local SpawnDanger = bgNPC.SpawnDanger

local defaults = {duration = 60, radius = 1500}

-- Return the source policy and the group affected by a death. Explicit false opts out.
function SpawnDanger.GetSettings(data)
  if not data then return end
  local policy = data.spawn_danger
  if policy == nil and istable(data.team) then
    for _, team in ipairs(data.team) do
      policy = bgNPC.cfg.spawn_danger_teams[team]
      if policy then break end
    end
  end

  if isstring(policy) and policy ~= '' then
    local settings = bgNPC.cfg.spawn_danger_groups[policy]
    if istable(settings) then return settings, policy end
    return defaults, policy
  end
  if istable(policy) and isstring(policy.group) and policy.group ~= '' then
    return policy, policy.group
  end
end

-- Both realms fall back to fixed limits for missing or invalid settings.
function SpawnDanger.GetLimit(settings, key)
  local value = settings[key]
  -- Preserve the original named group fields returned by GetSettings.
  if value == nil then value = settings[key .. '_cvar'] end
  if isnumber(value) and value >= 0 and value < math.huge then return value end
  if isstring(value) and bgNPC.CVars.IsRegistered(value) then return value end
  return defaults[key]
end
