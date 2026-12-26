--[[
	Step by step setup of the most important settings: a title, a short text, an optional clip and the controls.
	Opens on first start (Quick recommended), console "bgn_wizard", Overview or Personal settings.

	Clips are frame atlases (GMod can't play video): materials/background_npcs/wizard/<clip>.jpg, 2048x2048,
	CLIP_COLS x CLIP_ROWS frames of FRAME_W x FRAME_H, made by tools/make_wizard_clips.py.
	A step with "labels" shows the first label over the first half of the frames, the second over the rest.
--]]
local Menu = bgNPC.Menu
local C = Menu.colors
local ICONS = 'background_npcs/vgui/menu/'
local ATLAS, FRAME_W, FRAME_H, CLIP_COLS = 2048, 384, 216, 5
local CLIP_FPS = 10
CreateClientConVar('bgn_mode', 'classic', true, false, 'Background NPCs: set to classic by the bgn_classic command')
local cvar_chosen = CreateClientConVar('bgn_mode_chosen', '0', true, false, 'Background NPCs: the first-start setup was shown (1) or not (0)')
-- Workshop card: what it is, Subscribe (all the ids at once). Clicking the card opens the first item's page.
local function SubscribeCard(page, key, ids, required)
  page:Custom(function(panel)
    local s = Menu.Scale()
    local pad = math.Round(14 * s)
    panel:DockMargin(0, math.Round(8 * s), 0, 0)
    local function AllSubscribed()
      for _, id in ipairs(ids) do
        if not steamworks.IsSubscribed(id) then return false end
      end
      return true
    end

    local button = Menu.Button(panel, '', 'primary', function() end)
    surface.SetFont('BGN.Menu.Value')
    local widest = math.max(surface.GetTextSize(Menu.Text('#bgn.menu.works.subscribed')), surface.GetTextSize(Menu.Text('#bgn.menu.works.subscribe')))
    button:SetWide(widest + math.Round(40 * s))
    local function Refresh()
      local done = AllSubscribed()
      button.text = Menu.Text(done and '#bgn.menu.works.subscribed' or '#bgn.menu.works.subscribe')
      button.style = done and 'secondary' or 'primary'
      button:SetEnabled(not done)
    end

    Refresh()
    button.DoClick = function()
      Menu.Sound('click')
      for _, id in ipairs(ids) do
        steamworks.Subscribe(id)
      end

      steamworks.ApplyAddons()
      Refresh()
    end

    local base = '#bgn.wizard.vehicles.' .. key
    local tag = Menu.Text(required and '#bgn.wizard.vehicles.required' or '#bgn.wizard.vehicles.optional')
    local title = Menu.Text(base) .. ' (' .. tag .. ')'
    local description = Menu.Text(base .. '.desc')
    local gap = math.Round(4 * s)
    panel.PerformLayout = function(self, w)
      local width = w - pad * 2
      local y = pad + #Menu.Wrap(title, 'BGN.Menu.Body', width) * Menu.FontHeight('BGN.Menu.Body') + gap
      y = y + #Menu.Wrap(description, 'BGN.Menu.Small', width) * Menu.FontHeight('BGN.Menu.Small') + pad
      button:SetPos(pad, y)
      local want = y + button:GetTall() + pad
      if self:GetTall() ~= want then
        self:SetTall(want)
        Menu.ContentChanged()
      end
    end

    panel.Paint = function(_, w, h)
      local r = math.Round(8 * s)
      draw.RoundedBox(r, 0, 0, w, h, required and button:IsEnabled() and C.warn or C.border)
      draw.RoundedBox(r, 1, 1, w - 2, h - 2, C.surface)
      local y = pad
      for _, line in ipairs(Menu.Wrap(title, 'BGN.Menu.Body', w - pad * 2)) do
        draw.SimpleText(line, 'BGN.Menu.Body', pad, y, C.text)
        y = y + Menu.FontHeight('BGN.Menu.Body')
      end
      y = y + gap
      for _, line in ipairs(Menu.Wrap(description, 'BGN.Menu.Small', w - pad * 2)) do
        draw.SimpleText(line, 'BGN.Menu.Small', pad, y, C.muted)
        y = y + Menu.FontHeight('BGN.Menu.Small')
      end
    end

    panel.OnMousePressed = function(_, code) if code == MOUSE_LEFT then gui.OpenURL('https://steamcommunity.com/sharedfiles/filedetails/?id=' .. ids[1]) end end
    panel:SetCursor('hand')
  end)
end

local function Enabled(name)
  return GetConVar(name):GetBool()
end

local function Status()
  return Menu.Text(Enabled('bgn_enable') and '#bgn.menu.active' or '#bgn.menu.inactive')
end

-- Suspend setup while editing a full page. Open the menu before targeting a fold
-- so links from first start work even without an underlying settings window.
local function Details(page, id, topic)
  local label = topic and '#bgn.menu.faq.' .. topic or Menu.pages[id].title
  page:Button(label, function()
    local wizard = Menu.wizard
    Menu.resumeWizard = wizard.Rebuild
    wizard:Remove()
    Menu.Open(id)
    if topic then Menu.ShowPage('faq', {fold = 'faq.' .. topic}) end
  end, {text = '#bgn.menu.open_page'})
end

local function Welcome(page, frame)
  page:Choice('setup', '#bgn.wizard.path', {
    {'quick', '#bgn.wizard.quick'}, {'advanced', '#bgn.wizard.advanced'}
  }, {
    server = false,
    get = function() return frame.advanced and 'advanced' or 'quick' end,
    select = function(value) Menu.OpenWizard(value == 'advanced') end
  })
  if Menu.IsAdmin() then
    page:Section(game.SinglePlayer() and '#bgn.wizard.game' or '#bgn.menu.section.server', '#bgn.menu.enable_hint')
    page:Toggle('bgn_enable', '#bgn.settings.general.mod_enable')
  else
    page:Row(Status())
    page:Note('#bgn.menu.admin_hint')
  end
end

local function Population(page, frame)
  local locked = Enabled('bgn_ghost_crowd')
  if Menu.IsAdmin() then
    page:Note('#bgn.menu.crowd_density.help', 'warn')
  elseif not locked then
    page:Note('#bgn.menu.density_local')
  end
  Menu.DensityChoice(page, true)
  if frame.advanced and Menu.IsAdmin() then
    Details(page, 'actors')
    page:Toggle('bgn_ghost_crowd', '#bgn.wizard.ghosts.c1')
  end
  if frame.advanced or not Menu.IsAdmin() or not frame.classic or locked then
    if Menu.IsAdmin() and not game.SinglePlayer() then page:Section('#bgn.menu.section.client') end
    page:Toggle('bgn_cl_ghost_crowd', '#bgn.wizard.ghosts.c2', {server = false, locked = locked})
    if locked then page:Note('#bgn.menu.by_server', 'warn') end
  end
end

local function RouteName(provider)
  if provider == 'custom' then return Menu.Text('#bgn.menu.nav_custom') end
  if provider == 'navmesh' then return 'NavMesh' end
  if provider == 'nodegraph' then return 'Nodegraph' end
  return provider
end

local function RouteSummary(route)
  if not route then return Menu.Text('#bgn.wizard.unknown') end
  return string.format(Menu.Text('#bgn.wizard.points'), game.GetMap(), RouteName(route.provider), route.points)
end

local function Routes(page, frame)
  local route = frame.route
  page:Note(RouteSummary(route), 'text')
  if route then
    local networks = {}
    if route.navmesh then networks[#networks + 1] = 'NavMesh' end
    if route.nodegraph then networks[#networks + 1] = 'Nodegraph' end
    if #networks > 0 then page:Note(Menu.Text('#bgn.wizard.networks') .. ' ' .. table.concat(networks, ', ')) end
    if route.points == 0 then page:Note('#bgn.wizard.empty', 'warn') end
  end
  if Menu.IsAdmin() then
    if frame.advanced and route then
      local selected = GetConVar('bgn_nav_provider'):GetString()
      if selected ~= 'auto' and selected ~= route.provider then
        page:Note(Menu.Text('#bgn.wizard.fallback') .. ' ' .. RouteName(selected), 'warn')
      end
      Menu.RouteChoice(page, route)
    elseif route and route.points == 0 and (route.navmesh or route.nodegraph) and GetConVar('bgn_nav_provider'):GetString() ~= 'auto' then
      page:Button('#bgn.menu.nav_provider', function()
        RunConsoleCommand('bgn_nav_provider', 'auto')
      end, {text = '#bgn.wizard.use_auto', admin = true})
    end
    if route and route.runtime then
      page:Toggle('bgn_dynamic_nodes', '#bgn.settings.generation.dynamic_nodes')
      page:Note('#bgn.wizard.runtime')
    end
  else
    page:Note('#bgn.menu.faq.admin')
  end
  Details(page, 'faq', 'routes')
end

local function Gameplay(page, frame)
  Menu.BehaviorModes(page)
  if frame.advanced then
    page:Toggle('bgn_react_to_lethal_weapon', '#bgn.settings.extension.react_to_lethal_weapon')
    page:Toggle('bgn_pick_up_weapons', '#bgn.menu.pick_up_weapons')
    Details(page, 'behavior')
  end
end

local function Police(page)
  page:Toggle('bgn_enable_wanted_mode', '#bgn.wizard.wanted.c1')
  page:Toggle('bgn_arrest_mode', '#bgn.wizard.wanted.c2')
  Details(page, 'module_wanted')
  Details(page, 'module_arrest')
end

local function StreetScenes(page)
  page:Toggle('bgn_scenic', '#bgn.wizard.scenic.c1')
  Details(page, 'module_scenic')
end

local function Integrations(page)
  for _, module in ipairs(Menu.integrations) do
    local detected = module.detect()
    page:Toggle(module.cvar, module.label, {
      badge = detected and '#bgn.menu.detected' or '#bgn.menu.missing',
      locked = not detected and game.SinglePlayer() and not Enabled(module.cvar)
    })
  end
  page:Note('#bgn.menu.faq.guns.help')
  Details(page, 'faq', 'play')
  if not istable(DecentVehicleDestination) then
    SubscribeCard(page, 'dv', {'1587455087'}, true)
    SubscribeCard(page, 'pack', {'771487490', '1737050476', '2512607394'})
  end
end

local function Performance(page)
  page:Section('#bgn.menu.section.client')
  page:Toggle('bgn_cl_field_view_optimization', '#bgn.settings.optimization.cl_field_view_optimization')
  if Menu.IsAdmin() then
    page:Section('#bgn.menu.section.server', '#bgn.menu.walk_quota.help')
    page:Toggle('bgn_walk_quota', '#bgn.menu.walk_quota')
    Details(page, 'performance')
  end
  Details(page, 'faq', 'speed')
end

local function Behavior()
  if bgNPC.Modes.IsPeaceful() then return '#bgn.settings.general.peaceful_mode' end
  if bgNPC.Modes.IsFriend() then return '#bgn.settings.general.bgn_friend_mode' end
  if bgNPC.Modes.IsAggressive() then return '#bgn.settings.general.bgn_agressive_mode' end
  return '#bgn.wizard.normal'
end

-- Read synchronized values, never the last button pressed. A switch does not
-- establish that an external addon is present or a map has vehicle routes.
local function Summary(route)
  local lines = {Status()}
  local function Add(label, value)
    lines[#lines + 1] = Menu.Text(label) .. ' — ' .. tostring(value)
  end
  local preset = Menu.CurrentDensity()
  local server = Enabled('bgn_ghost_crowd')
  if Menu.IsAdmin() or not server then
    local density = preset == '' and '#bgn.menu.custom' or '#bgn.wizard.density.' .. preset
    Add(Menu.IsAdmin() and '#bgn.menu.crowd_density' or '#bgn.wizard.personal', Menu.Text(density))
  end
  Add('#bgn.menu.population_scale', GetConVar('bgn_max_npc'):GetInt())
  local limit = server and 'bgn_ghost_crowd_max' or 'bgn_cl_ghost_crowd_max'
  local ghosts = server or Enabled('bgn_cl_ghost_crowd')
  local cap = ghosts and GetConVar(limit):GetInt() or Menu.Text('#bgn.wizard.off')
  Add(server and '#bgn.menu.ghost_crowd_server_max' or '#bgn.menu.ghost_crowd_max', cap)
  Add('#bgn.menu.page.behavior', Menu.Text(Behavior()))
  local body = GetConVar('bgn_actor_body'):GetString()
  local brain = GetConVar('bgn_brain'):GetString()
  local body_name = body == 'nextbot' and 'NextBot' or string.upper(body)
  local brain_name = brain == 'auto' and Menu.Text('#bgn.menu.auto') or string.upper(brain)
  Add('#bgn.menu.body', body_name .. ' / ' .. brain_name)
  local features, missing = {}, {}
  local function Feature(name, label)
    if Enabled(name) then features[#features + 1] = Menu.Text(label) end
  end
  Feature('bgn_enable_wanted_mode', '#bgn.menu.page.wanted')
  Feature('bgn_arrest_mode', '#bgn.menu.page.arrest')
  Feature('bgn_scenic', '#bgn.wizard.scenic')
  for _, module in ipairs(Menu.integrations) do
    if Enabled(module.cvar) then
      features[#features + 1] = Menu.Text(module.label)
      if not module.detect() then missing[#missing + 1] = Menu.Text(module.label) end
    end
  end
  Add('#bgn.wizard.switches', #features > 0 and table.concat(features, ', ') or '—')
  if #missing > 0 then Add('#bgn.menu.missing', table.concat(missing, ', ')) end
  local function Switch(label, name)
    Add(label, Menu.Text(Enabled(name) and '#bgn.wizard.on' or '#bgn.wizard.off'))
  end
  Switch('#bgn.menu.walk_quota', 'bgn_walk_quota')
  Switch('#bgn.settings.optimization.cl_field_view_optimization', 'bgn_cl_field_view_optimization')
  lines[#lines + 1] = RouteSummary(route)
  return table.concat(lines, '\n')
end

local function Review(page, frame)
  frame.summary = Summary(frame.route)
  Menu.Paragraph(page.scroll, frame.summary, 'BGN.Menu.Body'):DockMargin(0, 0, 0, math.Round(16 * Menu.Scale()))
  Details(page, 'general')
  Details(page, 'faq')
end

local STEPS = {
  {id = 'welcome', build = Welcome},
  {id = 'density', clip = 'density', build = Population},
  {id = 'routes', build = Routes},
  {id = 'gameplay', admin = true, build = Gameplay},
  {
    id = 'technology', admin = true, advanced = true, clip = 'body',
    build = function(page)
      page:Choice('bgn_actor_body', '#bgn.menu.body', {{'npc', 'NPC'}, {'nextbot', 'NextBot'}})
      page:Choice('bgn_brain', '#bgn.menu.brain', {{'auto', '#bgn.menu.auto'}, {'fsm', 'FSM'}, {'goap', 'GOAP'}})
      Details(page, 'behavior')
    end
  },
  {id = 'wanted', admin = true, advanced = true, clip = 'wanted', build = Police},
  {id = 'scenic', admin = true, advanced = true, clip = 'scenic', build = StreetScenes},
  {id = 'vehicles', admin = true, advanced = true, clip = 'vehicles', build = Integrations},
  {id = 'performance', advanced = true, build = Performance},
  {
    id = 'voices', advanced = true, clip = 'voices',
    build = function(page)
      if Menu.IsAdmin() then page:Section('#bgn.menu.section.server', '#bgn.menu.replics_language.help') end
      Menu.AudioSettings(page)
    end
  },
  {id = 'interface', advanced = true, build = function(page) Menu.InterfaceSettings(page) end},
  {id = 'review', build = Review},
}

-- The path changes visibility only. Classic is a local preset hint, not a server lock.
function Menu.WizardSteps(advanced, admin, enabled, route)
  local steps = {}
  for _, step in ipairs(STEPS) do
    local include = (advanced or not step.advanced) and (admin or not step.admin)
    if step.id == 'routes' and not advanced and route and route.points > 0 then include = false end
    if not enabled and not advanced then
      include = step.id == 'welcome' or step.id == 'review'
    end
    if include then steps[#steps + 1] = step end
  end
  return steps
end

-- Clip widget
-- ---------------------------------------------------------------------------
-- Plays the frames of an atlas in a loop. A missing atlas draws a plain placeholder.
-- @param step table the STEPS entry
function Menu.Clip(parent, step)
  local s = Menu.Scale()
  local panel = parent:Add('DPanel')
  local mat = Material('background_npcs/wizard/' .. step.clip .. '.jpg', 'smooth')
  local started = RealTime()
  local frames = step.frames or 45
  local labels = step.labels
  if not labels and step.clip ~= 'voices' and step.clip ~= 'wanted' then
    local prefix = '#bgn.wizard.' .. step.clip
    labels = {prefix .. '.l1', prefix .. '.l2'}
  end
  if labels then
    local example = Menu.Text('#bgn.wizard.example')
    labels = {string.format(example, Menu.Text(labels[1])), string.format(example, Menu.Text(labels[2]))}
  end
  panel.Paint = function(self, w, h)
    local r = math.Round(8 * s)
    draw.RoundedBox(r, 0, 0, w, h, C.border)
    draw.RoundedBox(r, 1, 1, w - 2, h - 2, C.sidebar)
    if mat:IsError() then
      draw.SimpleText(step.clip, 'BGN.Menu.Body', w / 2, h / 2, C.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
      return
    end

    local frame = math.floor((RealTime() - started) * CLIP_FPS) % frames
    local col, row = frame % CLIP_COLS, math.floor(frame / CLIP_COLS)
    local u0, v0 = col * FRAME_W / ATLAS, row * FRAME_H / ATLAS
    -- inset by half a texel so the neighbouring frame does not bleed in
    local e = 0.5 / ATLAS
    surface.SetMaterial(mat)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRectUV(1, 1, w - 2, h - 2, u0 + e, v0 + e, u0 + FRAME_W / ATLAS - e, v0 + FRAME_H / ATLAS - e)
    if labels then
      local text = labels[frame < frames / 2 and 1 or 2]
      surface.SetFont('BGN.Menu.Value')
      local tw, th = surface.GetTextSize(text)
      local pad = math.Round(10 * s)
      draw.RoundedBox(math.Round(6 * s), pad, pad, tw + pad * 2, th + pad, Color(0, 0, 0, 170))
      draw.SimpleText(text, 'BGN.Menu.Value', pad * 2, pad + (th + pad) / 2, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
  end
  return panel
end

-- ---------------------------------------------------------------------------
-- Window
-- ---------------------------------------------------------------------------
function Menu.CloseWizard()
  local frame = Menu.wizard
  if not IsValid(frame) or frame.closing then return end
  frame.closing = true
  Menu.Sound('close')
  frame:AlphaTo(0, 0.1, 0, function() if IsValid(frame) then frame:Remove() end end)
end

-- Restore by stable ID when a menu link, language change or permission update rebuilds setup.
function Menu.OpenWizard(advanced, resume)
  Menu.resumeWizard = nil
  if IsValid(Menu.wizard) then Menu.wizard:Remove() end
  Menu.CreateFonts()
  Menu.ApplyTheme(true)
  local admin = Menu.IsAdmin()
  local enabled = Enabled('bgn_enable')
  local snapshot = GetGlobalString('bgn_route_status', '')
  local route = snapshot ~= '' and util.JSONToTable(snapshot) or nil
  local steps = Menu.WizardSteps(advanced, admin, enabled, route)
  local s = Menu.Scale()
  local R = math.Round
  local W = math.min(R(1100 * s), ScrW() - 32)
  local pad, gap = R(28 * s), R(24 * s)
  local left_w = math.min(R(460 * s), R(W * 0.45))
  local clip_h = R(left_w * FRAME_H / FRAME_W)
  local radius = R(10 * s)
  local index = 1
  local top = pad + Menu.FontHeight('BGN.Menu.PageTitle') + R(32 * s)
  local H = math.min(R(640 * s), ScrH() - 32)
  local frame = vgui.Create('EditablePanel')
  Menu.wizard = frame
  frame:SetSize(W, H)
  frame:Center()
  frame:MakePopup()
  frame:SetAlpha(0)
  frame:AlphaTo(255, 0.15)
  Menu.Sound('open')
  frame.OnRemove = function() if Menu.wizard == frame then Menu.wizard = nil end end
  local title_text = ''
  frame.advanced = advanced
  frame.classic = GetConVar('bgn_mode'):GetString() == 'classic'
  frame.route = route
  local ghosts = Enabled('bgn_ghost_crowd')
  local speech = GetConVar('bgn_module_replics_language'):GetString()
  local next_check = 0
  frame.Think = function(self)
    Menu.UpdateTheme()
    if self.closing then return end
    if RealTime() >= next_check then
      next_check = RealTime() + 0.3
      local current = GetGlobalString('bgn_route_status', '')
      if snapshot ~= current then
        snapshot = current
        route = snapshot ~= '' and util.JSONToTable(snapshot) or nil
        self.route = route
        if self.step == 'routes' then self.Show(index) end
      end
      if admin ~= Menu.IsAdmin() or enabled ~= Enabled('bgn_enable') then
        self:Rebuild()
        return
      end
      if ghosts ~= Enabled('bgn_ghost_crowd') or speech ~= GetConVar('bgn_module_replics_language'):GetString() then
        ghosts = Enabled('bgn_ghost_crowd')
        speech = GetConVar('bgn_module_replics_language'):GetString()
        if self.step == 'density' or self.step == 'voices' then self.Show(index) end
      end
      if self.step == 'review' and self.summary ~= Summary(route) then self.Show(index) end
    end
    if self.relayout and IsValid(self.content) then
      self.relayout = false
      self.content:InvalidateLayout()
    end
  end

  frame.Paint = function(self, w, h)
    DisableClipping(true)
    for i = 1, 4 do
      draw.RoundedBox(radius + i * 2, -i * 2, -i * 2 + 4, w + i * 4, h + i * 4, Menu.Fade(C.shadow, 0.35 / i))
    end

    DisableClipping(false)
    draw.RoundedBox(radius, 0, 0, w, h, C.bg)
    draw.SimpleText(title_text, 'BGN.Menu.PageTitle', pad, pad, C.text)
    -- progress: one dot per step
    local dot, dx = R(8 * s), pad
    for i = 1, #steps do
      local on = i <= index
      draw.RoundedBox(dot / 2, dx, pad + Menu.FontHeight('BGN.Menu.PageTitle') + R(10 * s), i == index and dot * 3 or dot, dot, on and C.accent or C.track)
      dx = dx + (i == index and dot * 3 or dot) + R(6 * s)
    end

    draw.SimpleText(string.format(Menu.Text('#bgn.wizard.step'), index, #steps), 'BGN.Menu.Small', dx + R(8 * s), pad + Menu.FontHeight('BGN.Menu.PageTitle') + R(8 * s), C.muted)
  end

  -- Both columns scroll independently so zoom cannot push text into the footer.
  local column_h = H - top - pad - R(54 * s)
  local info = frame:Add('DScrollPanel')
  info:SetPos(pad, top)
  info:SetSize(left_w, column_h)
  Menu.StyleScrollBar(info, s)
  local content = frame:Add('DScrollPanel')
  frame.content = content
  content:SetPos(pad + left_w + gap, top)
  content:SetSize(W - pad * 2 - left_w - gap, column_h)
  Menu.StyleScrollBar(content, s)
  local back, next_btn, skip
  local function Show(i)
    index = i
    local step = steps[i]
    title_text = Menu.Text('#bgn.wizard.' .. step.id)
    info:Clear()
    info:GetVBar():SetScroll(0)
    frame.step = step.id
    -- Capture values only: a detail page may outlive the removed wizard panel.
    frame.Rebuild = function() Menu.OpenWizard(advanced, step.id) end
    local description = '#bgn.wizard.' .. step.id .. '.desc'
    if step.id == 'welcome' and not admin then description = '#bgn.wizard.player' end
    if step.id == 'density' and not admin then description = '#bgn.menu.ghost_hint' end
    if step.id == 'performance' and not admin then description = '#bgn.wizard.render' end
    Menu.Paragraph(info, Menu.Text(description), 'BGN.Menu.Body')
    if step.id == 'welcome' then
      Menu.Paragraph(info, Menu.Text('#bgn.wizard.immediate'), 'BGN.Menu.Body', 'warn'):DockMargin(0, R(16 * s), 0, 0)
      if frame.classic and frame.advanced and admin then
        Menu.Paragraph(info, Menu.Text('#bgn.wizard.classic'), 'BGN.Menu.Small', 'muted'):DockMargin(0, R(16 * s), 0, 0)
      end
    end
    if step.id == 'technology' then
      Menu.Paragraph(info, Menu.Text('#bgn.wizard.ai'), 'BGN.Menu.Small', 'muted'):DockMargin(0, R(12 * s), 0, 0)
    end
    if step.clip then
      local clip = Menu.Clip(info, step)
      clip:Dock(TOP)
      clip:SetTall(clip_h)
      clip:DockMargin(0, R(16 * s), 0, 0)
    end
    content:GetVBar():SetScroll(0)
    content:Clear()
    local canvas = content:GetCanvas()
    canvas:SetAlpha(0)
    canvas:AlphaTo(255, 0.15)
    local page = Menu.NewBuilder(content)
    page.stack, page.nohelp = true, true
    if not game.SinglePlayer() and (step.admin or (admin and (step.id == 'density' or step.id == 'routes'))) then
      page:Section('#bgn.menu.section.server')
    end
    step.build(page, frame)
    skip:SetVisible(i < #steps)
    back:SetEnabled(i > 1)
    next_btn.text = Menu.Text(i == #steps and '#bgn.wizard.done' or '#bgn.wizard.next')
  end

  local y = H - pad - R(38 * s)
  back = Menu.Button(frame, Menu.Text('#bgn.wizard.back'), 'secondary', function() Show(index - 1) end)
  next_btn = Menu.Button(frame, Menu.Text('#bgn.wizard.next'), 'primary', function()
    if index == #steps then
      Menu.Sound('toggle_on')
      Menu.CloseWizard()
    else
      Show(index + 1)
    end
  end)

  next_btn:SetWide(R(130 * s))
  -- Leave the lower right corner free for live change notices.
  next_btn:SetPos(R((W + back:GetWide() - next_btn:GetWide()) / 2), y)
  back:SetPos(next_btn.x - R(8 * s) - back:GetWide(), y)
  skip = Menu.Button(frame, Menu.Text('#bgn.wizard.skip'), 'secondary', Menu.CloseWizard)
  skip:SetPos(pad, y)
  local size = R(36 * s)
  local theme = Menu.IconButton(frame, size, function() return GetConVar('bgn_menu_dark'):GetBool() and ICONS .. 'sun.png' or ICONS .. 'moon.png' end, Menu.Text('#bgn.menu.theme'), function()
    Menu.Sound('click')
    RunConsoleCommand('bgn_menu_dark', GetConVar('bgn_menu_dark'):GetBool() and '0' or '1')
  end)

  theme:SetPos(W - pad + R(4 * s) - size, R(18 * s))
  frame.Show = Show
  for i, step in ipairs(steps) do
    if step.id == resume then index = i end
  end
  Show(index)
end

concommand.Add('bgn_wizard', function(_, _, args) Menu.OpenWizard(args[1] == 'all') end, nil, 'Opens the step by step setup. bgn_wizard all: with the advanced steps')
-- First start: a few seconds after the player has loaded in. Only for the owner of the game (singleplayer or the
-- listen server host): a player who joins somebody's server is never greeted, the wizard stays in the menu and the console.
hook.Add('InitPostEntity', 'BGN_FirstStart', function()
  timer.Simple(5, function()
    if (game.SinglePlayer() or LocalPlayer():IsListenServerHost()) and not cvar_chosen:GetBool() and not Menu.IsOpen() and not IsValid(Menu.wizard) and not IsValid(Menu.loader_dialog) then
      RunConsoleCommand('bgn_mode_chosen', '1')
      Menu.OpenWizard(false)
    end
  end)
end)

hook.Add('OnPauseMenuShow', 'BGN_Wizard', function()
  if IsValid(Menu.loader_dialog) or not IsValid(Menu.wizard) then return end
  Menu.CloseWizard()
  return false
end)
