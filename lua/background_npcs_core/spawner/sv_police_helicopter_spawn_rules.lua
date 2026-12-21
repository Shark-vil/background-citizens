local lift = Vector(0, 0, 500)
-- The Apache raises itself another 150 units in Initialize, after the visibility check.
local offset = Vector(0, 0, 150)
local mins, maxs = Vector(-401, -286, -96), Vector(290, 286, 208)

function bgNPC.CanSpawnPoliceHelicopter(position)
  local raised = position + lift
  local origin = raised + offset
  if not util.IsInWorld(origin) or not bgNPC:IsHiddenSpawnPosition(raised) or not bgNPC:IsHiddenSpawnPosition(origin) then return false end
  local trace = util.TraceHull({start = origin, endpos = origin, mins = mins, maxs = maxs, mask = MASK_NPCSOLID})
  return not trace.Hit
end

hook.Add('BGN_PreSpawnActor', 'BGN_SetPoliceHelicopterUpperPosition', function(npc, npc_type, data)
  if npc_type ~= 'police_helicopter' then return end
  local pos = npc:GetPos()
  npc:SetPos(pos + lift)
  if data.class == 'npc_apache_scp_sb' then
    npc.ConstOnly = true
    npc.RocketLock = true
    npc.StartHealth = 300
  end
end)

timer.Create('BGN_PoliceHelicopterSetTarget', 1, 0, function()
  for _, actor in ipairs(bgNPC.Actors.GetByType('police_helicopter')) do
    if actor:IsAlive() and actor.class == 'npc_apache_scp_sb' then
      local enemy = actor:GetEnemy()
      if IsValid(enemy) then actor:GetNPC().ConstTarget = enemy end
    end
  end
end)
