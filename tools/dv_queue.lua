-- Isolated SERVER fixture. Run with ambient traffic disabled and a clear link.
assert(game.SinglePlayer() and game.GetMap() == 'gm_bigcity_improved')
local nodes = DecentVehicleDestination.Waypoints
local origin = nodes[282].Target
assert(origin:Distance(Vector(1495, 5622, -11144)) < 10, 'Expected the bundled Bigcity layout')
local classes = {
  'simfphys_gta_sa_sabre', 'declasse_merit', 'lvs_wheeldrive_2108',
  'declasse_merit', 'lvs_wheeldrive_2108', 'simfphys_gta_sa_sabre'
}
for _, class in ipairs(classes) do assert(bgNPC.Util.VehicleClassExists(class), class) end

local observer = player.GetHumans()[1]
local previous = observer:GetPos()
local cars, drivers, cleared = {}, {}, {}
local timerName = 'BGN.MixedQueue'
assert(not timer.Exists(timerName), 'Queue fixture already running')
observer:SetPos(origin + Vector(350, -2100, 80))

local function Remove(i)
  if drivers[i] and drivers[i]:IsAlive() then drivers[i]:Remove() end
  if IsValid(cars[i]) then cars[i]:Remove() end
end

local function Finish(reason)
  timer.Remove(timerName)
  for i = 1, #classes do Remove(i) end
  if IsValid(observer) then observer:SetPos(previous) end
  file.CreateDir('bgn_dv_lab')
  file.Write('bgn_dv_lab/queue.json', util.TableToJSON({
    passed = reason == nil, error = reason, exits = cleared
  }, true))
end

local started = CurTime()
local function Sample()
  local elapsed = CurTime() - started
  local remaining = 0
  for i, class in ipairs(classes) do
    if cleared[i] then continue end
    remaining = remaining + 1
    local car = cars[i]
    if not car then
      local y = i <= 3 and -1600 + (i - 1) * 480 or -2450 - (i - 4) * 480
      car = bgNPC:SpawnVehicle(class, origin + Vector(0, y, 40), Angle(0, i <= 3 and -90 or 90, 0))
      assert(IsValid(car), 'Spawn failed for ' .. class)
      cars[i] = car
    elseif not IsValid(car) then
      error('Vehicle disappeared before exit ' .. i)
    elseif not drivers[i] and elapsed >= 1 then
      local npc = ents.Create('npc_citizen')
      npc:SetPos(car:GetPos() + Vector(120, 0, 0))
      npc:Spawn()
      local actor = bgNPC.Actor.Create(npc, 'citizen', nil, false, true)
      drivers[i] = actor
      actor.eternal = true
      local provider = BGN_VEHICLE:Instance(car, 'residents', 'citizen')
      BGN_VEHICLE:AddToList(provider)
      actor:EnterVehicle(car)
    elseif elapsed >= 2 then
      local ai = car.DecentVehicle
      assert(IsValid(ai) and ai.bgnRoadHull, 'Missing road controller for ' .. class)
      if not ai.bgnQueueFixture then
        ai.bgnQueueFixture = true
        ai.PrevWaypoint = nodes[282]
        ai.Waypoint = nodes[283]
        ai.NextWaypoint = nodes[nodes[283].Neighbors[1]]
        if i > 3 then
          ai.PrevWaypoint = nodes[283]
          ai.Waypoint = {Target = origin, SpeedLimit = 280, Neighbors = {}}
          ai.NextWaypoint = {Target = origin + Vector(0, 600, 0), SpeedLimit = 200, Neighbors = {}}
        end
        ai.WaypointList = {}
        ai.WaitUntilNext, ai.Emergency = started + 3, 0
      end
      local distance = origin.y - car:GetPos().y
      if (i <= 3 and distance > 3600) or (i > 3 and distance < 450) then
        cleared[i] = elapsed
        Remove(i)
      end
    end
  end
  if remaining == 0 then return Finish() end
  assert(elapsed < 60, 'Queue did not clear in 60 seconds')
end

timer.Create(timerName, .1, 0, function()
  local ok, err = xpcall(Sample, debug.traceback)
  if not ok then Finish(err) end
end)
