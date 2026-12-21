local enabled = GetConVar('bgn_cl_taxi_route')
local route
local core = Material('color')
local line = Color(80, 207, 193, 148)
local cyan = Color(109, 222, 209)
local dark = Color(10, 23, 34, 226)
local lift = Vector(0, 0, 14)

-- Snapshots expire automatically on arrival, cancellation or loss of the taxi.
net.Receive('BGN_TaxiRoute', function()
  if not enabled:GetBool() then return end
  local car = net.ReadEntity()
  local pos = net.ReadVector()
  local pickup = net.ReadBool()
  local name = net.ReadString()
  local goal = net.ReadVector()
  local points = {}
  for i = 1, net.ReadUInt(8) do points[i] = net.ReadVector() + lift end
  points[#points + 1] = goal + lift
  route = {car = car, pos = pos, name = name, goal = goal, pickup = pickup,
    points = points, expires = CurTime() + 1.2}
end)

local function Active()
  if not route then return false end
  if route.expires < CurTime() or not enabled:GetBool() then
    route = nil
    return false
  end
  local pos = IsValid(route.car) and route.car:WorldSpaceCenter() or route.pos
  -- Keep guidance on nearby parallel streets until the final approach.
  return #route.points > 3 or pos:DistToSqr(route.goal) > 320 ^ 2
end

hook.Add('PostDrawTranslucentRenderables', 'BGN_TaxiRoute', function(depth, sky)
  if depth or sky or not Active() then return end
  local center = IsValid(route.car) and route.car:WorldSpaceCenter() or route.pos
  -- Project below the cabin even when the cab is outside the client's PVS.
  local ground = util.TraceLine({
    start = center,
    endpos = center - vector_up * 256,
    mask = MASK_SOLID_BRUSHONLY
  })
  local start = Vector(center.x, center.y, route.points[1].z)
  if ground.Hit and not ground.StartSolid then start = ground.HitPos + lift end

  render.SetMaterial(core)
  for _, point in ipairs(route.points) do
    if start:DistToSqr(point) > 1 then
      render.DrawBeam(start, point, 2, 0, 1, line)
    end
    start = point
  end
end)

hook.Add('HUDPaint', 'BGN_TaxiGuidance', function()
  if not Active() then return end
  local pos = IsValid(route.car) and route.car:WorldSpaceCenter() or route.pos
  local target = route.pickup and pos or route.points[1]
  local distance = pos:Distance(route.goal)
  local origin = route.pickup and EyePos() or pos
  local heading = (target - origin):Angle().y
  local angle = math.rad(math.AngleDifference(heading, EyeAngles().y))
  local x, y = ScrW() / 2, 54
  local dx, dy = -math.sin(angle), -math.cos(angle)
  local label = language.GetPhrase(route.pickup and 'bgn.taxi.pickup' or 'bgn.taxi.destination')
  local text = route.name .. '    ' .. math.Round(distance * .0254) .. ' m'
  surface.SetFont('BGN_TaxiLabel')
  local width = math.max(240, surface.GetTextSize(text) + 82, surface.GetTextSize(label) + 82)
  draw.RoundedBox(12, x - width / 2, y - 30, width, 60, dark)
  local left = x - width / 2 + 30
  surface.SetDrawColor(cyan)
  draw.NoTexture()
  surface.DrawPoly({
    {x = left + dx * 16, y = y + dy * 16},
    {x = left - dx * 11 - dy * 10, y = y - dy * 11 + dx * 10},
    {x = left - dx * 6, y = y - dy * 6},
    {x = left - dx * 11 + dy * 10, y = y - dy * 11 - dx * 10}
  })
  draw.SimpleText(label, 'BGN_TaxiLabel', left + 30, y - 11, cyan, 0, 1)
  draw.SimpleText(text, 'BGN_TaxiLabel', left + 30, y + 10, color_white, 0, 1)
end)
