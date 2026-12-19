local function VorbisDuration(sound)
  local rate
  local size = sound:Size()
  while sound:Tell() + 27 <= size do
    if sound:Read(5) ~= 'OggS\0' then return end
    local flags, samples, high = sound:ReadByte(), sound:ReadULong(), sound:ReadULong()
    sound:Skip(12) -- stream serial, page number and checksum
    local segments = sound:ReadByte()
    if sound:Tell() + segments > size then return end
    local body = 0
    for i = 1, segments do body = body + sound:ReadByte() end
    local next_page = sound:Tell() + body
    if next_page > size then return end

    -- shortcut: the bank uses one Vorbis stream per file, extend when supporting chained OGGs.
    if not rate then
      if body < 16 or sound:Read(7) ~= '\1vorbis' then return end
      sound:Skip(5) -- Vorbis version and channel count
      rate = sound:ReadULong()
      if rate == 0 then return end
    end
    if bit.band(flags, 4) ~= 0 and next_page == size and high == 0 and samples > 0 then
      return samples / rate -- the last page's granule position is the total PCM sample count
    end
    sound:Seek(next_page)
  end
end

function bgNPC.VoiceDuration(actor, line_id, index)
  local forced = GetConVar('bgn_module_replics_language'):GetString()
  local female = actor:GetGenderByModel() == 'female'
  local measured = {}
  local function Measure(language, bank)
    if forced ~= 'auto' then language = forced end
    if language ~= 'russian' then language = 'english' end
    local path = bgNPC.GetVoiceClip(language, line_id, index, female)
    if not path then return 0 end
    path = bgNPC.GetLocalVoiceClip(path, bank) or path
    if measured[path] == nil then
      if path:EndsWith('.ogg') then
        local sound = file.Open('sound/' .. path, 'rb', 'GAME')
        measured[path] = sound and VorbisDuration(sound) or 0
        if sound then sound:Close() end
      else
        measured[path] = SoundDuration(path)
      end
    end
    return measured[path]
  end

  local duration = 0
  local players = player.GetHumans()
  for _, ply in ipairs(players) do
    duration = math.max(duration, Measure(ply:GetInfo('bgn_cl_replics_language'), ply:GetInfo('bgn_cl_local_voice_bank')))
  end
  if #players == 0 then return Measure('english') end
  return duration
end
