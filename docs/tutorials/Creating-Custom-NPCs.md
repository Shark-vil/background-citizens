<a id="creating-a-custom-actor"></a>

# Create a custom actor

Add a **Town guard** to Sandbox using the standard citizen NPC class. This example registers a Background NPCs **actor type**, a set of rules for spawning and controlling a character. If you want a new engine NPC class or custom model, build or install that asset first and reference it in the [actor configuration](Actor-Config-Settings.md).

## Add the configuration

1. With Garry's Mod closed, create a separate folder called `mytown` inside `garrysmod/addons/`.
2. Inside it, create the directories and plain text file below. Check that the filename ends in `.lua` rather than `.lua.txt`.

    ```text
    mytown/
      lua/background_npcs_core/custom_modules/config/sh_mytown_guard.lua
    ```

3. Paste this complete example into the file and save it.

    ```lua
    bgNPC.cfg:SetActor('mytown_guard', {
        enabled = true,
        class = 'npc_citizen',
        name = 'Town guard',
        limit = 2,
        team = { 'residents' },
        health = 100,
        weapons = { 'weapon_pistol' },
        getting_weapon_chance = false,
        at_random = { walk = 70, idle = 30 },
        at_damage = { defense = 100 },
        at_protect = { defense = 100 },
    })
    ```

4. Start a Sandbox session on `gm_construct`. This example uses the normal NPC body and stock citizen, so it needs only Garry's Mod and the current Background NPCs Core.

The `config` stage runs after built-in definitions and before per-type settings are registered. Use the `sh_` prefix so the server and clients see the type. `SetActor(id, data)` requires a `class` and replaces that ID's definition. Give each addon its own file name and type ID.

## Verify the actor

1. Aim at clear, dry ground. Hold **Q**, open **NPCs → Background NPCs** and click **Town guard**.
2. A resident should appear near the point you aimed at. The pistol is available when the guard needs to fight. The calm weights make walking more likely than standing idle when a calm state is selected.
3. Undo the manual placement with **Z** (default). To try automatic population, check **Population → NPC types** for **Town guard** and a positive limit. On a fresh configuration the example gives this type a cap of two. Manual placement can succeed before automatic spawn conditions are met.

If the icon is missing, verify the shared file path and console errors. As admin, use `bgn_config_view mytown_guard` to inspect the resolved type. To undo the extension, remove your custom file and restart the game or server. Reload the map after editing an installed module. `bgn_config_reload` only clears the resolved cache. [Config commands](../reference/settings.md#command-index)

## Build on the example

- To inherit an existing type, add `inherit = 'citizen'`. Keep `class`, `name`, `enabled` and a raw `limit` or `fullness` on your own definition. The initial settings registration reads the raw fields, while actor behavior uses the resolved configuration.
- To use an installed model, add its `.mdl` path to `models`. See [editing actors](Modification-of-Existing-NPCs.md) for model selection and replacing lists.
- Use `preload` and `postload` for code that needs the API or initialized systems. See [load order](../architecture.md#load-sequence) before choosing a stage.
