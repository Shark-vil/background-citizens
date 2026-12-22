--
local slapSounds = {'physics/body/body_medium_impact_hard1.wav', 'physics/body/body_medium_impact_hard2.wav', 'physics/body/body_medium_impact_hard3.wav', 'physics/body/body_medium_impact_hard5.wav', 'physics/body/body_medium_impact_hard6.wav', 'physics/body/body_medium_impact_soft5.wav', 'physics/body/body_medium_impact_soft6.wav', 'physics/body/body_medium_impact_soft7.wav',}
local function TargetPlayerPush(npc, target, velocity)
  local forward = npc:GetForward()
  local angle_punch_pitch = math.Rand(-20, 20)
  local angle_punch_yaw = math.sqrt(20 * 20 - angle_punch_pitch * angle_punch_pitch)
  if math.random(0, 1) == 1 then angle_punch_yaw = angle_punch_yaw * -1 end
  target:ViewPunch(Angle(angle_punch_pitch, angle_punch_yaw, 0))
  target:EmitSound(bgNPC.Table.Random(slapSounds), 75, 100, 0.3, CHAN_AUTO)
  target:SetVelocity(forward * velocity)
end

-- The object scan checks a cone for NPCs and all directions for NextBots.
-- Neither check rules out a wall between the officer and the player.
local function CanPush(actor, ent, distance, angle, group)
  if distance > 50 or (angle and angle > 85) or not ent:IsPlayer() then return false end
  if not actor:EqualStateGroup(group) or not actor:HasTeam('police') then return false end
  if actor.hold_fire or actor:HasState('arrest') or actor:HasState('siege') then return false end
  if not ent:Alive() or ent:InVehicle() or not actor:IsSequenceFinished() then return false end
  return bgNPC.Vision.HasLineOfSight(actor:GetNPC(), ent, 'push')
end

hook.Add('BGN_ActorVisibleAtObject', 'BGN_PolicPlayerPushDanger', function(actor, ent, distance, angle)
  if not CanPush(actor, ent, distance, angle, 'danger') or actor:IsMeleeWeapon() then return end
  if (actor:GetStateData().LuggagePushDelay or 0) > CurTime() then return end

  local sequence = 'LuggagePush'
  if not actor:IsValidSequence(sequence) then
    sequence = actor:IsValidSequence('melee_gunhit') and 'melee_gunhit' or 'MeleeGunhit'
  end

  -- A missing or vetoed animation must not deliver a hit on every scan.
  if actor:PlayStaticSequence(sequence) then TargetPlayerPush(actor:GetNPC(), ent, 600) end
end)

hook.Add('BGN_ActorVisibleAtObject', 'BGN_PolicPlayerPushCalmly', function(actor, ent, distance, angle)
  if not CanPush(actor, ent, distance, angle, 'calm') then return end
  if not actor:IsValidSequence('LuggagePush') then return end
  local data = actor:GetStateData()
  local warnings = data.LuggageWarn or 0
  if warnings < 2 then
    if not actor:PlayStaticSequence('LuggageWarn') then return end
    if warnings == 0 then
      actor:Voice('police_luggage_1', 'npc/metropolice/vo/firstwarningmove.wav')
    else
      actor:Voice('police_luggage_2', 'npc/metropolice/vo/secondwarning.wav')
    end
    data.LuggageWarn = warnings + 1
  elseif actor:PlayStaticSequence('LuggagePush') then
    TargetPlayerPush(actor:GetNPC(), ent, 250)
    data.LuggageWarn = 0
  end
end)
