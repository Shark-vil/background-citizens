local SpawnDanger = bgNPC.SpawnDanger

local areas = {}

local function GetDuration(settings)
  if settings.duration_cvar then return GetConVar(settings.duration_cvar):GetFloat() end
  return settings.duration
end

local function IsExpired(area, now)
  return area.expires <= now or (area.attacker and not bgNPC.Util.IsLivingEntity(area.attacker))
end

-- Used by the spawn veto and medic dispatch with the actor's resolved config.
function SpawnDanger.IsBlocked(data, pos)
  if #areas == 0 then return false end
  local settings, group = SpawnDanger.GetSettings(data)
  if not settings or GetDuration(settings) <= 0 then return false end
  local radius = settings.radius
  if settings.radius_cvar then radius = math.max(0, GetConVar(settings.radius_cvar):GetFloat()) end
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
  local settings, group = SpawnDanger.GetSettings(actor:GetData())
  if not settings then return end
  local duration = GetDuration(settings)
  if duration <= 0 then return end

  attacker = bgNPC.Combat.ResolveVehicleAttacker(attacker)
  areas[#areas + 1] = {
    group = group,
    pos = npc:GetPos(),
    expires = CurTime() + duration,
    attacker = attacker ~= npc and bgNPC.Util.IsLivingEntity(attacker) and attacker or nil,
  }
end)

hook.Add('BGN_OnValidSpawnActor', 'BGN_SpawnDanger', function(_, data, _, pos)
  if SpawnDanger.IsBlocked(data, pos) then return true end
end)
