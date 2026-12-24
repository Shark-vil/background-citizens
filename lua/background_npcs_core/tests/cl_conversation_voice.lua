bgNPC.Test.Add('conversations.voice_obstruction', function(check)
  local sounds, stopped = {}, {}
  local speaker = {
    EyePos = function() return Vector(100, 0, 64) end,
    IsDormant = function() return false end,
    EmitSound = function(_, path, level, _, volume, channel, flags)
      sounds[#sounds + 1] = {path = path, level = level, volume = volume, channel = channel, flags = flags}
    end,
    StopSound = function(_, path) stopped[#stopped + 1] = path end
  }
  local actor = {
    GetNPC = function(self) return self.body end,
    IsAlive = function() return true end,
    HasTeam = function(_, team) return team == 'police' end,
    GetGenderByModel = function() return 'female' end,
    body = speaker
  }
  local position = Vector(0, 0, 64)
  local listener = {EyePos = function() return position end, GetVehicle = function() return nil end}
  local tick, now = nil, 10
  local traces, obstruction = 0, 'clear'
  local enabled = true
  local net, hooks = {}, {}
  local env = setmetatable({
    bgNPC = {
      Net = {Receive = function(name, fn) net[name] = fn end},
      Actors = {GetByUid = function() return actor end},
      cfg = {replics = {conv_test = {'Line'}, police_interrupt = {'Stop'}, calm = {'Hello'}}},
      GetVoiceClip = function(_, id) return id .. '.ogg' end,
      GetLocalVoiceClip = function(path) return 'bank/' .. path end
    },
    LocalPlayer = function() return listener end,
    IsValid = function(ent) return ent ~= nil end,
    CurTime = function() return now end,
    GetConVar = function(name)
      if name == 'bgn_cl_voices' then return {GetBool = function() return enabled end} end
      return {GetString = function() return 'qwen' end}
    end,
    util = {TraceLine = function(ray)
      traces = traces + 1
      return {Hit = obstruction == 'wall' or (obstruction == 'doorway' and ray.start.y == position.y)}
    end},
    timer = {Create = function(_, _, _, fn) tick = fn end},
    hook = {Add = function(event, _, fn) hooks[event] = fn end}
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/actor/cl_actor_voice.lua')), env)()

  local play = env.bgNPC.VoicePlay
  play(actor, 'conv_test', 1, 5)
  local first = sounds[1]
  check(first and first.volume == 1 and first.level == 85 and traces == 1,
    'direct speech keeps its original level and uses one trace')
  check(first and first.channel == CHAN_VOICE and first.path == 'bank/conv_test.ogg',
    'the clip uses the voice channel and chosen bank')

  obstruction = 'doorway'
  tick()
  local doorway = sounds[2]
  check(doorway and doorway.volume == 0.45 and doorway.flags == SND_CHANGE_VOL and doorway.path == first.path,
    'a partly open path adjusts the same recording in place')
  obstruction = 'wall'
  tick()
  check(sounds[3] and sounds[3].volume > 0 and sounds[3].volume < 0.12, 'nearby speech leaks faintly through a wall')
  position = Vector(-128, 0, 64)
  tick()
  check(sounds[4] and sounds[4].volume == 0, 'blocked speech goes silent at range')
  obstruction = 'clear'
  tick()
  check(sounds[5] and sounds[5].volume == 1 and sounds[5].flags == SND_CHANGE_VOL,
    'an opening restores running speech in place')

  now = 15
  local previous_traces = traces
  tick()
  check(traces == previous_traces, 'expired clips no longer use traces')
  position = Vector(-900, 0, 64)
  play(actor, 'police_interrupt', 1, 5)
  check(#sounds == 5 and traces == previous_traces, 'distant interruptions are skipped before tracing')
  net.bgn_actor_voice(nil, 1, 'calm')
  check(sounds[6] and sounds[6].path == 'calm.ogg' and traces == previous_traces,
    'ordinary voice events keep their original playback path')

  position = Vector(0, 0, 64)
  play(actor, 'police_interrupt', 1, 5)
  enabled = false
  tick()
  check(stopped[1] == 'bank/police_interrupt.ogg', 'muting stops the active clip by its actual file')
  enabled = true
  play(actor, 'conv_test', 1, 5)
  actor.body = nil
  tick()
  check(stopped[2] == 'bank/conv_test.ogg', 'rebind stops the old body voice')
  actor.body = speaker
  play(actor, 'conv_test', 1, 5)
  hooks.BGN_PostLoadScripts()
  check(stopped[3] == 'bank/conv_test.ogg', 'script reload stops tracked voices')
end)
