local Menu = bgNPC.Menu

-- The chat command only opens this prompt. Cancel and Escape never contact the server.
function Menu.ConfirmLegacy()
  if IsValid(Menu.loader_dialog) then return end
  local s = Menu.Scale()
  Menu.loader_dialog = Menu.Dialog(600, function(card)
    card.Think = Menu.UpdateTheme
    local function Line(key, font, color, gap)
      local line = Menu.Paragraph(card, Menu.Text('#bgn.loader.' .. key), font, color)
      line:DockMargin(0, math.Round(gap * s), 0, 0)
    end

    Line('title', 'BGN.Menu.PageTitle', 'text', 0)
    Line('intro', 'BGN.Menu.Body', 'text', 10)
    Line('features', 'BGN.Menu.Section', 'warn', 16)
    Line('updates', 'BGN.Menu.Section', 'warn', 6)
    Line('fixes', 'BGN.Menu.Section', 'warn', 6)
    Line('restart', 'BGN.Menu.Body', 'text', 16)

    Menu.DialogButtons(card, {
      {Menu.Text('#bgn.menu.cancel'), 'secondary'},
      {Menu.Text('#bgn.loader.confirm'), 'danger', function()
        net.Start('bgn_loader_switch')
        net.SendToServer()
      end},
    })
  end, true)
end

net.Receive('bgn_loader_switch', Menu.ConfirmLegacy)

hook.Add('OnPauseMenuShow', 'BGN_LoaderDialog', function()
  if not IsValid(Menu.loader_dialog) then return end
  Menu.loader_dialog.Close()
  return false
end)
