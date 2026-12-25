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
  if area.expires <= now then return true end
  -- The character can outlive both its walking body and its temporary DV visual.
  -- Health also reads the saved seat when the visual disappears before forced exit.
  local actor = area.actor
  if actor then return actor.is_removed or actor:Health() <= 0 end
  return area.attacker and not bgNPC.Util.IsLivingEntity(area.attacker)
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
    local attacker = area.actor and area.actor:GetNPC() or area.attacker
    if (attacker and attacker == victim) or IsExpired(area, now) then table.remove(areas, i) end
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
hook.Add('PlayerSilentDeath', 'BGN_SpawnDanger', ClearAttacker)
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
  if attacker == npc or not bgNPC.Util.IsLivingEntity(attacker) then attacker = nil end
  local killer = bgNPC.Actors.Get(attacker)
  if killer then attacker = nil end
  areas[#areas + 1] = {
    group = group,
    duration = duration_setting,
    radius = BindLimit(settings, 'radius'),
    pos = npc:GetPos(),
    expires = CurTime() + duration,
    actor = killer,
    attacker = attacker,
  }
end)

hook.Add('BGN_OnValidSpawnActor', 'BGN_SpawnDanger', function(_, data, _, pos)
  if SpawnDanger.IsBlocked(data, pos) then return true end
end)
