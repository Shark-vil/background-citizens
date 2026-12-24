local REACH_SQR = 100 ^ 2
local ATTEMPT_TIME = 5
local ESCAPE_TIME = 12

local function IsTargetAvailable(ent)
  if not bgNPC.Util.IsLivingEntity(ent) or bgNPC.Combat.IsIgnored(ent) then return false end
  if ent:IsPlayer() then return not ent:InVehicle() end
  if not ent:IsNPC() and not ent:IsNextBot() then return false end
  local actor = bgNPC.Actors.Get(ent)
  return not actor or (actor:GetType() ~= 'thief' and not actor:InVehicle())
end

local function SeesThief(target, thief)
  local actor = bgNPC.Actors.Get(target)
  if actor then return bgNPC.Combat.CanWitness(actor, thief, true) end
  return bgNPC.Util.IsInView(target, thief:WorldSpaceCenter(), 80)
    and bgNPC.Vision.HasLineOfSight(target, thief, 'theft', true)
end

hook.Add('BGN_Module_FirstAttackerValidator', 'BGN_StealTargetSet', function(attacker, target)
  local thief = bgNPC.Actors.Get(target)
  if not thief or not thief:HasState('steal_escape') then return end
  -- Only the victim of this attempt can retaliate as the second attacker.
  if thief:GetStateData().victim == attacker then return target, attacker end
end)

local function Escape(actor, target, origin)
  actor:SetState('steal_escape', {
    victim = target,
    origin = origin,
    expires = CurTime() + ESCAPE_TIME,
  }, true)
end

-- Animation is cosmetic. A sequence reset or a model without the crouch cannot commit a theft.
local function Finish(actor, data, success)
  data.finished = true
  local target = data.target
  if success then actor:GetNPC().bgn_is_stealer = true end
  Escape(actor, target, target:GetPos())
  hook.Run('BGN_StealFinish', actor, target, success)
end

bgNPC.States.Register('steal', 'wary', {
  pre_start = function(actor, state)
    if actor:InVehicle() or bgNPC.Modes.IsPeaceful() then return 'walk' end
    local npc = actor:GetNPC()
    local pos = npc:GetPos()
    local target, nearest
    for _, ent in ipairs(ents.FindInSphere(pos, 500)) do
      if ent ~= npc and IsTargetAvailable(ent) then
        local distance = pos:DistToSqr(ent:GetPos())
        if (not nearest or distance < nearest) and bgNPC.Vision.HasLineOfSight(npc, ent, 'theft') then
          target, nearest = ent, distance
        end
      end
    end

    if not target then return 'walk' end
    return state, {target = target, approach_until = CurTime() + 15, next_walk = 0}
  end,
  update = function(actor, _, data)
    local target, now = data.target, CurTime()
    if data.finished or not IsTargetAvailable(target) or bgNPC.Modes.IsPeaceful() then
      actor:SetState('walk')
      return
    end

    local npc = actor:GetNPC()
    local target_pos = target:GetPos()
    local close = npc:GetPos():DistToSqr(target_pos) <= REACH_SQR
      and bgNPC.Vision.HasLineOfSight(npc, target, 'theft')
    local spotted = close and SeesThief(target, npc)
    if data.attempt_until then
      if not close then
        Escape(actor, target, target_pos)
      elseif spotted then
        Finish(actor, data, false)
      elseif now >= data.attempt_until then
        Finish(actor, data, true)
      end
      return
    end

    if now >= data.approach_until then
      actor:SetState('walk')
    elseif close and not spotted then
      data.attempt_until = now + ATTEMPT_TIME
      actor:StopWalk()
      actor:ClearSchedule()
      actor:PlayStaticSequence('Crouch_IdleD', true, ATTEMPT_TIME)
      npc:EmitSound('background_npcs/bed_sheet_movement.mp3', 70, 100, 1, CHAN_AUTO)
    elseif close then
      actor:StopWalk()
    elseif now >= data.next_walk then
      actor:WalkToPos(target_pos)
      data.next_walk = now + 1
    end
  end,
})

-- A thief who bolts stays out of combat planning and needs no enemy to run away.
bgNPC.States.Register('steal_escape', 'other', {
  update = function(actor, _, data)
    local now = CurTime()
    if now >= data.expires then
      actor:SetState('walk')
      return
    end

    if #actor.walkPath > 0 or now < (data.next_path or 0) then return end
    data.next_path = now + 1
    local destination = actor:GetDistantPointToPoint(data.origin, 1000)
    if destination then actor:WalkToPos(destination, 'run') end
  end,
})
