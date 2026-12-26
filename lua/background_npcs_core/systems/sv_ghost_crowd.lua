--[[
	Ghost crowd (EXPERIMENTAL), server side (rules: sh_ghost_crowd.lua).
	- Local mode: sends navigation points around a player to its client side crowd (cl_ghost_crowd.lua).
	- Server mode ("bgn_ghost_crowd"): runs the ghosts itself for every player, so all players see the same
	  crowd. Visible ghosts inside the inner radius can become real actors as slots open up.

	Navigation answers are cached per map cell and radius, so players standing near each other (or one player
	walking back and forth) and the server ghosts share one navigation query.
--]]
local REQUEST_PERIOD = 2
local GhostCrowd = bgNPC.GhostCrowd
local MAX_POINTS = 1500
local CELL = GhostCrowd.CELL
local CACHE_TIME = 15
local cache = {}
local function GetPoints(pos, radius)
  local key = GhostCrowd.CellKey(pos) .. ':' .. radius
  local entry = cache[key]
  if entry and entry.time > CurTime() then return entry.points end
  -- The cell center, so every player of the cell gets the same points
  local center = Vector((math.floor(pos.x / CELL) + 0.5) * CELL, (math.floor(pos.y / CELL) + 0.5) * CELL, pos.z)
  local height = radius == GhostCrowd.POINT_RADIUS and radius or nil
  local points = bgNPC.Nav.GetPointsInRadius(center, radius, 'walk', MAX_POINTS, nil, height)
  while #points > MAX_POINTS do
    local i = math.random(#points)
    points[i] = points[#points]
    points[#points] = nil
  end

  cache[key] = {
    time = CurTime() + CACHE_TIME,
    points = points
  }
  return points
end

timer.Create('BGN_GhostCrowdCacheCleanup', CACHE_TIME, 0, function()
  local now = CurTime()
  for key, entry in pairs(cache) do
    if entry.time <= now then cache[key] = nil end
  end
end)

hook.Add('BGN_NavProviderChanged', 'BGN_GhostCrowdCache', function() cache = {} end)
bgNPC.Net.Receive('bgn_ghost_crowd_points', function(ply)
  if (ply.bgn_ghost_points_next or 0) > CurTime() then return end
  ply.bgn_ghost_points_next = CurTime() + REQUEST_PERIOD
  bgNPC.Net.Send('bgn_ghost_crowd_points', ply, GetPoints(ply:GetPos(), GhostCrowd.POINT_RADIUS))
end)

-- ---------------------------------------------------------------------------
-- Server mode
-- ---------------------------------------------------------------------------
local THINK_PERIOD = 0.25
local HANDOFFS_PER_THINK = 2
local CONTACT_DISTANCE = 96
local EMERGENCY_DISTANCE = 200
local EMERGENCY_SLOTS = 2
local HANDOFF_RETRY = 1
local MOOD_PERIOD = 1
local SPAWN_PER_THINK = 2
local next_rebalance = 0
local MAX_LOOKS = 32
local PANIC_SHARE = 0.2
local PANIC_HOLD = 10
local SYNC_PERIOD = 2
local GROUND_UP = Vector(0, 0, 48)
local GROUND_DOWN = Vector(0, 0, 160)
local ghosts = {} -- id -> { id, look, seg, seg_end, prev, retry_at, fade_at }
local next_id = 0
local looks, looks_index = {}, {}
local moods = {} -- player -> { panic_until, idle }
local outbox = {}
local next_mood = 0
-- Batch changes for all clients. Ops: a segment (with the look when the ghost is
-- new), { fade = true }, { remove = true }, { ent = entity index } (handoff).
local function Queue(op)
  outbox[#outbox + 1] = op
end

local function Flush()
  if #outbox == 0 then return end
  bgNPC.Net.Send('bgn_ghost_crowd', nil, outbox)
  outbox = {}
end

local function SegmentOp(ghost, with_look)
  local seg = ghost.seg
  return {
    id = ghost.id,
    from = seg.from,
    to = seg.to,
    t0 = seg.t0,
    speed = seg.speed,
    run = seg.run,
    panic = seg.panic,
    yaw = ghost.yaw,
    look = with_look and ghost.look or nil,
    fade = ghost.fade_at ~= nil or nil
  }
end

-- @param to Vector|nil nil stands still for duration seconds
local function SetSegment(ghost, from, to, speed, now, duration, panic)
  if to then ghost.yaw = (to - from):Angle().y end
  ghost.seg = {
    from = from,
    to = to or from,
    t0 = now,
    speed = speed,
    run = speed >= GhostCrowd.RUN_SPEED or nil,
    panic = panic or nil
  }

  ghost.seg_end = now + (to and from:Distance(to) / speed or duration)
  Queue(SegmentOp(ghost, false))
end

local function Remove(ghost)
  ghosts[ghost.id] = nil
  Queue({
    id = ghost.id,
    remove = true
  })
end

local function Fade(ghost, now)
  ghost.fade_at = now + GhostCrowd.FADE_TIME
  Queue({
    id = ghost.id,
    fade = true
  })
end

local function RemoveAll()
  for _, ghost in pairs(ghosts) do
    Remove(ghost)
  end

  Flush()
end

-- ---------------------------------------------------------------------------
-- Looks and mood, taken from the real actors
-- ---------------------------------------------------------------------------
local function RememberLook(actor, npc)
  local look = {
    type = actor:GetType(),
    model = npc:GetModel(),
    skin = npc:GetSkin(),
    bodygroups = GhostCrowd.BodygroupsOf(npc)
  }

  local key = look.type .. look.model .. look.skin .. look.bodygroups
  if looks_index[key] then return end
  if #looks >= MAX_LOOKS then
    local old = table.remove(looks, 1)
    looks_index[old.type .. old.model .. old.skin .. old.bodygroups] = nil
  end

  looks[#looks + 1] = look
  looks_index[key] = true
end

-- Panic follows nearby danger or wanted players, independently of distant placement.
local function UpdateMoods(players, r_out)
  local now = CurTime()
  local r_out_sqr = r_out * r_out
  local wanted = bgNPC.Modules.Get('wanted')
  local wanted_list = wanted and wanted:GetAllWanted() or {}
  local actors = bgNPC.Actors.GetAll()
  local pedestrians = GhostCrowd.ResetPedestrians()
  for _, actor in ipairs(actors) do
    local npc = actor:IsAlive() and not actor:InVehicle() and actor:GetNPC()
    if IsValid(npc) and not actor.data.hidden and (npc:SelectWeightedSequence(ACT_WALK) or -1) >= 0
      and (npc:SelectWeightedSequence(ACT_IDLE) or -1) >= 0 then
      pedestrians:AddNode(npc:GetPos())
      RememberLook(actor, npc)
    end
  end

  for _, p in ipairs(players) do
    local mood = moods[p.ply] or {
      panic_until = 0,
      idle = 0.25
    }

    moods[p.ply] = mood
    local total, danger, idle = 0, 0, 0
    for _, actor in ipairs(actors) do
      local npc = actor:IsAlive() and actor:GetNPC()
      if IsValid(npc) and npc:GetPos():DistToSqr(p.pos) <= r_out_sqr then
        local state = actor:GetState()
        total = total + 1
        if actor:EqualStateGroup('danger') or actor:EqualStateGroup('assault') or state == 'retreat' then danger = danger + 1 end
        if state == 'idle' then idle = idle + 1 end
      end
    end

    local wanted_near = false
    for _, w in ipairs(wanted_list) do
      if IsValid(w.target) and w.target:GetPos():DistToSqr(p.pos) <= r_out_sqr then
        wanted_near = true
        break
      end
    end

    local was_panic = mood.panic_until > now
    if (total > 0 and danger / total >= PANIC_SHARE) or wanted_near then mood.panic_until = now + PANIC_HOLD end
    mood.idle = total > 0 and math.min(idle / total, 0.6) or 0.25
    -- A fresh panic spreads at once: the ghosts around drop their goal and run
    if not was_panic and mood.panic_until > now then
      for _, ghost in pairs(ghosts) do
        if ghost.seg.from:DistToSqr(p.pos) <= r_out_sqr then ghost.seg_end = 0 end
      end
    end
  end
end

-- ---------------------------------------------------------------------------
-- Decisions
-- ---------------------------------------------------------------------------
local function GroundPos(pos)
  local tr = util.TraceLine({
    start = pos + GROUND_UP,
    endpos = pos - GROUND_DOWN,
    mask = MASK_NPCSOLID_BRUSHONLY
  })
  return tr.Hit and not tr.StartSolid and tr.HitPos or pos
end

-- Hand the unfinished segment to the normal walk state, respecting configured starts and state vetoes.
local function ResumeSegment(actor, seg)
  if actor.data.start_state or actor.data.start_random_state == false or actor:GetState() ~= 'none' then return end
  local state, data = 'idle', {}
  if seg.speed > 0 then
    state = 'walk'
    data.schedule = seg.run and 'run' or 'walk'
    local remaining = seg.t0 + seg.from:Distance(seg.to) / seg.speed - CurTime()
    if remaining > 0 then
      data.initialGoal = seg.to
      data.initialDuration = remaining
    end
  end
  if not actor:SetState(state, data) or not actor:IsAlive() or actor:GetState() ~= state then return end
  -- Actor:Init copied this config. Do not roll a new state one second into this walk.
  actor.data.start_random_state = false
end

-- A real actor of the ghost's type and look on its spot, facing its way. Clients drop the ghost when they get the entity.
-- The caller reserves an attempt and checks population immediately before spawning.
-- @return boolean
local function Handoff(ghost, pos)
  local look = ghost.look
  local actor = bgNPC:SpawnActor(look.type, pos, false, false, nil, {
    model = look.model, skin = look.skin, bodygroups = look.bodygroups, yaw = ghost.yaw or 0
  })
  local npc = actor and actor:GetNPC()
  if not IsValid(npc) then return false end
  actor.carry_initialized = true -- materialized ghosts never roll a carried item
  bgNPC.CarryItems.Remove(actor, false)
  ResumeSegment(actor, ghost.seg)
  if not actor:IsAlive() or actor:GetNPC() ~= npc then return false end
  ghosts[ghost.id] = nil
  Queue({
    id = ghost.id,
    ent = npc:EntIndex()
  })
  return true
end

-- Nav points near pos, from the cached cell answers
local function PointsNear(pos)
  local points = GetPoints(pos, math.Round(GhostCrowd.STEP_DIST + CELL, -2))
  return function(callback)
    for i = 1, #points do
      callback(points[i])
    end
  end
end

-- The driver's rendered camera can face away from the server aim. Read by tests/.
function GhostCrowd.IsSeenByPlayer(p, pos)
  if not IsValid(p.ply) then return false end -- the task can yield between ghosts
  if p.ply:InVehicle() then return bgNPC.CanSeeSpawnBody(p.ply, pos) end
  return GhostCrowd.IsSeen(p.eye, p.dir, pos + GhostCrowd.HEAD)
end

-- Only trace when deciding whether to remove or replace a ghost.
local function SeenByAnyone(players, pos)
  for _, p in ipairs(players) do
    if GhostCrowd.IsSeenByPlayer(p, pos) then return true end
  end
  return false
end

local function Move(ghost, pos, nearest, pass, distance, withdrawal)
  local now = pass.now
  local nearby = distance < pass.r_in
  local mood = moods[nearest.ply]
  local panic = mood and mood.panic_until > now
  if withdrawal > (ghost.withdrawal or 0) or (ghost.seg.panic and not panic) then ghost.seg_end = 0 end
  ghost.withdrawal = withdrawal
  if now < ghost.seg_end then return end
  local fleeing = ghost.retry_at ~= nil
  local speed = GhostCrowd.MoveSpeed(withdrawal, panic, fleeing)
  local run = speed >= GhostCrowd.RUN_SPEED
  if withdrawal == 0 and not run and math.random() < (mood and mood.idle or 0.25) * 0.5 then
    SetSegment(ghost, pos, nil, 0, now, math.Rand(3, 8))
    return
  end

  -- Do not trade clearance from the nearest player for a closer encounter with another.
  local clearance = math.min(distance, pass.r_in) ^ 2
  local covered
  if withdrawal == GhostCrowd.URGENT then
    covered = function(point) return not SeenByAnyone(pass.players, point) end
  end
  local target = GhostCrowd.NextPoint(pos, ghost.prev, nearest.pos, run, PointsNear(pos), function(point)
    for _, p in ipairs(pass.players) do
      if point:DistToSqr(p.pos) < clearance then return true end
    end
    return false
  end, withdrawal, covered)

  if not target then
    -- Sparse skyline points can have no neighbours. Keep visible figures standing.
    if not nearby and not SeenByAnyone(pass.players, pos) then return Remove(ghost) end
    if fleeing then return Fade(ghost, now) end
    if ghost.seg.speed == 0 then
      -- Already idle on every client. Retry the route without resending the same segment.
      ghost.seg_end = now + 1
      return
    end
    return SetSegment(ghost, pos, nil, 0, now, 1)
  end
  ghost.prev = pos
  SetSegment(ghost, pos, target, speed, now, nil, panic)
end

-- Shortest distance to the next quarter second of travel, including a fall from a bridge.
local function ApproachDistance(p, pos)
  if p.travel_sqr == 0 then return pos:Distance(p.pos) end
  local fraction = math.Clamp((pos - p.pos):Dot(p.travel) / p.travel_sqr, 0, 1)
  return pos:Distance(p.pos + p.travel * fraction)
end

-- Rank only visible candidates. A second player's path can be closer than the nearest player's.
local function Collect(ghost, pass)
  local now = pass.now
  if ghost.fade_at then
    if now >= ghost.fade_at then ghosts[ghost.id] = nil end
    return
  end

  local pos = GhostCrowd.SegmentPos(ghost.seg, now)
  local nearest, distance = nil, math.huge
  for _, p in ipairs(pass.players) do
    local dist = pos:Distance(p.pos)
    if dist < distance then nearest, distance = p, dist end
  end
  local crowded = GhostCrowd.IsCrowded(pos)
  local withdrawal = GhostCrowd.Withdrawal(distance, crowded)
  local should_leave = distance > pass.r_out or distance < pass.r_in or crowded
  if should_leave and not SeenByAnyone(pass.players, pos) then return Remove(ghost) end
  if distance >= pass.r_in then
    nearest.population = nearest.population + 1
    return Move(ghost, pos, nearest, pass, distance, withdrawal)
  end

  local priority = math.huge
  for _, p in ipairs(pass.players) do
    local approach = ApproachDistance(p, pos)
    if approach <= CONTACT_DISTANCE then
      withdrawal = GhostCrowd.URGENT
      priority = math.min(priority, approach)
    else
      local alignment = p.dir:Dot((pos + GhostCrowd.HEAD - p.eye):GetNormalized())
      priority = math.min(priority, approach * (2 - alignment))
    end
  end
  table.insert(pass.nearby, {
    ghost = ghost, pos = pos, nearest = nearest, priority = priority,
    distance = distance, withdrawal = withdrawal, crowded = crowded,
    emergency = distance < EMERGENCY_DISTANCE
  })
end

-- Count live and pending excess across types, so removal, reload and limit
-- changes release slots without tracking individual actors or timers.
local function HasEmergencySlot()
  local remaining = EMERGENCY_SLOTS
  for npc_type in pairs(bgNPC.cfg.actors) do
    if bgNPC.Config.IsTypeActive(npc_type) then
      local excess = bgNPC.GetSpawnPopulation(npc_type) - bgNPC.Config.GetPopulationLimit(npc_type)
      remaining = remaining - math.max(0, excess)
      if remaining <= 0 then return false end
    end
  end
  return true
end

-- Cleanup has its own budget so a full type cannot consume another type's spawn attempts.
local function HandoffPosition(candidate, pass)
  if candidate.crowded and not candidate.emergency then return end
  local npc_type = candidate.ghost.look.type
  if pass.full[npc_type] or not bgNPC.Config.IsTypeActive(npc_type) then return end
  -- The scheduler can yield while collecting the crowd. Never evict a pedestrian
  -- for a player who disconnected or teleported away in the meantime.
  local current = candidate.pos
  local now = CurTime()
  if now ~= pass.now then
    if not GhostCrowd.IsServerMode() or not GetConVar('bgn_enable'):GetBool() then return end
    local ply = candidate.nearest.ply
    if not IsValid(ply) or not ply:Alive() then return end
    local range = candidate.emergency and EMERGENCY_DISTANCE or pass.r_in
    -- Clients have kept interpolating during the yield.
    current = GhostCrowd.SegmentPos(candidate.ghost.seg, now)
    if ply:GetPos():DistToSqr(current) >= range ^ 2 then return end
  end
  local limit = bgNPC.Config.GetPopulationLimit(npc_type)
  if limit <= 0 then
    pass.full[npc_type] = true
    return
  end
  local count = bgNPC.GetSpawnPopulation(npc_type)
  if count < limit then return GroundPos(current) end
  if pass.cleanups == 0 then return end

  pass.cleanups = pass.cleanups - 1
  local pos = GroundPos(current)
  if not bgNPC:IsValidSpawnArea(npc_type, pos) or bgNPC.Util.IsVectorInWater(pos) then return end
  bgNPC.FreeGhostSlot(npc_type)
  if bgNPC.GetSpawnPopulation(npc_type) < limit then return pos end
  if candidate.emergency and not pass.overloaded and npc_type ~= 'medic'
    and limit == bgNPC.Config.GetTypeLimit(npc_type) and HasEmergencySlot() then return pos end
  pass.full[npc_type] = true
end

local function Decide(candidate, pass)
  local ghost = candidate.ghost
  if pass.attempts > 0 and (not ghost.retry_at or pass.now >= ghost.retry_at) then
    local pos = HandoffPosition(candidate, pass)
    if pos then
      pass.attempts = pass.attempts - 1
      if Handoff(ghost, pos) then
        -- Tell clients which entity replaces the ghost before the next budget yield.
        Flush()
        return
      end
      -- Only a real spawn failure starts the escape and retry timer.
      if not ghost.retry_at then ghost.seg_end = 0 end
      ghost.retry_at = pass.now + HANDOFF_RETRY
    end
  end
  candidate.nearest.population = candidate.nearest.population + 1
  Move(ghost, candidate.pos, candidate.nearest, pass, candidate.distance, candidate.withdrawal)
end

-- At capacity, try a few existing figures in rotation. Never move a figure
-- another player sees, or interrupt a handoff, escape or fade.
local observer_cursor, donor_cursor = 0, 0
local function FindReplacement(pass, view, visible)
  for _ = 1, math.min(4, #pass.present) do
    donor_cursor = donor_cursor % #pass.present + 1
    local ghost = pass.present[donor_cursor]
    local pos = GhostCrowd.SegmentPos(ghost.seg, pass.now)
    if not ghost.fade_at and not ghost.retry_at and (visible or view.dir:Dot(pos - view.eye) < 0)
      and not SeenByAnyone(pass.players, pos) then return ghost end
  end
end

local function TrySpawn(p, pass, replacing)
  if #looks == 0 or not IsValid(p.ply) then return false end
  local points = GetPoints(p.pos, GhostCrowd.POINT_RADIUS)
  local function Allowed(pos)
    for _, other in ipairs(pass.players) do
      if other ~= p then
        if pos:DistToSqr(other.pos) < (pass.r_in * 1.2) ^ 2 then return false end
        if pos:DistToSqr(other.eye) < GhostCrowd.DIRECT_DISTANCE ^ 2 and GhostCrowd.IsSeenByPlayer(other, pos) then return false end
      end
    end
    return true
  end

  local pos, visible = GhostCrowd.FindSpawn(points, p, pass.cells, Allowed, replacing)
  if not pos then return false end
  if replacing then
    local donor = FindReplacement(pass, p, visible)
    if not donor then return false end
    Remove(donor)
  end

  next_id = next_id + 1
  local ghost = {
    id = next_id,
    look = looks[math.random(#looks)],
    yaw = math.random() * 360,
    seg = {from = pos, to = pos, t0 = pass.now, speed = 0},
    seg_end = pass.now
  }
  ghosts[next_id] = ghost
  GhostCrowd.Occupy(pass.cells, pos)
  Queue(SegmentOp(ghost, true))
  return true
end

bgNPC.Tasks.Add('bgn_ghost_crowd_server', function(yield, wait, budget)
  while true do
    if not GhostCrowd.IsServerMode() or not GetConVar('bgn_enable'):GetBool() or player.GetCount() == 0 then
      if next(ghosts) then RemoveAll() end
      wait(1)
      continue
    end

    local now = CurTime()
    local r_in, r_out = GhostCrowd.Radii()
    local players = {}
    for _, ply in ipairs(player.GetAll()) do
      if ply:Alive() then
        local travel = (bgNPC.SpawnVehicleVelocity(ply) or ply:GetVelocity()) * THINK_PERIOD
        local eye, forward = bgNPC.SpawnView(ply)
        players[#players + 1] = {
          ply = ply,
          population = 0,
          pos = ply:GetPos(),
          eye = eye,
          dir = forward or ply:GetAimVector(),
          travel = travel,
          travel_sqr = travel:LengthSqr()
        }
      end
    end

    if #players ~= 0 then
      if now >= next_mood then
        next_mood = now + MOOD_PERIOD
        UpdateMoods(players, GhostCrowd.MoodRadius())
      end

      local pass = {now = now, players = players, r_in = r_in, r_out = r_out, nearby = {}, full = {}}
      for _, ghost in pairs(ghosts) do
        Collect(ghost, pass)
        budget()
      end

      if #pass.nearby > 0 then
        table.sort(pass.nearby, function(a, b)
          if a.emergency ~= b.emergency then return a.emergency end
          return a.priority < b.priority
        end)
        pass.overloaded = bgNPC.ServerLoad.IsOverloaded()
        pass.attempts = pass.overloaded and 1 or HANDOFFS_PER_THINK
        pass.cleanups = pass.attempts
        for _, candidate in ipairs(pass.nearby) do
          Decide(candidate, pass)
          budget()
        end
      end

      local max = GetConVar('bgn_ghost_crowd_max'):GetInt()
      local total = table.Count(ghosts)
      local rebalance = total >= max and total > 0 and now >= next_rebalance
      if total < max or rebalance then
        pass.cells, pass.present = {}, {}
        for _, ghost in pairs(ghosts) do
          if rebalance then pass.present[#pass.present + 1] = ghost end
          if total <= max then GhostCrowd.Occupy(pass.cells, GhostCrowd.SegmentPos(ghost.seg, now)) end
        end
      end
      if total < max then
        local share = math.ceil(max / #players)
        for _, p in ipairs(players) do
          for _ = 1, math.min(SPAWN_PER_THINK, share - p.population, max - total) do
            if TrySpawn(p, pass, false) then total = total + 1 end
          end
          budget()
        end
      elseif rebalance then
        next_rebalance = now + 1
        observer_cursor = observer_cursor % #players + 1
        local view = players[observer_cursor]
        if total > max then
          local donor = FindReplacement(pass, view, true)
          if donor then Remove(donor) end
        else
          TrySpawn(view, pass, true)
        end
      end
    end

    Flush()
    wait(THINK_PERIOD)
  end
end)

hook.Add('PlayerDisconnected', 'BGN_GhostCrowdMood', function(ply) moods[ply] = nil end)
-- A client that starts drawing (joined, switched it on) gets every ghost at once
bgNPC.Net.Receive('bgn_ghost_crowd_sync', function(ply)
  if (ply.bgn_ghost_sync_next or 0) > CurTime() then return end
  ply.bgn_ghost_sync_next = CurTime() + SYNC_PERIOD
  local ops = {}
  for _, ghost in pairs(ghosts) do
    ops[#ops + 1] = SegmentOp(ghost, true)
  end

  if #ops ~= 0 then bgNPC.Net.Send('bgn_ghost_crowd', ply, ops) end
end)
