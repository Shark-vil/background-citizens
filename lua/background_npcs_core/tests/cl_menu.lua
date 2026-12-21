local Menu = bgNPC.Menu
local Parse = Menu.ParseWorkshop
bgNPC.Test.Add('menu.workshop_parse', function(check)
  local html = '<div id="sharedfile_42" class="x"><img class="workshopItemPreviewImage " src="https://a/b.jpg?x=1&amp;y=2">' .. 'SharedFileBindMouseHover( "sharedfile_42", true, {"id":"42","title":"Mod","description":"Text {x}"} );' .. '<a href="?appid=4000&amp;p=2">2</a><a href="?appid=4000&amp;p=11">11</a><a href="?numperpage=30">'
  local items, pages = Parse(html)
  check(#items == 1 and items[1].id == '42' and items[1].title == 'Mod' and items[1].description == 'Text {x}', 'item')
  check(items[1].image == 'https://a/b.jpg?x=1&y=2', 'image url unescaped')
  check(pages == 11, 'pages from the paging links')
end)

bgNPC.Test.Add('menu.hide_server_rows', function(check)
  local was = Menu.as_player
  Menu.as_player = true
  local probe = vgui.Create('DPanel')
  probe:SetVisible(false)
  local page = Menu.NewBuilder(probe)
  page:Section('server')
  page:Toggle('bgn_enable', 'server row')
  check(page.rows == 1 and page.visible == 0, 'a server row is hidden from a non-admin')
  check(page.pending_head ~= nil, 'a section without visible rows has no heading')
  page:Toggle('bgn_menu_dark', 'client row')
  check(page.visible == 1 and page.pending_head == nil, 'a client row is shown under its heading')
  probe:Remove()
  Menu.as_player = was
end)

bgNPC.Test.Add('menu.player_pages', function(check)
  local was = Menu.as_player
  Menu.as_player = true
  local pages = Menu.pages
  local crowd = tobool(pages.crowd.available())
  local server = pages.general.available()
  local arrest = pages.module_arrest.available()
  local wanted = pages.module_wanted.available()
  Menu.as_player = was

  check(not server and not arrest, 'server pages and module links are hidden from players')
  check(wanted, 'players can reach their own wanted settings')
  check(crowd == (not GetConVar('bgn_ghost_crowd'):GetBool()), 'show Crowd only for local ghosts')
end)

bgNPC.Test.Add('menu.wanted_tracking_distance', function(check)
  local probe = vgui.Create('DPanel')
  probe:SetVisible(false)
  local page = Menu.NewBuilder(probe)
  local cvar = 'bgn_spawn_radius_visibility'
  local row = page:Slider(cvar, 'tracking distance', 0, 2500, {
    decimals = 1,
    cvar_scale = 2
  })
  local displayed
  for _, child in ipairs(row.control:GetChildren()) do
    if child:GetName() == 'DTextEntry' then
      child:Think()
      displayed = tonumber(child:GetText())
    end
  end
  probe:Remove()
  check(displayed == math.Round(GetConVar(cvar):GetFloat() / 2, 1), 'show the effective wanted NPC tracking distance')
end)
