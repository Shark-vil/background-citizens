local Menu = bgNPC.Menu
local VIDEO_URL = 'https://youtu.be/_BTR0MRAtfE'
local ANSWER_KEY = 'bgn_update_video_answered_' .. util.CRC(VIDEO_URL)

local function SaveAnswer()
  cookie.Set(ANSWER_KEY, '1')
end

local function ShowUpdateVideo()
  if IsValid(Menu.update_video_dialog) or cookie.GetString(ANSWER_KEY) == '1' then return end

  local window = IsValid(Menu.wizard) and Menu.wizard or Menu.frame
  if IsValid(Menu.loader_dialog) then window = Menu.loader_dialog end
  if IsValid(window) then
    -- Wait for setup or settings to close before taking keyboard and mouse focus.
    local on_remove = window.OnRemove
    window.OnRemove = function(self)
      if on_remove then on_remove(self) end
      timer.Simple(0, ShowUpdateVideo)
    end
    return
  end

  Menu.update_video_dialog = Menu.Dialog(460, function(card)
    Menu.Paragraph(card, Menu.Text('#bgn.menu.update_video.title'), 'BGN.Menu.PageTitle')
    Menu.Paragraph(card, Menu.Text('#bgn.menu.update_video.prompt'), 'BGN.Menu.Body')
    Menu.DialogButtons(card, {
      {Menu.Text('#bgn.menu.update_video.decline'), 'secondary', SaveAnswer},
      {Menu.Text('#bgn.menu.update_video.watch'), 'primary', function()
        SaveAnswer()
        gui.OpenURL(VIDEO_URL)
      end},
    })
  end, true)
end

concommand.Add('bgn_update_video_reset', function()
  cookie.Set(ANSWER_KEY, '0')
end, nil, 'Clears the saved update video response so the prompt can appear on the next map load.')

hook.Add('InitPostEntity', 'BGN_UpdateVideo', function()
  -- The first-start wizard opens five seconds after map initialization.
  timer.Simple(6, ShowUpdateVideo)
end)

hook.Add('OnPauseMenuShow', 'BGN_UpdateVideo', function()
  local dialog = Menu.update_video_dialog
  if IsValid(Menu.loader_dialog) or not IsValid(dialog) then return end
  dialog.Close()
  SaveAnswer()
  return false
end)
