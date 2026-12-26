--[[
	Ghost crowd, shared part: the rules both modes walk by.
	- Local mode (client only, "bgn_cl_ghost_crowd"): cl_ghost_crowd.lua invents ghosts for this player alone.
	- Server mode ("bgn_ghost_crowd"): sv_ghost_crowd.lua runs the ghosts, every client draws the same ones
	  (cl_ghost_crowd.lua). Nearby ghosts can become real actors when population slots are available.
	A server ghost moves along segments { from, to, t0, speed }: the server sends a segment once, every client
	computes the position from CurTime() (SegmentPos), so all players see a ghost at the same place.
--]]
local GhostCrowd = {}
bgNPC.GhostCrowd = GhostCrowd
GhostCrowd.STEP_DIST = 700 -- farthest next point
GhostCrowd.MAX_STEP_Z = 72 -- the most height change between two points
GhostCrowd.HEAD = Vector(0, 0, 64)
GhostCrowd.VIEW_DOT = 0.4 -- a bit wider than a usual horizontal FOV
GhostCrowd.WALK_SPEED = 75
GhostCrowd.RUN_SPEED = 210
GhostCrowd.FADE_TIME = 1.5
GhostCrowd.DIRECT_DISTANCE = 4500
GhostCrowd.CELL = 1024
GhostCrowd.POINT_RADIUS = 13200 -- covers the search radius even from the cached cell centre
local INNER, OUTER = 1000, 12000
local pedestrians
local CHEST = Vector(0, 0, 40)
function GhostCrowd.IsServerMode()
  return GetConVar('bgn_ghost_crowd'):GetBool()
end

-- Inside the inner radius local ghosts leave and server ghosts compete for real actor slots.
function GhostCrowd.Radii()
  return INNER, OUTER
end

-- Extending the skyline must not spread panic across the entire city.
function GhostCrowd.MoodRadius()
  return GetConVar('bgn_spawn_radius'):GetFloat() * 1.5
end

-- Reuse the once-per-second mood scan. Only positions survive between scans.
function GhostCrowd.ResetPedestrians()
  pedestrians = bgNPC.NodeGraph(512)
  return pedestrians
end

function GhostCrowd.IsCrowded(pos)
  if not pedestrians or pedestrians:Count() < 3 then return false end
  local count = 0
  pedestrians:ForEachInRadius(pos, 384, function()
    count = count + 1
    return count >= 3
  end)
  return count >= 3
end

-- Increasing urgency interrupts an existing route once, without restarting it every think.
GhostCrowd.DRIFT = 1
GhostCrowd.LEAVE = 2
GhostCrowd.URGENT = 3
function GhostCrowd.Withdrawal(distance, crowded)
  if distance < 1200 then return GhostCrowd.URGENT end
  if distance < 2000 or crowded then return GhostCrowd.LEAVE end
  if distance < 3200 then return GhostCrowd.DRIFT end
  return 0
end

-- Speed and threat animation are independent. A failed handoff is not a threat.
function GhostCrowd.MoveSpeed(withdrawal, panic, fleeing)
  if withdrawal == GhostCrowd.URGENT then return 275 end
  if panic or fleeing or withdrawal == GhostCrowd.LEAVE then return GhostCrowd.RUN_SPEED end
  if withdrawal == GhostCrowd.DRIFT then return 115 end
  return GhostCrowd.WALK_SPEED
end

-- In front of the eyes and not behind a wall
function GhostCrowd.IsSeen(eye, eye_dir, pos)
  local dir = pos - eye
  dir:Normalize()
  if eye_dir:Dot(dir) < GhostCrowd.VIEW_DOT then return false end
  return not util.TraceLine({
    start = eye,
    endpos = pos,
    mask = MASK_VISIBLE
  }).Hit
end

function GhostCrowd.CellKey(pos)
  local size = GhostCrowd.CELL
  return math.floor(pos.x / size) .. ':' .. math.floor(pos.y / size) .. ':' .. math.floor(pos.z / size)
end

-- Rebuild from current positions each placement pass, including points taken earlier in that pass.
function GhostCrowd.Occupy(cells, pos)
  local key = GhostCrowd.CellKey(pos)
  local cell = cells[key] or {}
  cell[#cell + 1] = pos
  cells[key] = cell
end

local function Density(cells, pos)
  local cell = cells[GhostCrowd.CellKey(pos)]
  if not cell then return 0 end
  for _, other in ipairs(cell) do
    if other:DistToSqr(pos) < 40 ^ 2 then return nil end
  end
  return #cell
end

-- Prefer the distant skyline, then streets ahead, with a small reserve offscreen.
-- A missing band never blocks placement on a smaller map.
local function PreferredBand()
  local roll = math.random()
  if roll < 0.5 then return 'far' end
  if roll < 0.8 then return 'middle' end
  if roll < 0.9 then return 'near' end
  return 'reserve'
end

-- Direct sight wins over a hidden point unless a different band needs filling.
local function SpawnScore(pos, view, cells, preferred, replacing)
  local distance = pos:Distance(view.pos)
  if distance < INNER * 1.2 or distance > OUTER then return 0 end
  local density = Density(cells, pos)
  if not density then return 0 end

  local ahead = view.dir:Dot((pos + GhostCrowd.HEAD - view.eye):GetNormalized()) >= GhostCrowd.VIEW_DOT
  if replacing and not ahead then return 0 end
  local seen = GhostCrowd.IsSeenByPlayer(view, pos)
  if seen and pos:DistToSqr(view.eye) < GhostCrowd.DIRECT_DISTANCE ^ 2 then return 0 end

  local band, score = 'reserve', 1
  if seen and distance >= 6000 then
    band, score = 'far', 5
  elseif ahead and distance >= 3000 and distance < 6000 then
    -- Prefer cover at medium range, but allow a slow fade on an open street.
    band, score = 'middle', seen and 2.5 or 3
  elseif ahead and distance < 3000 then
    band, score = 'near', 2
  end
  if band == preferred then score = score + 5 end
  return score / (1 + density), seen
end

-- Only score a bounded sample of walk points. The caller checks other players
-- before a candidate can win. A replacement must improve the current view.
function GhostCrowd.FindSpawn(points, view, cells, allowed, replacing)
  local preferred = replacing and 'far' or PreferredBand()
  local best, best_seen, best_score = nil, false, 0
  local sample = math.min(16, #points)
  for i = 1, sample do
    local index = i
    if #points > sample then index = math.random(#points) end
    local pos = points[index]
    local score, seen = SpawnScore(pos, view, cells, preferred, replacing)
    if score > best_score and not GhostCrowd.IsCrowded(pos) and allowed(pos) then
      best, best_seen, best_score = pos, seen, score
    end
  end
  return best, best_seen
end

-- SetBodyGroups format: one char per group, 0-9 then a-z
function GhostCrowd.BodygroupsOf(ent)
  local chars = {}
  for i = 0, ent:GetNumBodyGroups() - 1 do
    local value = ent:GetBodygroup(i)
    chars[#chars + 1] = value < 10 and tostring(value) or string.char(87 + value)
  end
  return table.concat(chars)
end

-- @return Vector the position on the segment at the time now
function GhostCrowd.SegmentPos(seg, now)
  if seg.speed <= 0 then return seg.from end
  local len = seg.from:Distance(seg.to)
  if len < 1 then return seg.to end
  return LerpVector(math.Clamp((now - seg.t0) * seg.speed / len, 0, 1), seg.from, seg.to)
end

--[[
	Choose a reachable step within STEP_DIST. Withdrawing ghosts can double back
	or take a side street if the step increases distance from the player.
	@param each function(callback) calls callback(pos) for every point near from
	@param blocked function(pos) true for points ghosts must not walk to
	@param withdrawal number|nil urgency, from Withdrawal
	@param covered function|nil prefer a reachable turn out of sight when running
	@return Vector|nil
--]]
function GhostCrowd.NextPoint(from, prev, away_from, run_away, each, blocked, withdrawal, covered)
  local away = from - away_from
  away.z = 0
  away:Normalize()
  local min_dot = run_away and 0.3 or -0.2
  withdrawal = withdrawal or 0
  if withdrawal > 0 then min_dot = 0 end -- allow a side street when the road ahead ends
  local max_sqr = GhostCrowd.STEP_DIST * GhostCrowd.STEP_DIST
  local candidates = {}
  each(function(pos)
    local dist_sqr = pos:DistToSqr(from)
    if dist_sqr < 2500 or dist_sqr > max_sqr or math.abs(pos.z - from.z) > GhostCrowd.MAX_STEP_Z then return end
    if (pos == prev and withdrawal == 0) or blocked(pos) then return end
    local dir = pos - from
    dir.z = 0
    dir:Normalize()
    local dot = dir:Dot(away)
    if dot >= min_dot and (withdrawal == 0 or pos:DistToSqr(away_from) > from:DistToSqr(away_from)) then
      local score = math.random()
      if run_away or withdrawal > 0 then score = score + dot end
      if withdrawal >= GhostCrowd.LEAVE then score = score + math.sqrt(dist_sqr) / GhostCrowd.STEP_DIST end
      candidates[#candidates + 1] = {
        pos = pos,
        score = score
      }
    end
  end)

  table.sort(candidates, function(a, b) return a.score > b.score end)
  local fallback, crowded_exit
  for i = 1, math.min(#candidates, 3) do
    local pos = candidates[i].pos
    if not util.TraceLine({
      start = from + CHEST,
      endpos = pos + CHEST,
      mask = MASK_SOLID_BRUSHONLY
    }).Hit then
      if not GhostCrowd.IsCrowded(pos) then
        if not covered or covered(pos) then return pos end
        fallback = fallback or pos
      elseif withdrawal >= GhostCrowd.LEAVE then
        crowded_exit = crowded_exit or pos
      end
    end
  end
  if fallback then return fallback end
  -- Only cross a busy patch as a last resort when already inside it.
  if crowded_exit and GhostCrowd.IsCrowded(from) then return crowded_exit end
end
