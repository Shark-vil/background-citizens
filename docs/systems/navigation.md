# Navigation

If a roaming pedestrian moves less than 24 units in five seconds with a pending route, it releases its walk slot and picks another destination. Graph routing avoids the stalled waypoint for 15 seconds. [Patrol areas](menu.md#spawn-area) also filter ordinary walk destinations and graph nodes.

| Movement source | Pedestrian routing on the server |
|---|---|
| **Auto** | An available BGN graph takes priority. Without one, NPCs prefer the map's HL2 nodegraph and NextBots prefer its NavMesh. If the preferred network is unavailable, the other map network can supply routes. With neither, the runtime generator can populate a custom graph. |
| **Custom** | Use the BGN graph from a route file, duplication or runtime generator. |
| **Navmesh** / **Nodegraph** | Use the selected map network exclusively when available. |

With BGN active in **Auto** or **Custom**, calm actors follow red `walk` links. Other state groups
can traverse all BGN links. While pursuing an enemy or another target, NextBots use NavMesh if available.
NPCs try the BGN route first and try the map's nodegraph if the BGN graph cannot reach the target.
Actors can join or leave a graph at a visible waypoint for a destination off the graph. A failed
calm route has no untyped shortcut. Engine NPCs use their ordinary schedules to reach each waypoint.

On foot, repeated orders to the same fixed graph destination reuse the current plan. Following an
entity refreshes the graph route every 10 seconds, even after a failed search. Changing the route
source or replacing the graph invalidates the plan.

On NavMesh, a NextBot follows the reachable part of an incomplete path. It retries the same goal
after 3–3.9 seconds, staggered by bot, while the order remains active. A new enemy, a goal change
of at least 10 units or forced stuck recovery can bypass the delay. Complete paths keep their
one-second refresh interval.

The active provider in `bgn_nav_info` is the map source used for point queries and the editor. An
individual actor can select another provider under the rules above.

The addon never starts the engine's NavMesh generation.

## Console

Navigation commands are available to admins and the server console. `around` and `bgn_save_map` require an in-game caller. `bgn_nav_info` prints to your chat in game or to the dedicated-server console.

| Command / cvar | Meaning |
|---|---|
| `bgn_nav_provider auto\|navmesh\|nodegraph\|custom` | force a provider (`auto` by default) |
| `bgn_nav_info` | print the active provider and its size |
| `bgn_nav_reload` | reload navigation data |
| `bgn_nav_generate` | generate nodes over the whole map (flood fill from spawn points and players) |
| `bgn_nav_generate around [radius]` | generate around you. Radius defaults to `bgn_dynamic_nodes_radius` |
| `bgn_nav_generate stop` | stop the generator |
| `bgn_nav_generator_max_nodes` | node limit of the generator (15000) |
| `bgn_dynamic_nodes 1` | keep generating around players on maps without saved data |
| `bgn_convert_legacy_nodes [map]` | convert an old route file (`background_npcs/nodes/<map>.dat`) to the new format |
| `bgn_compile` | pack BGN nodes, seat positions, Decent Vehicle waypoints and spawn zones for the Workshop |
| `bgn_save_map` | save the same map data to your duplications |

## Prepare a pedestrian route

1. Load the map and check its source with `bgn_nav_info`. If there is a usable built-in navigation network, try it first.
2. Before generating points, back up `garrysmod/data/background_npcs/graph/<map>.dat` on the server if it exists. Manual generation extends the active custom graph or switches the active provider to custom.
3. As an in-game admin, stand on reachable dry ground and run `bgn_nav_generate around 1500`. Wait for `Done`. The generator saves to the server when it finishes.
4. Run `bgn_nav_info` again. Check the point count and walk the area to verify that actors can appear and get around.
5. To stop a running job, enter `bgn_nav_generate stop`. Partial changes can remain in memory. To undo completed generation, stop the server, restore the backup or move aside the graph created by this test, then load the map again.

## Export a map pack

**Save for the Workshop** (`bgn_compile`) also downloads the route pack to the calling admin's computer:
`garrysmod/data/background_npcs/compile/bgn_compile_<map>.txt`. A result window shows the path and explains
how to rename it to `.lua` and put it in the published addon's `lua/autorun/server` folder.
Both formats use the same snapshot of the active BGN graph (including one loaded from a duplication) and the saved seat, DV and spawn zone files. A map with only seats, DV waypoints or zones can also be exported. A Workshop pack installs each included file on the matching map when that file is missing.

Packs with a graph also include a Legacy 1.2 route. On each map load the server restores missing
and empty files independently, including in Legacy. It ignores the old `revision.txt`. If
`background_npcs/nodes/<map>.json` exists, the installer compresses that route into the missing
`.dat` to preserve local edits. Restoring nodes keeps an existing Core graph.

Core offers admins updates only for recognized older versions. For example, on `gm_bigcity_improved`
DV routes can advance from 1 to 2 independently of pedestrian routes. Unknown files are preserved.
After declining, reopen **Navigation → Map updates available**. The server rechecks files before writing
and backs them up under `data/background_npcs/presets/<map>/backups/`. Approving a pedestrian
route replacement also backs up and clears the active Core graph, including local edits.
Reload the map after updating.

When publishing, carry over the previous pack's `previous` history and increment `revision` only for
changed components. Add the old revision and SHA-256 from the previous export's comment to
`previous`, e.g. `previous = { [1] = '…' }`. Hash uncompressed bytes, or raw JSON for spawn zones.
The Core graph ships and updates with `nodes`. Packs also restore files on installations without
the component installer.

Old route files are converted automatically on load, so map packs made for older versions keep working.
Unversioned routes and versions 1.0–1.2 are supported from `data/citizens_points/` and
`data/background_npcs/nodes/` (`.dat` or `.json`). Loading leaves the original files intact.
Automatic loading saves the converted route in the current format to `data/background_npcs/graph/<map>.dat`.
A valid new graph takes precedence; a broken graph is rebuilt from a legacy route when available.
Large graphs bypass JSON's 15,000-entry limits and keep their coordinates without rounding.
Saved point and link counts are checked when loading; a mismatch is reported as corruption.
Autocomplete for `bgn_convert_legacy_nodes` lists server maps with legacy routes and no new graph yet.
Without an argument, the command converts the current map.

Select a map save in the spawn menu's **Duplications** tab. Its graph opens on the server and in the point editor. Saving from the point editor keeps that graph after a restart. The duplication installs missing seat, DV and spawn zone files. Seats and zones reload immediately. Reload the map to apply imported DV waypoints. Existing files take precedence, including an empty file saved on purpose. Older graph-only and SLibrary `BGN_NODES` duplications still load. Saving and loading require admin rights. New duplications load only on their original map. Use the Workshop export if the data exceeds the duplication size limit.

## Automatic generation and spawn clearance

With `bgn_dynamic_nodes 1` (default), SERVER revisits all living players every 10 seconds when an unsaved custom graph is active. Each pass fills walkable floor around each player within twice `bgn_dynamic_nodes_radius` (default 1000), using `bgn_runtime_generator_grid_offset` (default 200) and the scheduler budget. Existing nodes are traversed to reach unfinished edges; a nearby point does not mean the whole region is complete. Walls, water, steep slopes and excessive drops stop expansion. The limit is `bgn_nav_generator_max_nodes` (default 15000).

Automatic points live in memory until navigation/map reload; the generator never writes them to a route file. `bgn_dynamic_nodes_save_progress 1` (default) retains earlier points between passes. With `0`, each pass replaces the generated graph with the regions around the current living players. This setting means keeping progress in memory, as in Legacy, rather than saving to disk.

Point editor saves and manual `bgn_nav_generate` commands explicitly save a route. Saved routes, duplications and NavMesh/nodegraph providers are left alone by automatic generation. Files previously written by Core's automatic generator are also treated as saved routes; they cannot safely be distinguished from authored routes and are not deleted automatically. Custom points do not create an engine NavMesh for NextBots.

SERVER spawn and recycling clearance use the body's hull against actual solid collision, ignoring the body itself and entities pending removal. A map prop's large bounding box alone does not block spawning. Hurt-trigger volumes remain forbidden. This applies to both NPC and NextBot bodies; visibility and population limits still apply separately.

## Editing routes

The **Point editor** tool edits the custom graph: create points, link them ("walk" links), remove them,
then save with the panel button (`cl_citizens_save_route`). The **Path finder** tool previews a walking route
between two points using the active map provider.

## API (server)

```lua
bgNPC.Points.Count()
bgNPC.Points.GetInRadius(center, radius, link_type)   -- point objects with :GetPos()
bgNPC.Points.GetRandom(center, radius, link_type)
bgNPC.Points.FindPath(start_pos, end_pos, nil, link_type, actor) -- positions, use_navmesh
bgNPC.Nav.GetProvider()   -- the active provider
bgNPC.Nav.GetInfo()       -- { provider, points, links, source }
```

`bgNPC.NodeGraph` is the graph class behind the custom provider (spatial hash, typed links, A*).

With an actor, `Points.FindPath` returns an empty list if its available network cannot route. The second
result is true when the NextBot should plan over NavMesh itself. Omit the actor to query the active map
provider with the compatibility fallback. `Points.GetAll` and `Points.GetInRadius` also accept an optional
actor as their last argument to sample that actor's provider.

`Points.GetRandom` returns a Vector or nil when there are no suitable points; an empty graph radius query
does not fall back to another part of the map. NavMesh samples use the loaded list of areas, not a guessed
continuous range of area IDs. Run `bgn_nav_reload` after changing the mesh externally.

## Hooks

| Hook | Realm | Arguments |
|---|---|---|
| `BGN_NavProviderChanged` | server | provider |
| `BGN_NavGeneratorFinished` | server | graph, added_count |
| `BGN_NavEditorGraphLoaded` | client | graph |
| `BGN_PreLoadRoutes`, `BGN_PostLoadRoutes` | server | **OUTDATED**, still called |
| `BGN_LoadingClientRoutes` | client | **OUTDATED**, still called |

## Emergency cars (Decent Vehicle)

Police cars (`npc_dvbgn_police`) chasing an enemy, and ambulances sent to a body (`actor.drive_target_pos`),
ignore traffic rules: siren on, no stopping at red lights or giving way. The route is the shortest one over
the DV waypoints taken in both directions, with jumps to waypoints within 600 units in sight (lane changes,
the opposite side of the road). When the target is in plain sight the car drives straight at it.
Paths are refreshed every 3 s, every 1 s within 1000 units of the target.
See [driver and passenger access](vehicles.md).

## Doors

| Cvar (server) | Default | Meaning |
|---|---|---|
| `bgn_npc_open_doors` | `1` | actors open closed doors on their way; `0`: only open doors are walked through |
| `bgn_npc_open_locked_doors` | `0` | locked doors too: unlocked to open, locked again when closed after 10 s |

Menu: **NPC behavior → World interactions**. `bgNPC.Util.CanActorOpenDoor(door)` checks both, `bgNPC.Util.IsDoorOpen(door)`
tells an open door (`prop_door_rotating`, `func_door*`). Engine NPCs get `CAP_OPEN_DOORS` only while doors are
allowed, NextBots open only the doors allowed; paths route only through doors that are open or may be opened.
An open door is not "opened" again: the opening animation used to stop actors in the doorway.
Rotating prop doors are asked to swing away from the opener. NextBots briefly back up to leave room for the swing and can sidestep on graph routes as well as NavMesh routes.

Away from doors, a walking actor that moves at most 16 units in 1.5 seconds can temporarily pass through nearby actors within 55 units. Both bodies use the doorway collision group for two seconds, renewed while blocked. Their original groups return when the pass expires outside the doorway.

For adjoining, similarly sized rotating leaves, ordinary opening also tries the other leaf; each leaf must be permitted independently. Pair detection uses closed geometry and skips parented or tilted doors.

On SERVER, a truthy `BGN_PreOpenDoor(actor, door)` veto stops scripted opening before unlocking.
NextBot path traces use the same check. A siege passes `'siege'` as the third argument and checks all leaves
again before opening. A siege inherits any pending relock. A shelter cannot claim a temporarily unlocked leaf.
Native HL2 automatic opening uses engine capabilities and can happen outside the Lua hook.
On the server, `CanActorOpenDoor` also rejects doors reserved by `hold_door`, including when opening locked
doors is enabled. GOAP can close and hold an open door when desperate; police can breach that temporary hold.
See [door shelter and breaching](brains.md#door-shelter-and-breaching).

Doorways: an actor within 90 units of a door doesn't collide with other actors
(`COLLISION_GROUP_NPC_SCRIPTED`, `actor/events/sv_door_pass.lua`), so a crowd going both ways passes instead of
jamming. Players and props still collide; sitting or riding actors keep their group.

## Nodegraph Editor Expansion

The SERVER provider reads version 37 binary graphs. In an isolated map copy, install the editor's exported graph as `maps/graphs/<map>.ain` and select `bgn_nav_provider nodegraph`, then `bgn_nav_reload` and `bgn_nav_info`. Check the point count. Only ground nodes with human walk links form walking paths. Use the point editor to save a custom route. Keep the original map graph backed up.
