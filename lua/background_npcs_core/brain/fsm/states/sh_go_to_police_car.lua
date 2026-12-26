--[[
	Runs to the nearest car the actor may take and gets in. The name stays for compatibility; it is not police only.
	- A car it may board (VEHICLE:CanBoard): the one it left or an empty one of its group.
	- data.seize: when there is none, a car of another group (VEHICLE:CanSeize): the police confiscate it, a gangster
	  carjacks it. Whoever sits inside is thrown out (VEHICLE:Eject) and the car joins the actor's group.
	- data.after_state: the state once inside (default: defense with enemies, walk without).
	Started by the fight when the enemy drives (sv_defense.lua), and by modules/dv/sv_return_to_vehicle.lua.
--]]
local MAX_CAR_DIST_SQR = 1000 ^ 2
local ENTER_DIST_SQR = 70 ^ 2 -- to the car's hull, i.e. right at the door (the timeout ends a blocked walk)
local SEIZE_DIST_SQR = 250 ^ 2 -- at the door: close enough to pull the driver out
-- @param can string 'CanBoard' or 'CanSeize'
-- @return Entity|nil the nearest car within reach the actor may take that way
local function NearestCar(actor, can)
  local npc_pos = actor:GetNPC():GetPos()
  local best, best_dist
  for _, vehicle_provider in ipairs(bgNPC.DVCars or {}) do
    if vehicle_provider[can](vehicle_provider, actor) then
      local car = vehicle_provider:GetVehicle()
      local dist = npc_pos:DistToSqr(car:GetPos())
      if dist <= MAX_CAR_DIST_SQR and (not best_dist or dist < best_dist) then best, best_dist = car, dist end
    end
  end
  return best
end

local function Seize(actor, car)
  local vehicle_provider = BGN_VEHICLE:GetVehicleProvider(car)
  if not vehicle_provider or not vehicle_provider:CanSeize(actor) then return false end
  if actor:HasTeam('police') then
    actor:Voice('police_seize', 'npc/metropolice/vo/movealong.wav')
  elseif actor:HasTeam('bandits') then
    actor:Voice('gangster_carjack')
  end

  vehicle_provider:Eject(actor)
  -- someone could not get out: taking the seat beside them would only get the officer thrown out again
  if vehicle_provider:GetDriver() then return false end
  vehicle_provider:SetGroup(actor.data.vehicle_group or actor:GetVehicleGroup())
  return true
end

-- Check live targets again after the turn. A suspect may have died while boarding.
local function Leave(actor, data)
  local has_enemies = not actor:HasNoEnemies() or (data.enemies and #data.enemies > 0)
  local next_state = data.after_state or (has_enemies and 'defense' or 'walk')
  actor:SetState(next_state)
  if actor:HasState('go_to_police_car') then actor:SetState('walk', nil, true) end
end

hook.Add('BGN_OnEnterVehicle', 'BGN_GoToCarSeated', function(actor)
  if not actor:HasState('go_to_police_car') then return end
  Leave(actor, actor:GetStateData())
end)

bgNPC.States.Register('go_to_police_car', 'danger', {
  pre_start = function(actor, state, data)
    -- a car of its own first, a seized one only when there is none near
    local car, seize
    if data.replacement then
      car = data.replacement
      local provider = BGN_VEHICLE:GetVehicleProvider(car)
      if not provider or provider.replacement ~= actor or not provider:CanReplaceDriver(actor) then return true end
    else
      car = NearestCar(actor, 'CanBoard')
    end
    if not car and data.seize then car, seize = NearestCar(actor, 'CanSeize'), true end
    if not car then return true end
    -- Police must still receive reports and witness new offenses on the way back.
    local enemies
    if not actor:HasTeam('police') and actor.mechanics.enemies_controller then
      enemies = table.Copy(actor.enemies)
      actor:RemoveAllEnemies()
      actor.mechanics.enemies_controller = false
      local body = actor:GetBody()
      body:SetDisposition(body:GetEnemy(), D_NU)
    end
    return state, {
      car = car,
      seize = seize,
      replacement = data.replacement,
      enemies = enemies,
      after_state = data.after_state,
      timeout = CurTime() + 20
    }
  end,
  update = function(actor, state, data)
    local npc = actor:GetNPC()
    local car = data.car
    local pos = npc:GetPos()
    if actor:HasTeam('police') and bgNPC.Actor.Helpers.HasFootThreat(actor, pos) then
      Leave(actor, data)
      return
    end
    if not IsValid(car) or data.timeout < CurTime() then
      Leave(actor, data)
      return
    end

    if data.boarding then return end
    local dist = pos:DistToSqr(car:GetPos())
    if dist > MAX_CAR_DIST_SQR then
      Leave(actor, data)
      return
    end
    if data.seize then
      if dist > SEIZE_DIST_SQR then
        actor:WalkToTarget(car, 'run')
        return
      end
      if not Seize(actor, car) then
        Leave(actor, data)
        return
      end
    else
      local door = car:NearestPoint(pos)
      local at_door = pos:DistToSqr(door) <= ENTER_DIST_SQR
      if not at_door and data.next_check and data.next_check > CurTime() then return end
      local provider = BGN_VEHICLE:GetVehicleProvider(car)
      local available
      if data.replacement then
        available = provider and provider.replacement == actor and provider:CanReplaceDriver(actor)
      else
        available = provider and provider:CanBoard(actor)
      end
      if not available then
        Leave(actor, data)
        return
      end
      if not at_door then
        data.next_check = CurTime() + .5
        -- WalkToTarget stops 150 units from the origin, often short of a side door.
        if not data.next_move or data.next_move <= CurTime() then
          actor:WalkToPos(door, 'run')
          data.next_move = CurTime() + 2
        end
        return
      end
    end

    -- boarding is visible (turn to the car): stay in the state until the actor is seated (BGN_OnEnterVehicle above), or the timeout
    local delay = actor:EnterVehicle(car, true)
    if not delay then
      Leave(actor, data)
      return
    end

    data.boarding = true
    data.timeout = math.min(data.timeout, CurTime() + delay + 2)
  end,
  stop = function(actor, state, data)
    if data.replacement then
      local provider = BGN_VEHICLE:GetVehicleProvider(data.car)
      if provider and provider.replacement == actor then provider.replacement = nil end
    end
    if data.enemies then
      actor.mechanics.enemies_controller = true
      for _, enemy in ipairs(data.enemies) do
        actor:AddEnemy(enemy)
      end
    end

    actor:WalkToTarget(nil)
  end
})
