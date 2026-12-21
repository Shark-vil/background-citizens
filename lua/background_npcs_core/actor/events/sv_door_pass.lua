--[[
	Doorways: actors close to a door stop colliding with each other (COLLISION_GROUP_NPC_SCRIPTED ignores itself),
	so actors going through it the opposite ways pass instead of jamming the doorway. Players and props still
	collide with them. Only the usual groups are switched: sitting or riding actors keep theirs.
--]]
local RADIUS = 90
local PERIOD = 0.3
local SWITCHABLE = {
  [COLLISION_GROUP_NONE] = true,
  [COLLISION_GROUP_NPC] = true
}

-- Sample displacement because both engines can report movement while pushing against another body.
local function NeedsPass(actor, npc)
  local now, pos = CurTime(), npc:GetPos()
  local stalled = false
  if not actor:WalkDestinationExists() or actor.is_animated or actor:InVehicle() then
    actor.pass_origin = nil
  elseif not actor.pass_origin or pos:DistToSqr(actor.pass_origin) > 16 ^ 2 then
    actor.pass_origin = pos
    actor.pass_check = now + 1.5
  else
    stalled = now >= actor.pass_check
  end

  local near_door = false
  for _, ent in ipairs(ents.FindInSphere(pos, RADIUS)) do
    if bgNPC.Util.IsDoor(ent) then near_door = true end
    -- Both sides need the scripted group, including an idle blocker.
    if stalled and ent ~= npc and ent.isBgnActor and pos:DistToSqr(ent:GetPos()) < 55 ^ 2 then
      local other = ent.BGN_ACTOR_OBJECT
      if other and other:IsAlive() then
        actor.pass_until = now + 2
        other.pass_until = actor.pass_until
      end
    end
  end
  return near_door or now < (actor.pass_until or 0)
end

bgNPC.Tasks.Add('BGN_DoorPass', function(yield, wait)
  while true do
    for _, actor in ipairs(bgNPC.Actors.GetAll()) do
      local npc = actor:GetNPC()
      if IsValid(npc) and actor:IsAlive() then
        local group = npc:GetCollisionGroup()
        if not actor.door_pass_group then
          local normal = SWITCHABLE[group] or (npc.IsBGNNextBot and group == COLLISION_GROUP_PLAYER)
          if normal and NeedsPass(actor, npc) then
            actor.door_pass_group = group
            npc:SetCollisionGroup(COLLISION_GROUP_NPC_SCRIPTED)
          end
        elseif group ~= COLLISION_GROUP_NPC_SCRIPTED then
          actor.door_pass_group = nil -- something else (a chair, a car) took over the group
        elseif not NeedsPass(actor, npc) then
          npc:SetCollisionGroup(actor.door_pass_group)
          actor.door_pass_group = nil
        end
      end

      yield()
    end

    wait(PERIOD)
  end
end)
