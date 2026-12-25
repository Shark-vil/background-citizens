local WantedModule = bgNPC.Modules.Get('wanted')
local ArrestModule = bgNPC.Modules.Get('player_arrest')
-- An actor gives up only below half of its health, before that it never does.
local function IsHurt(ent)
  return ent:Health() < ent:GetMaxHealth() * 0.5
end

-- An officer in the arrest state stays in it. The only way out is being attacked right now; the state's own exits
-- (target gone, arrest done, the target cannot be arrested) go through Leave().
local ATTACKED_WINDOW = 1.5
local function Leave(actor, change_state)
  actor.arrest_release = true
  change_state()
  actor.arrest_release = nil
end

hook.Add('BGN_PreSetState', 'BGN_ArrestHold', function(actor, state)
  if not actor:HasState('arrest') or actor.arrest_release then return end
  if state == 'arrest' then return true end
  -- The hit that triggered the arrest cannot immediately release the officer.
  local hit = actor.last_attacked_at
  if hit and hit > (actor:GetStateData().arrest_started or 0) and CurTime() - hit <= ATTACKED_WINDOW then return end
  return true
end)

hook.Add('BGN_PreCallForHelp', 'BGN_PlayerArrest', function(actor, enemy)
  if not ArrestModule:HasTarget(enemy) then return end
  return ArrestModule:GetTarget(enemy).arrested
end)

hook.Add('BGN_ConfirmedDamage', 'BGN_PlayerArrest', function(attacker, target, _, fallen)
  if not GetConVar('bgn_arrest_mode'):GetBool() then return end
  if attacker.bgn_traffic_hit and bgNPC.Combat.IsOrdinaryDriver(attacker) then return end
  if WantedModule:HasWanted(attacker) then return end
  -- A helped patrol has already recognized the kill. Other factions still get the damage event.
  if target.BGN_ACTOR_OBJECT and target.BGN_ACTOR_OBJECT.assisted_law then return end
  local TargetActor = bgNPC.Actors.Get(target)
  local AttackerActor = bgNPC.Actors.Get(attacker)
  -- players and actors (NextBot actors too, not IsNPC): a gangster in a shoot-out may give up
  if not attacker:IsPlayer() and not AttackerActor then return end
  if not ArrestModule:HasTarget(attacker) then
    local PoliceActor
    if TargetActor and TargetActor:HasTeam('police') then
      PoliceActor = TargetActor
    else
      PoliceActor = ArrestModule:FoundPoliceInRadius(attacker)
      if not PoliceActor then
        PoliceActor = ArrestModule:FoundPoliceInRadius(target)
        if not PoliceActor then return end
      end
    end

    if PoliceActor:GetNPC() ~= target and not bgNPC.Combat.CanWitness(PoliceActor, attacker) then return end
    local enemy
    if fallen then
      if PoliceActor:HasTeam(attacker) then return end
      enemy = attacker
    else
      enemy = bgNPC.Combat.ResolveEnemy(PoliceActor, target, attacker)
    end
    if not IsValid(enemy) then return end
    if not enemy:IsPlayer() and not bgNPC.Actors.Get(enemy) then
      PoliceActor:AddEnemy(enemy)
      return
    end

    if enemy ~= attacker then
      target = attacker
      attacker = enemy
      TargetActor = bgNPC.Actors.Get(target)
      AttackerActor = bgNPC.Actors.Get(attacker)
    end

    if not ArrestModule:AddTarget(attacker, PoliceActor) then return end
    if PoliceActor:InVehicle() then PoliceActor:ExitVehicle() end
    -- the surrender first: the arrest state checks it on start and shoots a target that isn't giving up
    if AttackerActor and not AttackerActor:HasState('arrest_surrender') and IsHurt(attacker) and bgNPC.Util.Chance(5) then
      AttackerActor:AddTarget(PoliceActor:GetNPC())
      AttackerActor:SetState('arrest_surrender', nil, true)
    end

    PoliceActor:RemoveAllTargets()
    PoliceActor:AddTarget(attacker)
    PoliceActor:SetState('arrest', nil, true)
    if TargetActor and TargetActor ~= PoliceActor and not TargetActor:HasState('arrest') then
      TargetActor:RemoveAllTargets()
      TargetActor:AddEnemy(attacker)
      if not TargetActor:EqualStateGroup('danger') then TargetActor:SetState('fear') end
    end
    return
  else
    local ArrestComponent = ArrestModule:GetTarget(attacker)
    if not ArrestComponent then return end
    if AttackerActor and not AttackerActor:HasState('arrest_surrender') and bgNPC.Util.Chance(10) and IsHurt(attacker) then
      ArrestModule:UpdatePolice(attacker)
      local policeActor = ArrestComponent.policeActor
      if policeActor and policeActor:IsAlive() then
        ArrestModule:UpdateArrest(attacker)
        AttackerActor:AddTarget(policeActor:GetNPC())
        AttackerActor:SetState('arrest_surrender', nil, true)
        policeActor:AddTarget(attacker)
        policeActor:SetState('arrest', nil, true)
        return
      end
    end
    -- Harm limits were evaluated by ArrestModule:RecordDamage before this hook.
  end
end)

hook.Add('BGN_AddActorEnemy', 'BGN_ArrestedNotEnemy', function(_, ent) if ent.bgn_arrested then return true end end)
local function OnSetDefense(actor)
  local target = actor:GetFirstTarget()
  local TargetActor = bgNPC.Actors.Get(target)
  if not IsValid(target) or not ArrestModule:CanArrest(target) or (TargetActor and not TargetActor:HasState('arrest_surrender')) then
    actor:RemoveAllTargets()
    if IsValid(target) then actor:AddEnemy(target) end
    return 'defense'
  end
end

-- Keep detention ownership explicit so an observing officer cannot restart the countdown.
local function SetHold(ArrestComponent, actor, hold)
  local holders = ArrestComponent.holders
  holders[actor] = hold or nil
  for holder in pairs(holders) do
    if not IsValid(holder:GetNPC()) then holders[holder] = nil end
  end

  ArrestComponent.detention = next(holders) ~= nil
end

bgNPC.States.Register('arrest', 'guarded', {
  pre_start = function(actor) return OnSetDefense(actor) end,
  start = function(_, _, data) data.arrest_started = CurTime() end,
  update = function(actor, state, data)
    local npc = actor:GetNPC()
    local target = actor:GetFirstTarget()
    local TargetActor = bgNPC.Actors.Get(target)
    local ArrestComponent = ArrestModule:GetTarget(target)
    if not IsValid(target) or actor:TargetsCount() == 0 or not ArrestComponent then
      Leave(actor, function() actor:RandomState() end)
      return
    end

    ArrestModule:CheckCompliance(target, actor)
    -- Escalation may remove an actor's arrest record when it becomes wanted.
    if not ArrestModule:HasTarget(target) then return end
    local defense = OnSetDefense(actor)
    if defense then
      Leave(actor, function() actor:SetState(defense) end)
      return
    end

    local primary = not bgNPC.Combat.CanPoliceUseStunstick(actor, target)
    local weapon = primary and actor:GetActorWeapon() or 'weapon_stunstick'
    if not weapon or (primary and weapon == 'weapon_stunstick') then weapon = 'weapon_pistol' end
    bgNPC.Combat.EquipActor(actor, weapon, true)
    npc.bgn_arrest_aim_target = primary and target or nil
    actor:GetBody():SetEnemy(NULL)
    actor:GetBody():SetAlertLevel('alert')
    if ArrestComponent.policeActor ~= actor then
      if not actor:HasNoEnemies() then
        actor:RemoveTarget(target)
        Leave(actor, function() actor:SetState('defense', nil, true) end)
      else
        local direction = (target:GetPos() - npc:GetPos()):Angle()
        npc:SetAngles(Angle(0, direction.y, 0))
      end
      return
    end
    if npc:GetPos():DistToSqr(target:GetPos()) > 40000 then
      if actor:IsAnimationPlayed() then actor:ResetSequence() end
      actor:WalkToTarget(target, 'run')
      SetHold(ArrestComponent, actor, false)
    else
      local addArrestTime = GetConVar('bgn_arrest_time'):GetFloat()
      local eyeAngles = target:EyeAngles()
      if not ArrestComponent.detention then ArrestComponent.arrest_time = CurTime() + addArrestTime end
      if not target:IsPlayer() or eyeAngles.x > 40 then
        local was_detention = ArrestComponent.detention
        SetHold(ArrestComponent, actor, true)
        if not was_detention then
          actor:Voice('police_arrest_warning', bgNPC.cfg.arrest['warning_sound'])
          if target:IsPlayer() then target:ChatPrint(bgNPC.cfg.arrest.GetText(target, 'warning_text')) end
        end
      else
        SetHold(ArrestComponent, actor, false)
        if actor:IsAnimationPlayed() then actor:ResetSequence() end
      end

      if not ArrestComponent.detention and ArrestComponent.notify_order_time < CurTime() then
        ArrestComponent.notify_order_time = CurTime() + 3
        if target:IsPlayer() then target:ChatPrint(bgNPC.cfg.arrest.GetText(target, 'order_text')) end
        actor:Voice('police_arrest_order', bgNPC.cfg.arrest['order_sound'])
      elseif ArrestComponent.detention then
        local time = ArrestComponent.arrest_time - CurTime()
        if time <= 0 then
          ArrestModule:RemoveTarget(target)
          data.arrested = true
          actor:Voice('police_arrested')
          local handled = hook.Run('BGN_PlayerArrest', target, actor)
          bgNPC.Combat.ResetPoliceThreat(target)
          if not handled then
            target:EmitSound('background_npcs/handcuffs_sound1.mp3')
            if not target:IsPlayer() then
              -- The body lingers for a few seconds: nobody may take it for a wanted enemy again.
              target.bgn_arrested = true
              WantedModule:RemoveWanted(target)
              if TargetActor then
                TargetActor:RemoveAllTargets()
                TargetActor:RemoveAllEnemies()
                TargetActor:StateLock(true)
              end

              local weapon = target:GetActiveWeapon()
              if IsValid(weapon) and (not TargetActor or not TargetActor.persistent_weapon) then weapon:Remove() end
              if TargetActor and TargetActor:IsValidSequence('arrestcurious') then
                TargetActor:PlayStaticSequence('arrestcurious', false, nil, function()
                  -- one-shot: a loop restarted it mid-pose
                  TargetActor:PlayStaticSequence('arrestidle', true)
                  bgNPC.Util.FadeRemove(target, .5)
                  return true -- Keep the idle pose while fading; ResetSequence would release the NPC.
                end)
              elseif TargetActor and TargetActor:IsValidSequence('checkmale') then
                TargetActor:PlayStaticSequence('checkmale', false, nil, function()
                  TargetActor:PlayStaticSequence('checkmalepost', true)
                  bgNPC.Util.FadeRemove(target, .5)
                  return true
                end)
              else
                bgNPC.Util.FadeRemove(target)
              end
            else
              target:ScreenFade(SCREENFADE.IN, Color(0, 0, 0, 255), 1, 3)
              target:KillSilent()
            end
          end

          for _, selectActor in ipairs(bgNPC.Actors.GetAll()) do
            selectActor:RemoveTarget(target)
            selectActor:RemoveEnemy(target)
          end
        else
          if target:IsPlayer() and ArrestComponent.notify_arrest_time < CurTime() then
            target:ChatPrint(string.Replace(bgNPC.cfg.arrest.GetText(target, 'arrest_notify'), '%time%', math.floor(time)))
            ArrestComponent.notify_arrest_time = CurTime() + 1
          end
        end
      end

      if primary and not data.arrested and npc:IsNPC() and actor:HasActiveWeapon() then
        local ang = (target:GetPos() - npc:GetPos()):Angle()
        npc:SetAngles(Angle(0, ang.y, 0))
        local selected = npc:GetActiveWeapon()
        local pistol = IsValid(selected) and (selected:GetClass() == 'weapon_pistol' or selected:GetClass() == 'weapon_357')
        local sequence = npc:SelectWeightedSequence(pistol and ACT_IDLE_ANGRY_PISTOL or ACT_IDLE_ANGRY_SMG1)
        if sequence and sequence >= 0 then actor:PlayStaticSequence(npc:GetSequenceName(sequence), true) end
      elseif not primary and ArrestComponent.detention and npc:IsNPC() then
        local ang = (target:GetPos() - npc:GetPos()):Angle()
        npc:SetAngles(Angle(0, ang.y, 0))
        actor:PlayStaticSequence('canal5bidle1', true)
      end
    end
  end,
  stop = function(actor, state, data)
    local npc = actor:GetNPC()
    if IsValid(npc) then npc.bgn_arrest_aim_target = nil end
    local ArrestComponent = ArrestModule:GetTarget(actor:GetFirstTarget())
    if ArrestComponent then
      SetHold(ArrestComponent, actor, false)
      if ArrestComponent.officers then ArrestComponent.officers[actor] = nil end
      -- The compliance timer hands an interrupted second chance to another nearby officer.
      if ArrestComponent.policeActor == actor and ArrestComponent.arrested and not actor.arrest_release and not ArrestComponent.surrender then
        ArrestModule:RemoveTarget(actor:GetFirstTarget())
      end
    end
    if data.arrested then hook.Run('BGN_PlayerArrestStop', actor, state, data) end
  end
})
