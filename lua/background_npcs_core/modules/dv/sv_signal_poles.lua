-- Opt in by map and DV approach ID. Coordinates are the curb anchors in the bundled graph.
local mounts = {
  gm_bigcity_improved = {
    [3] = Vector(-1628.34, -3492.11, -11135.97),
    [32] = Vector(-1749.96, -3988.77, -11135.97),
    [146] = Vector(-1039.54, -3560.95, -11139.97),
    [395] = Vector(-1195.48, -4151.43, -11135.97),
    [28] = Vector(-3700.14, -3561.34, -11135.97),
    [1198] = Vector(-3879.32, -4219.30, -11135.97),
    [1199] = Vector(-4528.51, -3988.39, -11135.97),
    [1200] = Vector(-3606.76, -5736.59, -11135.97),
    [385] = Vector(-4310.29, -5644.70, -11135.97),
    [487] = Vector(-3883.04, -6373.32, -11135.97),
    [741] = Vector(-4510.16, -6165.83, -11135.97),
    [1201] = Vector(3179.99, -5420.88, -11135.97),
    [448] = Vector(2965.79, -6165.55, -11135.97),
    [581] = Vector(3762.65, -5736.95, -11135.97),
    [626] = Vector(3606.42, -6441.90, -11135.97),
    [256] = Vector(4837.65, 6444.54, -11135.97),
    [1202] = Vector(4627.73, 5928.43, -11135.97),
    [1203] = Vector(5271.19, 5646.21, -11135.97),
    [1004] = Vector(5504.32, 6360.78, -11135.97),
  }
}

local anchors = mounts[game.GetMap()]
if not anchors then return end

local MODEL = 'models/bgn/signal_pole.mdl'
local HEAD_HEIGHT = 120
resource.AddFile(MODEL)
resource.AddFile('materials/models/bgn/pole_steel.vmt')
resource.AddFile('materials/models/bgn/pole_iron.vmt')
resource.AddFile('materials/models/bgn/pole_amber.vmt')

-- Match both the original DV placement and a graph saved with the head already mounted.
-- A customized graph may reuse the same waypoint ID at a different location.
local function Mount(light, base)
  if not IsValid(light) or light:GetClass() ~= 'ent_dv_traffic_light' or IsValid(light.bgnPole) then return end
  local pos = light:GetPos()
  local head = base + Vector(0, 0, HEAD_HEIGHT)
  if pos:DistToSqr(base + Vector(0, 0, 19)) > 2 ^ 2 and pos:DistToSqr(head) > 2 ^ 2 then return end

  local pole = ents.Create('prop_dynamic_override')
  if not IsValid(pole) then return end
  pole:SetModel(MODEL)
  pole:SetPos(base)
  pole:SetKeyValue('solid', '0')
  pole.DoNotDuplicate = true
  pole:Spawn()
  if not IsValid(pole) then return end

  -- DV owns the signal, its phases and its waypoint references. Remove the support with it.
  light:DeleteOnRemove(pole)
  light.bgnPole = pole
  local phys = light:GetPhysicsObject()
  if IsValid(phys) then phys:EnableMotion(false) end
  light:SetPos(head)
end

local function MountSignals()
  if not DecentVehicleDestination or not GetConVar('bgn_enable_dv_support'):GetBool() then return end
  if not util.IsValidModel(MODEL) then return end
  for id, base in pairs(anchors) do
    local waypoint = DecentVehicleDestination.Waypoints[id]
    if waypoint then Mount(waypoint.TrafficLight, base) end
  end
end

-- DV has linked the new signals before this hook. Also cover BGN reloads after DV initialization.
hook.Add('Decent Vehicle: OnLoadWaypoints', 'BGN_MountSignals', MountSignals)
MountSignals()
