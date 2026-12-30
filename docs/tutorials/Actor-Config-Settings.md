# Actor configuration options

Define types in a shared [config module](Creating-Custom-NPCs.md). Built-in definitions are under `lua/background_npcs_core/config/actors/`. The source registers initial type switches and quotas from raw fields, and each actor receives a copy of the resolved configuration for its behavior. Saved console values can override the initial quota.

Try the [Station porter](../examples.md#station-porter) to see how an inherited type can replace a weapon list, carry a briefcase and appear only on request. Use `bgn_config_view doc_porter` as an admin to see the resolved table.

<a id="inherit"></a>

## Reuse a definition

Set `inherit = 'citizen'` to copy fields that are absent. Explicit `false` overrides inheritance for a field where the consumer accepts it. `team = '@citizen'` copies just that field. A reference such as `'@citizen@police'` uses the first available scalar, or combines tables by appending indexed values and filling absent keyed values. Use acyclic references. Edit the original definitions and clear the config cache before creating new actors. Existing actors keep their copies.

## Identity and limits

| Field | Type | Contract |
| --- | --- | --- |
| <a id="enabled"></a>`enabled` | boolean | Initial per-type enable switch; absent is off. |
| <a id="class"></a>`class` | string / list | Engine NPC class or a list of class choices. Required by `SetActor`. The body setting can substitute a NextBot. |
| <a id="name"></a>`name` | string | Display name of the type in menus. |
| `menu_names` | table | Optional localized names for the NPC types page. The menu uses them only while `name` matches one of the translations. |
| `icon` | string | Material path for the actor's spawn-menu icon. Without it the menu uses the NPC class icon. |
| `menu_sliders` | list of tables | Each `{ cvar, label, min, max }` adds a slider to this type's own card in [NPC types](../systems/menu.md). Use a registered ConVar, a literal or `#phrase` label and numeric bounds with `min < max`. Inherited entries do not add controls to the child card. |
| <a id="fullness"></a>`fullness` | number | Percent of the population scale `bgn_max_npc`, rounded to an actor count. Use 0–100. Takes priority over `limit` on this definition. |
| <a id="limit"></a>`limit` | number | Fixed default count when the raw definition has no `fullness`. If both are absent, the default is zero. |
| <a id="wanted_level"></a>`wanted_level` | number | Level 1–5 for a response type. If wanted mode is off or the level is unreachable with level growth off, the type can spawn normally. |
| <a id="respawn_delay"></a>`respawn_delay` | number | Seconds for the type's death-replacement queue. `0` gives no delay; use a number even when overriding an inherited value. |
| <a id="validator"></a>`validator` | function | `validator(data, actor_type)` can return `false` to skip the current automatic pedestrian spawn. General manual `SpawnActor` has separate checks. |

## Appearance, equipment and reactions

| Field | Type | Contract |
| --- | --- | --- |
| <a id="models"></a>`models` | list / table | Installed `.mdl` paths. A flat list is shared by all classes in `class`. A list keyed by the selected class takes precedence when present. Model hooks can override the result. |
| <a id="default_models"></a>`default_models` | boolean | When a valid configured model is available, `true` keeps the engine model 20% of the time. See the [model override example](Modification-of-Existing-NPCs.md). |
| `random_model` | boolean | Pick from matching entries in Garry's Mod's `NPC` list. `bgn_all_models_random` can enable this path regardless of the field. |
| <a id="random_skin"></a>`random_skin` | boolean | Randomize a model's skin when supported. |
| <a id="random_bodygroups"></a>`random_bodygroups` | boolean | Randomize bodygroups when supported. |
| `nicks` / `gender` | list / string | The actor picks a name from nonempty `nicks` before consulting the built-in name pools. `gender` supplies the pool only if no pool exists for the model-derived gender. |
| <a id="health"></a>`health` | number / table | Fixed value or inclusive integer range `{ min, max }`. The selected value sets both current and maximum health. An absent value leaves the entity's health setup in place. |
| <a id="money"></a>`money` | number / table | Death reward or an inclusive integer range `{ min, max }`. Requires enabled money drops and a `BGN_DropMoney` handler. |
| <a id="weapons"></a>`weapons` | list | Weapon classes from which the actor makes its configured selection. |
| <a id="getting_weapon_chance"></a>`getting_weapon_chance` | number / false | Percent chance to select from `weapons`. `false` or omission skips the chance roll. |
| <a id="persistent_weapon"></a>`persistent_weapon` | string / false | Fallback firearm class; keep a weapon equipped even in calm states. `false` can override inheritance. |
| <a id="weapon_skill"></a>`weapon_skill` | enum | GMod `WEAPON_PROFICIENCY_*` value. NextBot bodies use it for spread. |
| <a id="team"></a>`team` | list | Team IDs, such as `residents`, `police` or `bandits`. An actor can belong to multiple teams. |
| <a id="relationship"></a>`relationship` | table | Dispositions such as `D_HT`, `D_LI` and `D_NU`. For other actors the `@team` or `@actor` key takes precedence over the entity class. For other entities an exact class key takes precedence over `@player` or `@npc`. |
| <a id="at_random"></a>`at_random` | table | Relative weights by state ID for calm action selection, for example `{ walk = 80, idle = 20 }`. |
| <a id="at_damage"></a>`at_damage` | table | Relative weights for reactions to damage to this actor. |
| <a id="at_protect"></a>`at_protect` | table | Relative weights for reactions to harm to an ally. |
| `start_random_state` / `start_state` | boolean / string | About one second after initialization, choose from `at_random` or enter a specific state. When omitted, the random flag follows the presence of `at_random`. Set it to `false` to use `start_state`. Body changes and danger can skip the delayed step. The Sandbox spawn menu also requests a random state immediately after spawning. |
| <a id="disable_states"></a>`disable_states` | boolean | `true` blocks ordinary state transitions. Forced transitions have separate rules. |
| <a id="replics"></a>`replics` | table | Maps `state_names` and `state_groups` to phrase group IDs. [Voices and phrase tables](../systems/voices.md) |
| <a id="bsmod_damage_animation_disable"></a>`bsmod_damage_animation_disable` | boolean | Prevents optional BSMod damage animations for this actor. |

## Vehicle configuration

| Field | Type | Contract |
| --- | --- | --- |
| <a id="vehicles"></a>`vehicles` | list | Registered vehicle class IDs. Availability depends on the installed base, vehicle and [driving provider](../systems/vehicles.md). |
| <a id="max_vehicle"></a>`max_vehicle` | number | Initial vehicle cap from this type's raw definition. Defaults to zero. |
| <a id="vehicle_group"></a>`vehicle_group` | string | Vehicle affiliation. A DV group can use `group\|ai_class\|ai_type\|passengers`. For example, `residents\|npc_decentvehicle\|default\|1-3` requests one to three passengers in addition to the driver, limited by free seats. |
| `vehicles_offset_position` / `vehicles_offset_angles` | Vector / Angle / table | Offsets applied when spawning DV vehicles. Use one `Vector` or `Angle` for all vehicles, or map vehicle class IDs to individual offsets. |
| <a id="enter_to_exist_vehicle_chance"></a>`enter_to_exist_vehicle_chance` | number | Percent chance to use an eligible existing vehicle as part of recycling. |
| <a id="vehicles_random_color"></a>`vehicles_random_color` | boolean / string | `true` to tint spawned vehicles, `false` to disable, `'white'` to tint only initially white entities. The model must support entity color. |
| <a id="vehicles_strict_color_chance"></a>`vehicles_strict_color_chance` | number | Percent chance to use a subdued color when random paint applies. |
| <a id="vehicles_random_skin"></a>`vehicles_random_skin` | boolean | Random skin for the newly spawned car when its model has a choice. |
| <a id="vehicles_random_bodygroups"></a>`vehicles_random_bodygroups` | boolean | Random bodygroups for the newly spawned car. |
| <a id="protected_vehicle_crew"></a>`protected_vehicle_crew` | boolean | Defaults to `false`. While an intact vehicle protects the crew, normal AI exits and occupant damage are blocked. Forced exits are possible. |

<a id="legacy-range-fields"></a>

Reaction tables accept positive weights, including fractions. Zero and nonnumeric entries are ignored. Core does not read the retired `at_random_range`, `at_damage_range` or `at_protect_range` fields.

<a id="vehicle_multiply_speed"></a>

Some built-in definitions still contain `vehicle_speed` and `vehicle_multiply_speed`. The DV controller reads these from the live driver object. Core currently does not copy the fields from the actor definition, so editing those rows does not tune the vehicle.

## spawn_danger {#spawn_danger}

When an actor dies, the server blocks spawns of its group around the death position. The **victim** determines the limits. Two types in one group can create areas of different sizes. Areas expire on timeout, tracked killer death or map cleanup.

In shared config after registering the types, give two types a shared radius slider and a fixed duration.

```lua
bgNPC.CVars.Register('bgn_patrol_radius', 2500, 'Patrol danger radius', 0, 5000)
bgNPC.cfg:EditActor('police', {
  spawn_danger = {group = 'patrol', radius = 'bgn_patrol_radius', duration = 90},
})
bgNPC.cfg:EditActor('thief', {spawn_danger = '@police'})
```

- For a fixed radius use a number such as `radius = 2500` and omit ConVar registration. A table requires a nonempty string `group`.
- A string such as `spawn_danger = 'patrol'` uses `bgNPC.cfg.spawn_danger_groups.patrol` if defined. Otherwise the defaults are 1500 units and 60 seconds. An inline table supplies its own limits. Each missing or invalid limit, including an unregistered ConVar, falls back to its default. `radius_cvar` and `duration_cvar` are aliases used only when the corresponding canonical key is absent. `radius_help` supplies help text for the radius slider.
- `duration = 0` prevents new areas. The server sets expiry at death. Radius ConVar changes apply immediately. A zero duration ConVar suspends existing restrictions until re-enabled within their original lifetime.
- `false` opts out even with inheritance. When absent after inheritance, the first team matching `bgNPC.cfg.spawn_danger_teams` applies (default `bandits`). The `medics` group uses [medic settings](../systems/medics.md).

## Current behavior and gang fields

| Field | Value | Purpose |
|---|---|---|
| `brain` | `fsm / goap` | Brain under bgn_brain=auto; a forced cvar takes precedence. |
| `carry_items` | `false / table` | `chance` is a percent roll. `items` lists item IDs, filtered by body and model. A table enables a per-type checkbox. `drop_lifetime` is in seconds (default 30, minimum 1) and applies only to physical drops. The three built-in items do not normally produce them. [Carry rules](Modification-of-Existing-NPCs.md#carried-items) |
| `goap_set` | `police / gangster / citizen` | GOAP goal set; otherwise derived from teams. |
| `gang` | `string` | Gang identity for alliance, visible-ally support and pack walking. |
| `heavy_chance` | `35` | Heavy member percentage for built-in gangs. |
| `light_weapons` | `table` | Light member weapon classes. |
| `heavy_weapons` | `table` | Heavy member weapon classes. |
| `mechanics` | `table` | Per-actor subsystem flags; see below. |
| `zombie_mode` | boolean | Opt this type into the server's zombie behavior, including hostility to players and actors outside its teams. The built-in zombie type enables it. |

Built-in `mechanics` flags default to true: `movement_controller`, `use_vehicle`, `call_for_help`, `fear`, `fear_scream`, `enemies_controller`, `targets_controller`, `states_controller`, `animator_controller`, `enhanced_npc_ignore`, `inpc_ignore`.

An explicit boolean `false` disables that mechanic; missing/non-boolean values use its default. For
`inpc_ignore = false`, the core does not set the iNPC ignore flag during creation. Existing actors keep their copies.
With `regeneration = true`, `regeneration_time` sets the interval (default 1 second) and
`regeneration_max_health` sets the ceiling (default entity max health). Regeneration adds one HP per interval
and never reduces health that already exceeds the ceiling.

Combat support, cvar defaults and models: [gangs](../systems/gangs.md). Sources: `actor/sh_actor.lua`, `config/actors/sh_gangs.lua`, `brain/sv_brain.lua`.

## Shared configuration tables {#shared-config-tables}

Patch these in a shared `custom_modules/config/` file, after the built-in definitions load. Console settings and commands are listed in [Settings and commands](../reference/settings.md).

| Table under `bgNPC.cfg` | Shape and use |
| --- | --- |
| `actors` | Map of type IDs to source definitions. Register a new type with `bgNPC.cfg:SetActor(id, data)`. Assign a new list to replace it completely, as in the [model example](Modification-of-Existing-NPCs.md). |
| `spawn_danger_groups` / `spawn_danger_teams` | Maps of group ID to limits, and team ID to fallback group. See [`spawn_danger`](#spawn_danger). |
| `player` | `team_parents`, `team_names_parents` and `usergroup_parents` map actor team IDs to lists of game team IDs, game team names and usergroups, respectively. The server matches them when assigning player alliances. |
| `melee_weapons` | List of class IDs Core treats as melee, for example `weapon_crowbar`. Used by combat and firearm selection. |
| `shotsound` | `whitelist_weapons` excludes weapon classes from the optional shot-sound reaction. `sound_name_found` lists Lua patterns tested against the sound name. [Perception settings](../systems/brains.md#perception) |
| `ambient` | Client list of `{ count, sound, volume }` entries. The highest threshold met by visible actors within 1000 units wins. `sound` is the asset path and `volume` defaults to `1`. |
| `sit_chairs` | List of seat definitions with `models` and position/angle callbacks. Used by sitting and scenic placement. [Placement and poses](../systems/scenic.md#placement-and-pose-rules) |
| `conversations` / `scenic` | Conversation scripts and scene definitions. See [Conversations](../systems/conversations.md) and [Adding a scene](../systems/scenic.md#adding-a-scene). |
| `wanted` / `arrest` | Wanted levels and display assets, and arrest notification text and sounds. See [Wanted](../systems/wanted.md) and [Arrest](../systems/arrest.md) for the associated settings. |
