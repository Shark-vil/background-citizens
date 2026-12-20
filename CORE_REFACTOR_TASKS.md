# Current core follow-up tasks

Scope starts at `22fce74f`. Paths beginning with a subsystem directory are relative to `lua/background_npcs_core/`. Use an isolated map and the checkout as the only BGN installation. See the [verification report](CORE_REFACTOR_REPORT.md) for snapshot identifiers.

## P1 · Medic integration · `systems/sv_medics.lua`, `brain/fsm/states/sv_medic_revive.lua`

**Coverage gap.** Single-player rescues succeeded on a standing citizen and an innocent player. The WIP provider creates the health and motion controller asynchronously. On a two-client Sandbox server, enable Artagdoll and BGN support, move the patient away mid-treatment, respawn or disconnect during the approach, then try two bodies at the same spot. Repeat with a wanted victim and after disabling each provider toggle. Accept fresh treatment only in reach, no stale spawn or duplicate body, no treatment after motion or health stops, and no removal of a nearby casualty. Check gamemodes with custom death or spawn rules before enabling support there.

## P1 · Arrest handoff · `systems/arrest/sv_surrender.lua`, `modules/sv_police_system.lua`, `modules/darkrp/`

**Coverage gap.** Native player surrender and NPC stage 3 worked with Police System 2849384648. Its own delayed callbacks expect the detained player and arrest entity to survive. On a private server disconnect during surrender, delete the arrest entity and remove the officer between stages. Include a DarkRP map with configured jail positions. Require a single handler, correct release or cancellation, no leaked helper after five seconds, and normal fallback with the module disabled. Test a rapid holster/switch and two suspects competing for one officer. Verify one attempt per wanted record, no offer through walls, and no interference with initial arrests. Historical Police System 2546066172 was unavailable.

## P1 · Live multiplayer and handoff · `modules/dv/sv_lock_service_cars.lua`, `actor/sync/sv_sync.lua`

**Coverage gap.** Only one local player was available. Test two human passengers, an owner with a lock addon, simultaneous entry and AI boarding, a blocked exit, and a control car with standalone DV. Try both DV lock values and switch seats during a lock change. Repeat with a NextBot driver, then reload scripts and clean up the map. Accept no stolen seat, no occupant eviction, no leaked BGN lock and preserved owner decisions. With nine ready clients in PVS, remove or rebind after send eight and disconnect the ninth. Verify monotonic sequences and no old body or invalid recipient. The current nine-recipient check is isolated. Glide shows physically empty pods for AI occupants. Check any future HUD adapter against passenger cameras and standalone DV. Never report a fake player to Glide input polling.

## P2 · Traffic and navigation · `modules/dv/sv_fix_autoload_routes.lua`, `modules/dv/sv_vehicle_traffic.lua`, `lua/entities/npc_dvbgn_police.lua`

**Known boundary and hypothesis.** The installed DV loader creates a save entity at InitPostEntity. BGN can call the loader again on route events. Count loader calls and save entities on startup, script reload and map cleanup with support and autoload toggled. Avoid changing the established enabled autoload behavior without a saved-route test. The pursuit graph now resets on DV load, but an in-place link edit with no count change or load event may stay stale. Exercise two equal-size routes and an editor relink on a road map. Accept correct paths, one intended route load, working sirens, brakes and pursuit, and unchanged standalone DV. Run the traffic fixtures in the [testing guide](docs/systems/testing.md) before tuning recovery or dormant LOD.

## P2 · Optional content · `config/actors/`, `modules/`, `nav/providers/sv_nodegraph_provider.lua`

**Unverified scenarios.** Use a disposable map copy for an editor-exported v37 graph. Load it as the map graph, save a custom route and reopen it. Verify the same walk links. Exercise sustained level-five helicopter pursuit, a complete BA2 infection, actual follower UI release, rainy recycling and the ULX menu with a non-admin. A live level-five helicopter acquired the target in one sample but had a different target in mixed combat. Check its target after competing enemies leave. Check custom police armors and inherited vehicle lists with each fleet pack alone. Require valid classes, restored movement, no premature deletion, correct balances and access denial for unauthorized clients. Obtain missing iNPC, Enhanced Sandbox NPC and BSMOD builds before validating their optional hook adapters. These are separate from the Workshop feature list.

## P3 · Scheduling and crowded scenes · `core/sh_tasks.lua`, `systems/scenic/`, `systems/sv_ghost_crowd.lua`, `systems/dialogue/sv_conversation.lua`

**Measurement needed.** Snapshot allocations, ghost mood scans and furniture traces are candidates only. Measure matched 60-second stationary and moving windows at 10 and 35 actors, one and several players, identical routes, addon set and ghost settings. Capture task time, traces, completed passes, send volume and dialogue timing. Only accept an optimization that lowers repeatable cost while retaining round-robin service, cancellation, visibility and cleanup. Exercise the siege, seating, carried-prop and scene fixtures separately before changing their ownership rules.
