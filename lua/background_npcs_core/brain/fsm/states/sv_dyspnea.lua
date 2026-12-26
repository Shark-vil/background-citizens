local _math_random = math.random
hook.Add('BGN_PreSetNPCState', 'BGN_OverrideDyspneaDangerStateToCallingPolice', function(actor, state) if state == 'dyspnea_danger' and _math_random(0, 100) < 10 then return 'calling_police' end end)
bgNPC.States.Register('dyspnea_danger', 'danger', {
  stop = function(actor) actor:StopStaticSequence() end,
  update = function(actor)
    if actor:HasNoEnemies() then
      actor:RandomState()
      return
    end

    local npc = actor:GetNPC()
    local data = actor:GetStateData()
    local enemy, pos = actor:GetFearThreat()
    data.isAnimationPlayed = data.isAnimationPlayed or false
    if not data.isAnimationPlayed then
      actor:PlayStaticSequence('d2_coast03_PostBattle_Idle02_Entry', false, nil, function()
        if not actor:IsAlive() or actor:GetStateData() ~= data then return end
        actor:PlayStaticSequence('d2_coast03_PostBattle_Idle02', true, math.random(5, 15), function()
          if not actor:IsAlive() or actor:GetStateData() ~= data or not actor:GetFearThreat() then return end
          actor:SetState('run_from_danger', {
            dyspnea_delay = CurTime() + math.random(10, 20)
          })
        end)
        -- true: the loop was started here, ResetSequence must not wipe it (it did, and the actor froze for good)
        return true
      end)

      data.isAnimationPlayed = true
    end

    if not enemy then
      data.lost_contact = true
      return
    end
    if data.lost_contact then
      actor:SetState('run_from_danger')
      return
    end
    if not pos then return end

    local dist = npc:GetPos():DistToSqr(pos)
    if dist >= 1000000 then return end
    if dist < 40000 then
      actor:SetState('fear')
    elseif _math_random(0, 100) < 40 then
      actor:SetState('run_from_danger', {
        dyspnea_delay = CurTime() + math.random(10, 20)
      })
    end
  end
})
