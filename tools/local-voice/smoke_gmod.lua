hook.Add('InitPostEntity', 'BGN_SmokeLocalVoiceBank', function()
  timer.Simple(3, function()
    local original = 'background_npcs/vo/russian/calm/1_f.ogg'
    local replacement = 'bgn_local_voice/qwen/russian/calm/1_f.ogg'
    local result = {}
    local ok, err = pcall(function()
      local old = GetConVar('bgn_cl_local_voice_bank'):GetString()
      local choose = hook.GetTable().EntityEmitSound.BGN_LocalVoiceBank
      local observed
      hook.Add('EntityEmitSound', 'BGN_LocalVoiceBank', function(data)
        local changed = choose(data)
        if data.OriginalSoundName == original or data.SoundName == replacement then
          observed = { changed = changed, path = data.SoundName, pitch = data.Pitch }
        end
        return changed
      end)
      RunConsoleCommand('bgn_cl_local_voice_bank', 'qwen')
      local player = LocalPlayer()
      player:EmitSound(original, 70, 100, 1, CHAN_VOICE)
      RunConsoleCommand('bgn_cl_local_voice_bank', old)
      hook.Add('EntityEmitSound', 'BGN_LocalVoiceBank', choose)
      assert(observed and observed.changed and observed.path == replacement, 'Qwen redirection not observed')
      assert(observed.pitch == 96 + (player:EntIndex() * 7) % 5, 'wrong pitch')
      result = observed
    end)
    result.ok = ok
    result.error = err
    file.Write('bgn_local_voice_smoke.json', util.TableToJSON(result))
  end)
end)
