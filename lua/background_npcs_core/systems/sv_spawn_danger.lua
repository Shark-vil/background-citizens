local SpawnDanger = {}
bgNPC.SpawnDanger = SpawnDanger

local areas = {}
local DEFAULT_DURATION = 60
local DEFAULT_RADIUS = 1500

local function GetGroup(data)
  if not data then return end
  local group = data.spawn_danger
  if group ~= nil then
    if isstring(group) and group ~= '' then return group end
    return
  end

  -- Preserve the default for custom actor types already using the bandits team.
  if istable(data.team) and bgNPC.Table.HasValue(data.team, 'bandits') then return 'bandits' end
end

local function GetDuration(group)
  if group == 'medics' then return GetConVar('bgn_medic_danger_time'):GetFloat() end
  return DEFAULT_DURATION
end

local function IsExpired(area, now)
  return area.expires <= now or (area.attacker and (not IsValid(area.attacker) or area.attacker:Health() <= 0))
end

-- Used by the spawn veto and medic dispatch with the actor's resolved config.
function SpawnDanger.IsBlocked(data, pos)
  if #areas == 0 then return false end
  local group = GetGroup(data)
  if not group or GetDuration(group) <= 0 then return false end
  local radius = DEFAULT_RADIUS
  if group == 'medics' then radius = math.max(0, GetConVar('bgn_medic_danger_radius'):GetFloat()) end
  local radius_sqr = radius ^ 2
  local now = CurTime()
  for i = #areas, 1, -1 do
    local area = areas[i]
    if IsExpired(area, now) then
      table.remove(areas, i)
    elseif area.group == group and area.pos:DistToSqr(pos) <= radius_sqr then
      return true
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
  if not IsValid(npc) then return end
  local group = GetGroup(actor:GetData())
  if not group then return end
  local duration = GetDuration(group)
  if duration <= 0 then return end

  attacker = bgNPC.Combat.ResolveVehicleAttacker(attacker)
  areas[#areas + 1] = {
    group = group,
    pos = npc:GetPos(),
    expires = CurTime() + duration,
    attacker = IsValid(attacker) and attacker ~= npc and attacker:Health() > 0 and attacker or nil,
  }
end)

hook.Add('BGN_OnValidSpawnActor', 'BGN_SpawnDanger', function(_, data, _, pos)
  if SpawnDanger.IsBlocked(data, pos) then return true end
end)
