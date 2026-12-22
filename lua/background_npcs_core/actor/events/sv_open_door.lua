--[[
	Doors: an actor looking at a closed door it may open (bgNPC.Util.CanActorOpenDoor: "bgn_npc_open_doors",
	"bgn_npc_open_locked_doors" for a locked one) opens it and closes it again after 10 s, locking it back if it
	was locked. An already open door is just walked through: the opening animation used to stop actors in the doorway.
	Engine NPCs also open doors themselves (CAP_OPEN_DOORS), only while "bgn_npc_open_doors" is on.
--]]
local DOOR_CAPABILITIES = CAP_AUTO_DOORS + CAP_OPEN_DOORS
bgNPC.Doors = bgNPC.Doors or {}

-- Stock HL2 classes can already have both flags at spawn. Apply the setting
-- explicitly, also when restoring just the flags held before a scripted pose.
function bgNPC.Doors.ApplyNative(npc, capabilities)
  if GetConVar('bgn_npc_open_doors'):GetBool() then
    npc:CapabilitiesAdd(capabilities or DOOR_CAPABILITIES)
  else
    npc:CapabilitiesRemove(DOOR_CAPABILITIES)
  end
end

-- While opening is disabled there is no active mask to save. If enabled during
-- the action, the usual capabilities take effect only after it ends.
function bgNPC.Doors.SuspendNative(npc)
  local restore = DOOR_CAPABILITIES
  if GetConVar('bgn_npc_open_doors'):GetBool() then
    restore = bit.band(npc:CapabilitiesGet(), DOOR_CAPABILITIES)
  end

  npc:CapabilitiesRemove(DOOR_CAPABILITIES)
  return restore
end

local function OpenDoor(actor, door, animate)
  if hook.Run('BGN_PreOpenDoor', actor, door) then return end
  if animate then actor:PlayStaticSequence('Open_door_away') end
  local opening = {locked = bgNPC.Util.IsDoorLocked(door)}
  door.bgNPCOpenDoor = opening
  if opening.locked then door:Fire('unlock', '', 0) end
  bgNPC.Doors.OpenFor(door, actor:GetNPC())
  hook.Run('BGN_PostOpenDoor', actor, door)
  timer.Simple(10, function()
    -- A hold or siege can take over, and the same leaf may already have a new timer.
    if not IsValid(door) or door.bgNPCOpenDoor ~= opening then return end
    door.bgNPCOpenDoor = false
    if hook.Run('BGN_PreCloseDoor', door) then return end
    door:Fire('close', '', 0)
    if opening.locked then door:Fire('lock', '', 0) end
    hook.Run('BGN_PostCloseDoor', door)
  end)
  return true
end

-- The look event and the NextBot movement trace have already checked the first
-- leaf's settings. A veto on that leaf must also stop the paired opening.
function bgNPC.Doors.OpenPair(actor, door, animate)
  -- Look events and NextBot path traces already run before a staged knock or brace starts.
  if actor.pending_scenic_door or door.bgNPCOpenDoor then return end
  local partner = bgNPC.Doors.FindPartner(door, ents.FindInSphere(door:GetPos(), 150))
  if not OpenDoor(actor, door, animate) then return end
  if IsValid(partner) and not partner.bgNPCOpenDoor
    and bgNPC.Util.CanActorOpenDoor(partner) and not bgNPC.Util.IsDoorOpen(partner) then
    OpenDoor(actor, partner, false)
  end
  return true
end

hook.Add('BGN_ActorLookAtObject', 'BGN_NPCDoorOpeningEvent', function(actor, ent, distance)
  if actor:HasState('scenic_npc') then return end
  if distance > 80 then return end
  local entities = ents.FindInSphere(ent:GetPos(), 150)
  for i = 1, #entities do
    local door = entities[i]
    if not door.bgNPCOpenDoor and bgNPC.Util.CanActorOpenDoor(door) and not bgNPC.Util.IsDoorOpen(door) then
      bgNPC.Doors.OpenPair(actor, door, true)
      break
    end
  end
end)

cvars.AddChangeCallback('bgn_npc_open_doors', function(_, _, value)
  local enable = tonumber(value) == 1
  for _, actor in ipairs(bgNPC.Actors.GetAll()) do
    local npc = actor:GetNPC()
    if IsValid(npc) and npc:IsNPC() then
      local posing = actor:HasState('scenic_npc') and actor:GetStateData().door
      if enable and not posing and not actor.siege then
        npc:CapabilitiesAdd(DOOR_CAPABILITIES)
      else
        npc:CapabilitiesRemove(DOOR_CAPABILITIES)
      end
    end
  end
end, 'BGN_NPCOpenDoors')
