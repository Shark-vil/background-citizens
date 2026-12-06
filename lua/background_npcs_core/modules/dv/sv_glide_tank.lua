local Wanted = bgNPC.Modules.Get('wanted')
local interval = 0.1
local aim = {}

function aim:GlideGetAimPos()
  return self.pos
end

hook.Add('BGN_OnValidSpawnActor', 'BGN_GlideTankWantedLevel', function(actor_type, data)
  if actor_type == 'tank_driver' and (not data.validator(data) or not bgNPC:GetWantedSpawnCenter(data.wanted_level)) then return true end
end)

timer.Create('BGN_GlideTankControl', interval, 0, function()
  if not Glide then return end
  for _, tank in ipairs(ents.FindByClass('gtav_rhino')) do
    if not tank.isBgnVehicle then continue end
    local provider = BGN_VEHICLE:GetVehicleProvider(tank)
    if not provider or provider.actor_type ~= 'tank_driver' then continue end

    local level = bgNPC.Config.GetWantedLevel(bgNPC.Config.GetActor('tank_driver'))
    if not level or not bgNPC:GetWantedSpawnCenter(level) then
      tank:Remove()
      continue
    end

    if IsValid(tank:GetDriver()) then continue end
    if tank:GetInputBool(1, 'attack') then tank:SetInputBool(1, 'attack', false) end
    local actor = provider:GetDriver()
    if not actor or tank:WaterLevel() >= 2 or tank:GetChassisHealth() <= 0 then continue end
    local enemy = actor:GetNearEnemy()
    local wanted = IsValid(enemy) and Wanted:GetWanted(enemy)
    if not wanted or wanted.level < level or enemy:Health() <= 0 then continue end

    local origin = tank:GetTurretOrigin()
    aim.pos = enemy:WorldSpaceCenter()
    if origin:DistToSqr(aim.pos) > 1600 ^ 2 then continue end

    local ang, aligned = tank:UpdateTurret(aim, interval, tank:GetTurretAngle())
    tank:SetTurretAngle(ang)
    tank:ManipulateTurretBones(ang)
    if not aligned then continue end
    local muzzle = tank:GetProjectileStartPos()
    tank.isCannonInsideWall = util.TraceLine(tank:GetTraceData(origin, muzzle)).Hit
    if tank.isCannonInsideWall then continue end
    local trace = util.TraceLine(tank:GetTraceData(muzzle, aim.pos))
    local hit = trace.Entity
    local seat = enemy:IsPlayer() and enemy:GetVehicle() or NULL
    if trace.Hit and hit ~= enemy and (not IsValid(seat) or (hit ~= seat and hit ~= seat:GetParent())) then continue end
    tank:SetCreator(provider:GetVehicleAI())
    tank:SetInputBool(1, 'attack', true)
  end
end)
