bgNPC.Test.Add('scenic.repeatable_presets', function(check)
  local transitions = {
    cheer1 = true,
    d1_town05_jacobs_heal_entry = true,
  }

  for id, scene in pairs(bgNPC.cfg.scenic) do
    for _, member in ipairs(scene.members) do
      local sequences = istable(member.seq) and member.seq or {member.seq}
      for _, sequence in ipairs(sequences) do
        check(not transitions[sequence:lower()], id .. ' loops the transition ' .. sequence)
      end
    end
  end
end)

bgNPC.Test.Add('scenic.freestanding_idle', function(check)
  local idle
  local env = setmetatable({
    bgNPC = {
      Table = bgNPC.Table,
      States = {
        Register = function(_, _, state) idle = state end
      }
    }
  }, {__index = _G})
  setfenv(CompileFile('background_npcs_core/brain/fsm/states/sv_idle.lua'), env)()
  local actor = {class = 'npc_citizen'}
  function actor:IsValidSequence(name)
    check(not name:lower():find('^plazastand'), 'a stand-up transition cannot be a continuous idle')
    return false -- inspect every candidate regardless of shuffle order
  end

  idle.start(actor, 'idle', {})
  function actor:IsValidSequence(name) return name == 'idle_subtle' end
  function actor:PlayStaticSequence(name, loop) self.playing = loop and name end
  idle.start(actor, 'idle', {})
  check(actor.playing == 'idle_subtle', 'a supported freestanding loop is still selected')
end)

-- A small independent stage for exercising real placement and delayed setup.
local function SceneWorld()
  local w = setmetatable({
    bgNPC = {
      cfg = bgNPC.cfg,
      Table = bgNPC.Table,
      Tasks = {Add = function() end},
      Commands = {Register = function() end},
      Util = {
        IsVectorInWater = function() return false end,
        IsDoorClosed = function(door) return door.closed end,
        Log = function() end
      },
      IsValidSpawnArea = function() return true end,
      IsHiddenSpawnPosition = function() return true end
    },
    util = {}
  }, {__index = _G})

  w.timer = {Simple = function(_, callback) w.start = callback end}
  w.IsValid = function(ent) return istable(ent) and ent.valid == true end
  -- Flat floor at z = 0 and a wall at x = 0, with optional gaps or obstructions.
  function w.util.TraceLine(trace)
    local from, to = trace.start, trace.endpos
    if to.z < from.z then
      return {Hit = true, HitPos = Vector(from.x, from.y, 0), HitNormal = Vector(0, 0, 1)}
    end
    if to.x > 0 or math.abs(from.y) > (w.width or 300) then return {Hit = false} end
    return {
      Hit = true,
      HitWorld = true,
      HitPos = Vector(0, from.y, from.z),
      HitNormal = Vector(1, 0, 0),
      Fraction = from.x / (from.x - to.x)
    }
  end

  function w.util.TraceHull(trace)
    return {Hit = w.blocked and math.abs(trace.start.y) > 50}
  end

  setfenv(CompileFile('background_npcs_core/systems/scenic/sv_scenic_finders.lua'), w)()
  setfenv(CompileFile('background_npcs_core/systems/scenic/sv_scenic_spawner.lua'), w)()
  return w
end

bgNPC.Test.Add('scenic.indoor_enclosure', function(check)
  local w = SceneWorld()
  local open_corner = true
  function w.util.TraceLine(trace)
    local delta = trace.endpos - trace.start
    local diagonal = math.abs(delta.x) > 1 and math.abs(delta.y) > 1
    return {
      Hit = not (open_corner and diagonal),
      HitWorld = true,
      HitNormal = delta.z > 0 and Vector(0, 0, -1) or Vector(1, 0, 0)
    }
  end

  local spots = w.bgNPC.Scenic.Spots
  check(not spots.InRoom(vector_origin), 'a roof and four isolated supports do not enclose a room')
  open_corner = false
  check(spots.InRoom(vector_origin), 'an enclosed room can still hold furniture')
end)

bgNPC.Test.Add('scenic.wall_groups', function(check)
  local w = SceneWorld()
  local scenic = w.bgNPC.Scenic
  local spot = {pos = Vector(14, 0, 0), ang = Angle()}
  for _, name in ipairs({'lean_back', 'lean_side'}) do
    local scene = table.Copy(bgNPC.cfg.scenic[name])
    scene.group.min = scene.group.max
    w.width, w.blocked = 300, false
    local plan = scenic.Plan(scene, spot, true)
    check(plan and #plan.members == scene.group.max, 'the full group fits a long wall')
    for _, member in ipairs(plan.members) do
      check(member.pos.x == scene.gap, name .. ' must keep each actor against the same wall')
    end
    w.width = 50
    check(not scenic.Plan(scene, spot, true), 'a wall behind the leader cannot support a group past its edge')
    w.width, w.blocked = 300, true
    check(not scenic.Plan(scene, spot, true), 'the second actor needs room beside the wall')
  end
end)

bgNPC.Test.Add('scenic.pending_reactions', function(check)
  local w = SceneWorld()
  local scenic = w.bgNPC.Scenic
  local scene = table.Copy(bgNPC.cfg.scenic.kneeling)
  local spot = {pos = Vector(), ang = Angle()}
  local npc = {valid = true}
  function npc:SetAngles() end
  function npc:SetPos(pos) self.pos = pos end
  function npc:GetModel() return 'citizen' end

  function w.bgNPC:SpawnActor()
    local actor = {mechanics = {}, data = {}, state = 'idle', enemies_count = 0}
    function actor:GetNPC() return npc end
    function actor:IsAlive() return not self.removed end
    function actor:Remove() self.removed = true end
    function actor:HasState(state) return self.state == state end
    function actor:IsStateLock() return self.locked end
    function actor:EqualStateGroup(group) return bgNPC.States.GetGroup(self.state) == group end
    function actor:IsValidSequence() return not self.unsupported end
    function actor:IsAnimationPlayed() return self.state == 'scenic_npc' end
    function actor:SetState(state, data)
      self.state = self.redirect == state and 'fear' or state
      self.state_data = data
      return {state = self.state}
    end

    return actor
  end

  local function Pending()
    npc.pos = nil
    local item = scenic.Create('kneeling', scene, spot)
    return item, item.actors[1]
  end

  local item, actor = Pending()
  w.start()
  check(actor:HasState('scenic_npc') and npc.pos, 'ordinary idle can yield to a scene')
  check(not actor.state_data.seated, 'a floor-level pose keeps normal physics')
  scenic.Remove(item)
  check(actor.removed, 'manual clear still removes staged actors')

  for _, cause in ipairs({'fear', 'enemy', 'lock', 'clear', 'none', 'scenic_npc'}) do
    item, actor = Pending()
    if cause == 'enemy' then
      actor.enemies_count = 1
    elseif cause == 'lock' then
      actor.locked = true
    elseif cause == 'clear' or cause == 'fear' then
      actor.state = 'fear'
      if cause == 'clear' then scenic.Remove(item) end
    else
      actor.redirect = cause -- a state hook takes over during the reset or the pose itself
    end

    w.start()
    check(actor:IsAlive() and not actor:HasState('scenic_npc'), 'setup must respect ' .. cause)
    check(item.removed and #scenic.active == 0, 'an abandoned scene must release its slot')
    if cause ~= 'scenic_npc' then check(not npc.pos, 'do not reposition a busy actor') end
  end

  spot.door = {closed = true}
  item, actor = Pending()
  check(actor.pending_scenic_door == spot.door, 'the actor must not open its own door before posing')
  spot.door.closed = false
  w.start()
  check(item.removed and not npc.pos and not actor:HasState('scenic_npc'), 'do not start against a moving leaf')
  check(not actor.pending_scenic_door, 'cancellation releases the pending door')

  spot.door.closed = true
  item, actor = Pending()
  w.start()
  check(actor:HasState('scenic_npc') and not actor.pending_scenic_door, 'the closed door passes to the pose')
  scenic.Remove(item)
  spot.door = nil

  scene.atomic = true
  item, actor = Pending()
  actor.state, actor.unsupported = 'fear', true
  w.start()
  check(item.removed and actor:IsAlive(), 'atomic failure cannot delete an actor already reacting')
  item, actor = Pending()
  actor.unsupported = true
  w.start()
  check(item.removed and actor.removed, 'an unsupported idle actor is still cleaned up')

  scene = table.Copy(bgNPC.cfg.scenic.ground_sit)
  scene.members[1].seq = 'sitcouchfeet1'
  item = scenic.Create('ground_sit', scene, spot)
  w.start()
  local pose = item.actors[1].state_data
  check(npc.pos.z == -16 and pose.seated, 'locomotion must not raise a lowered sequence to the floor')
  check(pose.exit_pos.z == 0, 'leaving the pose restores standing height')
  scenic.Remove(item)
end)

bgNPC.Test.Add('scenic.paired_poses', function(check)
  for _, name in ipairs({'healing', 'interrogation', 'arrest_ground', 'arrest_wall', 'couch_couple'}) do
    check(bgNPC.cfg.scenic[name].atomic, name .. ' needs both actors to start their poses')
  end
end)

bgNPC.Test.Add('scenic.healing_position', function(check)
  local scenic = SceneWorld().bgNPC.Scenic
  for _, yaw in ipairs({0, 90, 180, 270}) do
    local spot = {pos = Vector(100, 100, 0), ang = Angle(0, yaw, 0)}
    local plan = scenic.Plan(bgNPC.cfg.scenic.healing, spot, true)
    local patient, medic = unpack(plan.members)
    -- On the stock clips the torso is behind the patient's origin and the hands reach forward.
    local torso = patient.pos - patient.ang:Forward() * 10
    local hands = medic.pos + medic.ang:Forward() * 18
    check(hands:Distance(torso) <= 8, 'the kneeling medic must reach the patient')
  end
end)

bgNPC.Test.Add('scenic.interrogation_posture', function(check)
  local citizen = bgNPC.cfg.scenic.interrogation.members[1]
  for _, sequence in ipairs(citizen.seq) do
    check(sequence ~= 'arrestcurious', 'the prone arrest pose does not face the standing interrogation gesture')
  end
end)

bgNPC.Test.Add('scenic.wall_search_pair', function(check)
  local scene = bgNPC.cfg.scenic.arrest_wall
  local citizen, officer = scene.members[1], scene.members[2]
  check(officer.seq == 'spreadwall', 'the officer always plays the frisk')
  local citizen_offset = citizen.seq_offsets.spreadwallidle.x
  check(officer.pos.x + citizen_offset == 46, 'the officer can reach the citizen at the frisk distance')
end)

bgNPC.Test.Add('scenic.playback_after_npc_freeze', function(check)
  local rate, state = 0, 'scenic_npc'
  local npc = {
    SetSchedule = function() end,
    IsCurrentSchedule = function() return true end,
    GetSequence = function() return 7 end,
    GetCycle = function() return 0.4 end,
    GetPlaybackRate = function() return rate end,
    SetPlaybackRate = function(_, value) rate = value end,
  }
  local actor = {
    is_animated = true,
    anim_sequence = 7,
    IsAlive = function() return true end,
    GetNPC = function() return npc end,
    HasState = function(_, name) return state == name end,
    IsLoopSequence = function() return true end,
    IsSequenceLoopFinished = function() return false end,
  }
  local think
  local env = setmetatable({
    bgNPC = {Actors = {GetAll = function() return {actor} end}},
    hook = {Add = function(event, _, callback) if event == 'Think' then think = callback end end},
  }, {__index = _G})
  setfenv(CompileFile('background_npcs_core/systems/sv_static_animation_controller.lua'), env)()

  think()
  check(rate == 1, 'scenes resume playback after the engine enters its freeze task')
  rate = 0.5
  think()
  check(rate == 0.5, 'an already playing scene keeps its speed')
  state, rate = 'take_cover', 0
  think()
  check(rate == 1, 'the same engine freeze must not stall a scripted crouch outside a scene')
  state, rate = 'none', 0
  actor.anim_sequence = nil
  think()
  check(rate == 0, 'without a static sequence to play the controller must leave the NPC paused')
end)
