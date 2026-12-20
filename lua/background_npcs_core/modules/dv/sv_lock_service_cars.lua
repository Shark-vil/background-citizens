local LOCKED_SOUND = 'doors/handle_pushbar_locked1.wav'

-- Follow the active controller, not the passenger list. A passenger may outlive the driver.
local function IsReserved(car, seat)
  if not IsValid(car) then return false end
  if IsValid(seat) and IsValid(seat.BGN_DecentVehiclePassenger) then return true end
  local ai = car.DecentVehicle
  local provider = IsValid(ai) and ai.bgnProvider
  if provider and provider.ai == ai and provider:GetDriver() then
    if provider.ai_class == 'npc_dvbgn_police' then return true end
    if car.IsGlideVehicle then return seat == car.seats[1] end
    if car.IsSimfphyscar then return seat == car.DriverSeat end
    return seat == car
  end

  -- A player may take a vacant service car. Keep other seats closed while they drive.
  if not car:IsVehicle() then return false end
  local driver = car:GetDriver()
  if not IsValid(driver) or not driver:IsPlayer() then return false end
  provider = BGN_VEHICLE:GetVehicleProvider(car)
  return provider and provider.ai_class == 'npc_dvbgn_police'
end

local function Refuse(ply, ent)
  if (ply.bgn_locked_sound_time or 0) > CurTime() then return end
  ply.bgn_locked_sound_time = CurTime() + 1
  ent:EmitSound(LOCKED_SOUND)
end

local function CheckEntry(ply, ent)
  if not IsValid(ent) or not ent:IsVehicle() then return end
  local parent = ent:GetParent()
  local car = IsValid(parent) and parent:IsVehicle() and parent or ent
  if IsReserved(car, ent) then
    Refuse(ply, car)
    return false
  end
end

hook.Add('PlayerUse', 'BGN_LockServiceCars', CheckEntry)
hook.Add('CanPlayerEnterVehicle', 'BGN_LockServiceCars', CheckEntry)

local function CheckGlideSeat(ply, car, index)
  if not IsValid(car) or not car.IsGlideVehicle then return end
  if IsReserved(car, car.seats[index]) then
    Refuse(ply, car)
    return false
  end
end

hook.Add('Glide_CanEnterVehicle', 'BGN_ReserveDVDriverSeat', CheckGlideSeat)
hook.Add('Glide_CanSwitchSeat', 'BGN_ReserveDVDriverSeat', function(ply, index)
  -- Glide exits the current pod before it checks entry to the destination.
  local car = ply:GlideGetVehicle()
  if CheckGlideSeat(ply, car, index) == false then return false end
  if IsValid(car) and car:GetIsLocked() and BGN_VEHICLE:GetVehicleProvider(car)
    and not Glide.CanEnterLockedVehicle(ply, car) then return false end
end)

-- Direct EnterVehicle calls can skip the entry hooks.
hook.Add('Glide_OnEnterVehicle', 'BGN_ReserveDVDriverSeat', function(ply, car, index)
  if not IsValid(car) or (index == 1 and not IsValid(car.DecentVehicle)) then return end
  if CheckGlideSeat(ply, car, index) == false then ply:ExitVehicle() end
end)
