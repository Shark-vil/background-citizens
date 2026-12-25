-- Physical chair placement and map-seat reservations shared by ambient and staged seating.
local Seating = {}
bgNPC.Seating = Seating

-- Both entry points must reserve a custom seat before another actor can select it.
function Seating.ReserveCustom(npc)
  local seats = {}
  local pos = npc:GetPos()
  for _, seat in ipairs(BGN_SEAT:GetAllSeats()) do
    if (seat.sitDelay or 0) <= CurTime() and not IsValid(seat:GetSitting()) and seat:GetPos():DistToSqr(pos) < 250000 then
      seats[#seats + 1] = seat
    end
  end

  if #seats == 0 then return end
  local seat = bgNPC.Table.Random(seats)
  seat:SetSitting(npc)
  return {
    seat = seat,
    -- Actor rebinding remaps direct entity fields in state data. The reservation owns this body.
    occupant = {npc = npc},
    delay = CurTime() + math.random(10, 30),
    isSit = false,
    isMove = false,
    isStand = false,
    oldCollisionGroup = npc:GetCollisionGroup()
  }
end

local function CanSetLocomotion(npc)
  return IsValid(npc) and npc.loco and isfunction(npc.SetSolidMask) and isfunction(npc.loco.SetGravity)
end

-- NextBot physics can move the body out of the seated pose.
function Seating.SuspendLocomotion(npc)
  if not CanSetLocomotion(npc) or not isfunction(npc.GetSolidMask) or not isfunction(npc.loco.GetGravity) then return end
  local mask, gravity = npc:GetSolidMask(), npc.loco:GetGravity()
  npc:SetSolidMask(0)
  npc.loco:SetGravity(0)
  return mask, gravity
end

function Seating.RestoreLocomotion(npc, mask, gravity)
  if mask == nil or gravity == nil or not CanSetLocomotion(npc) then return end
  npc:SetSolidMask(mask)
  npc.loco:SetGravity(gravity)
end

function Seating.ReleaseCustom(npc, seat)
  if seat:GetSitting() ~= npc then return end
  seat:SetSitting(NULL)
  seat.sitDelay = CurTime() + 15
end

-- Returns the cleanup for this placement. Never unfreeze an already fixed prop
-- or the new physics object of a prop whose physics was replaced while occupied.
function Seating.PlaceOnChair(npc, chair, config)
  local pos = chair:GetPos() + chair:GetForward() * 35
  local ang = chair:GetAngles()
  if config.offsetPosition then pos = config.offsetPosition(npc, chair, pos) end
  if config.offsetAngle then ang = config.offsetAngle(npc, chair, ang) end
  npc:SetCollisionGroup(COLLISION_GROUP_WORLD)
  npc:SetPos(pos)
  npc:SetAngles(ang)
  if not npc.loco then
    -- Source deletes children with their parent. Detach while the chair still exists.
    npc:SetParent(chair)
    chair:CallOnRemove('BGN_SeatParent', function()
      if IsValid(npc) and npc:GetParent() == chair then npc:SetParent(nil) end
    end)
  end

  local phys = chair:GetPhysicsObject()
  local movable = IsValid(phys) and phys:IsMotionEnabled()
  if movable then phys:EnableMotion(false) end

  return function()
    if not IsValid(chair) then return end
    chair:RemoveCallOnRemove('BGN_SeatParent')
    if movable and IsValid(phys) and chair:GetPhysicsObject() == phys then
      phys:EnableMotion(true)
      phys:Wake()
    end
  end
end

-- Only the middle pose loops. A state change cancels the actor's current callback.
function Seating.Play(actor, data)
  local npc = actor:GetNPC()
  local duration = math.random(5, 120)
  local function StandUp()
    if not IsValid(npc) or data.isStandAnimation then return end
    data.isStandAnimation = true
    data.isStand = true
    actor:SetState(data.next_state or 'walk')
  end

  local function Leave()
    actor:PlayStaticSequence('Sit_Chair_To_Idle', false, nil, StandUp)
  end

  actor:PlayStaticSequence('Idle_To_Sit_Chair', false, nil, function()
    actor:PlayStaticSequence('Sit_Chair', true, duration, Leave)
  end)
end
