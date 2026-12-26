local REACH_SQR = 100 ^ 2
local ATTEMPT_TIME = 5
local ESCAPE_TIME = 12
local POLICE_RADIUS = 700
local PURSUIT_TIME = 8
local PUNCH_REACH_SQR = 60 ^ 2
local arrest_mode = GetConVar('bgn_arrest_mode')

-- Keep one inventory while seated. A destroyed DV visual may be invalid by
-- the time the new walking body is bound. Hits in the car use the same table.
local loot_fields = {'bgn_is_stealer', 'bgn_weaponStealData', 'bgn_moneySteal', 'bgn_nMoney2Steal'}
hook.Add('BGN_ActorEntityChanged', 'BGN_StealRebind', function(actor, old, npc)
  local source = actor.seated_loot or old
  if not actor.seated_loot and (not IsValid(old) or not old.bgn_is_stealer) then return end
  local destination = npc
  if actor.vehicle_body then
    destination = {}
    actor.seated_loot = destination
    npc.bgn_seated_loot = destination
  else
    actor.seated_loot = nil
  end
  for _, key in ipairs(loot_fields) do
    destination[key], source[key] = source[key], nil
  end
  if IsValid(old) then old.bgn_seated_loot = nil end
end)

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

local function CanPursue(actor)
  return actor:IsAlive() and not actor:InVehicle() and not actor:IsStateLock()
    and not actor:IsStateDelay() and not actor:GetData().disable_states and actor:HasNoEnemies()
    and actor:EqualStateGroup('calm') and not actor:HasState('scenic_npc')
end

-- A direct witness sees both participants. A shouted report can also alert an
-- officer who sees the caller and can pick out the thief in the street.
local function FindOfficer(thief, victim, reported)
  local npc = thief:GetNPC()
  local pos = npc:GetPos()
  local nearest, nearest_distance
  for _, officer in ipairs(bgNPC.Actors.GetInRadius(pos, POLICE_RADIUS)) do
    if officer:HasTeam('police') and not officer:HasTeam(thief) and CanPursue(officer) then
      local distance = officer:GetPos():DistToSqr(pos)
      if not nearest_distance or distance < nearest_distance then
        local body = officer:GetNPC()
        local sees_victim
        if reported then
          sees_victim = bgNPC.Vision.HasLineOfSight(body, victim, 'theft_report', true)
        else
          sees_victim = bgNPC.Combat.CanWitness(officer, victim, true)
        end
        if sees_victim and bgNPC.Combat.CanWitness(officer, npc, true) then
          nearest, nearest_distance = officer, distance
        end
      end
    end
  end
  return nearest
end

local function Pursue(actor, thief)
  return actor:SetState('steal_pursuit', {
    thief = thief,
    escape = thief:GetStateData(),
    expires = CurTime() + PURSUIT_TIME,
    last_seen = CurTime(),
  })
end

local function React(thief, target, noticed, officer)
  local police_pursuing = officer and Pursue(officer, thief)
  local victim = noticed and bgNPC.Actors.Get(target)
  if not victim or not victim:IsAlive() or victim:HasTeam(thief) then return end
  if victim:HasTeam('police') then
    if not police_pursuing and CanPursue(victim) then Pursue(victim, thief) end
    return
  end

  local reaction = math.random(3)
  if reaction == 1 then
    bgNPC.Conversation.Say(victim, 'theft_call_police')
    if not police_pursuing then
      officer = FindOfficer(thief, target, true)
      if officer then Pursue(officer, thief) end
    end
    return
  end

  if reaction == 3 and CanPursue(victim) and Pursue(victim, thief) then return end
  bgNPC.Conversation.Say(victim, 'theft_shout')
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
local function Finish(actor, data, success, noticed, officer)
  data.finished = true
  local target = data.target
  if success then actor:GetNPC().bgn_is_stealer = true end
  local origin = officer and officer:GetPos() or target:GetPos()
  Escape(actor, target, origin)
  hook.Run('BGN_StealFinish', actor, target, success)
  if actor:HasState('steal_escape') and bgNPC.Util.IsLivingEntity(target) then
    React(actor, target, noticed, officer)
  end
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
        return
      end

      local officer
      if now >= (data.next_police_check or 0) then
        data.next_police_check = now + 1
        officer = FindOfficer(actor, target, false)
      end
      if spotted or officer then
        Finish(actor, data, false, spotted, officer)
      elseif now >= data.attempt_until then
        Finish(actor, data, true, bgNPC.Util.Chance(30))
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

-- This pursuit keeps the suspect out of enemy lists, so it cannot spread to
-- nearby allies or turn the victim's punch into an armed fight.
bgNPC.States.Register('steal_pursuit', 'wary', {
  update = function(actor, _, data)
    local thief, now = data.thief, CurTime()
    if now >= data.expires or not thief:IsAlive() or not thief:HasState('steal_escape')
      or thief:GetStateData() ~= data.escape or bgNPC.Modes.IsPeaceful() then
      actor:SetState('walk')
      return
    end

    local target = thief:GetNPC()
    local npc = actor:GetNPC()
    if now < (data.next_update or 0) then return end
    data.next_update = now + 0.5
    if not bgNPC.Vision.HasLineOfSight(npc, target, 'theft_pursuit') then
      if now - data.last_seen >= 2 then actor:SetState('walk') end
      return
    end

    data.last_seen = now
    local pos = target:GetPos()
    if npc:GetPos():DistToSqr(pos) > PUNCH_REACH_SQR then
      actor:WalkToPos(pos, 'run')
      return
    end

    if actor:HasTeam('police') then
      if arrest_mode:GetBool() and not thief:IsWanted()
        and bgNPC.Modules.Get('player_arrest'):Surrender(thief, actor) then return end
      actor:SetState('walk')
      return
    end

    if not actor:SetState('walk') then return end
    local angles = npc:GetAngles()
    local direction = (pos - npc:GetPos()):Angle()
    npc:SetAngles(Angle(angles.x, direction.y, angles.z))
    bgNPC.Conversation.Animate(actor, 'punch')
    npc:EmitSound('Flesh.ImpactHard')
    target:SetHealth(math.max(target:Health() - math.random(4, 9), 1))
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
