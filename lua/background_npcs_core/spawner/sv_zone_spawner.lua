bgNPC.SPAWN_AREA_MODE_DEFAULT = 'default'
bgNPC.SPAWN_AREA_MODE_BLOCKED = 'blocked'
bgNPC.SPAWN_AREA_MODE_BOOSTED = 'boosted'
local AREA_MODE_DEFAULT = bgNPC.SPAWN_AREA_MODE_DEFAULT
local AREA_MODE_BLOCKED = bgNPC.SPAWN_AREA_MODE_BLOCKED
local AREA_MODE_BOOSTED = bgNPC.SPAWN_AREA_MODE_BOOSTED
local valid_modes = {
  allowed = true,
  [AREA_MODE_DEFAULT] = true,
  [AREA_MODE_BLOCKED] = true,
  [AREA_MODE_BOOSTED] = true
}

function bgNPC.SpawnAreaPath(map)
  return 'background_npcs/spawn_area/' .. (map or game.GetMap()) .. '.dat'
end

local file_path = bgNPC.SpawnAreaPath()
local function SanitizeAreaActors(actors)
  local sanitized = {}
  if istable(actors) then
    for actorType, value in pairs(actors) do
      if not isstring(actorType) then continue end
      if istable(value) then
        local mode = value.mode
        if not valid_modes[mode] then mode = AREA_MODE_DEFAULT end
        local count = math.Clamp(math.floor(tonumber(value.count) or 0), 0, 200)
        if count ~= count then count = 0 end
        if mode ~= AREA_MODE_DEFAULT then
          sanitized[actorType] = {
            mode = mode,
            count = count
          }
        end
      elseif value == false then
        -- Legacy format from the old tool: `false` meant "blocked"
        sanitized[actorType] = {
          mode = AREA_MODE_BLOCKED,
          count = 0
        }
      end
    end
  end
  return sanitized
end

local function Channel(value, fallback)
  if not isnumber(value) or value ~= value then return fallback end
  return math.Clamp(math.Round(value), 0, 255)
end

-- Normalize disk and editor input without mutating the tool's corner vectors.
local function MakeArea(name, first, last, actors, options)
  if not isstring(name) or string.Trim(name) == '' then return end
  if not isvector(first) or not isvector(last) then return end
  if not (first:LengthSqr() < math.huge and last:LengthSqr() < math.huge) then return end
  local low, high = Vector(first), Vector(last)
  OrderVectors(low, high)
  options = istable(options) and options or {}
  local color = istable(options.color) and options.color or {}
  local combat = options.combat
  if combat ~= 'pause' and combat ~= 'stop' then combat = 'continue' end
  return {
    name = name,
    startPoint = low,
    endPoint = high,
    actors = SanitizeAreaActors(actors),
    restricted = options.restricted == true,
    combat = combat,
    tags = isstring(options.tags) and string.Trim(options.tags) or '',
    color = Color(Channel(color.r, 90), Channel(color.g, 170), Channel(color.b, 255))
  }
end

function bgNPC:LoadSpawnAreas()
  local areas = {}
  if SERVER and file.Exists(file_path, 'DATA') then
    local readData = file.Read(file_path, 'DATA')
    local ok, decoded = pcall(util.JSONToTable, readData, false, true)
    if ok and istable(decoded) then
      for areaName, area in pairs(decoded) do
        if istable(area) then
          areas[areaName] = MakeArea(areaName, area.startPoint, area.endPoint, area.actors, area)
        end
      end
    end
  end

  bgNPC.SpawnArea = areas
  return areas
end

if SERVER then
  if not file.Exists('background_npcs/spawn_area', 'DATA') then file.CreateDir('background_npcs/spawn_area') end
  function bgNPC:SaveSpawnAreas()
    file.Write(file_path, util.TableToJSON(bgNPC.SpawnArea, true))
  end

  -- Saving replaces the named area and clears any combat pause for it.
  function bgNPC:SetSpawnArea(areaName, startPoint, endPoint, actors, options)
    local area = MakeArea(areaName, startPoint, endPoint, actors, options)
    if not area then return end
    bgNPC.SpawnArea[areaName] = area
    bgNPC:SaveSpawnAreas()
    return area
  end

  function bgNPC:RemoveSpawnArea(areaName)
    if not bgNPC.SpawnArea[areaName] then return false end
    bgNPC.SpawnArea[areaName] = nil
    bgNPC:SaveSpawnAreas()
    return true
  end
end

function bgNPC:GetSpawnAreas()
  return bgNPC.SpawnArea
end

function bgNPC:GetSpawnArea(areaName)
  return bgNPC.SpawnArea[areaName]
end

function bgNPC:GetAreaActorMode(area, actorType)
  local entry = area.actors[actorType]
  if not entry then
    if area.restricted then return AREA_MODE_BLOCKED, 0 end
    return AREA_MODE_DEFAULT, 0
  end
  return entry.mode, entry.count
end

function bgNPC:GetSpawnAreasAtPosition(position)
  local list = {}
  for _, area in pairs(bgNPC.SpawnArea) do
    if position:WithinAABox(area.startPoint, area.endPoint) then table.insert(list, area) end
  end
  return list
end

-- Combat state belongs to this instance only. Replacing the box resets it.
local pausedUntil = setmetatable({}, { __mode = 'k' })
local function IsCombatant(ent)
  return IsValid(ent) and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot())
end

-- A hit across a boundary affects both the shooter and victim zones.
hook.Add('PostEntityTakeDamage', 'BGN_SpawnAreaCombat', function(victim, damage, taken)
  if not taken or not next(bgNPC.SpawnArea) or not IsCombatant(victim) then return end
  local attacker = damage:GetAttacker()
  if attacker == victim or not IsCombatant(attacker) then return end
  for _, area in pairs(bgNPC.SpawnArea) do
    if area.combat ~= 'pause' and area.combat ~= 'stop' then continue end
    if victim:GetPos():WithinAABox(area.startPoint, area.endPoint)
      or attacker:GetPos():WithinAABox(area.startPoint, area.endPoint) then
      pausedUntil[area] = area.combat == 'stop' and math.huge or CurTime() + 30
    end
  end
end)

local function CountAliveInArea(area, actorType)
  local count = 0
  local actors = bgNPC.Actors.GetByType(actorType)
  for i = 1, #actors do
    local actor = actors[i]
    if actor:IsAlive() then
      local npc = actor:GetNPC()
      if IsValid(npc) and npc:GetPos():WithinAABox(area.startPoint, area.endPoint) then count = count + 1 end
    end
  end
  return count
end

-- A restricted box with a positive Maintain rule is a patrol area.
-- Plain no-spawn boxes still allow pedestrians to pass through.
local function IsPatrolArea(area)
  if not area.restricted then return false end
  for _, entry in pairs(area.actors) do
    if entry.mode == AREA_MODE_BOOSTED and entry.count > 0 then return true end
  end
  return false
end

-- Keep the local complement on foot. Explicit removal and population limits win.
function bgNPC:IsPatrollingArea(actorType, position)
  for _, area in pairs(bgNPC.SpawnArea) do
    local mode, target = self:GetAreaActorMode(area, actorType)
    if area.restricted and mode == AREA_MODE_BOOSTED and target > 0
      and position:WithinAABox(area.startPoint, area.endPoint)
      and CountAliveInArea(area, actorType) <= target then return true end
  end
  return false
end

-- Build constraints once per walk order. Visitors already inside can walk out.
function bgNPC:GetPatrolFilter(actorType, origin)
  if not next(bgNPC.SpawnArea) then return end
  local rules = {}
  for _, area in pairs(bgNPC.SpawnArea) do
    if IsPatrolArea(area) then
      local inside = origin:WithinAABox(area.startPoint, area.endPoint)
      local mode, target = self:GetAreaActorMode(area, actorType)
      if inside and mode == AREA_MODE_BOOSTED and target > 0 then
        rules[area] = true
      elseif not inside and mode == AREA_MODE_BLOCKED then
        rules[area] = false
      end
    end
  end
  if not next(rules) then return end
  return function(position)
    for area, inside in pairs(rules) do
      if position:WithinAABox(area.startPoint, area.endPoint) ~= inside then return false end
    end
    return true
  end
end

-- Every overlapping area must permit automatic creation or relocation.
function bgNPC:IsValidSpawnArea(actorType, spawnPosition)
  for _, area in pairs(bgNPC.SpawnArea) do
    if spawnPosition:WithinAABox(area.startPoint, area.endPoint) then
      if (pausedUntil[area] or 0) > CurTime() then return false end
      local mode, target = bgNPC:GetAreaActorMode(area, actorType)
      if mode == AREA_MODE_BLOCKED then return false end
      if mode == AREA_MODE_BOOSTED and target > 0 and CountAliveInArea(area, actorType) >= target then return false end
    end
  end
  return true
end

bgNPC:LoadSpawnAreas()
-- Workshop autorun scripts can install defaults after the core loads.
hook.Add('InitPostEntity', 'BGN_LoadSpawnAreaDefaults', function() bgNPC:LoadSpawnAreas() end)

-- Give one underfilled zone first choice of the normal spawn or recycling slot.
-- Uniform sampling keeps the search to one box without starving later entries.
function bgNPC:FindZoneSpawnPosition(actorType, target)
  local selected
  local candidates = 0
  for _, area in pairs(bgNPC.SpawnArea) do
    local entry = area.actors[actorType]
    if not entry or entry.mode ~= AREA_MODE_BOOSTED or entry.count <= 0 then continue end
    if (pausedUntil[area] or 0) > CurTime() then continue end
    if CountAliveInArea(area, actorType) >= entry.count then continue end
    candidates = candidates + 1
    if math.random(candidates) == 1 then selected = area end
  end
  if not selected then return end

  local center = (selected.startPoint + selected.endPoint) / 2
  return self:FindSpawnPositionAsync({
    position = center,
    radius = center:Distance(selected.startPoint) + 1,
    bounds = selected,
    target = target,
    accept = function(position)
      if not position:WithinAABox(selected.startPoint, selected.endPoint) then return false end
      if actorType == 'police_helicopter' then return bgNPC.CanSpawnPoliceHelicopter(position) end
      return true
    end
  })
end
