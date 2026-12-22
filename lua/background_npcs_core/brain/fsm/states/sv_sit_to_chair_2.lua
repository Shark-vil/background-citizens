bgNPC.States.Register('sit_to_chair_2', 'calm', {
  pre_start = function(actor, state)
    local reservation = bgNPC.Seating.ReserveCustom(actor:GetNPC())
    if not reservation then return true end
    return state, reservation
  end,
  update = function(actor, state, data)
    local npc = actor:GetNPC()
    local seat = data.seat
    if seat:GetSitting() ~= npc or (not data.isSit and data.delay < CurTime()) then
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
    -- NextBot physics would push the seated body up onto the bench.
    npc:SetCollisionGroup(COLLISION_GROUP_WORLD)
    if npc.loco then
      data.oldSolidMask, data.oldGravity = npc:GetSolidMask(), npc.loco:GetGravity()
      npc:SetSolidMask(0)
      npc.loco:SetGravity(0)
    end

    npc:SetPos(seat:GetPos())
    npc:SetAngles(seat:GetAngles())
    bgNPC.Seating.Play(actor, data)
  end,
  stop = function(actor, state, data)
    local npc = actor:GetNPC()
    bgNPC.Seating.ReleaseCustom(npc, data.seat)
    if not IsValid(npc) or not data.isSit then return end
    npc:SetCollisionGroup(data.oldCollisionGroup)
    if data.oldSolidMask then
      npc:SetSolidMask(data.oldSolidMask)
      npc.loco:SetGravity(data.oldGravity)
    end

    if data.isStandAnimation then
      npc:SetPos(data.seat:GetStartSittingPos())
    elseif data.old_pos then
      npc:SetAngles(Angle(0, 0, 0))
      npc:SetPos(data.old_pos)
      npc:PhysWake()
    end
  end
})
