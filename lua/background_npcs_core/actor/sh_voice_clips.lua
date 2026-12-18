local ROOT = 'background_npcs/vo/'

function bgNPC.GetVoiceClip(language, line_id, index, female)
  local base = ROOT .. language .. '/' .. line_id .. '/' .. index
  if female and file.Exists('sound/' .. base .. '_f.ogg', 'GAME') then return base .. '_f.ogg' end
  if file.Exists('sound/' .. base .. '.ogg', 'GAME') then return base .. '.ogg' end
end

function bgNPC.GetLocalVoiceClip(path, bank)
  if bank ~= 'editor' and bank ~= 'qwen' and bank ~= 'xtts' then return end
  if path:sub(1, #ROOT) ~= ROOT then return end
  local relative = path:sub(#ROOT + 1)
  if not relative:EndsWith('.ogg') then return end
  if relative:match('^%a+/fear/[78]_?f?%.ogg$') then
    return relative:match('_f%.ogg$') and 'ambient/voices/f_scream1.wav' or 'ambient/voices/m_scream1.wav'
  end

  local replacement = 'bgn_local_voice/' .. bank .. '/' .. relative
  if file.Exists('sound/' .. replacement, 'GAME') then return replacement end
  if bank == 'editor' then
    replacement = 'bgn_local_voice/qwen/' .. relative
    if file.Exists('sound/' .. replacement, 'GAME') then return replacement end
  end
end
