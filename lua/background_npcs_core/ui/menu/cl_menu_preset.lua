local Menu = bgNPC.Menu
local CHANNEL = 'bgn_preset_update'
local revision = Menu.preset_revision or 0
local prompted
local dialog

local function DeclineKey(version)
  local server = util.CRC(game.GetIPAddress())
  return 'bgn_preset_declined_' .. LocalPlayer():SteamID64() .. '_' .. server .. '_' .. game.GetMap() .. '_' .. version
end

local function Request(version)
  if not Menu.IsAdmin() then return end
  net.Start(CHANNEL)
  net.WriteUInt(version, 32)
  net.SendToServer()
end

local function ShowUpdate()
  if not Menu.IsAdmin() or revision == 0 then return end
  local version = revision
  prompted = version
  if not Menu.IsOpen() then Menu.Open('tools') end

  dialog = Menu.Dialog(470, function(card)
    Menu.Paragraph(card, Menu.Text('#bgn.menu.preset.title'), 'BGN.Menu.Body')
    Menu.Paragraph(card, Menu.Text('#bgn.menu.preset.help'), 'BGN.Menu.Body')
    Menu.DialogButtons(card, {
      {Menu.Text('#bgn.menu.preset.decline'), 'secondary', function() cookie.Set(DeclineKey(version), '1') end},
      {Menu.Text('#bgn.menu.preset.accept'), 'primary', function() Request(version) end},
    })
  end)
end

function Menu.AddPresetUpdate(page)
  if not Menu.IsAdmin() or revision == 0 then return end
  page:Section('#bgn.menu.preset.title')
  page:Button('#bgn.menu.preset.title', ShowUpdate, {
    admin = true,
    text = '#bgn.menu.preset.accept',
    help = '#bgn.menu.preset.help',
  })
end

net.Receive(CHANNEL, function()
  if not Menu.IsAdmin() then return end
  local previous = revision
  revision = net.ReadUInt(32)
  Menu.preset_revision = revision
  local result = net.ReadUInt(2)
  if revision == 0 and IsValid(dialog) then dialog.Close() end
  if result ~= 0 then
    local phrase = result == 1 and '#bgn.menu.preset.success' or '#bgn.menu.preset.failure'
    bgNPC.Util.Notify(nil, Menu.Text(phrase), result == 1 and NOTIFY_GENERIC or NOTIFY_ERROR, 10)
  end

  if revision ~= previous and Menu.IsOpen() and Menu.page_id == 'tools' then
    Menu.ShowPage('tools')
  end

  if revision == 0 or prompted == revision then return end
  if cookie.GetString(DeclineKey(revision)) ~= '1' then ShowUpdate() end
end)
