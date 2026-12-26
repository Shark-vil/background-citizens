bgNPC.Test.Add('ghost_crowd.handoff_retry', function(check)
  local now, attempts, routes = 0, 0, 0
  local task, handed_off
  local origin = Vector(1000, 0, 0)
  local function Ignore() end
  local function Yes() return true end
  local ply = {
    Alive = Yes, InVehicle = function() return false end,
    GetPos = function() return now == 0 and Vector() or Vector(900, 0, 0) end,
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
  local api = {
    Tasks = {Add = function(_, fn) task = fn end},
    Net = {Receive = Ignore, Send = function(_, _, ops) handed_off = ops[1].ent end},
    Modules = {Get = Ignore}, CarryItems = {Remove = Ignore},
    Nav = {GetPointsInRadius = function() return {origin} end},
    Actors = {GetAll = function() return {actor} end, GetNPCsByType = function() return {} end},
    Config = {GetTypeLimit = function() return 2 end, IsTypeActive = Yes},
    GhostCrowd = {
      STEP_DIST = 700, RUN_SPEED = 190, HEAD = Vector(), IsServerMode = Yes,
      Radii = function() return 700, 3000 end, BodygroupsOf = function() return '' end,
      IsSeen = function() return now > 0 end,
      SegmentPos = function(seg) return seg.from end,
      NextPoint = function()
        routes = routes + 1
        return origin + Vector(600, 0, 0)
      end
    },
    SpawnActor = function()
      attempts = attempts + 1
      if now >= 2.25 then return actor end
    end
  }
  local env = setmetatable({
    bgNPC = api, hook = {Add = Ignore}, timer = {Create = Ignore},
    player = {GetCount = function() return 1 end, GetAll = function() return {ply} end},
    CurTime = function() return now end, IsValid = function(ent) return ent == ply or ent == npc end,
    GetConVar = function() return {GetBool = Yes, GetInt = function() return 1 end} end,
    util = {TraceLine = function() return {} end}
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/systems/sv_ghost_crowd.lua')), env)()

  -- Spawn out of sight, then approach and stay visible through two failed attempts.
  local thread = coroutine.create(task)
  for tick = 0, 9 do
    now = tick * 0.25
    assert(coroutine.resume(thread, Ignore, coroutine.yield, Ignore))
    if tick > 0 then check(attempts == math.ceil(tick / 4), 'retry once per second at tick ' .. tick) end
  end
  check(routes == 1, 'failed retries preserve the current escape route')
  check(handed_off == 42, 'successful retry replaces the ghost with the actor')
end)
