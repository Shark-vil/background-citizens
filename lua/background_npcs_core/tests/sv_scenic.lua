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

bgNPC.Test.Add('scenic.wall_search_pair', function(check)
  local scene = bgNPC.cfg.scenic.arrest_wall
  local citizen, officer = scene.members[1], scene.members[2]
  check(scene.atomic, 'wall search requires both participants')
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
