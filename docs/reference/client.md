# Client API

`bgNPC.Actors.GetByUid(uid)` may return nil before initialization or after retirement. Check `IsValid(actor:GetNPC())` before rendering. [Snapshot delivery](../architecture.md) depends on readiness and PVS. A local record cannot tell whether a driver pod is available. See [vehicles](../systems/vehicles.md).

CLIENT handles presentation and received snapshots. It does not own actor AI.

## Actor

### SyncState

`actor:SyncState(state)`

Internal client sync entry: stores the received name without running server state callbacks. Client state data is not a full copy of server state data.

Source: `lua/background_npcs_core/actor/components/sh_state.lua`.

## Settings window

Source: `lua/background_npcs_core/ui/menu/cl_menu.lua`. See the [page example below](#add-a-settings-page).

| API | Purpose |
|---|---|
| `bgNPC.Menu.AddPage(id, def)` | Register `{title, order, icon, group, build}`; build receives a page. |
| `bgNPC.Menu.RemovePage(id)` | Remove a registered page. |
| `bgNPC.Menu.Open(page_id)`, `Close()`, `IsOpen()` | Window lifecycle. |
| `bgNPC.Menu.ShowPage(page_id)` | Select an existing page. |
| `bgNPC.Menu.Text(value)`, `Phrase(key)` | Resolve localized display text. |
| `bgNPC.Menu.IsAdmin()` | UI visibility check; server permission checks remain authoritative. |
| `bgNPC.Actors.ReceiveBinding(npc, npc_type, uid, info, generation, class, model)` | Internal receiver: ignores stale generations and rebinds the existing UID. Do not construct client actors independently. |

Voice playback, subtitles, wanted display, corpse fading, ghost crowd and debug overlays live in `cl_` files; they consume server events. They do not provide separate client AI methods.

## Add a settings page

In a client file at `custom_modules/postload/cl_mytown_menu.lua`, register a local setting and a page. Reload the map and run `bgn_menu mytown` in the client console. Toggling the switch updates `mytown_hints` for that player. Other code in the extension can read it via `GetConVar`. Remove the file and reload the map to remove the page.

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

| Method | Notes |
| --- | --- |
| `page:Section(title, help, accent)` | Starts a titled card (`accent = true` tints it like the quick settings block); the following controls go into it. The heading appears with the first visible row. |
| `page:Fold(id, title, help, build, toggle)` | Pass an optional `function(body)` that adds rows to the same card on expansion and during search. Without it, `if page:Fold(...) then` rebuilds the page on toggle. Optional `toggle = {cvar = "…", label = "…"}` adds an independent switch to the header and uses its label in search. Use a unique, stable ID. Returns true when expanded or searching. The second result is the header row outside search. |
| `page:Link(id, help)` | Open a registered page by ID. Check its availability before adding a link. Omitted in search. |
| `page:Toggle(cvar, label, opts)` | `opts.on_change(enabled)`. |
| `page:Slider(cvar, label, min, max, opts)` | `opts.decimals` (0), `opts.limit` — the max for typed values (they may pass `max`). The value is sent on release. |
| `page:Button(label, command or function, opts)` | `opts.text` caption, `opts.confirm` (true or a question), `opts.danger`, `opts.admin`. |
| `page:Color(label, { r, g, b }, opts)` | Three integer cvars. |
| `page:Choice(cvar, label, { { value, text }, ... }, opts)` | Segmented control for a few string values; `opts.on_change(value)`; `opts.get()` gives the active value when `cvar` is a console command. |
| `page:Note(text)` | A muted paragraph between cards. |
| `page:Row(label, help, server, cvar)` | An empty row: put your panel into `row.control`, it is placed on the right. `cvar` is searchable. |
| `page:Custom(function(panel) end)` | Any panel, docked at the top. Hidden while searching. |

A title can be a string, a localization key or a locale table. The optional predicate `def.available()` governs availability in the sidebar, search and direct access. `hidden = true` omits the page from the sidebar, and `parent` names the sidebar entry to highlight. Search can build the page with `page.filter` set. The builder should keep side effects out of search. `server` and `admin` control visibility. The server handler still owns authorization.

For built-in pages, `skip_filtered = true` avoids creating unmatched controls. A row method can then return nil. Leave this unset if an extension customizes returned panels. Use `opts.percent` on a slider to display 1 as 100 and `opts.cvar_scale` for stored units per displayed unit. Function buttons can add `opts.keywords` to search.
