local function FindChair(actor)
  local npc = actor:GetNPC()
  local npc_pos = npc:GetPos()
  local entities = ents.FindInSphere(npc_pos, 500)
  for _, ent in ipairs(entities) do
    if not IsValid(ent) or not ent:GetClass():StartWith('prop_') then continue end
    local ent_model = ent:GetModel()
    if not ent_model then continue end
    ent_model = ent_model:lower()
    for id, chair_data in ipairs(bgNPC.cfg.sit_chairs) do
      for _, model in ipairs(chair_data.models) do
        if model:lower() == ent_model and not ent.occupied and (not ent.sitDelay or ent.sitDelay < CurTime()) then
          local ang = ent:GetAngles()
          if math.abs(ang.x) < 10 and math.abs(ang.z) < 10 then return ent, id end
        end
      end
    end
  end
end

local function ReleaseChair(data)
  if data.detach then data.detach() end
  if IsValid(data.chair) then
    data.chair.sitDelay = CurTime() + 15
    data.chair.occupied = false
  end
end

bgNPC.States.Register('sit_to_chair', 'calm', {
  pre_start = function(actor, state)
    local chair, chairId = FindChair(actor)
    local npc = actor:GetNPC()
    if not IsValid(chair) then
      local reservation = bgNPC.Seating.ReserveCustom(npc)
      if not reservation then return true end
      return 'sit_to_chair_2', reservation
    end

    chair.occupied = true
    return state, {
      chair = chair,
      occupant = {npc = npc},
      chairDataId = chairId,
      delay = CurTime() + math.random(10, 30),
      isSit = false,
      isStand = false,
      oldCollisionGroup = npc:GetCollisionGroup()
    }
  end,
  start = function(actor, state, data)
    -- Removing the actor bypasses stop, including while it is still approaching the chair.
    actor:GetNPC():CallOnRemove('BGN_Chair', function() ReleaseChair(data) end)
  end,
  update = function(actor, state, data)
    local npc = actor:GetNPC()
    local chair = data.chair
    if actor:InVehicle() or (data.occupant and data.occupant.npc ~= npc)
      or not IsValid(chair) or (not data.isSit and data.delay < CurTime()) then
      data.isStand = true
      actor:SetState('walk')
      return
    end

    if data.isSit then
      -- A vetoed animation has no completion callback.
      if not actor:IsAnimationPlayed() then actor:SetState('walk') end
      return
    end

    bgNPC.MoveToPoint(actor, data, chair:GetPos() + chair:GetForward() * 35, false)
    if npc:GetPos():DistToSqr(chair:GetPos()) > 3600 then return end
    actor:WalkToPos(nil)
    actor:GetBody():StopMoving()
    data.oldSolidMask, data.oldGravity = bgNPC.Seating.SuspendLocomotion(npc)

    data.isSit = true
    data.detach = bgNPC.Seating.PlaceOnChair(npc, chair, bgNPC.cfg.sit_chairs[data.chairDataId])
    bgNPC.Seating.Play(actor, data)
  end,
  stop = function(actor, state, data)
    local npc = data.occupant and data.occupant.npc or actor:GetNPC()
    if IsValid(npc) and (data.occupant or not actor:InVehicle()) then
      npc:RemoveCallOnRemove('BGN_Chair')
      npc:SetParent(nil)
      bgNPC.Seating.RestoreLocomotion(npc, data.oldSolidMask, data.oldGravity)

      local yaw = IsValid(data.chair) and data.chair:GetAngles().y or 0
      npc:SetAngles(Angle(0, yaw, 0))
      npc:SetPos(npc:GetPos() + npc:GetForward() * 15)
      npc:SetCollisionGroup(data.oldCollisionGroup)
      npc:PhysWake()
    end

    ReleaseChair(data)
  end
})
