local lift = Vector(0, 0, 500)
-- The Apache raises itself another 150 units in Initialize, after the visibility check.
local offset = Vector(0, 0, 150)
local mins, maxs = Vector(-401, -286, -96), Vector(290, 286, 208)
local min_player_distance_sqr = 1200 ^ 2
local police_material = 'models/bgn/police_apache'

resource.AddFile('materials/' .. police_material .. '.vmt')
resource.AddFile('materials/' .. police_material .. '.vtf')

local function IsFarEnoughFromPlayers(position)
  for _, ply in ipairs(player.GetAll()) do
    if not ply:Alive() then continue end
    local player_pos = ply:GetPos()
    local dx, dy = position.x - player_pos.x, position.y - player_pos.y
    if dx * dx + dy * dy < min_player_distance_sqr then return false end
  end
  return true
end

function bgNPC.CanSpawnPoliceHelicopter(position)
  if not IsFarEnoughFromPlayers(position) then return false end
  local raised = position + lift
  local origin = raised + offset
  if not util.IsInWorld(origin) or not bgNPC:IsHiddenSpawnPosition(raised) or not bgNPC:IsHiddenSpawnPosition(origin) then return false end
  local trace = util.TraceHull({start = origin, endpos = origin, mins = mins, maxs = maxs, mask = MASK_NPCSOLID})
  return not trace.Hit
end

-- Candidate selection can yield. Revalidate distance and the final hull before the entity is created.
hook.Add('BGN_OnValidSpawnActor', 'BGN_CheckPoliceHelicopterSpawn', function(npc_type, _, _, position)
  if npc_type == 'police_helicopter' and not bgNPC.CanSpawnPoliceHelicopter(position) then return true end
end)

hook.Add('BGN_PreSpawnActor', 'BGN_SetPoliceHelicopterUpperPosition', function(npc, npc_type, data)
  if npc_type ~= 'police_helicopter' then return end
  local pos = npc:GetPos()
  npc:SetPos(pos + lift)
  if data.class == 'npc_apache_scp_sb' then
    -- Older Apache versions still use the original BGN cleanup path.
    npc.BGNPoliceHelicopter = npc.UpdateApacheRetreat ~= nil
    npc.ConstOnly = true
    npc.RocketLock = true
    npc.StartHealth = 300
  end
end)

hook.Add('BGN_InitActor', 'BGN_PoliceHelicopterLivery', function(actor)
  if actor:GetType() ~= 'police_helicopter' then return end
  local npc = actor:GetNPC()
  if npc:GetClass() ~= 'npc_apache_scp_sb' then return end
  for index, name in ipairs(npc:GetMaterials()) do
    -- The model also searches the stock Combine_Helicopter directory for this slot.
    if string.GetFileFromFilename(name):lower() == 'combine_helicopter01' then
      npc:SetSubMaterial(index - 1, police_material)
      return
    end
  end
end)

timer.Create('BGN_PoliceHelicopterSetTarget', 1, 0, function()
  for _, actor in ipairs(bgNPC.Actors.GetByType('police_helicopter')) do
    if actor:IsAlive() and actor.class == 'npc_apache_scp_sb' and not actor:GetNPC().BGNPoliceHelicopter then
      local enemy = actor:GetEnemy()
      if IsValid(enemy) then actor:GetNPC().ConstTarget = enemy end
    end
  end
end)
