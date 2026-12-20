-- Glide and simfphys can move and rotate the rendered camera independently of server aim.
local channel = 'bgn_vehicle_view'
if CLIENT then
  local next_update = 0
  local enabled = GetConVar('bgn_enable')
  -- Observe the final view without overriding either vehicle base's camera hook.
  hook.Add('RenderScene', 'BGN_VehicleView', function(origin, angles)
    if CurTime() < next_update or not enabled:GetBool() then return end
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:InVehicle() then return end
    next_update = CurTime() + 0.1
    bgNPC.Net.SendToServer(channel, ply:GetVehicle(), origin - ply:EyePos(), angles:Forward())
  end)
  return
end

local views = {}
bgNPC.Net.Receive(channel, function(ply, seat, offset, forward)
  if seat ~= ply:GetVehicle() or not IsValid(seat) then return end
  if not isvector(offset) or not isvector(forward) then return end
  local length = forward:LengthSqr()
  if not (offset:LengthSqr() <= 1500 ^ 2 and length > 0.99 and length < 1.01) then return end
  views[ply] = {seat = seat, offset = offset, forward = forward, expires = CurTime() + 0.35}
end)

local function ClearView(ply)
  views[ply] = nil
end

hook.Add('PlayerLeaveVehicle', 'BGN_VehicleView', ClearView)
hook.Add('PlayerDisconnected', 'BGN_VehicleView', ClearView)

-- A parented seat and its passenger can both report zero velocity at road speed.
function bgNPC.SpawnVehicleVelocity(ply)
  local seat = ply:GetVehicle()
  if not IsValid(seat) then return end
  local parent = seat:GetParent()
  return (IsValid(parent) and parent or seat):GetVelocity()
end

-- Ignore parking manoeuvres and small physics movements.
function bgNPC.DrivingVelocity(ply)
  local velocity = bgNPC.SpawnVehicleVelocity(ply)
  if velocity and velocity:LengthSqr() > 200 ^ 2 then return velocity end
end

-- Ignore vertical motion outside vehicles so jumping cannot trigger early recycling.
function bgNPC.SpawnTravelVelocity(ply)
  if ply:InVehicle() then return bgNPC.DrivingVelocity(ply) end
  local velocity = ply:GetVelocity()
  if velocity.x ^ 2 + velocity.y ^ 2 > 200 ^ 2 then
    return Vector(velocity.x, velocity.y, 0)
  end
end

-- Follow the moving seat between reports. Until a fresh report arrives, require cover in every direction.
function bgNPC.SpawnView(ply)
  local view = views[ply]
  if view and view.seat == ply:GetVehicle() and view.expires > CurTime() then
    return ply:EyePos() + view.offset, view.forward
  end
  return ply:EyePos()
end

function bgNPC.InSpawnView(ply, point)
  if not ply:InVehicle() then return bgNPC.Vision.PlayerCanSeePos(ply, point) end
  local eye, forward = bgNPC.SpawnView(ply)
  return not forward or forward:Dot(point - eye) >= 0
end
