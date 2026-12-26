# Actor configuration options

Define types in a shared [config module](Creating-Custom-NPCs.md). Built-in definitions are under `lua/background_npcs_core/config/actors/`. The source registers initial type switches and quotas from raw fields, and each actor receives a copy of the resolved configuration for its behavior. Saved console values can override the initial quota.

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
| <a id="fullness"></a>`fullness` | number | Percent of the population scale `bgn_max_npc`, rounded to an actor count. Use 0–100. Takes priority over `limit` on this definition. |
| <a id="limit"></a>`limit` | number | Fixed default count when the raw definition has no `fullness`. If both are absent, the default is zero. |
| <a id="wanted_level"></a>`wanted_level` | number | Level 1–5 for a response type. If wanted mode is off or the level is unreachable with level growth off, the type can spawn normally. |
| <a id="respawn_delay"></a>`respawn_delay` | number | Seconds for the type's death-replacement queue. `0` gives no delay; use a number even when overriding an inherited value. |
| <a id="validator"></a>`validator` | function | `validator(data, actor_type)` can return `false` to skip the current automatic pedestrian spawn. General manual `SpawnActor` has separate checks. |

## Appearance, equipment and reactions

| Field | Type | Contract |
| --- | --- | --- |
| <a id="models"></a>`models` | list | Installed `.mdl` paths. Use a list for a single class or a table keyed by class for a multiple-class definition. Global random models and model hooks use separate paths. |
| <a id="default_models"></a>`default_models` | boolean | When a valid configured model is available, `true` keeps the engine model 20% of the time. See the [model override example](Modification-of-Existing-NPCs.md). |
| <a id="random_skin"></a>`random_skin` | boolean | Randomize a model's skin when supported. |
| <a id="random_bodygroups"></a>`random_bodygroups` | boolean | Randomize bodygroups when supported. |
| <a id="health"></a>`health` | number / table | Fixed starting health or an inclusive integer range `{ min, max }`. An absent value leaves the entity's health setup in place. |
| <a id="money"></a>`money` | number / table | Death reward or an inclusive integer range `{ min, max }`. Requires enabled money drops and a `BGN_DropMoney` handler. |
| <a id="weapons"></a>`weapons` | list | Weapon classes from which the actor makes its configured selection. |
| <a id="getting_weapon_chance"></a>`getting_weapon_chance` | number / false | Percent chance to select from `weapons`. `false` or omission skips the chance roll. |
| <a id="persistent_weapon"></a>`persistent_weapon` | string / false | Fallback firearm class; keep a weapon equipped even in calm states. `false` can override inheritance. |
| <a id="weapon_skill"></a>`weapon_skill` | enum | GMod `WEAPON_PROFICIENCY_*` value. NextBot bodies use it for spread. |
| <a id="team"></a>`team` | list | Team IDs, such as `residents`, `police` or `bandits`. An actor can belong to multiple teams. |
| <a id="relationship"></a>`relationship` | table | Disposition overrides under keys such as `@player`, `@actor`, `@team` and `@npc`. Values include `D_HT`, `D_LI`, `D_NU`. |
| <a id="at_random"></a>`at_random` | table | Relative weights by state ID for calm action selection, for example `{ walk = 80, idle = 20 }`. |
| <a id="at_damage"></a>`at_damage` | table | Relative weights for reactions to damage to this actor. |
| <a id="at_protect"></a>`at_protect` | table | Relative weights for reactions to harm to an ally. |
| <a id="disable_states"></a>`disable_states` | boolean | `true` blocks ordinary state transitions. Forced transitions have separate rules. |
| <a id="replics"></a>`replics` | table | Maps `state_names` and `state_groups` to phrase group IDs. [Voices and phrase tables](../systems/voices.md) |
| <a id="bsmod_damage_animation_disable"></a>`bsmod_damage_animation_disable` | boolean | Prevents optional BSMod damage animations for this actor. |

## Vehicle configuration

| Field | Type | Contract |
| --- | --- | --- |
| <a id="vehicles"></a>`vehicles` | list | Registered vehicle class IDs. Availability depends on the installed base, vehicle and [driving provider](../systems/vehicles.md). |
| <a id="max_vehicle"></a>`max_vehicle` | number | Initial vehicle cap from this type's raw definition. Defaults to zero. |
| <a id="vehicle_group"></a>`vehicle_group` | string | Vehicle affiliation used when choosing whether an actor may use a car. |
| <a id="vehicle_multiply_speed"></a>`vehicle_multiply_speed` | table | Speed multipliers by state group, such as `{ danger = 4 }`. |
| <a id="enter_to_exist_vehicle_chance"></a>`enter_to_exist_vehicle_chance` | number | Percent chance to use an eligible existing vehicle as part of recycling. |
| <a id="vehicles_random_color"></a>`vehicles_random_color` | boolean / string | `true` to tint spawned vehicles, `false` to disable, `'white'` to tint only initially white entities. The model must support entity color. |
| <a id="vehicles_strict_color_chance"></a>`vehicles_strict_color_chance` | number | Percent chance to use a subdued color when random paint applies. |
| <a id="vehicles_random_skin"></a>`vehicles_random_skin` | boolean | Random skin for the newly spawned car when its model has a choice. |
| <a id="vehicles_random_bodygroups"></a>`vehicles_random_bodygroups` | boolean | Random bodygroups for the newly spawned car. |
| <a id="protected_vehicle_crew"></a>`protected_vehicle_crew` | boolean | Defaults to `false`. While an intact vehicle protects the crew, normal AI exits and occupant damage are blocked. Forced exits are possible. |

<a id="legacy-range-fields"></a>

Reaction weights need no total of 100. Core does not read the retired `at_random_range`, `at_damage_range` or `at_protect_range` fields.

## spawn_danger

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
- A string such as `spawn_danger = 'patrol'` uses `bgNPC.cfg.spawn_danger_groups.patrol` if defined. Otherwise the defaults are 1500 units and 60 seconds. An inline table supplies its own limits. Each missing or invalid limit, including an unregistered ConVar, falls back to its default.
- `duration = 0` prevents new areas. The server sets expiry at death. Radius ConVar changes apply immediately. A zero duration ConVar suspends existing restrictions until re-enabled within their original lifetime.
- `false` opts out even with inheritance. When absent after inheritance, the first team matching `bgNPC.cfg.spawn_danger_teams` applies (default `bandits`). The `medics` group uses [medic settings](../systems/medics.md).

## Current behavior and gang fields

| Field | Value | Purpose |
|---|---|---|
| `brain` | `fsm / goap` | Brain under bgn_brain=auto; a forced cvar takes precedence. |
| `carry_items` | `false / table` | `{ chance = 5, items = { 'ration', 'suitcase', 'newspaper' }, drop_lifetime = 30 }`: rare items on unarmed actors; enables a per-type checkbox. See [carry rules](Modification-of-Existing-NPCs.md#carried-items). |
| `goap_set` | `police / gangster / citizen` | GOAP goal set; otherwise derived from teams. |
| `gang` | `string` | Gang identity for alliance, visible-ally support and pack walking. |
| `heavy_chance` | `35` | Heavy member percentage for built-in gangs. |
| `light_weapons` | `table` | Light member weapon classes. |
| `heavy_weapons` | `table` | Heavy member weapon classes. |
| `mechanics` | `table` | Per-actor subsystem flags; see below. |

Built-in `mechanics` flags default to true: `movement_controller`, `use_vehicle`, `call_for_help`, `fear`, `fear_scream`, `enemies_controller`, `targets_controller`, `states_controller`, `animator_controller`, `enhanced_npc_ignore`, `inpc_ignore`.

An explicit boolean `false` disables that mechanic; missing/non-boolean values use its default. For
`inpc_ignore = false`, the core does not set the iNPC ignore flag during creation. Existing actors keep their copies.
With `regeneration = true`, `regeneration_time` sets the interval (default 1 second) and
`regeneration_max_health` sets the ceiling (default entity max health). Regeneration adds one HP per interval
and never reduces health that already exceeds the ceiling.

Combat support, cvar defaults and models: [gangs](../systems/gangs.md). Sources: `actor/sh_actor.lua`, `config/actors/sh_gangs.lua`, `brain/sv_brain.lua`.
