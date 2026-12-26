local Assert = bgNPC.Assert
local Vision = bgNPC.Vision
local Actors = bgNPC.Actors
local table_HasValueBySeq = bgNPC.Table.HasValue
--
local trace_data = {}
-- @return entity|nil car, entity|nil its parent (a seat of simfphys/Glide/LVS sits on the car body)
function Vision.CarOf(ent)
  local car
  if ent:IsPlayer() then
    car = ent:GetVehicle()
  else
    local actor = Actors.Get(ent)
    car = actor and actor:GetVehicle()
  end

  if not IsValid(car) then return end
  local parent = car:GetParent()
  return car, IsValid(parent) and parent or nil
end

-- Checks a direct line of sight from the watcher's eyes to the entity's center.
-- Visual perception ignores glass and can see a head above a sill. Keep
-- physical checks (e.g. obstruction, combat) solid by default.
-- A car the entity sits in counts as the entity.
-- @param visual boolean|nil use the visibility mask instead of solid collision
-- @return boolean visible, entity hit entity
function Vision.HasLineOfSight(watcher, ent, channel, visual)
  if not bgNPC.Util.IsLivingEntity(watcher) or not bgNPC.Util.IsLivingEntity(ent) then return false end
  -- a NextBot has no view offset, its EyePos is at the feet and low cover would block the view
  trace_data.start = watcher.BGN_EyePos and watcher:BGN_EyePos() or watcher:EyePos()
  trace_data.endpos = ent:WorldSpaceCenter()
  local watcher_car, watcher_parent = Vision.CarOf(watcher)
  trace_data.filter = watcher_car and {watcher, watcher_car, watcher_parent or watcher_car, watcher.Seat} or watcher
  trace_data.mask = visual and MASK_VISIBLE_AND_NPCS or MASK_SOLID
  local tr = util.TraceLine(trace_data)
  -- Only retry an obstructed player trace. The common open-street path stays one ray.
  if visual and tr.HitWorld and ent:IsPlayer() and not ent:InVehicle() then
    trace_data.endpos = ent:EyePos()
    tr = util.TraceLine(trace_data)
  end
  local hit = tr.Entity
  local visible = false
  if not tr.Hit then
    -- Source can reach the player's eyes without intersecting their hull.
    -- A clear endpoint confirms sight only, never a physical hit.
    visible = visual == true and ent:IsPlayer() and not ent:InVehicle()
      and tr.Fraction == 1 and not tr.StartSolid and not tr.AllSolid
  else
    if hit == ent then
      visible = true
    else
      local target_car, target_parent = Vision.CarOf(ent)
      visible = target_car ~= nil and (hit == target_car or hit == target_parent)
    end
  end

  local debug = bgNPC.DebugInspector
  if SERVER and debug and debug.Sight then debug.Sight(watcher, ent, visible, channel or 'los', tr) end
  return visible, hit
end

-- Perception only. Shooting and arrests always trace independently. A body
-- replacement or movement invalidates the sample even within the same frame.
local samples = setmetatable({}, {__mode = 'k'})
if SERVER then
  hook.Add('PlayerSpawn', 'BGN_ResetPlayerSight', function(ply) samples[ply] = nil end)
end

-- Evaluate rear detection before consulting the trace cache. A change of
-- settings, wanted status or attention can invalidate permission immediately.
local function CanWatchBehind(npc, ply)
  if not GetConVar('bgn_actor_fov'):GetBool() then return true end
  if GetConVar('bgn_wanted_ignore_fov'):GetBool() and bgNPC.Modules.Get('wanted'):HasWanted(ply) then return true end

  local duration = GetConVar('bgn_actor_fov_memory'):GetFloat()
  if duration <= 0 then return false end
  local actor = Actors.Get(npc)
  local contact = actor and actor:GetThreatContactTime(ply)
  return contact and CurTime() - contact <= duration
end

function Vision.SeesPlayer(npc, ply, channel)
  if not bgNPC.Util.IsLivingEntity(npc) or not bgNPC.Util.IsLivingEntity(ply) then return false end
  local eye = npc.BGN_EyePos and npc:BGN_EyePos() or npc:EyePos()
  local center = ply:WorldSpaceCenter()
  -- An NPC can keep aiming at its engine enemy after its body has turned away.
  local forward = npc:GetForward()
  if forward:Dot(center - eye) <= 0 and not CanWatchBehind(npc, ply) then return false end

  local observers = samples[ply]
  if not observers then
    observers = setmetatable({}, {__mode = 'k'})
    samples[ply] = observers
  end

  local sample = observers[npc]
  local now = CurTime()
  if sample and sample.expires > now and sample.eye == eye and sample.center == center then return sample.visible end
  sample = sample or {}
  sample.eye, sample.center = eye, center
  sample.expires = now + 0.35
  sample.visible = Vision.HasLineOfSight(npc, ply, channel, true)
  observers[npc] = sample
  return sample.visible
end

-- Checks whether the position is inside the NPC's field of view.
-- NextBots and non-NPC entities always "see" in all directions.
-- @param fov number|nil half-angle of the view cone in degrees (default 90)
function Vision.NPCCanSeePos(ent, pos, fov)
  Assert.Arg(2, pos, 'vector', 'bgNPC.Vision.NPCCanSeePos')
  Assert.Arg(3, fov, 'number|nil', 'bgNPC.Vision.NPCCanSeePos')
  if not bgNPC.Util.IsLivingEntity(ent) then return false end
  if not ent:IsNPC() then return true end
  local direction = pos - ent:GetShootPos()
  local length = direction:Length()
  if length == 0 then return true end
  return ent:GetAimVector():Dot(direction) / length >= math.cos(math.rad(fov or 90))
end

-- Checks whether the position is inside the player's view.
function Vision.PlayerCanSeePos(ply, pos, radius)
  Assert.Arg(2, pos, 'vector', 'bgNPC.Vision.PlayerCanSeePos')
  if not IsValid(ply) then return false end
  return bgNPC.Util.IsInView(ply, pos, radius)
end

local function ActorSees(actor, ent)
  if not actor or not actor:IsAlive() then return false end
  local npc = actor:GetNPC()
  return IsValid(npc) and bgNPC.Util.CanSeeEntity(npc, ent, true)
end

-- Checks whether any actor sees the entity.
-- @param exclude actor|table|nil actor or list of actors to skip
-- @return boolean, actor|nil
function Vision.AnyActorSees(ent, exclude)
  if not IsValid(ent) then return false end
  if istable(exclude) and exclude.isBgnClass then exclude = {exclude} end
  local has_exclude = istable(exclude) and #exclude ~= 0
  local actors = Actors.GetAll()
  for i = 1, #actors do
    local actor = actors[i]
    if not (has_exclude and table_HasValueBySeq(exclude, actor)) and ActorSees(actor, ent) then return true, actor end
  end
  return false
end

-- Returns all actors that see the entity.
-- @return boolean, table
function Vision.ActorsThatSee(ent)
  if not IsValid(ent) then return false, {} end
  local actors, result = Actors.GetAll(), {}
  -- IsAlive can unregister a dying observer. Iterate backwards so the next witness is still visited.
  for i = #actors, 1, -1 do
    local actor = actors[i]
    if actor and actor:GetNPC() ~= ent and ActorSees(actor, ent) then result[#result + 1] = actor end
  end
  return #result ~= 0, result
end
