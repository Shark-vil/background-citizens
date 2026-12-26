--[[
	Built-in pages of the settings window (cl_menu.lua). Texts: resource/localization/*/bgn_*.properties.
	Mixed pages group related settings by topic and label each section by scope.
--]]
local Menu = bgNPC.Menu
local ICONS = 'background_npcs/vgui/menu/'
local SERVER_GROUP = '#bgn.menu.group.server'

-- Crowd density: one choice sets the NPC and ghost limits at once (type limits follow bgn_max_npc, sv_cvars.lua).
-- What it changes depends on the player: an admin sets the server limits and his own ghosts; a player who is
-- not an admin sets only his own ghosts, and only while the server does not run the ghost crowd (bgn_ghost_crowd 0).
local DENSITY = {
  {
    id = 'low',
    values = {
      bgn_max_npc = 25,
      bgn_ghost_crowd_max = 0,
      bgn_cl_ghost_crowd_max = 0
    }
  },
  {
    id = 'medium',
    values = {
      bgn_max_npc = 35,
      bgn_ghost_crowd_max = 40,
      bgn_cl_ghost_crowd_max = 40
    }
  },
  {
    id = 'high',
    values = {
      bgn_max_npc = 60,
      bgn_ghost_crowd_max = 80,
      bgn_cl_ghost_crowd_max = 80
    }
  },
  {
    id = 'ultra',
    values = {
      bgn_max_npc = 100,
      bgn_ghost_crowd_max = 150,
      bgn_cl_ghost_crowd_max = 150
    }
  },
}

local CLIENT_ONLY = {
  bgn_cl_ghost_crowd_max = true
}

-- @return string|nil 'all' (admin) | 'client' (own ghosts only) | nil (the server decides, nothing can be changed)
local function DensityScope()
  if Menu.IsAdmin() then return 'all' end
  local server_ghosts = GetConVar('bgn_ghost_crowd')
  if server_ghosts and not server_ghosts:GetBool() then return 'client' end
end

-- the values of a preset this player can change
local function DensityValues(preset)
  local scope = DensityScope()
  if scope == 'all' then return preset.values end
  if scope ~= 'client' then return {} end
  local values = {}
  for name, value in pairs(preset.values) do
    if CLIENT_ONLY[name] then values[name] = value end
  end
  return values
end

-- @return string the preset matching the current settings, '' when they were changed by hand
local function CurrentDensity()
  for _, preset in ipairs(DENSITY) do
    local match, any = true, false
    for name, value in pairs(DensityValues(preset)) do
      any = true
      local cv = GetConVar(name)
      if not cv or cv:GetInt() ~= value then
        match = false
        break
      end
    end

    if match and any then return preset.id end
  end
  return ''
end

Menu.DENSITY, Menu.CurrentDensity = DENSITY, CurrentDensity
concommand.Add('bgn_crowd_density', function(_, _, args)
  if not DensityScope() then return MsgN('[Background NPCs] bgn_crowd_density: the server controls the crowd') end
  for _, preset in ipairs(DENSITY) do
    if preset.id == args[1] then
      for name, value in pairs(DensityValues(preset)) do
        RunConsoleCommand(name, tostring(value))
      end
      return
    end
  end

  MsgN('[Background NPCs] bgn_crowd_density low | medium | high | ultra')
end)

function Menu.DensityChoice(page, simple)
  if not DensityScope() then return end
  local options = {}
  for i, preset in ipairs(DENSITY) do
    options[i] = {preset.id, (simple and '#bgn.wizard.density.' or '#bgn.menu.crowd_density.') .. preset.id}
  end

  local choice = page:Choice('bgn_crowd_density', simple and '#bgn.wizard.density.label' or '#bgn.menu.crowd_density', options, {
    get = CurrentDensity,
    server = false,
    help = Menu.IsAdmin() and '#bgn.menu.crowd_density.help' or '#bgn.menu.density_local',
  })
  if page.filter or not choice then return end
  local label = choice.label
  choice.Think = function(row)
    if (row.next_check or 0) > RealTime() then return end
    row.next_check = RealTime() + 0.25
    local custom = CurrentDensity() == ''
    if row.custom == custom then return end
    row.custom = custom
    row.label = custom and label .. ' · ' .. Menu.Text('#bgn.menu.custom') or label
    row:InvalidateLayout()
  end
end

local cvar_quick_hidden = CreateClientConVar('bgn_menu_quick_hidden', '0', true, false, 'Background NPCs menu: hide the quick settings block on the General page')

-- A zero-delay timer can run before the queued console command.
cvars.AddChangeCallback('bgn_menu_quick_hidden', function()
  if Menu.IsOpen() and Menu.page_id == 'general' and not Menu.frame.query then Menu.ShowPage('general') end
end, 'BGN_Menu')

-- The quick settings block, tinted with the accent. Dismissal keeps a compact setup link.
local function QuickSettings(page)
  page:Custom(function(panel)
    local s = Menu.Scale()
    local pad, gap = math.Round(16 * s), math.Round(8 * s)
    local C = Menu.colors
    local first = Menu.Button(panel, Menu.Text('#bgn.menu.quick.wizard'), 'primary', function() RunConsoleCommand('bgn_wizard') end)
    local help = Menu.Text('#bgn.menu.quick.help')
    local close = Menu.IconButton(panel, math.Round(28 * s), function() return ICONS .. 'close.png' end, Menu.Text('#bgn.menu.close'), function()
      Menu.Sound('click')
      RunConsoleCommand('bgn_menu_quick_hidden', '1')
    end)

    panel.PerformLayout = function(self, w)
      local lines = Menu.Wrap(help, 'BGN.Menu.Small', w - pad * 2)
      local h = pad + Menu.FontHeight('BGN.Menu.Section') + math.Round(4 * s) + #lines * Menu.FontHeight('BGN.Menu.Small') + math.Round(12 * s) + first:GetTall() + pad
      first:SetPos(pad, h - pad - first:GetTall())
      if close then close:SetPos(w - close:GetWide() - gap, gap) end
      if self:GetTall() ~= h then
        self:SetTall(h)
        Menu.ContentChanged()
      end
    end

    panel.Paint = function(_, w)
      local r = math.Round(8 * s)
      draw.RoundedBox(r, 0, 0, w, panel:GetTall(), Menu.Fade(C.accent, 0.55))
      draw.RoundedBox(r, 1, 1, w - 2, panel:GetTall() - 2, Menu.LerpColor(0.1, C.surface, C.accent))
      draw.SimpleText(Menu.Text('#bgn.menu.quick'), 'BGN.Menu.Section', pad, pad, C.text)
      local y = pad + Menu.FontHeight('BGN.Menu.Section') + math.Round(4 * s)
      for _, line in ipairs(Menu.Wrap(help, 'BGN.Menu.Small', w - pad * 2)) do
        draw.SimpleText(line, 'BGN.Menu.Small', pad, y, C.muted)
        y = y + Menu.FontHeight('BGN.Menu.Small')
      end
    end
  end)
end

Menu.AddPage('general', {
  group = '#bgn.menu.group.start',
  title = '#bgn.menu.page.general',
  icon = ICONS .. 'overview.png',
  order = 100,
  skip_filtered = true,
  build = function(page)
    if Menu.IsAdmin() then
      page:Toggle('bgn_enable', '#bgn.settings.general.mod_enable', {help = '#bgn.menu.enable_hint'})
    else
      local enabled = GetConVar('bgn_enable')
      local status = page:Row('#bgn.settings.general.mod_enable', '#bgn.menu.admin_hint')
      if enabled and not page.filter then
        status.Think = function(row)
          local active = enabled:GetBool()
          if row.active == active then return end
          row.active = active
          row.label = Menu.Text(active and '#bgn.menu.active' or '#bgn.menu.inactive')
          row:InvalidateLayout()
        end
      end
    end
    if not page.filter and not cvar_quick_hidden:GetBool() then
      QuickSettings(page)
    else
      page:Button('#bgn.menu.quick.wizard', 'bgn_wizard', {help = '#bgn.menu.quick.help', text = '#bgn.menu.open_page'})
    end
    page:Link('crowd', Menu.IsAdmin() and '#bgn.menu.population_hint' or '#bgn.menu.player_crowd')
    page:Link('tools', '#bgn.menu.check_hint')
  end,
})

-- Each limit can be fixed or controlled by a registered server setting.
local function AddSpawnDangerRows(page, data)
  local settings, group = bgNPC.SpawnDanger.GetSettings(data)
  if not settings then return end

  local duration = bgNPC.SpawnDanger.GetLimit(settings, 'duration')
  local radius = bgNPC.SpawnDanger.GetLimit(settings, 'radius')
  if isnumber(duration) and isnumber(radius) then
    local help = string.format(Menu.Text('#bgn.menu.spawn_danger_fixed.help'), group, radius, duration)
    page:Row('#bgn.menu.spawn_danger_fixed', help, true)
    return
  end

  local function AddLimit(value, label, maximum, help)
    if isstring(value) then
      page:Slider(value, label, 0, maximum, {help = help, badge = group})
    else
      page:Row(label, help or label .. '.help', true, nil, nil, group .. ' / ' .. tostring(value))
    end
  end

  AddLimit(duration, '#bgn.menu.spawn_danger_duration', 600)
  AddLimit(radius, '#bgn.menu.spawn_danger_radius', 5000, settings.radius_help)
end

Menu.AddPage('actors', {
  group = '#bgn.menu.group.play',
  available = Menu.IsAdmin,
  title = '#bgn.menu.page.actors',
  icon = ICONS .. 'actor_types.png',
  order = 225,
  skip_filtered = true,
  build = function(page)
    for actor_type, data in SortedPairs(bgNPC.cfg.actors) do
      if not data.hidden then
        -- Re-resolve built-in names after a language switch, but respect addon renames.
        local title = data.name or actor_type
        if istable(data.menu_names) and table.HasValue(data.menu_names, title) then
          title = bgNPC.Util.Lang(data.menu_names)
        end
        local toggle = {cvar = 'bgn_npc_type_' .. actor_type, label = '#bgn.menu.actor.enabled'}
        local _, row = page:Fold('actor.' .. actor_type, title, nil, function(page)
          local wanted = data.wanted_level and {
            badge = string.format(Menu.Phrase('bgn.menu.actor.wanted') or 'Wanted %d+', data.wanted_level),
            help = string.format(Menu.Phrase('bgn.menu.actor.wanted.help') or '', data.wanted_level),
          } or nil

          page:Slider('bgn_npc_type_max_' .. actor_type, '#bgn.menu.actor.max', 0, 200, wanted)
          local resolved = bgNPC.Config.GetActor(actor_type)
          if istable(resolved.carry_items) then page:Toggle('bgn_carry_items_' .. actor_type, '#bgn.menu.actor.carry_items') end
          if istable(data.weapons) and #data.weapons ~= 0 then page:Toggle('bgn_disable_weapon_' .. actor_type, '#bgn.menu.actor.no_weapons') end
          if DecentVehicleDestination and istable(data.vehicles) and #data.vehicles ~= 0 then
            page:Slider('bgn_npc_vehicle_max_' .. actor_type, '#bgn.menu.actor.max_vehicles', 0, 200, {
              badge = 'Decent Vehicle',
              badge_color = 'accent'
            })
          end

          AddSpawnDangerRows(page, resolved)
          -- Actor-specific controls appear only on the declaring card, even for inherited types.
          if istable(data.menu_sliders) then
            for _, slider in ipairs(data.menu_sliders) do
              if istable(slider) and bgNPC.CVars.IsRegistered(slider.cvar) and isstring(slider.label)
                and isnumber(slider.min) and isnumber(slider.max) and slider.min < slider.max then
                page:Slider(slider.cvar, slider.label, slider.min, slider.max)
              end
            end
          end
        end, toggle)
        if row then
          local enabled = GetConVar(toggle.cvar)
          local limit = GetConVar('bgn_npc_type_max_' .. actor_type)
          if enabled and limit then
            row.Think = function(panel)
              local active, count = enabled:GetBool(), limit:GetInt()
              if panel.active == active and panel.count == count then return end
              panel.active, panel.count = active, count
              panel.help = string.format(Menu.Text(active and '#bgn.menu.type_on' or '#bgn.menu.type_off'), count)
              panel:InvalidateLayout()
            end
          end
        end
      end
    end
  end,
})

Menu.AddPage('spawn', {
  group = '#bgn.menu.group.play',
  available = Menu.IsAdmin,
  title = '#bgn.menu.page.spawn',
  icon = ICONS .. 'spawn.png',
  order = 300,
  skip_filtered = true,
  build = function(page)
    page:Section('#bgn.menu.appearance', '#bgn.menu.units')
    page:Slider('bgn_spawn_radius', '#bgn.settings.spawn.spawn_radius', 0, 5000)
    page:Toggle('bgn_spawn_danger', '#bgn.menu.spawn_danger')
    page:Slider('bgn_spawn_block_radius', '#bgn.settings.spawn.spawn_block_radius', 0, 5000)
    page:Slider('bgn_spawn_period', '#bgn.settings.spawn.spawn_period', 0, 50, {
      decimals = 1
    })

    page:Section('#bgn.menu.section.teleport')
    page:Toggle('bgn_actors_teleporter', '#bgn.settings.spawn.actors_teleporter')
    page:Slider('bgn_actor_unseen_time', '#bgn.settings.spawn.actor_unseen_time', 0, 600)
    page:Slider('bgn_actors_max_teleports', '#bgn.settings.spawn.actors_max_teleports', 1, 10)
    page:Fold('visibility', '#bgn.menu.visibility', nil, function(page)
      page:Toggle('bgn_spawn_no_visibility_trace', '#bgn.settings.spawn.spawn_no_visibility_trace')
    end)
    page:Section('#bgn.menu.related')
    page:Link('crowd')
    page:Link('navigation')
  end,
})

function Menu.BehaviorModes(page)
  page:Toggle('bgn_peaceful_mode', '#bgn.settings.general.peaceful_mode')
  page:Toggle('bgn_friend_mode', '#bgn.settings.general.bgn_friend_mode')
  page:Toggle('bgn_agressive_mode', '#bgn.settings.general.bgn_agressive_mode')
  page:Toggle('bgn_ignore_another_npc', '#bgn.settings.general.ignore_another_npc')
end

Menu.AddPage('behavior', {
  group = '#bgn.menu.group.play',
  available = Menu.IsAdmin,
  title = '#bgn.menu.page.behavior',
  icon = ICONS .. 'npc_behavior.png',
  order = 250,
  skip_filtered = true,
  build = function(page)
    page:Section('#bgn.menu.section.modes', '#bgn.menu.modes_hint')
    Menu.BehaviorModes(page)
    page:Toggle('bgn_team_damage', '#bgn.settings.general.team_damage')
    page:Section('#bgn.menu.combat')
    page:Toggle('bgn_module_tactical_groups', '#bgn.settings.extension.tactical_groups')
    page:Toggle('bgn_pick_up_weapons', '#bgn.menu.pick_up_weapons')
    page:Toggle('bgn_react_to_lethal_weapon', '#bgn.settings.extension.react_to_lethal_weapon')
    page:Toggle('bgn_actor_fov', '#bgn.settings.extension.actor_fov')
    page:Slider('bgn_actor_fov_memory', '#bgn.settings.extension.actor_fov_memory', 0, 60)
    page:Toggle('bgn_threat_search', '#bgn.settings.extension.threat_search')
    page:Slider('bgn_enemy_share_period', '#bgn.menu.enemy_share_period', 0, 10)
    page:Slider('bgn_fight_cooldown', '#bgn.menu.fight_cooldown', 0, 120)
    page:Section('#bgn.menu.world')
    page:Toggle('bgn_npc_open_doors', '#bgn.settings.general.npc_open_doors')
    page:Toggle('bgn_npc_open_locked_doors', '#bgn.settings.general.npc_open_locked_doors')
    page:Toggle('bgn_all_models_random', '#bgn.settings.extension.all_models_random')
    page:Fold('brain', '#bgn.menu.advanced_ai', nil, function(page)
      page:Choice('bgn_brain', '#bgn.menu.brain', {{'auto', '#bgn.menu.auto'}, {'fsm', 'FSM'}, {'goap', 'GOAP'},})
      page:Choice('bgn_actor_body', '#bgn.menu.body', {{'npc', 'NPC'}, {'nextbot', 'NextBot'},})
      page:Toggle('bgn_nextbot_jump', '#bgn.menu.nextbot_jump')
    end)
    page:Section('#bgn.menu.section.corpses')
    page:Toggle('bgn_corpse_cleanup', '#bgn.menu.corpse_cleanup')
    page:Slider('bgn_corpse_cleanup_time', '#bgn.menu.corpse_cleanup_time', 10, 600)
    page:Fold('experimental', '#bgn.menu.section.experimental', nil, function(page)
      page:Toggle('bgn_module_custom_gestures', '#bgn.settings.extension.custom_gestures')
      page:Toggle('bgn_shot_sound_mode', '#bgn.settings.extension.shot_sound_mode')
    end)
  end,
})

-- Setup can restrict map-specific choices to the server's reported capabilities.
function Menu.RouteChoice(page, route)
  local options = {{'auto', '#bgn.menu.auto'}}
  if not route or route.navmesh then options[#options + 1] = {'navmesh', 'NavMesh'} end
  if not route or route.nodegraph then options[#options + 1] = {'nodegraph', 'Nodegraph'} end
  options[#options + 1] = {'custom', '#bgn.menu.nav_custom'}
  page:Choice('bgn_nav_provider', '#bgn.menu.nav_provider', options)
end

Menu.AddPage('navigation', {
  group = '#bgn.menu.group.play',
  available = Menu.IsAdmin,
  title = '#bgn.menu.page.navigation',
  icon = ICONS .. 'navigation.png',
  order = 400,
  skip_filtered = true,
  build = function(page)
    page:Section('#bgn.menu.method')
    Menu.RouteChoice(page)
    page:Section('#bgn.menu.section.generation')
    page:Toggle('bgn_dynamic_nodes', '#bgn.settings.generation.dynamic_nodes')
    page:Toggle('bgn_dynamic_nodes_save_progress', '#bgn.settings.generation.dynamic_nodes_save_progress')
    page:Fold('generation', '#bgn.menu.advanced_generation', nil, function(page)
      page:Slider('bgn_runtime_generator_grid_offset', '#bgn.settings.generation.runtime_generator_grid_offset', 50, 500)
      page:Slider('bgn_dynamic_nodes_radius', '#bgn.settings.generation.dynamic_nodes_radius', 0, 2000)
      page:Slider('bgn_nav_generator_max_nodes', '#bgn.menu.nav_max_nodes', 1000, 50000, {
        limit = 200000
      })
      page:Slider('bgn_point_z_limit', '#bgn.menu.point_z_limit', 0, 500)
    end)
    Menu.AddPresetUpdate(page)
    page:Section('#bgn.menu.section.server_routes')
    page:Button('#bgn.settings.general.cl_citizens_load_route', 'cl_citizens_load_route', {
      admin = true,
      text = '#bgn.menu.load',
    })

    page:Button('#bgn.settings.general.clear_nodes', 'cl_citizens_clear_route', {
      admin = true,
      text = '#bgn.menu.clear',
      confirm = '#bgn.menu.confirm.clear',
    })

    page:Button('#bgn.settings.general.remove_routes', 'cl_citizens_remove_route yes', {
      admin = true,
      text = '#bgn.menu.delete',
      confirm = '#bgn.menu.confirm.remove',
      danger = true,
    })
  end,
})

Menu.AddPage('crowd', {
  group = '#bgn.menu.group.play',
  title = '#bgn.menu.page.crowd',
  icon = ICONS .. 'actors.png',
  order = 200,
  skip_filtered = true,
  build = function(page)
    page:Section('#bgn.menu.section.crowd_density', '#bgn.menu.ghost_hint')
    if not DensityScope() then page:Row('#bgn.menu.crowd_density.by_server', nil, false) end
    Menu.DensityChoice(page)
    if Menu.IsAdmin() then
      page:Section(SERVER_GROUP)
      page:Slider('bgn_max_npc', '#bgn.menu.population_scale', 0, 200)
      page:Link('actors', '#bgn.menu.types_hint')
      page:Toggle('bgn_ghost_crowd', '#bgn.menu.ghost_crowd_server')
      page:Slider('bgn_ghost_crowd_max', '#bgn.menu.ghost_crowd_server_max', 0, 150)
    end

    page:Section('#bgn.menu.section.local_ghosts')
    -- the server runs the ghosts for everyone: this player's own ghost settings do nothing then
    local by_server = GetConVar('bgn_ghost_crowd'):GetBool()
    local options = {locked = by_server}

    page:Toggle('bgn_cl_ghost_crowd', '#bgn.menu.ghost_crowd', options)
    page:Slider('bgn_cl_ghost_crowd_max', '#bgn.menu.ghost_crowd_max', 0, 150, options)
    if by_server and Menu.IsAdmin() then page:Note('#bgn.menu.ghost_crowd.by_server', 'warn') end
  end,
})

function Menu.AudioSettings(page)
  page:Toggle('bgn_disable_dialogues', '#bgn.settings.extension.disable_dialogues')
  page:Slider('bgn_dialogue_chance', '#bgn.settings.extension.dialogue_chance', 0, 100, {limit = 100})
  page:Toggle('bgn_module_replics_enable', '#bgn.settings.extension.replics_enable')
  page:Choice('bgn_module_replics_language', '#bgn.menu.replics_language', {{'auto', '#bgn.menu.auto'}, {'english', 'English'}, {'russian', 'Русский'},})
  page:Section('#bgn.menu.audio')
  local language = GetConVar('bgn_module_replics_language'):GetString()
  local forced = language ~= 'auto'
  page:Toggle('bgn_cl_ambient_sound', '#bgn.settings.client.cl_ambient_sound')
  page:Toggle('bgn_cl_voices', '#bgn.settings.client.cl_voices')
  page:Choice('bgn_cl_voice_language', '#bgn.menu.voice_language', {{'auto', '#bgn.menu.auto'}, {'english', 'English'}, {'russian', 'Русский'},}, {locked = forced})
  if forced then
    local names = {english = 'English', russian = 'Русский'}
    page:Note(Menu.Text('#bgn.menu.by_server') .. ' — ' .. (names[language] or language), 'warn')
  end
end

Menu.AddPage('sound', {
  group = '#bgn.menu.group.settings',
  title = '#bgn.menu.page.sound',
  icon = ICONS .. 'sound.png',
  order = 750,
  skip_filtered = true,
  build = function(page)
    page:Section('#bgn.menu.conversations')
    Menu.AudioSettings(page)
  end,
})

Menu.AddPage('performance', {
  group = '#bgn.menu.group.settings',
  title = '#bgn.menu.page.performance',
  icon = ICONS .. 'performance.png',
  order = 650,
  skip_filtered = true,
  build = function(page)
    if not page.filter then
      page:Button('#bgn.menu.faq.speed_link', function()
        Menu.ShowPage('faq', {fold = 'faq.speed'})
      end, {text = '#bgn.menu.page.faq'})
    end
    page:Link('crowd', '#bgn.menu.reduce')
    page:Link('modules', '#bgn.menu.cost')
    page:Section('#bgn.menu.render')
    page:Toggle('bgn_cl_field_view_optimization', '#bgn.settings.optimization.cl_field_view_optimization')
    page:Slider('bgn_cl_field_view_optimization_range', '#bgn.settings.optimization.cl_field_view_optimization_range', 0, 2000)
    page:Section('#bgn.menu.simulation')
    page:Toggle('bgn_walk_quota', '#bgn.menu.walk_quota')
    page:Slider('bgn_walk_limit', '#bgn.menu.walk_limit', -1, 64)
    page:Slider('bgn_disable_logic_radius', '#bgn.settings.optimization.disable_logic', 0, 1000)
    page:Slider('bgn_lod_near_radius', '#bgn.menu.lod_near_radius', 0, 10000)
    if Menu.IsAdmin() then
      page:Fold('timing', '#bgn.menu.timing', nil, function(page)
        page:Slider('bgn_logic_pause', '#bgn.menu.logic_pause', 0, 30, {
          decimals = 2
        })

        page:Slider('bgn_logic_active', '#bgn.menu.logic_active', 0.1, 30, {
          decimals = 2
        })

        page:Slider('bgn_logic_stagger', '#bgn.menu.logic_stagger', 0, 10, {
          decimals = 2
        })
      end)
    end
  end,
})

function Menu.InterfaceSettings(page)
  page:Choice('bgn_cl_ui_language', '#bgn.menu.ui_language', {{'auto', '#bgn.menu.auto'}, {'english', 'English'}, {'russian', 'Русский'},})
  page:Slider('bgn_cl_ui_scale', '#bgn.menu.ui_scale', 0.75, 2, {
    percent = true,
    limit = 2,
    decimals = 2
  })

  page:Toggle('bgn_menu_dark', '#bgn.menu.dark')
  page:Toggle('bgn_menu_sounds', '#bgn.menu.sounds')
end

Menu.AddPage('client', {
  group = '#bgn.menu.group.settings',
  title = '#bgn.menu.page.client',
  icon = ICONS .. 'client.png',
  order = 850,
  skip_filtered = true,
  build = function(page)
    page:Section('#bgn.menu.section.menu')
    Menu.InterfaceSettings(page)
    page:Section('#bgn.menu.section.about')
    page:Button('#bgn.wizard.title', 'bgn_wizard', {
      text = '#bgn.menu.open_page'
    })

    page:Button('#bgn.settings.general.updateinfo', 'bgn_updateinfo', {
      text = '#bgn.menu.open_page'
    })
  end,
})

Menu.AddPage('tools', {
  group = '#bgn.menu.group.maintenance',
  title = '#bgn.menu.page.tools',
  icon = ICONS .. 'tools.png',
  order = 1100,
  skip_filtered = true,
  build = function(page)
    page:Section('#bgn.menu.checks')
    page:Link('faq')
    page:Button('#bgn.diag.run_settings', 'bgn_test_settings', {
      text = '#bgn.menu.run'
    })

    page:Button('#bgn.diag.report', 'bgn_test_report', {
      text = '#bgn.menu.open_page'
    })

    page:Note('#bgn.diag.note')
    if Menu.IsAdmin() then
      page:Section('#bgn.menu.admin_tools', '#bgn.menu.world_warning')
      page:Button('#bgn.diag.run', 'bgn_test', {
        admin = true,
        text = '#bgn.menu.run'
      })

      page:Button('#bgn.settings.workshop.save_to_script', 'bgn_compile', {
        admin = true,
        text = '#bgn.menu.save'
      })
    end

    page:Fold('debug', '#bgn.menu.developer', nil, function(page)
      page:Toggle('bgn_debug', '#bgn.settings.general.debug')
      page:Slider('bgn_test_server_value', '#bgn.diag.cvar_server', 0, 100)
      if Menu.IsAdmin() then page:Toggle('bgn_cl_draw_npc_path', '#bgn.menu.draw_npc_path') end
      page:Slider('bgn_cl_test_value', '#bgn.diag.cvar_client', 0, 100, {server = false})
    end)

    page:Section('#bgn.menu.section.server_reset')
    page:Button('#bgn.settings.general.reset_cvars_to_factory_settings', 'bgn_reset_cvars_to_factory_settings', {
      admin = true,
      text = '#bgn.menu.reset',
      confirm = '#bgn.menu.confirm.reset',
      danger = true,
    })
  end,
})
