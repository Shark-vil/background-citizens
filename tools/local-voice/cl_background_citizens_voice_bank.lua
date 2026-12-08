local selected = CreateClientConVar('bgn_cl_local_voice_bank', 'qwen', true, false)

hook.Add('EntityEmitSound', 'BGN_LocalVoiceBank', function(data)
  local bank = selected:GetString()
  if bank ~= 'qwen' and bank ~= 'xtts' and bank ~= 'editor' then return end
  if data.Channel ~= CHAN_VOICE then return end
  local relative = data.SoundName:match('^background_npcs/vo/(.+%.ogg)$')
  if not relative then return end
  if relative:match('^%a+/fear/[78]_?f?%.ogg$') then
    data.SoundName = relative:match('_f%.ogg$') and 'ambient/voices/f_scream1.wav' or 'ambient/voices/m_scream1.wav'
    data.Pitch = 100
    return true
  end

  local path = 'bgn_local_voice/' .. bank .. '/' .. relative
  if bank == 'editor' and not file.Exists('sound/' .. path, 'GAME') then
    path = 'bgn_local_voice/qwen/' .. relative
  end
  if not file.Exists('sound/' .. path, 'GAME') then return end
  data.SoundName = path
  -- Keep pitch stable per speaker; dialogue clips can last up to 4% longer.
  if bank ~= 'xtts' and IsValid(data.Entity) then
    data.Pitch = 96 + (data.Entity:EntIndex() * 7) % 5
  end
  return true
end)
