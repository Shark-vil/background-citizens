local function CrowdWorld()
  local w = {now = 0, attempts = 0, routes = 0, count = 0, limit = 2, max = 1, cleanups = 0, ops = {}}
  local task
  local origin = Vector(1000, 0, 0)
  local function Ignore() end
  local function Yes() return true end
  local ply = {
    Alive = Yes, InVehicle = function() return false end,
    GetPos = function() return w.pos or Vector() end, GetVelocity = function() return w.velocity or Vector() end,
    EyePos = function() return Vector() end, GetAimVector = function() return Vector(1, 0, 0) end
  }
  local npc = {
    SelectWeightedSequence = function() return 1 end, GetModel = function() return 'model' end,
    GetSkin = function() return 0 end, GetPos = function() return origin end,
    SetModel = Ignore, SetSkin = Ignore, SetBodyGroups = Ignore, SetAngles = Ignore,
    EntIndex = function() return 42 end
  }
  local actor = {
    data = {}, IsAlive = Yes, InVehicle = ply.InVehicle, GetNPC = function() return npc end,
    GetType = function() return 'citizen' end, GetState = Ignore, EqualStateGroup = Ignore
  }
  w.players = {ply}
  local api = {
    Tasks = {Add = function(_, fn) task = fn end},
    Net = {Receive = Ignore, Send = function(_, _, ops) w.ops = ops end},
    Modules = {Get = Ignore}, CarryItems = {Remove = Ignore},
    Nav = {GetPointsInRadius = function() return w.points or {origin} end},
    Actors = {GetAll = function() return {actor} end},
    GetSpawnPopulation = function() return w.count end,
    Config = {GetPopulationLimit = function() return w.limit end, IsTypeActive = Yes},
    ServerLoad = {IsOverloaded = function() return w.overloaded end},
    SpawnView = ply.EyePos, SpawnVehicleVelocity = Ignore,
    IsValidSpawnArea = Yes, Util = {IsVectorInWater = Ignore},
    FreeGhostSlot = function()
      w.cleanups = w.cleanups + 1
      if w.can_remove then w.count = w.count - 1 end
    end,
    GhostCrowd = {
      STEP_DIST = 700, RUN_SPEED = 190, WALK_SPEED = 75, HEAD = Vector(), IsServerMode = Yes,
      Radii = function() return 700, 3000 end, BodygroupsOf = function() return '' end,
      IsSeen = function() return w.pos ~= nil end,
      SegmentPos = function(seg) return seg.from end,
      NextPoint = function()
        w.routes = w.routes + 1
        if w.dead_end then return end
        return origin + Vector(600, 0, 0)
      end
    },
    SpawnActor = function(_, _, pos)
      w.attempts = w.attempts + 1
      if w.now < (w.blocked_until or 0) then return end
      w.count = w.count + 1
      w.last_spawn = pos
      return actor
    end
  }
  local point_index = 0
  local function PickPoint(count)
    if not count then return 0.9 end
    if count == 1 then return 1 end
    point_index = point_index % count + 1
    return point_index
  end
  local env = setmetatable({
    math = setmetatable({random = PickPoint}, {__index = math}),
    bgNPC = api, hook = {Add = Ignore}, timer = {Create = Ignore},
    player = {GetCount = function() return #w.players end, GetAll = function() return w.players end},
    CurTime = function() return w.now end, IsValid = function(ent) return ent == npc or ent and ent.Alive == Yes end,
    GetConVar = function() return {GetBool = Yes, GetInt = function() return w.max end} end,
    util = {TraceLine = function() return {} end}
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/systems/sv_ghost_crowd.lua')), env)()

  local thread = coroutine.create(task)
  local function Budget()
    if w.on_budget then w.on_budget() end
  end
  function w.step()
    w.ops = {}
    assert(coroutine.resume(thread, Ignore, coroutine.yield, Budget))
    w.now = w.now + 0.25
  end
  return w
end

bgNPC.Test.Add('ghost_crowd.handoff_retry', function(check)
  local w = CrowdWorld()
  w.blocked_until = 2.25
  w.step()
  w.pos = Vector(900, 0, 0)
  for tick = 1, 9 do
    w.step()
    check(w.attempts == math.ceil(tick / 4), 'retry once per second at tick ' .. tick)
  end
  check(w.routes == 1, 'failed retries preserve the current escape route')
  check(w.ops[1].ent == 42, 'successful retry replaces the ghost with the actor')
end)

bgNPC.Test.Add('ghost_crowd.handoff_budget', function(check)
  local w = CrowdWorld()
  w.players[2] = setmetatable({}, {__index = w.players[1]})
  -- Both players share the same ring, so the local share is four.
  w.max, w.limit = 8, 4
  w.points = {Vector(900, 0, 0), Vector(950, 0, 0), Vector(1000, 0, 0), Vector(1100, 0, 0)}
  w.step()
  check(#w.ops == 4, 'two players populate the crowd')
  w.pos, w.velocity = Vector(900, 0, 200), Vector(800, 0, -800)
  w.overloaded = true
  w.step()
  check(w.attempts == 1 and w.last_spawn.x == 1100, 'the landing spot gets the only overloaded slot')
  w.overloaded = false
  w.step()
  check(w.attempts == 3, 'two attempts shared by both players')
  w.step()
  check(w.count == 4, 'waiting ghosts remain eligible next pass')
end)

bgNPC.Test.Add('ghost_crowd.handoff_capacity', function(check)
  local w = CrowdWorld()
  w.max, w.count, w.dead_end = 2, 2, true
  w.step()
  w.pos = Vector(800, 0, 0)
  w.step()
  check(w.cleanups == 1 and w.attempts == 0, 'one unsuccessful search per full type')
  check(#w.ops == 2 and not w.ops[1].fade and not w.ops[1].run, 'waiting in a dead end stays calm and visible')
  w.limit = 0
  w.step()
  check(w.cleanups == 1 and w.attempts == 0, 'zero limit cannot trigger cleanup')
  w.limit, w.can_remove = 2, true
  w.step()
  check(w.count == 2 and w.attempts == 2, 'two replacements stay within the effective limit')
end)

bgNPC.Test.Add('ghost_crowd.teleport_during_pass', function(check)
  local w = CrowdWorld()
  w.count, w.can_remove = 2, true
  w.step()
  w.pos = Vector(900, 0, 0)
  w.on_budget = function()
    w.now = w.now + 0.015
    w.pos = Vector(5000, 0, 0)
  end
  w.step()
  check(w.cleanups == 0 and w.attempts == 0, 'a stale approach cannot evict an actor after teleport')
end)
