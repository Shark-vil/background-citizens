local Menu = bgNPC.Menu
local CHANNEL = 'bgn_preset_components'
local token = Menu.preset_token or 0
local components = Menu.preset_components or {}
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
  if not Menu.IsAdmin() or token == 0 then return end
  local version = token
  prompted = version
  if not Menu.IsOpen() then Menu.Open('navigation') end

  dialog = Menu.Dialog(470, function(card)
    Menu.Paragraph(card, Menu.Text('#bgn.menu.preset.title'), 'BGN.Menu.Body')
    for _, component in ipairs(components) do
      local label = Menu.Text('#bgn.menu.preset.' .. component.key)
      Menu.Paragraph(card, string.format('%s   %d → %d', label, component.old, component.new), 'BGN.Menu.Body')
      if component.key == 'nodes' then
        Menu.Paragraph(card, Menu.Text('#bgn.menu.preset.graph_warning'), 'BGN.Menu.Body')
      end
    end
    Menu.Paragraph(card, Menu.Text('#bgn.menu.preset.help'), 'BGN.Menu.Body')
    Menu.DialogButtons(card, {
      {Menu.Text('#bgn.menu.preset.decline'), 'secondary', function() cookie.Set(DeclineKey(version), '1') end},
      {Menu.Text('#bgn.menu.preset.accept'), 'primary', function() Request(version) end},
    })
  end)
end

function Menu.AddPresetUpdate(page)
  if not Menu.IsAdmin() or token == 0 then return end
  page:Section('#bgn.menu.preset.title')
  page:Button('#bgn.menu.preset.title', ShowUpdate, {
    admin = true,
    text = '#bgn.menu.preset.accept',
    help = '#bgn.menu.preset.help',
  })
end

net.Receive(CHANNEL, function()
  if not Menu.IsAdmin() then return end
  local previous = token
  token = net.ReadUInt(32)
  Menu.preset_token = token
  local result = net.ReadUInt(2)
  components = {}
  for i = 1, net.ReadUInt(8) do
    components[i] = {key = net.ReadString(), old = net.ReadUInt(32), new = net.ReadUInt(32)}
  end
  Menu.preset_components = components
  if token ~= previous and IsValid(dialog) then dialog.Close() end
  if result ~= 0 then
    local phrase = result == 1 and '#bgn.menu.preset.success' or '#bgn.menu.preset.failure'
    bgNPC.Util.Notify(nil, Menu.Text(phrase), result == 1 and NOTIFY_GENERIC or NOTIFY_ERROR, 10)
  end

  if token ~= previous and Menu.IsOpen() and Menu.page_id == 'navigation' then
    Menu.ShowPage('navigation')
  end

  if token == 0 or prompted == token then return end
  if cookie.GetString(DeclineKey(token)) ~= '1' then ShowUpdate() end
end)
