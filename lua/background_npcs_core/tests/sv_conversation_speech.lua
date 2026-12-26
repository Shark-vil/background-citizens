bgNPC.Test.Add('conversations.ambient_speech', function(check)
  local actors, timers, tasks = {}, {}, {}
  local hooks, enabled, now = 0, true, 100
  local env = setmetatable({
    bgNPC = {
      Table = {
        Random = function(lines) return lines[1], 1 end
      },
      Util = {
        Chance = function() return true end
      },
      Actors = {
        GetAll = function() return actors end,
        GetByTeam = function() return actors end
      },
      Tasks = {
        Add = function(id, fn) tasks[id] = fn end
      },
      cfg = {
        replics = {
          calm = {'ambient line'}
        }
      },
    },
    GetConVar = function()
      return {
        GetBool = function() return enabled end
      }
    end,
    CurTime = function() return now end,
    IsValid = function(ent) return ent ~= nil end,
    timer = {
      Create = function(id, _, _, fn) timers[id] = fn end
    },
    hook = {
      Run = function() hooks = hooks + 1 end
    },
  }, {
    __index = _G
  })

  for _, path in ipairs({'actor/events/sv_state_randomize.lua', 'systems/npcs/sv_random_voice.lua'}) do
    setfenv(assert(CompileFile('background_npcs_core/' .. path)), env)()
  end

  local function Actor(replics)
    local actor = {
      lines = 0,
      coughs = 0
    }

    local npc = {
      EmitSound = function() actor.coughs = actor.coughs + 1 end
    }

    function actor:IsAlive()
      return true
    end

    function actor:InVehicle()
      return false
    end

    function actor:GetNPC()
      return npc
    end

    function actor:GetData()
      return {
        replics = replics
      }
    end

    function actor:HasState()
      return true
    end

    function actor:EqualStateGroup()
      return true
    end

    function actor:SayReplic()
      self.lines = self.lines + 1
    end

    actors[#actors + 1] = actor
    return actor
  end

  -- Cover both config paths, and a free actor after the conversation participants.
  local named = Actor({
    state_names = {
      dialogue = 'calm'
    }
  })

  local grouped = Actor({
    state_groups = {
      calm = 'calm'
    }
  })

  local free = Actor({
    state_groups = {
      calm = 'calm'
    }
  })

  local coughs = coroutine.create(tasks.BGN_ActorsResidentsRandomVoice)
  local function Tick()
    timers.BGN_Timer_StateRandomizeReplics()
    for _ = 1, #actors + 1 do
      local ok, err = coroutine.resume(coughs, coroutine.yield, coroutine.yield)
      assert(ok, err)
    end
  end

  for _, phase in ipairs({'gather', 'talk', 'react'}) do
    named.conversation, grouped.conversation = {
      phase = phase
    }, {
      phase = phase
    }

    now = now + 100
    Tick()
    check(named.lines == 0 and grouped.lines == 0, phase .. ': no random state lines')
    check(named.coughs == 0 and grouped.coughs == 0, phase .. ': no ambient coughs')
    check(named._delay_cough_sound == nil and grouped._delay_cough_sound == nil, 'suppressed coughs do not consume cooldown')
  end

  check(free.lines == 3 and free.coughs == 3 and hooks == 3, 'free actors still speak and emit their hooks')
  named.conversation, grouped.conversation = nil, nil
  now = now + 100
  Tick()
  check(named.lines == 1 and grouped.lines == 1, 'random lines resume after the conversation')
  check(named.coughs == 1 and grouped.coughs == 1 and hooks == 6, 'coughs and line hooks resume')
  enabled = false
  Tick()
  check(hooks == 6, 'the random-line setting still disables lines')
  check(named.coughs == 1 and grouped.coughs == 1, 'cough cooldown still applies')
end)

bgNPC.Test.Add('conversations.start_chance', function(check)
  local disabled, percent, searches = false, 0, 0
  local settings = {
    bgn_disable_dialogues = {GetBool = function() return disabled end},
    bgn_dialogue_chance = {GetInt = function() return percent end},
  }
  local env = setmetatable({
    bgNPC = {
      Util = bgNPC.Util,
      States = {Register = function() end},
      Actors = {
        GetInRadius = function()
          searches = searches + 1
          return {}
        end,
      },
    },
    GetConVar = function(name) return settings[name] end,
    hook = {Add = function() end},
    timer = {Create = function() end},
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/systems/dialogue/sv_conversation.lua')), env)()
  local npc = {GetPos = function() return vector_origin end}
  local actor = {GetNPC = function() return npc end}
  local tryStart = env.bgNPC.Conversation.TryStart

  check(not tryStart(actor) and searches == 0, 'zero chance skips the partner search')
  percent = 100
  check(not tryStart(actor) and searches == 1, 'full chance still requires a partner')
  disabled = true
  check(not tryStart(actor) and searches == 1, 'disabling conversations takes priority')
  disabled = false
  actor.conversation = {}
  check(not tryStart(actor) and searches == 1, 'busy actors cannot start another conversation')
end)

bgNPC.Test.Add('conversations.clip_timing', function(check)
  local tick, callback, delay
  local env = setmetatable({
    bgNPC = {
      Util = {Chance = function() return true end},
      States = {Register = function() end},
      cfg = {replics = {conv_test = {'Same text', 'Same text'}, conv_interrupt = {'Private conversation'}}},
      VoiceDuration = function(actor) return actor.clip_length end,
    },
    GetConVar = function() end,
    CurTime = function() return 0 end,
    IsValid = function(ent) return ent ~= nil end,
    hook = {Add = function() end},
    timer = {
      Create = function(_, _, _, fn) tick = fn end,
      Simple = function(time, fn) delay, callback = time, fn end,
    },
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/systems/dialogue/sv_conversation.lua')), env)()
  local system = env.bgNPC.Conversation

  local function Actor(length)
    return {
      clip_length = length,
      GetPos = function() return vector_origin end,
      GetNPC = function() end,
      IsAlive = function() return true end,
      HasState = function() return true end,
      HasTeam = function() return false end,
      IsSequenceFinished = function() return false end,
      StopWalk = function() end,
      SayReplic = function(self, id, index, seconds) self.spoken = {id, index, seconds} end,
      IsValidSequence = function() return true end,
      PlayStaticSequence = function(self, _, _, seconds) self.gesture_time = seconds end,
      RandomState = function(self) self.left = true end,
    }
  end

  local function Start(first, second)
    local conv = {
      script = {id = 'test', lines = {{1}, {2}}},
      cast = {first, second}, slots = {vector_origin, vector_origin}, phase = 'gather', line = 0,
    }
    first.conversation, second.conversation = conv, conv
    system.list[1] = conv
    tick()
    return conv
  end

  local finals = 0
  system.FINALS.test = function() finals = finals + 1 end
  for _, lengths in ipairs({{1.75, 2.25}, {1.75, 6.125}, {4.5, 6.125}}) do
    local first, second = Actor(lengths[1]), Actor(lengths[2])
    local conv = Start(first, second)
    conv.script.final = 'test'
    check(delay >= lengths[1] + 0.4 and delay <= lengths[1] + 1 and first.gesture_time == lengths[1] and first.spoken[3] == lengths[1] and not second.spoken,
      'the first clip finishes before the pause between speakers')
    local previous_finals = finals
    callback()
    check(delay == lengths[2] and second.gesture_time == delay and second.spoken[3] == delay and finals == previous_finals,
      'the second clip has its own duration despite identical text')
    callback()
    check(first.left and second.left and #system.list == 0 and finals == previous_finals + 1,
      'the final action runs after the final clip')
  end

  local male, female = Actor(6.125), Actor(1.75)
  local conv = Start(male, female)
  system.Interrupt(conv, {})
  check(conv.phase == 'talk' and not female.spoken, 'an interruption waits for the current line')
  callback()
  local reaction = male.spoken[1] == 'conv_interrupt' and male or female
  check(conv.phase == 'react' and reaction.spoken[1] == 'conv_interrupt' and delay == reaction.clip_length,
    'the interruption uses the length of its own clip')
  callback()
  check(male.left and female.left and #system.list == 0, 'the scene ends after the interruption')
end)

bgNPC.Test.Add('conversations.speech_deadline', function(check)
  local actor = {uid = 1}
  local api = {
    Actor = actor,
    Assert = bgNPC.Assert,
    cfg = {replics = {calm = {'hello'}}},
    VoiceDuration = function() return 7 end,
    Net = {Send = function() end}
  }
  local env = setmetatable({bgNPC = api, SERVER = true, CurTime = function() return 100 end}, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/actor/components/sh_speech.lua')), env)()
  actor:SayReplic('calm', 1)
  check(actor.speech_until == 107, 'long clips protect the speaker through playback')
  actor:SayReplic('calm', 1, 3)
  check(actor.speech_until == 103, 'explicit timing replaces the previous line')
  actor:Say('hello')
  check(actor.speech_until == 105, 'plain text also protects the speaker')
end)
