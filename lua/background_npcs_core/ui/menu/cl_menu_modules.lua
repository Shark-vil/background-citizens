local Menu = bgNPC.Menu
local ICONS = 'background_npcs/vgui/menu/'
local SERVER_GROUP = '#bgn.menu.group.server'
local CLIENT_GROUP = '#bgn.menu.group.client'

-- Modules: a switch per module; the configuration button opens the module's own settings page (hidden from the sidebar, but searchable).
-- server / client: function(page) with the settings of that side; has_server: function() false when there is nothing to show.
local MODULES = {
  {
    id = 'wanted',
    title = '#bgn.menu.page.wanted',
    section = 'builtin',
    cvar = 'bgn_enable_wanted_mode',
    label = '#bgn.menu.page.wanted',
    help = '#bgn.settings.wanted.enable_wanted_mode.help',
    icon = 'wanted.png',
    server = function(page)
      page:Section('#bgn.menu.detection')
      page:Slider('bgn_wanted_detection_radius', '#bgn.settings.wanted.detection_radius', 0, 5000)
      page:Toggle('bgn_wanted_ignore_fov', '#bgn.settings.wanted.ignore_fov')
      page:Toggle('bgn_wanted_share_position', '#bgn.settings.wanted.share_position')
      page:Slider('bgn_spawn_radius_visibility', '#bgn.settings.wanted.tracking_distance', 0, 2500, {
        decimals = 1,
        cvar_scale = 2
      })
      page:Section('#bgn.menu.levels')
      page:Toggle('bgn_wanted_level', '#bgn.settings.wanted.level')
      page:Slider('bgn_wanted_level_up_period', '#bgn.settings.wanted.level_up_period', 0, 600)
      page:Toggle('bgn_wanted_police_instantly', '#bgn.settings.wanted.police_instantly')
      page:Section('#bgn.menu.duration')
      page:Slider('bgn_wanted_time', '#bgn.settings.wanted.time', 0, 300)
      page:Slider('bgn_wanted_impunity_limit', '#bgn.settings.wanted.impunity_limit', 0, 50)
      page:Slider('bgn_wanted_impunity_reduction_period', '#bgn.settings.wanted.impunity_reduction_period', 0, 300)
      page:Section('#bgn.menu.section.hud')
      page:Toggle('bgn_wanted_hud_text', '#bgn.settings.wanted.hud_text')
      page:Toggle('bgn_wanted_hud_stars', '#bgn.settings.wanted.hud_stars')
      page:Toggle('bgn_disable_halo_calling', '#bgn.settings.wanted.disable_halo_calling')
      page:Toggle('bgn_disable_halo_wanted', '#bgn.settings.wanted.disable_halo_wanted')
      page:Section('#bgn.menu.section.colors')
      for _, name in ipairs({'calling_police_text', 'calling_police_halo', 'wanted_halo'}) do
        local prefix = 'bgn_wanted_color_' .. name
        page:Color('#bgn.settings.wanted.' .. name .. '_color', {prefix .. '_r', prefix .. '_g', prefix .. '_b'})
      end
    end,
    client = function(page)
      page:Toggle('bgn_cl_disable_hud_local', '#bgn.settings.wanted.cl_disable_hud_local')
      page:Toggle('bgn_cl_disable_halo', '#bgn.settings.wanted.cl_disable_halo')
      page:Toggle('bgn_cl_disable_self_halo_wanted', '#bgn.settings.wanted.cl_disable_self_halo_wanted')
    end,
  },
  {
    id = 'arrest',
    title = '#bgn.menu.page.arrest',
    cvar = 'bgn_arrest_mode',
    label = '#bgn.menu.page.arrest',
    help = '#bgn.settings.arrest.arrest_mode.help',
    icon = 'arrest.png',
    server = function(page)
      page:Section('#bgn.menu.arrest_time')
      page:Slider('bgn_arrest_time', '#bgn.settings.arrest.arrest_time', 0, 100, {
        decimals = 1
      })

      page:Slider('bgn_arrest_time_limit', '#bgn.settings.arrest.arrest_time_limit', 0, 100, {
        decimals = 1
      })

      page:Section('#bgn.menu.cars')
      page:Slider('bgn_arrest_car_wait', '#bgn.settings.arrest.car_wait', 0, 60, {
        decimals = 1
      })

      page:Slider('bgn_arrest_car_time', '#bgn.settings.arrest.car_time', 1, 60, {
        decimals = 1
      })

      page:Slider('bgn_police_car_kill_time', '#bgn.settings.arrest.car_kill_time', 0, 300)
    end,
  },
  {
    id = 'scenic',
    title = '#bgn.menu.section.scenic',
    cvar = 'bgn_scenic',
    label = '#bgn.menu.scenic',
    icon = 'scenic.png',
    server = function(page)
      page:Slider('bgn_scenic_max', '#bgn.menu.scenic_max', 0, 20)
      page:Slider('bgn_scenic_period', '#bgn.menu.scenic_period', 5, 300)
      for id, scene in SortedPairs(bgNPC.cfg.scenic) do
        if (scene.weight or 10) > 0 then
          page:Toggle('bgn_scenic_' .. id, bgNPC.Util.Lang(scene.name or {
            default = id
          }))
        end
      end
    end,
  },
  {
    id = 'dv',
    title = '#bgn.settings.addon.decent_vehicle',
    section = 'cars',
    detect = function() return istable(DecentVehicleDestination) end,
    cvar = 'bgn_enable_dv_support',
    label = '#bgn.settings.addon.decent_vehicle',
    icon = 'vehicle.png',
    has_server = function() return istable(DecentVehicleDestination) end,
    server = function(page) page:Slider('bgn_vehicle_spawn_visibility_radius', '#bgn.settings.spawn.vehicle_spawn_visibility_radius', 0, 5000) end,
    client = function(page) page:Toggle('bgn_cl_taxi_route', '#bgn.taxi.route') end,
  },
  {
    section = 'external',
    cvar = 'bgn_enable_police_system_support',
    label = '#bgn.settings.addon.police_system',
    icon = 'siren.png'
  },
  {
    cvar = 'bgn_module_artagdoll',
    label = '#bgn.settings.addon.artagdoll',
    icon = 'addons.png'
  },
  {
    cvar = 'bgn_module_stormfox2',
    label = '#bgn.settings.addon.stormfox2',
    icon = 'weather.png'
  },
  {
    cvar = 'bgn_module_followers_mod_addon',
    label = '#bgn.settings.addon.followers_mod_addon',
    icon = 'follow.png'
  },
  {
    cvar = 'bgn_module_n2money',
    label = '#bgn.settings.addon.n2money',
    icon = 'coin.png'
  },
  {
    cvar = 'bgn_module_bio_annihilation_two_replacement',
    label = '#bgn.settings.addon.bio_annihilation_two_replacement',
    icon = 'skull.png'
  },
  {
    section = 'weapons',
    detect = function() return ArcCW end,
    cvar = 'bgn_module_arccw_weapon_replacement',
    label = '#bgn.settings.addon.arccw_weapon_replacement',
    icon = 'weapon.png'
  },
  {
    detect = function() return ARC9 end,
    cvar = 'bgn_module_arc9_weapon_replacement',
    label = '#bgn.settings.addon.arc9_weapon_replacement',
    icon = 'weapon.png'
  },
  {
    detect = function() return weapons.GetStored('tfa_gun_base') end,
    cvar = 'bgn_module_tfa_weapon_replacement',
    label = '#bgn.settings.addon.tfa_weapon_replacement',
    icon = 'weapon.png'
  },
}

-- Share the same local detection hints with setup. They cannot verify server support.
local integrations = {}
for _, module in ipairs(MODULES) do
  if module.detect then integrations[#integrations + 1] = module end
end
Menu.integrations = integrations

local function HasServerSettings(module)
  return module.server and (not module.has_server or module.has_server())
end

-- the configuration button is shown when the player has something on the module page: server rows for an admin, client rows for everybody
local function HasSettings(module)
  return module.client ~= nil or (Menu.IsAdmin() and HasServerSettings(module))
end

for _, module in ipairs(MODULES) do
  if module.id then
    Menu.AddPage('module_' .. module.id, {
      hidden = true,
      available = function() return HasSettings(module) end,
      parent = 'modules',
      title = module.title,
      order = 901,
      skip_filtered = true,
      build = function(page)
        if not page.filter then -- not a search result
          page:Button('#bgn.menu.page.modules', function() Menu.ShowPage('modules') end, {
            text = '#bgn.menu.back'
          })
        end

        if Menu.IsAdmin() and HasServerSettings(module) then
          page:Section(SERVER_GROUP)
          module.server(page)
        end

        if module.client then
          page:Section(CLIENT_GROUP)
          module.client(page)
        end
      end,
    })
  end
end

Menu.AddPage('modules', {
  group = '#bgn.menu.group.play',
  title = '#bgn.menu.page.modules',
  icon = ICONS .. 'addons.png',
  order = 500,
  skip_filtered = true,
  build = function(page)
    if not Menu.IsAdmin() then
      page:Section(CLIENT_GROUP)
      for _, module in ipairs(MODULES) do
        if module.client then
          page:Button(module.label, function() Menu.ShowPage('module_' .. module.id) end, {
            text = '#bgn.menu.module_settings',
            help = false
          })
        end
      end
      return
    end

    for _, module in ipairs(MODULES) do
      if module.section then page:Section('#bgn.menu.' .. module.section) end
      local options = {help = module.help}
      -- Client detection is a hint only. Server installation and eligibility may differ.
      if module.detect then
        options.badge = module.detect() and '#bgn.menu.detected' or '#bgn.menu.missing'
      end
      local row = page:Toggle(module.cvar, module.label, options)
      if row then row.icon = ICONS .. module.icon end
      if row and module.id and HasSettings(module) then
        -- Keep configuration separate from the row click that toggles the module.
        local button = Menu.Button(row, Menu.Text('#bgn.menu.module_settings'), 'secondary', function()
          Menu.ShowPage('module_' .. module.id)
        end)
        row.reserve = button:GetWide() + math.Round(12 * Menu.Scale())
        local layout = row.PerformLayout
        row.PerformLayout = function(panel, w, h)
          layout(panel, w, h)
          button:SetPos(panel.control.x - panel.reserve, math.Round((panel:GetTall() - button:GetTall()) / 2))
        end
      end
    end

    page:Section('#bgn.menu.gamemode')
    page:Toggle('bgn_drop_money', '#bgn.settings.extension.drop_money', {
      badge = engine.ActiveGamemode() == 'darkrp' and 'DarkRP' or '#bgn.menu.darkrp',
      badge_color = 'danger',
      locked = engine.ActiveGamemode() ~= 'darkrp'
    })
  end,
})
