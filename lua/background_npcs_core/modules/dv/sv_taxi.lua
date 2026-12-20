util.AddNetworkString('BGN_TaxiStops')
util.AddNetworkString('BGN_TaxiRoute')

-- A distant sign may be outside the caller's PVS. Only return public stations,
-- and leave dispatch, route selection and payment to DV's existing messages.
net.Receive('BGN_TaxiStops', function(_, ply)
  local dvd = DecentVehicleDestination
  if not dvd or not dvd.TaxiStations or not GetConVar('bgn_enable_dv_support'):GetBool() then return end
  if (ply.bgnTaxiRequest or 0) > CurTime() then return end
  ply.bgnTaxiRequest = CurTime() + .25
  local source = net.ReadEntity()
  if not IsValid(source) then return end
  local origin
  if dvd.TaxiStations[source] then
    if ply:GetPos():DistToSqr(source:GetPos()) > 256 ^ 2 then return end
    origin = source:GetStationName()
  elseif not source.IsDVTaxiDriver or source.Caller ~= ply then
    return
  end

  local has_taxi = false
  for driver in pairs(dvd.TaxiDrivers or {}) do
    if IsValid(driver) and IsValid(driver.v) then
      has_taxi = true
      break
    end
  end
  if not has_taxi then return end

  local stops = {}
  local seen = {}
  for station in pairs(dvd.TaxiStations) do
    if not IsValid(station) then continue end
    local name = station:GetStationName()
    if name == '' or #name > 200 or name == origin or seen[name] then continue end
    seen[name] = true
    stops[#stops + 1] = station
    if #stops == 255 then break end
  end

  net.Start('BGN_TaxiStops')
  net.WriteEntity(source)
  net.WriteUInt(#stops, 8)
  for _, station in ipairs(stops) do
    net.WriteString(station:GetStationName())
    net.WriteVector(station:GetPos())
  end
  net.Send(ply)
end)

-- DV consumes its path from the tail. Send the remaining road in driving order,
-- even when the dispatched car is not yet networked to its caller.
local function SendRoute(driver, ply)
  local path = driver.WaypointList
  local points = {}
  local function Append(point)
    if point and point.Target ~= points[#points] then points[#points + 1] = point.Target end
  end
  local trip = driver.bgnTaxiTrip
  -- The last DV point is a continuation after the stop, not part of this fare.
  if not driver.WaitForCaller then
    Append(driver.Waypoint)
    if #path > 0 then Append(driver.NextWaypoint) end
    for i = #path, 2, -1 do Append(path[i]) end
  end

  local car = driver.v
  local sign = trip and trip.pickup == driver.Coming and trip.sign
  if not IsValid(sign) then
    local goal = path[1] and path[1].Target or points[#points] or car:GetPos()
    sign = bgNPC.FindTaxiStation(driver, goal)
  end
  if not IsValid(sign) then return end

  net.Start('BGN_TaxiRoute')
  net.WriteEntity(car)
  net.WriteVector(car:WorldSpaceCenter())
  net.WriteBool(driver.Coming)
  net.WriteString(sign:GetStationName())
  net.WriteVector(sign:GetPos())
  net.WriteUInt(math.min(#points, 255), 8)
  for i = 1, math.min(#points, 255) do net.WriteVector(points[i]) end
  net.Send(ply)
end

timer.Create('BGN_TaxiRoute', .4, 0, function()
  local dvd = DecentVehicleDestination
  if not dvd or not dvd.TaxiDrivers or not GetConVar('bgn_enable_dv_support'):GetBool() then return end
  for driver in pairs(dvd.TaxiDrivers) do
    if not IsValid(driver) or not IsValid(driver.v) or not (driver.Coming or driver.Transporting) then continue end
    local ply = driver.Caller
    if not IsValid(ply) or not ply:IsPlayer() or ply:GetInfoNum('bgn_cl_taxi_route', 1) == 0 then continue end
    if driver.WaitForCaller or (driver.Transporting and not ply:InVehicle()) then continue end
    SendRoute(driver, ply)
  end
end)
