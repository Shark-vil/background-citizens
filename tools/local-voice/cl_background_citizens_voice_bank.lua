local selected = CreateClientConVar('bgn_cl_local_voice_bank', 'qwen', true, true)

hook.Add('EntityEmitSound', 'BGN_LocalVoiceBank', function(data)
  if data.Channel ~= CHAN_VOICE or not bgNPC or not bgNPC.GetLocalVoiceClip then return end
  local path = bgNPC.GetLocalVoiceClip(data.SoundName, selected:GetString())
  if not path then return end
  data.SoundName = path
  data.Pitch = 100
  return true
end)
