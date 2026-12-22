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
