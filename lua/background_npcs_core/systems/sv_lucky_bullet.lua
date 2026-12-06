hook.Add('EntityFireBullets', 'BGN_LuckyBullet', function(shooter, bullet)
  local actor = bgNPC.Actors.Get(shooter)
  if not actor or not actor:IsAlive() then return end
  local target = actor:GetEnemy()
  local victim = IsValid(target) and bgNPC.Actors.Get(target)
  if not victim or victim == actor or not victim:IsAlive() then return end
  if IsValid(bullet.Attacker) and bullet.Attacker ~= shooter then return end
  if not bullet.Src or not bullet.Dir or math.random(100) ~= 1 then return end

  local direction = (target:WorldSpaceCenter() - bullet.Src):GetNormalized()
  if direction:Dot(bullet.Dir:GetNormalized()) < 0.9 then return end
  bullet.Dir = direction
  bullet.Spread = vector_origin
  local callback = bullet.Callback
  bullet.Callback = function(attacker, trace, damage)
    local result = callback and callback(attacker, trace, damage)
    if trace.Entity == target and (not result or result.damage ~= false) and damage:GetDamage() > 0 then
      damage:SetDamage(math.max(damage:GetDamage(), target:Health() * 100 + 100))
    end
    return result
  end
  return true
end)
