local Menu = bgNPC.Menu

-- Question key, destination and common searches in either language.
local topics = {
  {
    id = 'start',
    questions = {
      {'enable', 'general', 'bgn_enable'},
      {'open', 'general', 'bgn_menu'},
      {'wizard', 'general', 'bgn_wizard classic'},
      {'types', 'crowd', 'actors crowd жители толпа'},
      {'access', 'tools', 'admin permissions права админ'},
      {'manual', 'actors', 'sandbox'},
    },
  },
  {
    id = 'speed',
    questions = {
      {'fps', 'performance', 'lag fps slow тормозит лаги фпс'},
      {'stutter', 'modules', 'stutter freezes hitch lag фризы зависания рывки лаги'},
      {'limit', 'crowd', 'bgn_max_npc'},
      {'ghosts', 'crowd', 'ghosts призраки'},
      {'optional', 'modules', 'modules модули'},
      {'caps', 'actors', 'custom лимиты'},
    },
  },
  {
    id = 'routes',
    questions = {
      {'empty', 'crowd', 'NPCs not spawning empty map no npcs НПС не появляются нет нпс не спавнятся пусто'},
      {'map', 'navigation', 'map карта'},
      {'near', 'spawn', 'distance радиус'},
      {'stuck', 'performance', 'stuck стоят застряли'},
      {'network', 'navigation', 'navmesh nodegraph навмеш'},
      {'reload', 'navigation', 'bgn_nav_generate reload перезагрузка'},
    },
  },
  {
    id = 'play',
    questions = {
      {'unexpected', 'behavior', 'ai ии'},
      {'body', 'behavior', 'nextbot goap fsm'},
      {'peace', 'behavior', 'peaceful hostile агрессия мирный'},
      {'addons', 'modules', 'addons dependencies аддоны'},
      {'vehicles', 'modules', 'vehicles cars taxi машины транспорт такси'},
      {'speech', 'sound', 'voices silent голоса молчат'},
      {'override', 'crowd', 'locked сервер заблокировано'},
      {'mode', 'modules', 'darkrp sandbox'},
      {'arrest', 'modules', 'arrest wanted арест розыск'},
      {'guns', 'modules', 'weapons оружие'},
    },
  },
  {
    id = 'support',
    questions = {
      {'reset', 'tools', 'defaults reset сброс'},
      {'test', 'tools', 'diagnostics bgn_test_settings диагностика'},
      {'bug', 'tools', 'bug report ошибка баг'},
      {'conflicts', 'tools', 'conflict конфликт'},
    },
  },
}

Menu.AddPage('faq', {
  hidden = true,
  title = '#bgn.menu.page.faq',
  skip_filtered = true,
  build = function(page)
    if not page.filter then
      page:Button('#bgn.menu.faq.hint', Menu.BackFromHelp, {text = '#bgn.menu.back'})
      if not Menu.IsAdmin() then page:Note('#bgn.menu.faq.admin') end
    end
    for _, topic in ipairs(topics) do
      page:Fold('faq.' .. topic.id, '#bgn.menu.faq.' .. topic.id, nil, function(page)
        for _, question in ipairs(topic.questions) do
          local key, id, aliases = unpack(question)
          local label = '#bgn.menu.faq.' .. key
          local def = Menu.pages[id]
          if def and (not def.available or def.available()) then
            page:Button(label, function() Menu.ShowPage(id) end, {text = def.title, keywords = aliases})
          else
            page:Row(label, label .. '.help', false, aliases)
          end
        end
      end)
    end
  end,
})
