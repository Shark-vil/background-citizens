--[[
	Step by step setup of the most important settings: a title, a short text, a looped clip and the controls.
	Opens by itself on the first start (every step), console "bgn_wizard", Overview or Personal settings.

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
-- modern: the step is skipped in the Classic mode (its settings are fixed there)
-- advanced: only "bgn_wizard all": the mode already decides these, the wizard must not override the choice
-- build(page): controls, the same builder as the settings pages; server rows are hidden from non-admins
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
      draw.RoundedBox(r, 0, 0, w, h, required and not AllSubscribed() and C.warn or C.border)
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

local STEPS = {
  {
    id = 'density',
    clip = 'density',
    frames = 45,
    labels = {'#bgn.wizard.density.l1', '#bgn.wizard.density.l2'},
    build = function(page) Menu.DensityChoice(page, true) end,
  },
  {
    id = 'body',
    modern = true,
    advanced = true,
    clip = 'body',
    frames = 45,
    labels = {'#bgn.wizard.body.l1', '#bgn.wizard.body.l2'},
    build = function(page) page:Choice('bgn_actor_body', '#bgn.wizard.body.label', {{'npc', '#bgn.wizard.body.npc'}, {'nextbot', '#bgn.wizard.body.nextbot'}}) end,
  },
  {
    id = 'brain',
    modern = true,
    advanced = true,
    clip = 'brain',
    frames = 45,
    labels = {'#bgn.wizard.brain.l1', '#bgn.wizard.brain.l2'},
    build = function(page) page:Choice('bgn_brain', '#bgn.wizard.brain.label', {{'auto', '#bgn.wizard.brain.auto'}, {'fsm', '#bgn.wizard.brain.fsm'}, {'goap', '#bgn.wizard.brain.goap'}}) end,
  },
  {
    id = 'ghosts',
    modern = true,
    advanced = true,
    clip = 'ghosts',
    frames = 45,
    labels = {'#bgn.wizard.ghosts.l1', '#bgn.wizard.ghosts.l2'},
    build = function(page)
      if not Menu.IsAdmin() and GetConVar('bgn_ghost_crowd'):GetBool() then return end
      page:Toggle('bgn_ghost_crowd', '#bgn.wizard.ghosts.c1')
      local locked = GetConVar('bgn_ghost_crowd'):GetBool()
      page:Toggle('bgn_cl_ghost_crowd', '#bgn.wizard.ghosts.c2', {
        server = false,
        locked = locked
      })
      if locked then page:Note('#bgn.menu.ghost_crowd.by_server', 'warn') end
    end,
  },
  {
    id = 'scenic',
    modern = true,
    clip = 'scenic',
    frames = 45,
    labels = {'#bgn.wizard.scenic.l1', '#bgn.wizard.scenic.l2'},
    build = function(page)
      page:Toggle('bgn_scenic', '#bgn.wizard.scenic.c1')
      page:Slider('bgn_scenic_max', '#bgn.wizard.scenic.c2', 0, 20)
    end,
  },
  {
    id = 'wanted',
    clip = 'wanted',
    frames = 45,
    build = function(page)
      page:Toggle('bgn_enable_wanted_mode', '#bgn.wizard.wanted.c1')
      page:Toggle('bgn_arrest_mode', '#bgn.wizard.wanted.c2')
      page:Slider('bgn_wanted_time', '#bgn.wizard.wanted.c3', 0, 300)
    end,
  },
  {
    id = 'voices',
    clip = 'voices',
    frames = 45,
    build = function(page)
      page:Toggle('bgn_cl_voices', '#bgn.wizard.voices.c1', {
        server = false
      })

      page:Toggle('bgn_cl_ambient_sound', '#bgn.wizard.voices.c2', {
        server = false
      })
    end,
  },
  {
    id = 'vehicles',
    clip = 'vehicles',
    frames = 45,
    labels = {'#bgn.wizard.vehicles.l1', '#bgn.wizard.vehicles.l2'},
    build = function(page)
      page:Toggle('bgn_enable_dv_support', '#bgn.wizard.vehicles.c1')
      SubscribeCard(page, 'dv', {'1587455087'}, true)
      SubscribeCard(page, 'pack', {'771487490', '1737050476', '2512607394'})
    end,
  },
}

-- ---------------------------------------------------------------------------
-- Clip widget
-- ---------------------------------------------------------------------------
-- Plays the frames of an atlas in a loop. A missing atlas draws a plain placeholder.
-- @param step table the STEPS entry
function Menu.Clip(parent, step)
  local s = Menu.Scale()
  local panel = parent:Add('DPanel')
  local mat = Material('background_npcs/wizard/' .. step.clip .. '.jpg', 'smooth')
  local started = RealTime()
  panel.Paint = function(self, w, h)
    local r = math.Round(8 * s)
    draw.RoundedBox(r, 0, 0, w, h, C.border)
    draw.RoundedBox(r, 1, 1, w - 2, h - 2, C.sidebar)
    if mat:IsError() then
      draw.SimpleText(step.clip, 'BGN.Menu.Body', w / 2, h / 2, C.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
      return
    end

    local frame = math.floor((RealTime() - started) * CLIP_FPS) % step.frames
    local col, row = frame % CLIP_COLS, math.floor(frame / CLIP_COLS)
    local u0, v0 = col * FRAME_W / ATLAS, row * FRAME_H / ATLAS
    -- inset by half a texel so the neighbouring frame does not bleed in
    local e = 0.5 / ATLAS
    surface.SetMaterial(mat)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRectUV(1, 1, w - 2, h - 2, u0 + e, v0 + e, u0 + FRAME_W / ATLAS - e, v0 + FRAME_H / ATLAS - e)
    if step.labels then
      local text = Menu.Text(step.labels[frame < step.frames / 2 and 1 or 2])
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
-- Does the step have anything this player can use (available addon, rows not hidden by the rights)?
local function StepUsable(step, classic)
  if step.modern and classic then return false end
  local probe = vgui.Create('DPanel')
  probe:SetVisible(false)
  local page = Menu.NewBuilder(probe)
  pcall(step.build, page)
  local visible = page.visible
  probe:Remove()
  return visible > 0
end

function Menu.CloseWizard()
  local frame = Menu.wizard
  if not IsValid(frame) or frame.closing then return end
  frame.closing = true
  Menu.Sound('close')
  frame:AlphaTo(0, 0.1, 0, function() if IsValid(frame) then frame:Remove() end end)
end

-- @param all boolean also the advanced steps (console: bgn_wizard all)
function Menu.OpenWizard(all)
  if IsValid(Menu.wizard) then Menu.wizard:Remove() end
  Menu.CreateFonts()
  Menu.ApplyTheme(true)
  local classic = GetConVar('bgn_mode'):GetString() == 'classic'
  local steps = {}
  for _, step in ipairs(STEPS) do
    -- "all" ignores the mode too: every step, even those the Classic mode fixes (rows hidden by the rights still hide a step)
    if (all or not step.advanced) and StepUsable(step, classic and not all) then steps[#steps + 1] = step end
  end

  if #steps == 0 then return end
  local s = Menu.Scale()
  local R = math.Round
  local W = math.min(R(1100 * s), ScrW() - 32)
  local pad, gap = R(28 * s), R(24 * s)
  local left_w = math.min(R(460 * s), R(W * 0.45))
  local clip_h = R(left_w * FRAME_H / FRAME_W)
  local lh = Menu.FontHeight('BGN.Menu.Body')
  local radius = R(10 * s)
  local index = 1
  -- tall enough for the longest description and the longest control column
  local top = pad + Menu.FontHeight('BGN.Menu.PageTitle') + R(26 * s)
  local longest = 0
  for _, step in ipairs(steps) do
    longest = math.max(longest, #Menu.Wrap(Menu.Text('#bgn.wizard.' .. step.id .. '.desc'), 'BGN.Menu.Body', left_w))
  end

  local H = math.min(top + math.max(clip_h + R(16 * s) + longest * lh, R(260 * s)) + R(24 * s) + R(38 * s) + pad, ScrH() - 32)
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
  local ghosts = GetConVar('bgn_ghost_crowd')
  local server_ghosts = ghosts:GetBool()
  frame.Think = function(self)
    Menu.UpdateTheme()
    if server_ghosts ~= ghosts:GetBool() then
      server_ghosts = ghosts:GetBool()
      if not Menu.IsAdmin() then
        -- Even a previous step can disappear when the server takes over.
        Menu.OpenWizard(all)
        return
      end
      if steps[index].id == 'ghosts' then self.Show(index) end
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
  local back, next_btn
  local function Show(i)
    index = i
    local step = steps[i]
    title_text = Menu.Text('#bgn.wizard.' .. step.id)
    info:Clear()
    info:GetVBar():SetScroll(0)
    local clip = Menu.Clip(info, step)
    clip:Dock(TOP)
    clip:SetTall(clip_h)
    clip:DockMargin(0, 0, 0, R(16 * s))
    local description = '#bgn.wizard.' .. step.id .. '.desc'
    if step.id == 'density' and not Menu.IsAdmin() then description = '#bgn.menu.wizard_local' end
    Menu.Paragraph(info, Menu.Text(description), 'BGN.Menu.Body')
    content:GetVBar():SetScroll(0)
    content:Clear()
    local canvas = content:GetCanvas()
    canvas:SetAlpha(0)
    canvas:AlphaTo(255, 0.15)
    local page = Menu.NewBuilder(content)
    page.stack, page.nohelp = true, true -- plain labels under each other, the text on the left explains
    step.build(page)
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
  next_btn:SetPos(W - pad - next_btn:GetWide(), y)
  back:SetPos(next_btn.x - R(8 * s) - back:GetWide(), y)
  local skip = Menu.Button(frame, Menu.Text('#bgn.wizard.skip'), 'secondary', Menu.CloseWizard)
  skip:SetPos(pad, y)
  local size = R(36 * s)
  local theme = Menu.IconButton(frame, size, function() return GetConVar('bgn_menu_dark'):GetBool() and ICONS .. 'sun.png' or ICONS .. 'moon.png' end, Menu.Text('#bgn.menu.theme'), function()
    Menu.Sound('click')
    RunConsoleCommand('bgn_menu_dark', GetConVar('bgn_menu_dark'):GetBool() and '0' or '1')
  end)

  theme:SetPos(W - pad + R(4 * s) - size, R(18 * s))
  frame.Show = Show
  Show(1)
end

concommand.Add('bgn_wizard', function(_, _, args) Menu.OpenWizard(args[1] == 'all') end, nil, 'Opens the step by step setup. bgn_wizard all: with the advanced steps')
-- First start: a few seconds after the player has loaded in. Only for the owner of the game (singleplayer or the
-- listen server host): a player who joins somebody's server is never greeted, the wizard stays in the menu and the console.
hook.Add('InitPostEntity', 'BGN_FirstStart', function()
  timer.Simple(5, function()
    if (game.SinglePlayer() or LocalPlayer():IsListenServerHost()) and not cvar_chosen:GetBool() and not Menu.IsOpen() and not IsValid(Menu.wizard) then
      RunConsoleCommand('bgn_mode_chosen', '1')
      Menu.OpenWizard(true)
    end
  end)
end)

hook.Add('OnPauseMenuShow', 'BGN_Wizard', function()
  if not IsValid(Menu.wizard) then return end
  Menu.CloseWizard()
  return false
end)
