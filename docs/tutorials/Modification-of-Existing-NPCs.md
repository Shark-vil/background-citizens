# Editing existing actors

Create a shared file in `custom_modules/config`, as described in [creating an actor](Creating-Custom-NPCs.md). For scalar fields use:

```lua
bgNPC.cfg:EditActor('citizen', { health = 80, random_skin = true })
```

`EditActor` merges data through `table.Merge`, including nested tables. To replace whole model, team or reaction lists, assign a new table directly:

```lua
-- lua/background_npcs_core/custom_modules/config/sh_mytown_citizens.lua
local citizen = bgNPC.cfg.actors['citizen']
citizen.health = 80
citizen.default_models = false
citizen.models = { 'models/Humans/Group01/male_07.mdl' }
citizen.at_random = { walk = 80, idle = 20 }
```

Do not use `SetActor` for a partial edit: it replaces the complete configuration. Reload the map and spawn a fresh citizen using the [Sandbox steps](../getting-started.md#spawn-one-actor-yourself). Remove the custom file and reload to restore the built-in definition. Built-in configs live in `lua/background_npcs_core/config/actors/`, for example `sh_citizen.lua`.

## Carried items

`carry_items` enables a combined chance per newly created, unarmed actor. Ordinary citizens default to 5%;
police, medics, gangsters, thieves and taxi drivers override the inherited field with `false`.

```lua
bgNPC.cfg.actors.citizen.carry_items = {
    chance = 5,
    items = { 'ration', 'suitcase', 'newspaper' },
    drop_lifetime = 30,
}
-- Set carry_items = false to disable this capability for a custom type.
```

Types with this table expose **Spawn with carried items** in both actor settings menus
(`bgn_carry_items_<type>`, server-owned, default `1`). The switch affects ordinary new actors. Both ghost modes and actors materialized from server ghosts always have empty hands.

| Item | Supported bodies | What to expect |
| --- | --- | --- |
| `suitcase` | NPC and NextBot with the right-hand bone | Client prop attached to the hand. It disappears during danger or on death and never drops as a physical item. |
| `ration`, `newspaper` | NextBot with the required idle and walk animations | Stowed when a state needs free hands or the actor runs. Both hands support the newspaper. |

Admins can use **Background NPCs Debug → Carried item debugger** (`bgn_carry_debug`): select briefcase, food parcel or newspaper, then left-click a living unarmed actor on foot in a calm state. This bypasses carry spawn chance and its checkbox; body/model support still applies. Right-click removes the item. Issuing an item starts walking and suppresses subsequent automatic item selection.

Carry equipment is excluded from `actor:GetActiveWeapon()` / `HasActiveWeapon()` and threat checks; it does
not replace the actor's intended combat weapon. The native entity may still expose its carry weapon.
