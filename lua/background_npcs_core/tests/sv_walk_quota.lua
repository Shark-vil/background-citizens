local function QuotaWorld(limit)
  local w = setmetatable({}, {
    __index = _G
  })

  w.now, w.actors, w.players, w.hooks, w.timers = 100, {}, {}, {}, {}
  w.CurTime = function() return w.now end
  w.CreateConVar = function()
    return {
      GetInt = function() return w.limit end,
      GetBool = function() return w.enabled end
    }
  end

  w.limit, w.enabled = limit, true
  w.hook = {
    Add = function(name, id, fn) w.hooks[name .. '/' .. id] = fn end
  }

  w.timer = {
    Create = function(id, _, _, fn) w.timers[id] = fn end
  }

  w.player = {
    GetAll = function() return w.players end
  }

  w.SetGlobal2Int, w.SetGlobal2Bool = function() end, function() end
  w.util = {
    TraceLine = function()
      return {
        Hit = false
      }
    end,
    TraceHull = function() return {} end
  }

  w.bgNPC = {
    Actors = {
      GetAll = function() return w.actors end
    },
    Points = {
      GetAll = function() return {} end
    },
    Tasks = {
      Add = function() end
    },
    Util = {
      Log = function() end
    }
  }

  setfenv(assert(CompileFile('background_npcs_core/systems/sv_walk_quota.lua')), w)()
  w.Request = function(actor, path_type) return w.hooks['BGN_PreSetWalkPos/BGN_WalkQuota'](actor, Vector(), 'walk', path_type or 'walk') end
  w.Tick = function() w.timers.BGN_WalkQuota() end
  return w
end

local function Actor(state, pos)
  local data = {
    updateTargetPointDelay = 50
  }
  return {
    state = state,
    pos = pos or Vector(0, 5000, 0),
    data = data,
    GetState = function(self) return self.state end,
    GetStateData = function() return data end,
    GetPos = function(self) return self.pos end,
    IsAlive = function() return true end,
    InVehicle = function() return false end
  }
end

bgNPC.Test.Add('walk_quota.limits_only_new_idle_walks', function(check)
  local w = QuotaWorld(2)
  local walker, old, seen, late = Actor('walk'), Actor('walk'), Actor('walk', Vector(500, 0, 0)), Actor('walk')
  walker.walkPos = Vector(1, 0, 0)
  w.actors = {walker, old, seen, late}
  w.players = {
    {
      EyePos = function() return Vector() end,
      GetAimVector = function() return Vector(1, 0, 0) end
    }
  }

  check(w.Request(walker) == nil, 'a started walk may pick a new destination')
  check(w.Request(old) == false, 'a new walk over the limit is held back')
  w.now = 101
  check(w.Request(seen) == false and w.Request(late) == false, 'every waiting walker is held back')
  check(w.Request(Actor('fear')) == nil, 'fear is never limited')
  check(w.Request(Actor('walk'), 'run_from_danger') == nil, 'other path types are never limited')
  w.Tick()
  check(seen.walk_quota_grant ~= nil and seen.data.updateTargetPointDelay == 0, 'a seen actor gets the free slot first')
  check(old.walk_quota_grant == nil and late.walk_quota_grant == nil, 'only free slots are granted')
  check(w.Request(seen) == nil and seen.walk_quota_grant == nil, 'a grant lets one walk start')
  walker.walkPos, seen.walkPos = nil, Vector(2, 0, 0)
  w.players = {}
  w.Tick()
  check(old.walk_quota_grant ~= nil and late.walk_quota_grant == nil, 'unseen actors wait in arrival order')
  w.enabled = false
  check(w.Request(late) == nil, 'the switch disables the quota')
  w.enabled, w.limit = true, 0
  check(w.Request(late) == nil, 'limit 0 disables the quota')
end)
