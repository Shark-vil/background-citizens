local Actors = bgNPC.Actors
local WINDOW = 5

-- Two confirmed attacks on police, not multiple pellets from one blast. A
-- nearby patrol shares one budget even when several opponents are shooting.
hook.Add('BGN_ConfirmedDamage', 'BGN_PoliceCover', function(attacker, target)
  local shooter = Actors.Get(attacker)
  if not shooter or shooter:HasTeam('police') then return end
  local victim = Actors.Get(target) or target.BGN_ACTOR_OBJECT
  if not victim or not victim:HasTeam('police') then return end

  local now = CurTime()
  local previous = shooter.last_police_hit
  if previous and now - previous < .25 then return end
  shooter.last_police_hit = now
  if not previous or now - previous > WINDOW then return end

  local available, assigned = {}, 0
  local origin = target:GetPos()
  for _, officer in ipairs(Actors.GetInRadius(origin, 1200)) do
    if not officer:HasTeam('police') or not officer:IsAlive() or officer:InVehicle()
      or not officer:HasState('defense') or officer.hold_fire or officer:HasTeam(shooter) then continue end
    if not bgNPC.Combat.HasPlayerEnemy(officer) then continue end

    if officer.cover_attacker and now < officer.cover_until and officer.cover_attacker:IsAlive()
      and officer:HasEnemy(officer.cover_attacker:GetNPC()) then
      assigned = assigned + 1
      if officer.cover_attacker == shooter then officer.cover_until = now + WINDOW end
    else
      available[#available + 1] = officer
    end
  end

  local count = #available + assigned
  if count < 2 then return end
  local slots = math.max(1, math.floor(count / 4 + .5)) - assigned
  if slots <= 0 then return end
  table.sort(available, function(a, b)
    return a:GetPos():DistToSqr(origin) < b:GetPos():DistToSqr(origin)
  end)
  for _, officer in ipairs(available) do
    if officer == victim or officer:HasEnemy(attacker) or bgNPC.Combat.CanWitness(officer, attacker) then
      officer:AddEnemy(attacker)
      if officer:HasEnemy(attacker) then
        officer.cover_attacker = shooter
        officer.cover_until = now + WINDOW
        slots = slots - 1
        if slots == 0 then break end
      end
    end
  end
end)
