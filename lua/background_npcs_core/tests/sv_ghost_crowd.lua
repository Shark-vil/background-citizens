local function CrowdWorld()
  local w = {now = 0, attempts = 0, routes = 0, count = 0, limit = 2, max = 1, cleanups = 0, ops = {}}
  local task
  local origin = Vector(1500, 0, 0)
  local function Ignore() end
  local function Yes() return true end
  local ply = {
    Alive = Yes, InVehicle = function() return false end,
    GetPos = function() return w.pos or Vector() end, GetVelocity = function() return w.velocity or Vector() end,
    EyePos = function(self) return self:GetPos() end, GetAimVector = function() return w.dir or Vector(1, 0, 0) end
  }
  local npc = {
    SelectWeightedSequence = function() return 1 end, GetModel = function() return 'model' end,
    GetSkin = function() return 0 end, GetPos = function() return origin end,
    SetModel = Ignore, SetSkin = Ignore, SetBodyGroups = Ignore, SetAngles = Ignore,
    EntIndex = function() return 42 end
  }
  local actor = {
    data = {}, IsAlive = Yes, InVehicle = ply.InVehicle, GetNPC = function() return npc end,
    GetType = function() return 'citizen' end, GetState = Ignore, EqualStateGroup = function() return w.threat end
  }
  w.players = {ply}
  local api = {
    NodeGraph = bgNPC.NodeGraph,
    Table = bgNPC.Table or {},
    States = {Register = function(_, _, handlers) w.walk = handlers end},
    cfg = {actors = {citizen = {}}},
    Tasks = {Add = function(_, fn) task = fn end},
    Net = {Receive = Ignore, Send = function(_, _, ops)
      for _, op in ipairs(ops) do table.insert(w.ops, op) end
    end},
    Modules = {Get = Ignore}, CarryItems = {Remove = Ignore},
    Nav = {GetPointsInRadius = function(_, radius, _, _, _, height)
      w.radius, w.height = radius, height
      return w.points or {origin}
    end},
    Actors = {GetAll = function() return {actor} end},
    GetSpawnPopulation = function() return w.count end,
    Config = {
      GetPopulationLimit = function() return w.limit end,
      GetTypeLimit = function() return w.base_limit or w.limit end,
      IsTypeActive = Yes
    },
    ServerLoad = {IsOverloaded = function() return w.overloaded end},
    SpawnView = ply.EyePos, SpawnVehicleVelocity = Ignore,
    IsValidSpawnArea = Yes, Util = {IsVectorInWater = Ignore},
    FreeGhostSlot = function()
      w.cleanups = w.cleanups + 1
      if w.can_remove then w.count = w.count - 1 end
    end,
    SpawnActor = function(_, _, pos, _, _, _, appearance)
      w.attempts = w.attempts + 1
      if w.now < (w.blocked_until or 0) then return end
      w.count = w.count + 1
      w.last_spawn = pos
      w.appearance = appearance
      local spawned = setmetatable({
        data = {start_random_state = true, start_state = w.start_state}, state = 'none', walkPath = {}
      }, {__index = actor})
      function spawned:GetState() return self.state end
      function spawned:SetState(state, data)
        if w.veto then return end
        self.state, self.state_data = state, data or {}
        if state == 'walk' then w.walk.start(self, state, data) end
        return self.state_data
      end
      function spawned:GetStateData() return self.state_data end
      function spawned:WalkToPos(target, schedule, path_type)
        if w.waiting then
          self.walk_quota_wait = w.now
          return
        end
        self.walkPos = target
        if not w.no_path then self.walkPath[1] = target end
        self.schedule, self.path_type = schedule, path_type
      end
      function spawned:StopWalk() self.walkPos = nil end
      function spawned:UpdateMovement() self.moving = true end
      w.spawned = spawned
      return spawned
    end
  }
  local point_index = 0
  local function PickPoint(count)
    if not count then return w.roll or 0.9 end
    if count == 1 then return 1 end
    point_index = point_index % count + 1
    return point_index
  end
  local env = setmetatable({
    math = setmetatable({random = PickPoint}, {__index = math}),
    bgNPC = api, hook = {Add = Ignore}, timer = {Create = Ignore},
    player = {GetCount = function() return #w.players end, GetAll = function() return w.players end},
    CurTime = function() return w.now end, IsValid = function(ent) return ent == npc or ent and ent.Alive == Yes end,
    GetConVar = function() return {GetBool = Yes, GetInt = function() return w.max end, GetFloat = function() return 3000 end} end,
    util = {TraceLine = function() return {} end}
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/systems/sh_ghost_crowd.lua')), env)()
  setfenv(assert(CompileFile('background_npcs_core/brain/fsm/states/sv_walk.lua')), env)()
  local crowd = api.GhostCrowd
  w.crowd, w.api = crowd, api
  w.next_point = crowd.NextPoint
  w.segment_pos = crowd.SegmentPos
  crowd.BodygroupsOf = function() return '' end
  crowd.IsSeen = function(eye, dir, pos)
    if w.seen then return w.seen(eye, dir, pos) end
    return w.pos ~= nil
  end
  crowd.SegmentPos = function(seg) return seg.from end
  crowd.NextPoint = function()
    w.routes = w.routes + 1
    if w.dead_end then return end
    return w.target or origin + Vector(600, 0, 0)
  end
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

bgNPC.Test.Add('ghost_crowd.skyline', function(check)
  local w = CrowdWorld()
  w.max, w.roll, w.dead_end = 2, 0.2, true
  w.points = {
    Vector(2500, 0, 0), Vector(7000, 0, 0), Vector(7100, 0, 0),
    Vector(10000, 0, 0), Vector(13000, 0, 0)
  }
  w.seen = function() return true end
  w.step()
  check(w.radius >= 12000 and w.height >= 12000, 'the point query includes streets below a high camera')
  check(#w.ops == 2 and w.ops[1].from.x == 7000 and w.ops[2].from.x == 10000,
    'visible streets in separate cells win over a nearby exposed point and a duplicate crowd')
  w.pos = Vector(-8000, 0, 0)
  w.points = {}
  w.step()
  check(#w.ops == 0 and w.routes == 2, 'visible dead ends remain idle without repeating the idle message')
  w.seen = function() return false end
  w.step()
  check(#w.ops == 2 and w.ops[1].remove and w.ops[2].remove, 'release distant figures once out of sight')
end)

bgNPC.Test.Add('ghost_crowd.redistribution', function(check)
  local w = CrowdWorld()
  w.points = {Vector(-8000, 0, 0), Vector(8000, 0, 0)}
  w.roll = 0.2
  w.seen = function(eye, dir, pos) return dir:Dot(pos - eye) > 0 end
  w.step()
  check(w.ops[1].from.x == 8000, 'prefer a visible horizon over the street behind')
  local original = w.ops[1].id
  w.dir = Vector(-1, 0, 0)
  w.players[2] = setmetatable({GetAimVector = function() return Vector(1, 0, 0) end}, {__index = w.players[1]})
  w.step()
  for _, op in ipairs(w.ops) do
    check(not op.remove and not op.look, 'a second observer keeps the old figure')
  end
  w.players[2] = nil
  for _ = 1, 4 do w.step() end
  check(#w.ops == 2 and w.ops[1].remove and w.ops[1].id == original and w.ops[2].from.x == -8000,
    'at capacity an unseen figure can repopulate the opposite view')
end)

bgNPC.Test.Add('ghost_crowd.near_observer', function(check)
  local w = CrowdWorld()
  w.players[2] = setmetatable({GetPos = function() return Vector(5500, 0, 0) end}, {__index = w.players[1]})
  w.points = {Vector(8000, 0, 0)}
  w.seen = function() return true end
  w.step()
  check(#w.ops == 0, 'a second player sees the distant point from up close')
end)

bgNPC.Test.Add('ghost_crowd.withdrawal', function(check)
  local w = CrowdWorld()
  w.count = w.limit
  w.step()
  w.pos = Vector(-1000, 0, 0)
  w.step()
  check(w.ops[1].speed == 115 and not w.ops[1].run, 'brisk walk at 2500')
  w.pos = Vector()
  w.step()
  check(w.routes == 2 and w.ops[1].speed == 210 and w.ops[1].run and not w.ops[1].panic, 'ordinary run at 1500')
  w.pos = Vector(800, 0, 0)
  w.step()
  check(w.routes == 3 and w.ops[1].speed == 275 and not w.ops[1].panic, 'fast run without panic at 700')
  w.step()
  check(w.routes == 3 and w.attempts == 0, 'preserve the escape route without spending the reserve')
  w.seen = function() return false end
  w.step()
  check(w.ops[1].remove, 'an unseen nearby figure leaves immediately')
end)

bgNPC.Test.Add('ghost_crowd.pedestrian_density', function(check)
  local w = CrowdWorld()
  w.step()
  local pedestrians = w.crowd.ResetPedestrians()
  for x = 1400, 1600, 100 do pedestrians:AddNode(Vector(x, 0, 0)) end
  local function Allowed() return true end
  local view = {pos = Vector(), eye = Vector(), dir = Vector(1, 0, 0), ply = w.players[1]}
  local point = w.crowd.FindSpawn({Vector(1500, 0, 0), Vector(2100, 0, 0)}, view, {}, Allowed)
  check(point.x == 2100, 'avoid spawning among three real pedestrians')
  w.pos = Vector(800, 0, 0)
  w.step()
  check(w.attempts == 0 and w.ops[1].to.x == 2100, 'leave the crowd instead of adding another pedestrian')
  w.pos = Vector(1400, 0, 0)
  w.step()
  check(w.attempts == 1, 'imminent contact takes priority over local density')
end)

bgNPC.Test.Add('ghost_crowd.escape_route', function(check)
  local w = CrowdWorld()
  local from, ahead, turn = Vector(300, 0, 0), Vector(900, 0, 0), Vector(300, 400, 0)
  local function Each(add)
    add(ahead)
    add(turn)
    add(Vector(100, 0, 0))
  end
  local function Open() return false end
  local function Covered(pos) return pos == turn end
  local target = w.next_point(from, turn, Vector(), true, Each, Open, w.crowd.URGENT, Covered)
  check(target == turn, 'a covered side street wins even when it was the previous point')
  target = w.next_point(from, nil, Vector(), true, Each, Open, w.crowd.URGENT, Open)
  check(target == ahead, 'use an open route away from the player when no cover exists')
end)

bgNPC.Test.Add('ghost_crowd.emergency_slots', function(check)
  local w = CrowdWorld()
  w.max, w.count = 3, w.limit
  w.points = {Vector(1500, 0, 0), Vector(1550, 0, 0), Vector(1600, 0, 0)}
  w.step()
  w.step()
  w.pos = Vector(1450, 0, 0)
  w.overloaded = true
  w.step()
  check(w.attempts == 0, 'overload disables the reserve')
  w.overloaded, w.base_limit = false, 4
  w.step()
  check(w.attempts == 0, 'a reduced population cap remains binding')
  w.base_limit = nil
  w.api.cfg.actors.police = {}
  w.api.GetSpawnPopulation = function(kind)
    if kind == 'police' then return w.limit + 1 end
    return w.count
  end
  w.step()
  check(w.attempts == 1 and w.count == w.limit + 1, 'another type already occupies one of two shared slots')
  w.step()
  check(w.attempts == 1, 'the reserve is bounded across updates')
  w.api.cfg.actors.police = nil
  w.step()
  check(w.attempts == 2 and w.count == w.limit + 2, 'a released slot is available again')
end)

bgNPC.Test.Add('ghost_crowd.threat', function(check)
  local w = CrowdWorld()
  w.threat = true
  w.step()
  w.pos = Vector()
  w.step()
  check(w.ops[1].run and w.ops[1].panic, 'nearby danger enables the panic gait')
end)

bgNPC.Test.Add('ghost_crowd.handoff_motion', function(check)
  for _, distance in ipairs({2500, 1500}) do
    local w = CrowdWorld()
    w.target = Vector(1500, 600, 0)
    w.step()
    w.pos = Vector(1500 - distance, 0, 0)
    w.step()
    local yaw = w.ops[1].yaw
    w.pos = Vector(800, 0, 0)
    w.step()
    local actor = w.spawned
    check(yaw == 90 and w.appearance.yaw == yaw and w.appearance.model == 'model', 'spawn facing the current segment')
    check(actor.state == 'walk' and not actor.data.start_random_state, 'keep the initial state through post-initialization')
    check(actor.moving and actor.walkPath[1] == w.target and actor.path_type == 'walk', 'start the same route immediately')
    check(actor.schedule == (distance == 2500 and 'walk' or 'run'), 'keep the gait shown before conversion')
  end
end)

bgNPC.Test.Add('ghost_crowd.handoff_interpolation', function(check)
  local w = CrowdWorld()
  w.crowd.SegmentPos = w.segment_pos
  w.step()
  w.pos = Vector()
  w.step()
  w.pos = Vector(900, 0, 0)
  w.on_budget = function()
    w.now = w.now + 0.1
    w.on_budget = nil
  end
  w.step()
  check(math.abs(w.last_spawn.x - (1500 + 210 * 0.35)) < 0.01, 'spawn where clients see the runner after a yield')
end)

bgNPC.Test.Add('ghost_crowd.handoff_quota', function(check)
  local w = CrowdWorld()
  w.waiting = true
  w.step()
  w.pos = Vector()
  w.step()
  w.pos = Vector(800, 0, 0)
  w.step()
  local actor = w.spawned
  check(not actor.moving and actor.walk_quota_wait, 'a handoff respects the walking quota')
  w.waiting, actor.walk_quota_wait = false, nil
  actor.state_data.updateTargetPointDelay = 0
  w.walk.update(actor)
  check(actor.moving and actor.walkPos.x == 2100 and actor.schedule == 'run', 'resume the same run on grant')
end)

bgNPC.Test.Add('ghost_crowd.handoff_idle', function(check)
  local w = CrowdWorld()
  w.step()
  local yaw = w.ops[1].yaw
  w.pos = Vector(800, 0, 0)
  w.step()
  check(w.appearance.yaw == yaw and w.spawned.state == 'idle' and not w.spawned.moving, 'standing ghosts retain their facing')
end)

bgNPC.Test.Add('ghost_crowd.handoff_control', function(check)
  for _, reason in ipairs({'veto', 'start_state', 'no_path'}) do
    local w = CrowdWorld()
    w[reason] = true
    w.step()
    w.pos = Vector()
    w.step()
    w.pos = Vector(800, 0, 0)
    w.step()
    check(not w.spawned.moving and w.ops[1].ent == 42, 'respect actor movement constraints on ' .. reason)
    if reason == 'no_path' then
      check(not w.spawned.walkPos, 'drop an unreachable goal')
    else
      check(w.spawned.state == 'none', 'respect startup state ownership')
    end
  end
end)

bgNPC.Test.Add('ghost_crowd.handoff_retry', function(check)
  local w = CrowdWorld()
  w.blocked_until = 2.25
  w.step()
  w.pos = Vector(1400, 0, 0)
  for tick = 1, 9 do
    w.step()
    check(w.attempts == math.ceil(tick / 4), 'retry once per second at tick ' .. tick)
    if tick == 1 then check(not w.ops[1].panic, 'spawn failure is not a threat') end
  end
  check(w.routes == 1, 'failed retries preserve the current escape route')
  check(w.ops[1].ent == 42, 'successful retry replaces the ghost with the actor')
end)

bgNPC.Test.Add('ghost_crowd.handoff_budget', function(check)
  local w = CrowdWorld()
  w.players[2] = setmetatable({}, {__index = w.players[1]})
  w.max, w.limit = 4, 4
  w.points = {Vector(1400, 0, 0), Vector(1450, 0, 0), Vector(1500, 0, 0), Vector(1600, 0, 0)}
  w.step()
  check(#w.ops == 4, 'two players populate the crowd')
  w.pos, w.velocity = Vector(1400, 0, 200), Vector(800, 0, -800)
  w.overloaded = true
  w.step()
  check(w.attempts == 1 and w.last_spawn.x == 1600, 'the landing spot gets the only overloaded slot')
  w.overloaded = false
  w.step()
  check(w.attempts == 3, 'two attempts shared by both players')
  w.step()
  check(w.count == 4, 'waiting ghosts remain eligible next pass')
end)

bgNPC.Test.Add('ghost_crowd.handoff_capacity', function(check)
  local w = CrowdWorld()
  w.max, w.count, w.dead_end = 2, 2, true
  w.points = {Vector(1500, 0, 0), Vector(1600, 0, 0)}
  w.step()
  w.pos = Vector(1300, 0, 0)
  w.step()
  check(w.cleanups == 1 and w.attempts == 0, 'one unsuccessful search per full type')
  check(#w.ops == 0 and w.routes == 2, 'waiting in a dead end stays calm and visible')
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
