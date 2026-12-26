# Клиентский API

`bgNPC.Actors.GetByUid(uid)` может вернуть nil до инициализации или после удаления. Перед отрисовкой проверяйте `IsValid(actor:GetNPC())`. [Получение снимков](../architecture.md) зависит от готовности клиента и PVS. По локальной записи нельзя судить о доступности места водителя. См. [транспорт](../systems/vehicles.md).

CLIENT отвечает за отображение и полученные снимки состояния. ИИ акторов управляет сервер.

## Actor

### SyncState

`actor:SyncState(state)`

Внутренняя клиентская синхронизация: сохраняет имя без серверных callbacks. Полная таблица данных состояния клиенту не передаётся.

Исходник: `lua/background_npcs_core/actor/components/sh_state.lua`.

## Окно настроек

Исходник: `lua/background_npcs_core/ui/menu/cl_menu.lua`; [пример страницы ниже](#add-a-settings-page).

| API | Назначение |
|---|---|
| `bgNPC.Menu.AddPage(id, def)` | Регистрирует `{title, order, icon, group, build}`; build получает страницу. |
| `bgNPC.Menu.RemovePage(id)` | Удаляет страницу из реестра. |
| `bgNPC.Menu.Open(page_id)`, `Close()`, `IsOpen()` | Жизненный цикл окна. |
| `bgNPC.Menu.ShowPage(page_id)` | Выбор существующей страницы. |
| `bgNPC.Menu.Text(value)`, `Phrase(key)` | Разрешение локализованных строк. |
| `bgNPC.Menu.IsAdmin()` | Проверка отображения; сервер всё равно проверяет права. |
| `bgNPC.Actors.ReceiveBinding(npc, npc_type, uid, info, generation, class, model)` | Внутренний приёмник привязки: игнорирует старые поколения, сохраняет UID. Не создавайте клиентских акторов независимо. |

Голоса, субтитры, HUD розыска, исчезновение тел, визуальная толпа и отладка находятся в cl_-файлах. Они обрабатывают серверные события, а не выполняют отдельный клиентский ИИ.

<a id="add-a-settings-page"></a>

## Своя страница настроек

В клиентском файле `custom_modules/postload/cl_mytown_menu.lua` зарегистрируйте параметр и страницу. Перезагрузите карту и выполните `bgn_menu mytown` в клиентской консоли. Переключатель меняет значение `mytown_hints` у этого игрока. Остальные скрипты дополнения могут прочитать его через `GetConVar`. Удалите файл и перезагрузите карту, чтобы убрать страницу.

```lua
CreateClientConVar('mytown_hints', '1', true, false)
bgNPC.Menu.AddPage('mytown', {
    title = { en = 'My town', ru = 'Мой город' },
    group = '#bgn.menu.group.client',
    order = 1300,
    build = function(page)
        page:Section('Hints')
        page:Toggle('mytown_hints', 'Show hints')
    end,
})
```

| Метод | Назначение |
| --- | --- |
| `page:Section(title, help, accent)` | Карточка с заголовком. `accent = true` включает выделение. |
| `page:Fold(id, title, help)` | Добавляйте строки внутри `if page:Fold(...) then`. Используйте уникальный постоянный ID. Возвращает true в раскрытом виде и при поиске. Второй результат вне поиска — строка заголовка. |
| `page:Link(id, help)` | Открывает зарегистрированную страницу по ID. Перед добавлением ссылки проверьте доступность страницы. При поиске ссылка скрыта. |
| `page:Toggle(cvar, label, opts)` | Переключатель, `opts.on_change(enabled)` получает новое значение. |
| `page:Slider(cvar, label, min, max, opts)` | Ползунок; `opts.decimals` по умолчанию 0, `opts.limit` ограничивает ввод числа. Значение отправляется после отпускания ползунка. |
| `page:Button(label, command_or_function, opts)` | Кнопка. Доступны `opts.text`, `opts.confirm`, `opts.danger`, `opts.admin`. |
| `page:Color(label, { r, g, b }, opts)` | Три целочисленных параметра цвета. |
| `page:Choice(cvar, label, choices, opts)` | Варианты `{{ value, text }, ...}`. `opts.on_change(value)` получает выбор; `opts.get()` читает активное значение для команды. |
| `page:Note(text)` | Примечание между карточками. |
| `page:Row(label, help, server, cvar)` | Пустая строка с областью `row.control` для элемента интерфейса. `cvar` индексируется поиском. |
| `page:Custom(build)` | Передаёт в `build(panel)` пользовательскую панель. Она скрыта при поиске. |

Поддерживаются заголовок-строка, ключ локализации или таблица по языкам. `def.available()` управляет показом страницы в списке, поиске и по прямому переходу. `hidden = true` убирает страницу из списка; `parent` указывает активный пункт. Конструктор может вызываться при поиске. Проверяйте `page.filter`, чтобы избежать лишней работы. Опции `server` и `admin` управляют видимостью; право на серверное действие проверяет его обработчик.

На встроенных страницах `skip_filtered = true` пропускает создание неподходящих элементов. Метод строки может вернуть nil. Оставьте поле пустым, если расширение настраивает полученные панели. Для ползунка `opts.percent` показывает 1 как 100, а `opts.cvar_scale` задаёт число хранимых единиц на одну отображаемую. Кнопкам с функцией можно добавить поисковые слова через `opts.keywords`.
