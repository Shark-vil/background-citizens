# Settings and commands

Use this page to look up common Core settings and administrative commands. For click-by-click instructions, see [Configure the game](../tutorials/Change%20basic%20configuration.md).

A **ConVar** is a named console setting. Enter its name to inspect it, or enter its name followed by a value, for example `bgn_cl_voices 0`. In the tables, `0/1` means off/on. Distances use Hammer units (the game's map coordinates). Ranges marked **menu** describe the slider bounds.

- **Server settings** registered through `bgNPC.CVars` are saved by the server. Change them from the server console or, with admin privileges, from the client menu or console. Clients receive a synchronized copy.
- **Local settings** in the table are archived on the player's machine. They affect that client. The server can still control shared features such as voice language or server ghosts.
- A saved override can differ from the registered default. The server can reapply values from its startup configuration.

## Population and behavior

These are server settings. Changes take effect during play, subject to the next spawn, update or recycling pass as applicable.

| ConVar | Default | Values and effect |
| --- | --- | --- |
| `bgn_enable` | `1` | `0/1`. Controls ordinary automatic population. See [what stays active](../tutorials/Change%20basic%20configuration.md#pause-automatic-population). |
| `bgn_max_npc` | `35` | Population scale (integer, menu 0–200). Changing it recomputes type quotas. Fixed and manually configured quotas can make the total differ from the scale. |
| `bgn_npc_type_<type>` | From `enabled` | `0/1` for a registered actor type, for example `bgn_npc_type_citizen`. Controls its automatic population. |
| `bgn_npc_type_max_<type>` | From `fullness` or `limit` | Integer per-type cap. `0` prevents ordinary automatic spawning of that type. See [type settings](../tutorials/Actor-Config-Settings.md#fullness). |
| `bgn_npc_vehicle_max_<type>` | From `max_vehicle`, otherwise `0` | Integer per-type vehicle cap; requires [Decent Vehicle](../systems/vehicles.md) and suitable assets/routes. |
| `bgn_carry_items_<type>` | `1` where registered | `0/1` for types with a resolved `carry_items` table. Affects new eligible actors. |
| `bgn_disable_weapon_<type>` | `0` | `0/1`. Blocks normal selection from the type's weapons list and ordinary weapon pickup. A persistent fallback is configured separately. Types with a configured weapons list expose it in **Population → NPC types**. |
| `bgn_pick_up_weapons` | `0` | `0/1`. Lets eligible unarmed actors seek a dropped weapon during combat. |
| `bgn_nextbot_jump` | `0` | `0/1`. Allows NextBot jumps for stuck recovery and vehicle impacts. |
| `bgn_actor_body` | `npc` | `npc`, `nextbot`, `auto` (resolves to `npc`). Applies to new bodies. Reload the map to start with a fresh population. |
| `bgn_brain` | `fsm` | `fsm`, `goap`, `auto` ([per-type brain, then weapon-based fallback](../systems/brains.md#choosing-a-brain)). Rebuilds existing brains when changed. |
| `bgn_peaceful_mode` | `0` | `0/1`. Applies the peaceful-mode reaction rules and clears existing actor enemies when enabled. |
| `bgn_friend_mode`, `bgn_agressive_mode` | `0` each | `0/1`. Change actors' player relationship/reaction logic. `agressive` is the actual identifier. |
| `bgn_enable_wanted_mode` | `1` | `0/1`. Controls normal wanted logic. Changing it clears current wanted records. |
| `bgn_arrest_mode` | `1` | `0/1`. Gates arrest mechanics. For timings, see [Arrest](../systems/arrest.md). |
| `bgn_disable_dialogues` | `0` | `0/1`. `1` blocks new [conversations](../systems/conversations.md). |
| `bgn_dialogue_chance` | `50` | Integer from 0 to 100. Percent chance to look for partners after choosing dialogue. 0 blocks new conversations. 100 restores the original behavior. |
| `bgn_module_replics_enable` | `1` | `0/1`. Display overhead lines. |
| `bgn_module_replics_language` | `auto` | `auto`, `english`, `russian`. A forced language overrides the client voice/line language. |
| `bgn_ghost_crowd`, `bgn_ghost_crowd_max` | `0`, `40` | Server [ghost mode](../systems/ghost-crowd.md) switch and shared figure cap (menu 0–150). |
| `bgn_scenic`, `bgn_scenic_max`, `bgn_scenic_period` | `1`, `4`, `30` | [Scenes](../systems/scenic.md) switch, active cap (menu 0–20) and seconds between automatic placement attempts (menu 5–300). |

For spatial limits and controls, use [Spawning](../systems/menu.md#spawn-and-recycling-settings), [zones](../systems/menu.md#spawn-area) and [navigation](../systems/navigation.md#console). Module-specific settings live with [wanted](../systems/wanted.md), [medics](../systems/medics.md), [vehicles](../systems/vehicles.md) and [optional integrations](../systems/menu.md#optional-addons-on-server).

## Performance and local preferences

| ConVar | Where | Default | Values and effect |
| --- | --- | --- | --- |
| `bgn_walk_quota`, `bgn_walk_limit` | Server | `1`, `-1` | Enable the idle walking quota; set slots (`-1` automatic, `0` unlimited, menu up to 64). |
| `bgn_lod_near_radius`, `bgn_disable_logic_radius` | Server | `2500`, `500` | Full-rate distance and dormant-logic distance threshold, respectively. See [actor update tiers](../systems/brains.md#lod). |
| `bgn_tasks_budget_ms` | Each realm | Server `3`, client `1.5` | `0.1`–`50` ms; archived scheduler budget. This governs scheduled work and is not a measured per-frame cost for the entire addon. |
| `bgn_cl_field_view_optimization`, `bgn_cl_field_view_optimization_range` | Client | `1`, `500` | Local visibility optimization switch and minimum distance for its check (menu 0–2000). |
| `bgn_cl_ghost_crowd`, `bgn_cl_ghost_crowd_max` | Client | `0`, `40` | Local ghost switch and cap (menu 0–150). Server ghost mode overrides both. |
| `bgn_cl_ambient_sound`, `bgn_cl_voices` | Client | `1`, `1` | Separate `0/1` switches for crowd noise and actor voice playback. |
| `bgn_cl_ui_language`, `bgn_cl_voice_language` | Client | `auto` each | `auto`, `english`, `russian`. UI language is independent from the voice/line preference. |
| `bgn_menu_dark`, `bgn_cl_ui_scale` | Client | `1`, `1` | Dark-mode switch and scale multiplier (0.75–2, subject to window fit). |

## Command index

In this table, **admin** includes superadmins. **Server console** means the dedicated-server terminal or hosting panel.

| Syntax | Where / who | Result |
| --- | --- | --- |
| `bgn_menu [page]`, `bgn_wizard [all]` | Client, any player | Open Settings or the setup wizard. Example `bgn_menu sound`. Server controls inside still require admin. |
| `bgn_crowd_density low\|medium\|high\|ultra` | Client | Changes caps according to [player authority](../systems/menu.md#crowd-density). |
| `bgn_classic` | Admin client or server console | Apply the current Core's Classic preset. Local changes apply only to an in-game caller. |
| `bgn_reset_cvars_to_factory_settings` | Admin client | Apply the [factory reset](../tutorials/Change%20basic%20configuration.md#restore-default-settings) for the covered values. |
| `!bgnclassic` / `!bgnv2` | Superadmin in chat | [Switch versions](../migration.md#running-the-113-classic-core) and restart the map for everyone. Core asks for confirmation. Legacy returns immediately. |
| `bgn_loader [core\|legacy]` | Superadmin client or server console | Select the core for the next map. No argument reports usage in the server console. [Legacy](../migration.md#running-the-113-classic-core) |
| `bgn_config_view <type>` | Admin client or server console | Print the resolved config, for example `bgn_config_view citizen`. For an in-game caller it prints in both realms. |
| `bgn_config_reload` | Admin client or server console | Clear the resolved config cache on server and clients. |
| `bgn_scripts_reload` | Admin client or server console | Rerun the addon script loader on server and clients, and reload navigation on the server. Use a fresh map for validating changed bodies or saved world state. |
| `bgn_print_spawned_actors_count [type]` | Admin client or server console | Print the actor count. The caller's client count can differ from the server count. |

See [route commands](../systems/navigation.md#console) and [diagnostics](../systems/testing.md) for their arguments, scope and examples.

**Source map.** `lua/background_npcs_core/cvars/` defines the main values and registrations, `core/sh_cvars.lua` handles synchronization, `commands/sh_cmd_config.lua` owns config commands and `ui/menu/` binds the settings pages. System-specific settings are registered alongside their owning code.
