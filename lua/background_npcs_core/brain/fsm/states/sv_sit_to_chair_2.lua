bgNPC.States.Register('sit_to_chair_2', 'calm', {
  pre_start = function(actor, state)
    local reservation = bgNPC.Seating.ReserveCustom(actor:GetNPC())
    if not reservation then return true end
    return state, reservation
  end,
  update = function(actor, state, data)
    local npc = actor:GetNPC()
    local seat = data.seat
    if actor:InVehicle() or seat:GetSitting() ~= npc or (not data.isSit and data.delay < CurTime()) then
      data.isStand = true
      actor:SetState('walk')
      return
    end

    if data.isSit then
      if not actor:IsAnimationPlayed() then actor:SetState('walk') end
      return
    end

    local start_pos = seat:GetStartSittingPos()
    actor:WalkToPos(start_pos)
    -- Movement counts as finished within 150 units of the approach point.
    if npc:GetPos():DistToSqr(start_pos) > 22500 then return end
    actor:WalkToPos(nil)
    actor:GetBody():StopMoving()
    data.isSit = true
    data.old_pos = npc:GetPos()
    npc:SetCollisionGroup(COLLISION_GROUP_WORLD)
    data.oldSolidMask, data.oldGravity = bgNPC.Seating.SuspendLocomotion(npc)

    npc:SetPos(seat:GetPos())
    npc:SetAngles(seat:GetAngles())
    bgNPC.Seating.Play(actor, data)
  end,
  stop = function(actor, state, data)
    -- Active reservations from before a Lua refresh may not have an owner snapshot.
    local npc = data.occupant and data.occupant.npc or actor:GetNPC()
    bgNPC.Seating.ReleaseCustom(npc, data.seat)
    if not IsValid(npc) or not data.isSit or (not data.occupant and actor:InVehicle()) then return end
    npc:SetCollisionGroup(data.oldCollisionGroup)
    bgNPC.Seating.RestoreLocomotion(npc, data.oldSolidMask, data.oldGravity)

    if data.isStandAnimation then
      npc:SetPos(data.seat:GetStartSittingPos())
    elseif data.old_pos then
      npc:SetAngles(Angle(0, 0, 0))
      npc:SetPos(data.old_pos)
      npc:PhysWake()
    end
  end
})
