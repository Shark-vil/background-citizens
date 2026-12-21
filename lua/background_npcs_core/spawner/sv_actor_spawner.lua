local StopAnimator = bgNPC.Animator.Stop
--
-- bgNPC:IsValidSpawnArea is defined in modules/spawner/actors/sv_zone_spawner.lua,
-- alongside the rest of the spawn-area/zone system.
function bgNPC:ActorSpawnOnPosition(npc_type, position)
  if not bgNPC:IsValidSpawnArea(npc_type, position) then return end
  if not bgNPC:IsHiddenSpawnPosition(position) then return end
  local actor = bgNPC:SpawnActor(npc_type, position, false, true)
  if not actor or not actor:IsAlive() then return end
  if npc_type == 'tank_driver' then
    local _, target = bgNPC:GetWantedSpawnCenter(actor:GetData().wanted_level)
    if not target or not bgNPC:SpawnVehicleWithActor(actor, false, target) then actor:Remove() end
    return
  end

  if not bgNPC:EnterActorInExistVehicle(actor) then bgNPC:SpawnVehicleWithActor(actor) end
  -- actor:RandomState()
end

-- Wanted-only actors appear (and are moved) near the newest wanted target at their level or above.
-- @return Vector|nil, Entity|nil
function bgNPC:GetWantedSpawnCenter(wanted_level)
  local wanted_list = bgNPC.Modules.Get('wanted'):GetAllWanted()
  for i = #wanted_list, 1, -1 do
    local wanted = wanted_list[i]
    if wanted and IsValid(wanted.target) and wanted.level >= wanted_level then return wanted.target:GetPos(), wanted.target end
  end
end

-- Break the client's interpolation history across a teleport. Otherwise a single
-- frame can draw the body on the road between two completely hidden positions.
local function ResetTeleportInterpolation(npc)
  if npc:GetNoDraw() and not npc.bgn_teleport_hidden then return end
  npc.bgn_teleport_hidden = true
  npc:SetNoDraw(true)
  bgNPC.Util.EntityTimer(npc, 'teleport_visibility', 0.1, 1, function(body)
    body.bgn_teleport_hidden = nil
    if not body:GetNW2Bool('bgn_knocked_down', false) then body:SetNoDraw(false) end
  end)
end

function bgNPC:RespawnActor(actor, spawn_position, func)
  if not actor or not actor:IsAlive() or actor.siege or bgNPC.Combat.IsInCombatRadius(actor) then
    if func and isfunction(func) then func(false) end
    return
  end

  if not bgNPC:IsHiddenSpawnPosition(spawn_position, actor:GetNPC()) then
    if func and isfunction(func) then func(false) end
    return
  end

  -- if bgNPC.Util.IsVectorInWater(spawn_position) then
  -- 	if func and isfunction(func) then func(false) end
  -- 	return
  -- end
  local npc = actor:GetNPC()
  local old_pos = npc:GetPos()
  npc:SetPos(spawn_position)
  npc:PhysWake()
  if bgNPC:NPCIsStuck(npc) then
    npc:SetPos(old_pos)
    npc:PhysWake()
    if func and isfunction(func) then func(false) end
    return
  end

  StopAnimator(npc)
  ResetTeleportInterpolation(npc)
  actor:CallStateAction(nil, 'stop', actor:GetState(), actor:GetStateData())
  actor.anim_action = nil
  actor:ResetSequence()
  local state_data = actor:GetStateData()
  if state_data.updateMovementTypeDelay then state_data.updateMovementTypeDelay = 0 end
  if state_data.updateTargetPointDelay then state_data.updateTargetPointDelay = 0 end
  hook.Run('BGN_RespawnActor', actor, spawn_position)
  if func and isfunction(func) then func(true) end
end

local function InitActorsSpawner(delay)
  bgNPC.Tasks.Add('bgn_actors_spawner_process', function(yield, wait)
    while true do
      wait(delay)
      local bgn_enable = GetConVar('bgn_enable'):GetBool()
      if not bgn_enable or player.GetCount() == 0 then continue end
      bgNPC.Actors.ClearRemoved()
      for npc_type in pairs(bgNPC.cfg.actors) do
        yield()
        -- resolved: an inherited field (respawn_delay of the gangs) counts like an own one
        local npc_data = bgNPC.Config.GetActor(npc_type)
        if not npc_data then continue end
        if not bgNPC.Config.IsTypeActive(npc_type) or npc_data.hidden then continue end
        local max_limit = bgNPC.Config.GetPopulationLimit(npc_type)
        if max_limit == 0 or bgNPC.Actors.Count(npc_type) >= max_limit then continue end
        local pos
        local wanted_level = bgNPC.Config.GetWantedLevel(npc_data)
        if wanted_level then
          pos = bgNPC:GetWantedSpawnCenter(wanted_level)
          if not pos then continue end
        end

        if npc_data.validator then
          local result = npc_data.validator(npc_data, npc_type)
          if isbool(result) and not result then continue end
        end

        local spawn_delayer = bgNPC.respawn_actors_delay[npc_type]
        if npc_data.respawn_delay and spawn_delayer and spawn_delayer.count ~= 0 then
          if spawn_delayer.time < CurTime() then
            bgNPC.respawn_actors_delay[npc_type].time = CurTime() + npc_data.respawn_delay
            bgNPC.respawn_actors_delay[npc_type].count = spawn_delayer.count - 1
          else
            continue
          end
        end

        local node_position = bgNPC:FindSpawnPositionAsync({
          position = pos,
          accept = npc_type == 'police_helicopter' and bgNPC.CanSpawnPoliceHelicopter or nil
        })

        if node_position then bgNPC:ActorSpawnOnPosition(npc_type, node_position) end
      end
    end
  end)
end

InitActorsSpawner(GetConVar('bgn_spawn_period'):GetFloat())
cvars.AddChangeCallback('bgn_spawn_period', function(_, _, new_value) InitActorsSpawner(tonumber(new_value)) end, 'bgn_spawn_period')
hook.Add('BGN_InitActor', 'BGN_CheckActorSpawnWantedLevel', function(actor)
  if not actor:HasTeam('police') then return end
  local wanted_level = bgNPC.Config.GetWantedLevel(actor:GetData())
  if wanted_level then
    local asset = bgNPC.Modules.Get('wanted')
    local wanted_list = asset:GetAllWanted()
    for i = 1, #wanted_list do
      local WantedClass = wanted_list[i]
      if WantedClass.level >= wanted_level then
        actor:AddEnemy(WantedClass.target)
        if actor:GetState() ~= 'defense' then
          actor:SetState('defense')
          bgNPC.Util.Log('Spawn wanted level actor - ' .. actor:GetType(), 'Actor | Spawn')
        end
      end
    end
  end
end)
