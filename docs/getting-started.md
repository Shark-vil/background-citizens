# Quick start

Start in Sandbox on `gm_construct`. Background NPCs ships a pedestrian route for this map, so you can check your installation before trying a community map.

## Install and open settings

1. Subscribe to [Background NPCs on Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=2341497926) and enable it in the main menu's **Addons** list. For a manual install, put the addon folder in `garrysmod/addons/`. The folder should contain `addon.json` and `lua/` directly. Use one installation.
2. Launch **Start New Game**, select Sandbox and load `gm_construct`. The current Core requires no separate SLibrary addon.
3. Hold the context-menu key (default **C**) and click **Background NPCs**. Or run `bgn_menu` in the [in-game console](#use-the-console). In Sandbox you can also open the settings via **Q → Options → Background NPCs → New settings menu → Open the new settings menu**.
4. On their first map, a single-player or listen-server host gets the setup wizard. Choose **Quick Setup** to start. **Advanced Setup** includes movement and decision settings. A **body** is the entity you see and interact with. A **brain** controls its decisions. See [body and brain options](systems/brains.md#bodies) before switching.
5. Walk around and look behind you or around corners. Automatic actors usually appear away from you and out of sight. Each population type has a quota. It takes time for actors to appear.

On a multiplayer server an admin controls the population and gameplay settings. Each player can adjust their own voices and interface.

## Vehicles are optional

Vehicles are optional and need [Decent Vehicle, models and their own waypoints](systems/vehicles.md).

## Spawn one actor yourself

1. In Sandbox, aim at clear ground a few steps away.
2. Hold **Q** and open **NPCs → Background NPCs**. Click a civilian icon to spawn it at your aim point.
3. Press **Z** (default Undo) to remove it. The gamemode's NPC spawn rules still apply.

If the manual spawn works and the streets stay empty, follow [automatic spawn checks](troubleshooting.md#no-actors-spawn).

## Use the console

In Garry's Mod, open **Options → Keyboard → Advanced**, enable the developer console and use the bound console key (usually **~**). Type one command per line and press Enter. The console opened inside the game is the **client console**. Dedicated-server operators also have a separate **server console** in their terminal or hosting panel. Commands that open a window, such as `bgn_menu`, belong in the client console.

## Reopen setup

Run `bgn_wizard` in the client console, or `bgn_wizard all` to include the advanced steps. Changes apply as you select them. To undo one, return to its setting and restore the earlier value. [Configure the game](tutorials/Change%20basic%20configuration.md)

## Back to the old behavior

Admins can apply the [Classic preset](systems/menu.md#classic-spawn-menu-pages) through `bgn_classic` in the console or `!bgn_classic` in chat. It sets NPC/FSM, turns off server ghosts and scenic scenes, and switches off local ghosts for the in-game caller. Existing bodies keep their type. Reload the map for a fresh population.

To run version 1.13.7, a superadmin can type `!bgnclassic` and confirm. In Legacy, `!bgnv2` returns immediately. Both switches [restart the map for everyone](migration.md#running-the-113-classic-core).

## Check navigation

Run `bgn_nav_info` as an in-game admin or in the server console. It identifies the route source and point count. See [navigation](systems/navigation.md) before generating a route for another map.
