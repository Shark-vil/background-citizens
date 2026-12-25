# Settings menu

Open it with the console command `bgn_menu [page]`, the **Background NPCs** icon in the context menu (C),
or **Spawn menu → Options → Background NPCs → New settings menu → Open the new settings menu**.
For common actions and defaults, see [Configure the game](../tutorials/Change%20basic%20configuration.md) and the [settings reference](../reference/settings.md).

The window scales with the screen height and width (designed at 960 px of height, so 1080p is 1.125x; the narrower side wins, so it fits 4:3 and small screens, minimum 0.75x), has a light and a dark theme
(`bgn_menu_dark`, also the sun / moon button) and soft interface sounds (`bgn_menu_sounds`).
Texts follow the game language (English and Russian), or the one chosen in **My settings → Settings window**
(`bgn_cl_ui_language`: `auto`, `english`, `russian`): the chosen language's
`resource/localization/<lang>/bgn_*.properties` are loaded over the game's. `language.Add` doesn't replace a
phrase the game already loaded, so they are also kept in `bgNPC.Phrases`, which `Menu.Text` reads first.
The interface language doesn't change the NPC phrases: they have `bgn_cl_voice_language` (see voices.md).
Language synchronization sends only the language code to SERVER (`bgn_cl_language`), so server-generated Tool reports use the selected mod language as well.

The search field (Ctrl+F) looks through every page: labels, help texts and cvar names; Esc clears it.
The full screen button (or a double click on the header) maximizes the window.

**Server** changes the game for everyone. **Client** changes your own game. **Shared** groups related server and client controls under separate headings.
Players without admin rights see only the client options, including in search.

- **Crowd** (`bgn_menu crowd`) groups density, the population scale and both ghost modes. To stop seeing ghosts, turn off server ghosts first, then your own. If the server controls ghosts, only admins see this page.
- **Sound & speech** groups conversations, subtitles, voices and crowd noise.
- **Performance** groups walking limits, distant NPC activity and local rendering.
- **Tools** separates server tests and maintenance from local checks.

`bgn_menu_as_player [1/0]` (no argument toggles) shows the window as a non-admin sees it, for debugging; the
server still checks the rights.

**Tools → Server · Testing** runs the [testing mode](testing.md): spawn, vehicle, state and settings checks with a copyable log.

Spawnmenu **Options → Background NPCs → Debugging** collects debug overlays, NPC paths, actor WH,
the state/decision inspector, sight visualization and an actor first-person camera. See [debug controls](testing.md#spawnmenu-debug-page).

**Modules** keeps the server switches and settings gears for admins. Players get a direct link to **Wanted** for their own display and highlight settings, and to **Decent Vehicle** for the taxi route hologram. Module pages are searchable. Decent Vehicle server settings require `DecentVehicleDestination`.
**Modules → Scenic NPCs (gear)** has a checkbox for each automatically eligible scene (`bgn_scenic_<id>`).
**Actors** shows the vehicle count of a type with a blue **Decent Vehicle** badge (only while Decent Vehicle is loaded) and **Spawn with carried items** (`bgn_carry_items_<type>`) only for types with a `carry_items`
config table. Both controls also exist in Classic settings and affect future spawning. Ghosts and materialized server ghosts do not carry items.
Admins can disable all danger zones under NPC spawning (`bgn_spawn_danger 0`). No new zones form and existing zones are ignored until re-enabled or expired. All bandit cards share duration and radius sliders (60 seconds and 1500 units). Set duration to 0 to disable just one group.

Each card shows the [area created by that actor's death](../tutorials/Actor-Config-Settings.md#spawn_danger). Numbers are fixed. Bound ConVars get sliders for duration (0–600 seconds) and radius (0–5000 units). Extra `menu_sliders` appear only on the declaring card, such as the medic's [hopeless death chance](medics.md).
Tools are split into **Background NPCs: Editor** (route points, spawn areas, seats) and **Background NPCs: Debugging** (actor inspector, navigation, movement, scenes, carried items). The debug page shares UID selection, visualization modes, distance/limit filters and freeze controls with the inspector Tool.


**Behavior → AI** and **Classic → Extensions** contain **React to weapons in hands**
(`bgn_react_to_lethal_weapon`, SERVER/admin, default `0`). Learning continues while off;
see [detection, reactions and stored weapon classes](brains.md#lethal-weapons).
These panels include [actor vision and attention time](brains.md#actor-fov). The wanted player override sits beside the detection radius in [wanted settings](wanted.md).
They also contain **Panic and threat search** (`bgn_threat_search`, SERVER/admin, default `0`);
see [panic and threat search](brains.md#threat-search).

**Behavior → Doors** contains the controls for opening doors and locked doors; see [navigation](navigation.md).

## Spawn and recycling settings

While seated, the client reports the rendered camera offset and direction up to ten times per second. Without a fresh report the server checks every direction from the seat. The player's car cannot hide a spawn. In third person, cover must block both the camera and the seat, including the pedestrian's shoulders.

Above 200 units per second, the server prioritizes pedestrian spots along the route. It uses chassis velocity in vehicles and horizontal player velocity otherwise. In vehicles it also checks cover a quarter second ahead. While someone moves that fast, the unseen delay is capped at two seconds for eligible pedestrians outside every player's spawn radius.

The **Spawning** page holds the pedestrian settings; the vehicle visibility radius is in **Modules → Decent Vehicle (gear)**. Server defaults:

| Cvar | Default | Meaning |
| --- | --- | --- |
| `bgn_spawn_period` | 0 | Pause in seconds between spawner passes. |
| `bgn_actors_max_teleports` | 10 | Maximum actor teleports per second. |
| `bgn_actors_teleporter` | 1 | Move eligible unseen actors instead of removing them. After a successful teleport, actors forget all enemies except wanted targets. |
| `bgn_spawn_radius` | 3000 | Radius used to find spawn points around players. |
| `bgn_spawn_block_radius` | 600 | No pedestrian spawns this close to any player. |
| `bgn_spawn_no_visibility_trace` | 0 | Skip the pedestrian cover trace: a spawn or teleport point in any player's field of view is rejected even behind an obstacle. |
| `bgn_vehicle_spawn_visibility_radius` | 2000 | Within this distance in a player's view direction vehicles spawn only when the whole car body (a grid of points over its size) is hidden behind cover; affects vehicles only. |
| `bgn_actor_unseen_time` | 30 | Seconds unseen by every player before normal recycling. The fast movement exception above also applies to over-limit actors. Zero permits immediate recycling out of sight. |
| `bgn_vehicle_takeover_delay` | 15 | Seconds after a BGN driver dies before a nearby actor may recover the car. Set to `0` to disable. |
| `bgn_vehicle_cleanup_time` | 120 | Cleanup timeout for an unseen BGN car left without a driver or failing to move more than 128 units from its anchor; `0` disables this additional cleanup. |

Pedestrian spawn and teleport checks test feet, chest and head against visible obstructions; vehicle spawns test a grid over the car body. A point in a player's view counts as covered only when the obstruction stops the sight line at least 40 units short of it, and the player's own car does not count as cover. Outside the view cone, points beyond the block radius remain eligible. Candidate checks do not yield midway. After a successful teleport the server briefly stops transmitting the body so clients do not draw it between the two positions. Busy actors (conversation, arrest, revival and scenic work), seated actors and locked states are protected from normal recycling. The unseen timeout applies to over-limit actors too; disabling the addon or an actor type follows its separate removal path. Vehicle cleanup checks the chassis against all players, including partially exposed cars and occupied seats.

## Wanted NPC tracking

**Modules → Wanted → Wanted NPC tracking distance** and the classic **Wanted** page show the effective distance (default **1000** units). For compatibility, `bgn_spawn_radius_visibility` stores twice that distance (default `2000`). This setting affects [wanted NPCs](wanted.md) only.

## Adding a page

```lua
-- client side, after Background NPCs is loaded
bgNPC.Menu.AddPage('my_addon', {
	title = { en = 'My addon', ru = 'Мой аддон' },   -- or '#phrase' from resource/localization, or plain text
	icon = 'background_npcs/vgui/menu/general.png',  -- optional: a white glyph on transparent, 64x64
	order = 1300,                                    -- built-in pages use 100..1200
	group = '#bgn.menu.group.client',                -- optional sidebar heading: '#bgn.menu.group.server' or your own
	hidden = true,                                   -- optional: not listed in the sidebar (open it with ShowPage; search still finds it)
	parent = 'modules',                              -- optional: the sidebar item shown as active while this page is open
	build = function(page)
		page:Section('Movement')
		page:Toggle('my_addon_enabled', 'Enable')
		page:Slider('my_addon_radius', 'Radius', 0, 5000, { help = 'In units.' })
		page:Button('Clear cache', 'my_addon_clear', { confirm = true, danger = true })
	end,
})
```

| Method | Notes |
| --- | --- |
| `page:Section(title, help, accent)` | Starts a titled card (`accent = true` tints it like the quick settings block); the following controls go into it. The heading appears with the first visible row. |
| `page:Toggle(cvar, label, opts)` | `opts.on_change(enabled)`. |
| `page:Slider(cvar, label, min, max, opts)` | `opts.decimals` (0), `opts.limit` — the max for typed values (they may pass `max`). The value is sent on release. |
| `page:Button(label, command or function, opts)` | `opts.text` caption, `opts.confirm` (true or a question), `opts.danger`, `opts.admin`. |
| `page:Color(label, { r, g, b }, opts)` | Three integer cvars. |
| `page:Choice(cvar, label, { { value, text }, ... }, opts)` | Segmented control for a few string values; `opts.on_change(value)`; `opts.get()` gives the active value when `cvar` is a console command. |
| `page:Note(text)` | A muted paragraph between cards. |
| `page:Row(label, help, server, cvar)` | An empty row: put your panel into `row.control`, it is placed on the right. `cvar` is searchable. |
| `page:Custom(function(panel) end)` | Any panel, docked at the top. Hidden while searching. |

An optional `def.available()` predicate controls sidebar, search and direct access. Return a truthy value to make the page available.
Search builds each available page with a filter: rows that don't match are created in a hidden panel, so `build`
functions need no changes. `page.filter` is set while searching (skip expensive work there if needed).

Common options: `help` (a `'#key'` label uses `'#key.help'` when it exists), `server` (default: the cvar is a
`bgNPC.CVars` setting; hides the control from non-admins). `opts.admin` does the same for buttons.

Other API: `bgNPC.Menu.Open(page)`, `ShowPage(page)`, `Close()`, `IsOpen()`, `RemovePage(id)`, `Confirm(text, on_yes, danger)`,
`Dialog(width, build)`, `Sound(name)`, `colors` (the current palette), `Builder` (add your own control methods).

## Other works

The last page (`other_works`, `order = math.huge`, `highlight = true` tints it in the sidebar) shows a random
page of the author's Workshop items: preview, title, short description, Subscribe (`steamworks.Subscribe`).
The page count is read from the first page. Previews are cached in `data/bgn_workshop/<id>.jpg|png`;
GIF previews are skipped. A failed load is not retried until the next map, the page says it couldn't load.
Any page can use `highlight = true`.

## Interface size and migration

`bgn_cl_ui_scale` (0.75 - 2, default 1, Settings, My settings) multiplies the menu scale, which otherwise follows the screen size (`Menu.Scale`); the menu reopens on change. Zoom is capped by screen width. Wide sliders and choices move below their labels when space is tight.

One-time migration (`systems/sh_settings_migration.lua`): while `bgn_settings_rev` (server) / `bgn_cl_settings_rev` (client) is 0, the settings that 2.x turned on by itself go back to the old behavior: ghost crowd off, `bgn_actor_body auto` -> `npc`, `bgn_brain auto` -> `fsm`. A client already in `bgn_mode new` keeps its choice.

## First start: setup wizard

On the first map (5 seconds after loading, while `bgn_mode_chosen` is 0) the setup wizard opens with every step (the same as `bgn_wizard all`), only for the owner of the game (singleplayer or the listen server host). `bgn_mode_chosen` is set to 1 at that moment. A player who joins a server is never greeted; the wizard stays available from the menu and the console.

The wizard (`ui/menu/cl_menu_wizard.lua`) shows a title, a short text, a looped clip and the controls of the step.
The controls are the settings rows (`Menu.NewBuilder`), so server rows are hidden from non-admins and a step
without a visible row is skipped. Changes apply at once; closing the wizard does not roll them back.

The wizard text is written in plain words, its controls have their own short labels (`bgn.wizard.<step>.*`) and no technical help text (`builder.nohelp`), and segmented choices sit under their label (`builder.stack`). The body step selects regular engine NPCs or NextBots. Brain, ghost crowd and scenic scenes have separate controls.
The client setting `bgn_mode` (default `classic`) determines which modern steps plain `bgn_wizard` hides.

Steps: crowd density, body, brain, ghost crowd, scenic scenes, wanted and arrest, voices and sound, vehicles. The *body*, *brain* and *ghost crowd* steps are
`advanced`: they show up on the first start and in `bgn_wizard all`, not in the plain `bgn_wizard`. Steps with
`modern = true` (body, brain, ghosts, scenic scenes) are skipped in Classic, except for `bgn_wizard all`.
The vehicles step has Workshop cards: Decent Vehicle (required) and a pack of three items (simfphys, GTA SA cars,
Background NPCs support) that is subscribed at once.

| Command | Opens |
| --- | --- |
| `bgn_wizard` | The wizard without the advanced steps |
| `bgn_wizard all` | The wizard with every step |
| `bgn_mode_chosen 0` | Nothing now: the wizard comes back on the next map |

The wizard can be opened from the **Quick settings** block and from My settings. The block is at the top of the General page until it is closed with its cross (`bgn_menu_quick_hidden`, a client setting), and also appears on Tools for admins.

## Classic spawn menu pages

Spawn menu → Options → Background NPCs also keeps the pages of the old versions (General, Actors, Spawn, Wanted, Arrest, Extensions, Optimization, Addons, Client, Workshop) for those who are used to them. They are generated from the `PAGES` table in `ui/settings/cl_classic_settings.lua`: an item is `{ kind, cvar_or_command, phrase_key, ... }` (`check`, `slider`, `button`, `actors`), a page marked `admin = true` shows a note to non-admins. Optimization hides server rows from players. Text comes from `resource/localization/<lang>/bgn_*.properties` (English and Russian, or the language chosen in the settings window). An item whose cvar or command no longer exists is skipped. The *Settings* page there opens the new window. Admin command `bgn_classic` / chat `!bgn_classic` applies the classic preset (`bgNPC.ClassicPreset` in `systems/sh_classic_mode.lua`, the same one the *Classic* mode uses).

Add a step: an entry of `STEPS` in `cl_menu_wizard.lua` (`id`, `clip`, `frames`, `labels`, `modern`, `advanced`,
`build(page)`) and the phrases `bgn.wizard.<id>` and `bgn.wizard.<id>.desc` (plus `.l1` / `.l2` for the labels).

### Clips

GMod can't play video, so a clip is a frame atlas: `materials/background_npcs/wizard/<clip>.jpg`, 2048x2048,
5 columns of 384x216 frames, 45 frames played at 10 fps. With `labels` the first label is shown over the first half
of the frames and the second over the rest ("before" / "after"). A missing atlas draws a plain placeholder.

`python tools/make_wizard_clips.py <addon root> <clip> <frames dir> [<frames dir> ...]` builds an atlas: every
folder gives an equal share of the frames (two folders: before, after), the first two frames of each folder are
dropped. The clips were recorded in game on gm_bigcity_improved: a fixed time step (`host_framerate 10`), a
screenshot per frame, a free camera and hand-made scenes (NPCs placed in front of the camera, a staged
firefight, a chase with the wanted level set).

## Crowd density

The Crowd page and the setup wizard offer a preset that sets
`bgn_max_npc` (type limits follow it), `bgn_ghost_crowd_max` and `bgn_cl_ghost_crowd_max`. It works on any server,
by who presses it: an **admin** changes the server limits and his own ghosts; a **player** changes only his own ghosts
(`bgn_cl_ghost_crowd_max`), and only while the server does not run the ghost crowd (`bgn_ghost_crowd 0`). When the
server runs the ghosts and the player is not an admin, the preset and ghost steps are hidden.

| Preset | Population scale | Ghost cap per mode |
| --- | ---: | ---: |
| `low` | 25 | 0 |
| `medium` (registered defaults) | 35 | 40 |
| `high` | 60 | 80 |
| `ultra` | 100 | 150 |

Example in the client console: `bgn_crowd_density low`.

The population scale feeds the percentage quotas. Each enabled type uses its own quota, including any fixed quotas. No preset is selected when the preset values were changed by hand. Presets: `DENSITY` in `ui/menu/cl_menu_pages.lua`.

## Setting change notices

Every change of a setting shows a notice in the bottom right corner, drawn above the menus: a **blue** *SERVER*
plate (`#03a9f4`) for a server setting (also one changed by the testing mode's *Fix* button), announced to all players
after the server has applied it, and an **amber** *CLIENT* plate (`#dea909`) for a `bgn_cl_*` setting, shown only to its
player. A plate has the name and `old > new`; every change gets a plate (no cap, the stack grows upwards), a plate lives 6 seconds and they leave one by one in the
order they came; every switch makes a new plate, while a slider changed again updates its own plate in place instead of stacking new ones, and the limits that
the mod rewrites by itself after `bgn_max_npc` are not announced. If an admin's copy is stale, the server sends the real
value back quietly.

The notices are standalone (`core/sh_notice.lua`): the file is included first, has its own network string, language
check and drawing, and a drawing error is caught, so a failure of any later script cannot silence them. For your own
cvar call `bgNPC.Notice.Watch(name)` (server cvar: everybody sees it; client cvar: its player).

## Optional addons on SERVER

* `bgn_module_artagdoll` (0) enables [rescue of living Artagdoll casualties](medics.md).
* `bgn_module_stormfox2` defaults to 0. At 1, rain or night halves each type limit, rounded to the nearest integer. The normal unseen-actor recycler checks the current cap, so clearing weather leaves no pending weather removals. The stored limit stays unchanged.
* `bgn_module_arc9_weapon_replacement`, `bgn_module_arccw_weapon_replacement` and `bgn_module_tfa_weapon_replacement` default to 0. For weapon-capable NPCs enable a module, install guns and enable `arc9_npc_autoreplace` or ArcCW’s NPC replacement setting as applicable. TFA accepts spawnable, non-admin magazine firearms with positive clip size and pistol, SMG1, AR2, buckshot, 357 or sniperround ammo. Melee, grenades, bows, explosive launchers and guns with custom ammo outside this list are excluded. The same check applies to pickups and BGN weapon grants. BGN uses ARC9 and ArcCW’s own weapon pools and tries another enabled base on an empty pool. Stunsticks and crowbars stay intact. The addons can also run their own spawn hooks independently.
* With `bgn_drop_money` and `bgn_module_n2money` enabled, a nonzero actor reward spawns `ent_money`. The addon's clipboard mode (`NO_CSS_MODE = 1`) works without the CSS model.
* Police System needs the arrest hook and helper methods. Missing dependencies leave normal arrest handling in place. [Troubleshooting](../troubleshooting.md) covers setup.

DarkRP owns player arrests and money drops when installed as the active gamemode. In Sandbox with `bgn_enable_police_system_support` and Police System 1.3 enabled, players use the addon’s surrender handler and NPCs use its arrest entity.

## Spawn Area

As an admin, equip **Spawn Area** under **Background NPCs Editor**. Left-click two opposite corners or use `//pos1` and `//pos2` at your feet. Two level floor clicks give the box 128 units of height. Click **Create zone** to save those corners for the current map. Enter a unique name or leave it blank to get the next available name, such as **Zone 1**. Open **Zone Manager** to set the color, comma-separated tags, and spawn rules. Use **Clear selection** or right-click to start with fresh corners. [Map duplications and Workshop packs](navigation.md#console) also carry saved zones. Select a saved name to edit it. A different name saves a copy.

Type part of a tag in either list to filter both lists and the colored world outlines and labels. Clear the filter to see everything.

| Goal | Settings |
| --- | --- |
| Allow walking through without spawning | Check **Block spawning by default** and leave all types on **Zone default**. |
| Police station | Block by default and set police to **Maintain** with the desired count. |
| Office for workers only | Block by default and select **Allowed** for a configured worker type, or **Maintain** for a target. |
| Exclude one type | Leave the default open and choose **Blocked** for that type. |

**Maintain** (1–200) gives underfilled boxes priority when spawning or recycling. Once the target is met, automatic placement of that type stops inside. With **Block spawning by default** and at least one positive **Maintain** target, the box also controls ordinary pedestrian walks. Blocked types outside avoid destinations inside. Maintained types inside pick local destinations. Graph routes apply the same rules to intermediate nodes. **Allowed** types can pass freely. A simple no-spawn box still permits passage. Combat, pursuits and manual orders can cross the boundary.

Automatic recycling keeps the local patrol up to its target, subject to removal and population limits. Set `bgn_npc_type_max_police` to at least 10 for ten officers. Changing `bgn_max_npc` recalculates type limits from configuration. Every overlapping box must permit placement. Manual player spawns are exempt. If a room stays empty, check walk points, visibility, player distance, type availability, wanted requirements and global limits. A target cannot reserve slots already used elsewhere.

Combat defaults to continued spawning. Choose a 30-second pause after the latest hit or stop until the zone is saved again or the map reloads. A hit means actual damage between distinct players, NPCs or NextBots with either participant inside. Misses do not trigger it. Other spawn restrictions still apply.
