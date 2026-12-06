bgNPC.Test.Add('lucky_bullet.actor_shots', function(check)
  local fire, roll = nil, 1
  local shooter, target, outsider = {}, {}, {}
  local actors = {}
  local actor = {
    IsAlive = function() return true end,
    GetEnemy = function() return target end
  }

  local victim = {
    IsAlive = function() return true end
  }

  actors[shooter], actors[target] = actor, victim
  function target:WorldSpaceCenter()
    return Vector(100, 0, 0)
  end

  function target:Health()
    return 100
  end

  local env = setmetatable({
    hook = {
      Add = function(_, _, fn) fire = fn end
    },
    bgNPC = {
      Actors = {
        Get = function(ent) return actors[ent] end
      }
    },
    IsValid = function(ent) return ent ~= nil end,
    math = setmetatable({
      random = function() return roll end
    }, {
      __index = math
    }),
  }, {
    __index = _G
  })

  setfenv(assert(CompileFile('background_npcs_core/systems/sv_lucky_bullet.lua')), env)()
  local function shot()
    return {
      Src = Vector(0, 0, 0),
      Dir = Vector(1, 0, 0),
      Spread = Vector(1, 1, 0)
    }
  end

  local bullet = shot()
  check(fire(shooter, bullet) == true and bullet.Spread == vector_origin, 'lucky shot aims without spread')
  local damage = {
    value = 10,
    GetDamage = function(self) return self.value end,
    SetDamage = function(self, n) self.value = n end
  }

  bullet.Callback(shooter, {
    Entity = outsider
  }, damage)

  check(damage.value == 10, 'another entity is not given lethal damage')
  bullet.Callback(shooter, {
    Entity = target
  }, damage)

  check(damage.value > target:Health(), 'target receives lethal damage')
  roll = 2
  check(fire(shooter, shot()) == nil, 'ordinary shot is unchanged')
  roll = 1
  actors[target] = nil
  check(fire(shooter, shot()) == nil and fire(outsider, shot()) == nil, 'non-actor shooter or target is excluded')
  actors[target] = victim
  bullet = shot()
  bullet.Callback = function()
    return {
      damage = false
    }
  end

  fire(shooter, bullet)
  damage.value = 10
  check(bullet.Callback(shooter, {
    Entity = target
  }, damage).damage == false and damage.value == 10, 'existing callback can block damage')
end)
