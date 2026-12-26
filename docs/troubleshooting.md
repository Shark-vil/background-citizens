# Troubleshooting

Start with the symptom that matches what you see. For a configuration question such as turning off arrest, use the [FAQ](faq.md).

## No actors spawn

1. As an admin, open `bgn_menu`. In **Overview**, check **Enable the addon**. In **Population → NPC types**, check that a common type such as a citizen is enabled and has a positive population limit.
2. Try the [manual spawn](getting-started.md#spawn-one-actor-yourself). If it fails on clear ground, check the console for the error, then try Sandbox with Background NPCs as your only gameplay addon.
3. If only automatic spawning fails, run `bgn_nav_info` as an in-game admin or in the server console. Look for a provider with usable points. Try `gm_construct` to compare with a bundled route.
4. If the map needs pedestrian points, follow the [route setup guide](systems/navigation.md#console). For a local test around your position, an **in-game admin** can run `bgn_nav_generate around 1500`, wait, and check `bgn_nav_info` again. The command saves a custom route when it completes. Back up existing map data before using it. The `stop` subcommand cancels a running job.
5. If navigation is available, move away from the spawn area and give the spawner time. Minimum distance, visibility, zones, type caps and wanted-level requirements can all narrow the available spots. [Spawn and recycling settings](systems/menu.md#spawn-and-recycling-settings)

## Actors spawn but stand still

- Try the same type on `gm_construct`. A route used for finding spawn positions can still lead to somewhere the selected body cannot reach. Check the [route source and body requirements](systems/navigation.md).
- In **Performance**, check the [walking quota](systems/brains.md#lod). Idle actors may take turns walking. Actors can also stop for conversations, combat and scenes.
- If the issue affects a custom type, verify the model, state weights and current body. Compare with a built-in citizen on the same map. [Actor settings](tutorials/Actor-Config-Settings.md)

## Settings are missing or revert

Server rows require admin privileges. Use `bgn_test_settings` in the client console for a rights and synchronization check, and share its result with the server operator. If you enabled the preview via `bgn_menu_as_player 1`, run `bgn_menu_as_player 0` to return to your usual view. [Testing and access](systems/testing.md)

<a id="optional-addons"></a>

<a id="empty-seat-or-idle-medic"></a>

## Missing voices, cars or medics

| Symptom | What to check |
| --- | --- |
| No voices | In **Sound & speech**, turn on **NPC voices** (`bgn_cl_voices 1`). Check the language and whether the relevant sound files are installed. The **No conversations** server switch controls conversations, and voice playback and overhead lines have separate controls. [Voices](systems/voices.md) |
| No AI-driven cars | Check Decent Vehicle, the configured vehicle models, the type's vehicle limit and DV waypoints. Pedestrian points serve a different purpose. [Vehicles](systems/vehicles.md) |
| Can't enter a car | Try an open passenger seat. The AI may reserve the driver seat even when an associated seat entity is invalid, and external locks still apply. [Access rules](systems/vehicles.md#player-access-on-server) |
| Medics ignore a casualty | Check the medic's limit, nearby danger, witness eligibility and whether the casualty can be rescued. With Artagdoll, a fallen NPC can bleed out before a medic arrives. [Medic dispatch](systems/medics.md) |
| Weapon stays unchanged | Look for server errors and check both the BGN replacement module and the weapon pack's settings. If no eligible replacement is found, the original weapon remains. [Optional integrations](systems/menu.md#optional-addons-on-server) |

## Low FPS or server stutter

1. Compare the same map, location and settings. A client rendering problem and server simulation load can have different effects.
2. As admin, record `bgn_max_npc` and any custom per-type limits, then try the [Low crowd preset](tutorials/Change%20basic%20configuration.md#change-the-crowd) or reduce one busy type. Compare at similar actor counts and restore your recorded values afterward.
3. If only your view is affected, try disabling local [ghosts](systems/ghost-crowd.md) where the server permits. Test the default NPC body and FSM brain on a fresh map if the issue occurs with NextBot or GOAP enabled.
4. Reproduce on a clean Sandbox session and re-enable optional addons individually. Keep the map, actor count and addon versions with your result.

## Report a reproducible problem

Record the map, gamemode, addon version, body and brain, optional addons, console errors and exact steps. Include `bgn_nav_info` for route issues. In a spare session, an admin can run `bgn_test` and copy the [diagnostic report](systems/testing.md). The full test temporarily creates actors and vehicles. Use `bgn_test_settings` first for a permissions problem.
