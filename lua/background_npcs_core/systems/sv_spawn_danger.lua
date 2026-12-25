local SpawnDanger = bgNPC.SpawnDanger

local enabled = GetConVar('bgn_spawn_danger')
local areas = {}

-- Bind once per death so spawn checks never look up ConVars by name.
local function BindLimit(settings, key)
  local value = SpawnDanger.GetLimit(settings, key)
  if isstring(value) then return GetConVar(value) end
  return value
end

local function ReadLimit(value)
  if isnumber(value) then return value end
  return math.max(0, value:GetFloat())
end

local function IsExpired(area, now)
  return area.expires <= now or (area.attacker and not bgNPC.Util.IsLivingEntity(area.attacker))
end

-- Used by the spawn veto and medic dispatch with the actor's resolved config.
function SpawnDanger.IsBlocked(data, pos)
  if #areas == 0 or not enabled:GetBool() then return false end
  local _, group = SpawnDanger.GetSettings(data)
  if not group then return false end
  local now = CurTime()
  for i = #areas, 1, -1 do
    local area = areas[i]
    if IsExpired(area, now) then
      table.remove(areas, i)
    elseif area.group == group then
      -- Radius and the disable switch stay live even for existing areas.
      local radius = ReadLimit(area.radius)
      if area.pos:DistToSqr(pos) <= radius ^ 2 and ReadLimit(area.duration) > 0 then return true end
    end
  end
  return false
end

local function ClearAttacker(victim)
  local now = CurTime()
  for i = #areas, 1, -1 do
    local area = areas[i]
    -- Death also retires expired entries in groups that have no current spawn requests.
    if (area.attacker and area.attacker == victim) or IsExpired(area, now) then table.remove(areas, i) end
  end
end

-- Script reload leaves hooks from the former separate implementations registered.
for _, event in ipairs({'PlayerDeath', 'OnNPCKilled', 'PostCleanupMap', 'BGN_OnKilledActor', 'BGN_OnValidSpawnActor'}) do
  hook.Remove(event, 'BGN_BanditSpawnDanger')
end
hook.Remove('PlayerDeath', 'BGN_Medics_ClearDanger')
hook.Remove('OnNPCKilled', 'BGN_Medics_ClearDanger')
hook.Remove('BGN_OnValidSpawnActor', 'BGN_Medics_DangerArea')

hook.Add('PlayerDeath', 'BGN_SpawnDanger', ClearAttacker)
hook.Add('OnNPCKilled', 'BGN_SpawnDanger', ClearAttacker)
hook.Add('PostCleanupMap', 'BGN_SpawnDanger', function() table.Empty(areas) end)

hook.Add('BGN_OnKilledActor', 'BGN_SpawnDanger', function(actor, attacker)
  local npc = actor:GetNPC()
  -- Actor deaths also cover NextBots, whose deaths can bypass OnNPCKilled.
  ClearAttacker(npc)
  if not enabled:GetBool() or not IsValid(npc) then return end
  local settings, group = SpawnDanger.GetSettings(actor:GetData())
  if not settings then return end
  -- Capture the victim's settings so other members cannot change this area's limits.
  local duration_setting = BindLimit(settings, 'duration')
  local duration = ReadLimit(duration_setting)
  if duration <= 0 then return end

  attacker = bgNPC.Combat.ResolveVehicleAttacker(attacker)
  areas[#areas + 1] = {
    group = group,
    duration = duration_setting,
    radius = BindLimit(settings, 'radius'),
    pos = npc:GetPos(),
    expires = CurTime() + duration,
    attacker = attacker ~= npc and bgNPC.Util.IsLivingEntity(attacker) and attacker or nil,
  }
end)

hook.Add('BGN_OnValidSpawnActor', 'BGN_SpawnDanger', function(_, data, _, pos)
  if SpawnDanger.IsBlocked(data, pos) then return true end
end)
