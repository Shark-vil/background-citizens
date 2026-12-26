local Menu = bgNPC.Menu
local Parse = Menu.ParseWorkshop

bgNPC.Test.Add('menu.inline_fold', function(check)
  Menu.CreateFonts()
  local actors = Menu.pages.actors
  check(not actors.hidden and not actors.parent and actors.group == Menu.pages.crowd.group
    and actors.order > Menu.pages.crowd.order and actors.order < Menu.pages.behavior.order,
    'NPC types has its own sidebar entry after population')
  local scroll = vgui.Create('DScrollPanel')
  scroll:SetVisible(false)
  local page = Menu.NewBuilder(scroll)
  local builds = 0
  local function Build(body)
    builds = builds + 1
    body:Row('Detail')
  end
  local _, header = page:Fold('test.inline', 'Example', nil, Build)
  local toggle = {cvar = 'bgn_menu_dark', label = 'Theme'}
  local _, sibling = page:Fold('test.switch', 'Sibling', nil, Build, toggle)
  check(IsValid(sibling.control) and isfunction(sibling.control.OnMousePressed)
    and sibling.control.OnMousePressed ~= sibling.OnMousePressed, 'switch has its own input target')
  check(builds == 0 and sibling:GetParent() ~= header:GetParent(), 'closed fold defers its own rows')
  header:OnMousePressed(MOUSE_LEFT)
  check(builds == 1 and IsValid(sibling) and IsValid(header), 'opening preserves neighboring rows')
  check(not IsValid(header.control), 'plain folds need no separate disclosure button')
  header:OnMousePressed(MOUSE_LEFT)
  local search = Menu.NewBuilder(scroll, {query = 'detail', page_title = 'Test', results = {count = 0}})
  search:Fold('test.inline', 'Example', nil, Build)
  check(search.visible == 1 and builds == 2, 'search visits closed content')
  local open = page:Fold('test.inline', 'Example', nil, Build)
  check(not open and builds == 2, 'search leaves the fold closed')
  scroll:Remove()
end)

bgNPC.Test.Add('menu.wizard_paths', function(check)
  local function Path(advanced, admin, enabled, points)
    local ids = {}
    local route = points and {points = points}
    for _, step in ipairs(Menu.WizardSteps(advanced, admin, enabled, route)) do
      ids[#ids + 1] = step.id
    end
    return table.concat(ids, ' ')
  end

  check(Path(false, true, true, 20) == 'welcome density gameplay review', 'Quick skips healthy routes')
  check(Path(false, true, true, 0) == 'welcome density routes gameplay review', 'empty graph offers help')
  check(Path(false, false, true) == 'welcome density routes review', 'unknown map keeps help for players')
  check(Path(false, true, false, 0) == 'welcome review', 'disabled spawning shortens Quick')
  check(Path(true, false, true, 20) == 'welcome density routes performance voices interface review',
    'players retain personal options without server-only steps')
  check(Path(true, true, true, 20):find('technology wanted scenic vehicles', 1, true),
    'Advanced separates police responses from ambient street scenes')
end)

bgNPC.Test.Add('menu.update_video_prompt', function(check)
  local script = assert(CompileFile('background_npcs_core/ui/menu/cl_menu_update_video.lua'))
  local expected_url = 'https://youtu.be/_BTR0MRAtfE'
  for answer = 1, 3 do
    local callbacks, scheduled = {}, nil
    local commands = {}
    local saved, opened, buttons
    local wizard = {OnRemove = function(self) self.original_removed = true end}
    local menu = {wizard = wizard, Text = function(key) return key end, Paragraph = function() end}
    menu.DialogButtons = function(_, definitions) buttons = definitions end
    menu.Dialog = function(_, build, standalone)
      check(standalone, 'the prompt opens without the settings window')
      local card = {}
      card.Close = function() card.removed = true end
      build(card)
      return card
    end

    local world = setmetatable({
      bgNPC = {Menu = menu},
      IsValid = function(panel) return panel ~= nil and not panel.removed end,
      hook = {Add = function(event, _, callback) callbacks[event] = callback end},
      concommand = {Add = function(name, callback) commands[name] = callback end},
      timer = {Simple = function(_, callback) scheduled = callback end},
      util = {CRC = function(url)
        check(url == expected_url, 'persistence is keyed to the video')
        return 'video'
      end},
      cookie = {
        GetString = function(key) return saved and saved[key] end,
        Set = function(key, value) saved = {[key] = value} end,
      },
      gui = {OpenURL = function(url)
        check(saved ~= nil, 'the answer is recorded before opening YouTube')
        opened = url
      end},
    }, {__index = _G})

    setfenv(script, world)()
    callbacks.InitPostEntity()
    scheduled()
    check(buttons == nil, 'setup keeps focus')
    wizard:OnRemove()
    wizard.removed = true
    scheduled()
    check(wizard.original_removed and buttons ~= nil, 'the prompt opens after setup cleanup')
    if answer == 3 then
      check(callbacks.OnPauseMenuShow() == false, 'Escape dismisses the prompt')
    else
      buttons[answer][3]()
    end
    check(saved ~= nil, 'the answer is persisted')
    check(opened == (answer == 2 and expected_url or nil), 'only Watch video opens the requested link')

    buttons = nil
    menu.update_video_dialog = nil
    setfenv(script, world)()
    callbacks.InitPostEntity()
    scheduled()
    check(buttons == nil, 'the prompt stays dismissed on the next map')

    commands.bgn_update_video_reset()
    check(buttons == nil, 'reset leaves the prompt closed until map load')
    callbacks.InitPostEntity()
    scheduled()
    check(buttons ~= nil, 'the prompt returns after reset on the next map')
  end
end)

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
  local crowd = not pages.crowd.available or pages.crowd.available()
  local server = pages.behavior.available() or pages.actors.available()
  local arrest = pages.module_arrest.available()
  local wanted = pages.module_wanted.available()
  Menu.as_player = was

  check(not server and not arrest, 'server pages and module links are hidden from players')
  check(wanted, 'players can reach their own wanted settings')
  check(crowd and not pages.general.available, 'players can see status and crowd override guidance')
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

bgNPC.Test.Add('menu.actor_spawn_danger', function(check)
  local pages = {}
  local actors = {
    mixed = {spawn_danger = {group = 'patrol', radius = 'bgn_medic_danger_radius', duration = 3}},
    timed = {spawn_danger = {group = 'guards', radius = 30, duration = 'bgn_medic_danger_time'}},
    medic_variant = {inherit = 'medic'},
    opted_out = {spawn_danger = false, team = {'bandits'}},
    custom = {spawn_danger = 'patrol'},
    thief = {team = {'bandits'}},
    citizen = {},
  }
  local world = setmetatable({
    concommand = {Add = function() end},
    CreateClientConVar = function() end,
    bgNPC = {
      Menu = {AddPage = function(id, def) pages[id] = def end, Text = Menu.Text},
      Config = {GetActor = function(id) return id == 'medic_variant' and actors.medic or actors[id] end},
      cfg = {actors = actors, SetActor = function(_, id, data) actors[id] = data end},
      Util = {Lang = function(text) return text.default end},
      CVars = bgNPC.CVars,
    },
  }, {__index = _G})
  setfenv(assert(CompileFile('background_npcs_core/config/sh_main.lua')), world)()
  setfenv(assert(CompileFile('background_npcs_core/config/actors/sh_medic.lua')), world)()
  setfenv(assert(CompileFile('background_npcs_core/config/actors/sh_gangs.lua')), world)()
  setfenv(assert(CompileFile('background_npcs_core/systems/sh_spawn_danger.lua')), world)()
  setfenv(assert(CompileFile('background_npcs_core/ui/menu/cl_menu_pages.lua')), world)()

  local cards, rows = {}, {}
  local page = {Toggle = function() end, Choice = function() end, Link = function() end}
  function page:Fold(id, title, help, build, toggle)
    local actor = id:match('^actor%.(.+)$')
    if actor then
      check(toggle and toggle.cvar == 'bgn_npc_type_' .. actor, 'type switch belongs to its header')
    else
      check(not toggle, 'behavior folds only reveal settings')
    end
    self:Section(title)
    build(self)
    return true
  end
  function page:Section(title)
    rows = {}
    cards[title] = rows
  end
  function page:Slider(cvar) rows[cvar] = true end
  function page:Row(label, help, server) rows[label] = server and help end
  pages.actors.build(page)

  local fixed = '#bgn.menu.spawn_danger_fixed'
  check(cards.Medic.bgn_medic_danger_time and cards.Medic.bgn_medic_danger_radius and cards.Medic.bgn_medic_hopeless_chance,
    'the medic card has all three settings')
  check(cards.medic_variant.bgn_medic_danger_time and not cards.medic_variant.bgn_medic_hopeless_chance,
    'inherited danger settings are shared while the verdict belongs to the medic card')
  check(cards.mixed.bgn_medic_danger_radius and cards.mixed['#bgn.menu.spawn_danger_duration'],
    'a fixed duration and editable radius are independent')
  check(cards.timed.bgn_medic_danger_time and cards.timed['#bgn.menu.spawn_danger_radius'],
    'a fixed radius and editable duration are independent')
  for _, card in ipairs({'Black Raven', 'Red Wolf', 'thief'}) do
    check(cards[card].bgn_bandit_danger_time and cards[card].bgn_bandit_danger_radius,
      card .. ' uses the shared bandit sliders')
  end
  check(cards.custom[fixed], 'custom groups without settings retain fixed limits')
  check(not cards.opted_out[fixed] and not cards.citizen[fixed], 'actors outside a group have no restriction row')
  pages.behavior.build(page)
  check(not cards['#bgn.menu.section.medics'], 'Behavior no longer has the Medics card')
end)

bgNPC.Test.Add('menu.search_disclosure', function(check)
  Menu.CreateFonts()
  local probe = vgui.Create('DPanel')
  probe:SetVisible(false)
  local function Matches(id, query)
    local def = Menu.pages[id]
    local results = {count = 0}
    local page = Menu.NewBuilder(probe, {
      page_id = id, page_title = Menu.Text(def.title),
      query = Menu.Normalize(query), results = results,
    })
    page.skip_filtered = def.skip_filtered
    def.build(page)
    return results.count
  end

  check(Matches('faq', 'ФРИЗЫ') > 0 and Matches('faq', 'NPCs not spawning') > 0, 'both symptom languages find offline help')
  check(Matches('performance', 'bgn_logic_stagger') == (Menu.IsAdmin() and 1 or 0), 'collapsed timing respects permissions')
  check(Matches('performance', 'bgn_cl_field_view_optimization_range') == 1, 'local rendering remains searchable')
  probe:Remove()
end)
