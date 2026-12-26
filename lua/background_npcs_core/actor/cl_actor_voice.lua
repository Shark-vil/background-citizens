--[[
	Voiced lines (cvar "bgn_cl_voices", this computer only). The server only says who speaks which line:
	SayReplic (text + voice) and Actor:Voice (voice only). Enabled in both actor modes; 0 mutes voices.
	Conversations use their own clips; individual events may supply a fallback sound. The clip is
		sound/background_npcs/vo/<language>/<line id>/<index>[_f].ogg
	in the language of the phrases (config/replics), index = the phrase's place in bgNPC.cfg.replics[line id],
	_f = the female take when there is one. Made by tools/voices/make_voices.py.
--]]
local cvar_voices = GetConVar('bgn_cl_voices')
local UPDATE_INTERVAL = 0.15
local OPEN_FADE_START, OPEN_RANGE = 600, 800
local BLOCKED_FADE_START, BLOCKED_RANGE = 48, 192
local RAY_OFFSET = 12
local UP = Vector(0, 0, 1)
local SIDE = Vector(1, 0, 0)
local active = bgNPC.ActiveConversationVoices or {}
bgNPC.ActiveConversationVoices = active -- keep ownership of playing clips until the reload hook stops them

-- The extra rays let speech carry through a partially open doorway. They still test direct paths.
local function ConversationVolume(ply, npc)
  local ear, mouth = ply:EyePos(), npc:EyePos()
  local direction = mouth - ear
  if direction:LengthSqr() >= OPEN_RANGE ^ 2 then return 0 end
  local vehicle = ply:GetVehicle()
  local ray = {
    mask = MASK_SOLID,
    filter = function(ent)
      return ent ~= npc and ent ~= vehicle and not (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot())
    end
  }
  local function IsClear(offset)
    ray.start = ear + offset
    ray.endpos = mouth + offset
    local hit = util.TraceLine(ray)
    return hit and not hit.Hit
  end

  local distance = direction:Length()
  local open_gain = 1 - math.Clamp((distance - OPEN_FADE_START) / (OPEN_RANGE - OPEN_FADE_START), 0, 1)
  if IsClear(vector_origin) then return open_gain end
  local side = direction:Cross(UP)
  if side:LengthSqr() == 0 then side = SIDE end
  local offset = side:GetNormalized() * RAY_OFFSET
  if IsClear(offset) or IsClear(-offset) then return open_gain * 0.45 end

  local blocked_gain = 1 - math.Clamp((distance - BLOCKED_FADE_START) / (BLOCKED_RANGE - BLOCKED_FADE_START), 0, 1)
  return blocked_gain * 0.12
end

local function StopConversationVoice(actor)
  local voice = active[actor]
  if not voice then return end
  active[actor] = nil
  if IsValid(voice.npc) then voice.npc:StopSound(voice.path) end
end

local function StopConversationVoices()
  for actor in pairs(active) do StopConversationVoice(actor) end
end

hook.Add('BGN_PostLoadScripts', 'BGN_ConversationVoices', StopConversationVoices)
hook.Add('PostCleanupMap', 'BGN_ConversationVoices', StopConversationVoices)

-- Update only running clips. A volume change on CHAN_VOICE keeps the current playback position.
timer.Create('BGN_ConversationVoices', UPDATE_INTERVAL, 0, function()
  if next(active) == nil then return end
  local ply = LocalPlayer()
  if not cvar_voices:GetBool() or not IsValid(ply) then return StopConversationVoices() end
  local now = CurTime()
  for actor, voice in pairs(active) do
    local npc = voice.npc
    if now >= voice.finish then
      active[actor] = nil
    elseif not IsValid(npc) or npc:IsDormant() or not actor:IsAlive() or actor:GetNPC() ~= npc then
      StopConversationVoice(actor)
    else
      local volume = ConversationVolume(ply, npc)
      if volume ~= voice.volume then
        npc:EmitSound(voice.path, voice.level, 100, volume, CHAN_VOICE, SND_CHANGE_VOL)
        voice.volume = volume
      end
    end
  end
end)

-- say_time is the server's line window for scripted conversations, across all client languages.
local function Emit(actor, path, say_time)
  local npc = actor:GetNPC()
  if not IsValid(npc) then return end
  StopConversationVoice(actor)
  -- police shout and use the radio: heard further than citizens talking
  local level = actor:HasTeam('police') and 85 or 70
  local volume = 1
  if say_time then
    local ply = LocalPlayer()
    if not IsValid(ply) or npc:IsDormant() then return end
    volume = ConversationVolume(ply, npc)
    if volume == 0 then return end

    -- Updates and cleanup must address the file actually playing, including a local bank replacement.
    local bank = GetConVar('bgn_cl_local_voice_bank')
    if bank then path = bgNPC.GetLocalVoiceClip(path, bank:GetString()) or path end
    active[actor] = {npc = npc, path = path, level = level, volume = volume, finish = CurTime() + say_time}
  end
  npc:EmitSound(path, level, 100, volume, CHAN_VOICE)
end

-- @return boolean a clip was found, including a conversation clip muted for this listener
local function Play(actor, line_id, index, say_time)
  if not line_id or not cvar_voices:GetBool() then return false end
  local lines = bgNPC.cfg.replics[line_id]
  if not lines or #lines == 0 then return false end
  index = index or math.random(#lines)
  local path = bgNPC.GetVoiceClip(bgNPC.cfg.replics_language, line_id, index, actor:GetGenderByModel() == 'female')
  if not path then return false end
  if line_id:sub(1, 5) == 'conv_' or line_id == 'police_interrupt' or line_id == 'gangster_interrupt' then
    Emit(actor, path, say_time)
  else
    Emit(actor, path)
  end
  return true
end

bgNPC.VoicePlay = Play -- the phrases with text (cl_actor_text_say.lua)
bgNPC.Net.Receive('bgn_actor_voice', function(_, actor_uid, voice_id, fallback)
  local actor = bgNPC.Actors.GetByUid(actor_uid)
  if not actor or Play(actor, voice_id) or not fallback or not cvar_voices:GetBool() then return end
  Emit(actor, fallback)
end)
