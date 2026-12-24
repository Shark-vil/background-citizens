# Ghost crowd (experimental)

Garry's Mod can't afford hundreds of real NPCs. The ghost crowd fills the far distance with cheap
client-side figures (`ClientsideModel`) that look and behave like the real actors near you, in the spirit
of the "Legion" system from Serious Sam 4. Local mode only requests navigation points from the server; server mode also runs and synchronizes ghost movement.

Two modes:

The ghost crowd is **off by default** (`bgn_ghost_crowd 0`, `bgn_cl_ghost_crowd 0`); turn it on in the menu or choose the *New* mode. A ghost that a player sees never fades next to them: it runs away (or, on the server, becomes a real actor).

- **Server** (`bgn_ghost_crowd 1`): the server runs the ghosts, every player sees the same ones, and a
  ghost a player walks up to becomes a real actor on its spot. The client settings then do nothing (locked for admins and hidden for other players).
- **Local** (`bgn_ghost_crowd 0` and `bgn_cl_ghost_crowd 1`): every client may invent its own ghosts. They change nothing in the game,
  players see different ones, and a ghost can't be caught: it runs away or fades.

| Cvar | Default | Meaning |
|---|---|---|
| `bgn_cl_ghost_crowd` (client) | `0` | local mode: enable the ghost crowd |
| `bgn_cl_ghost_crowd_max` (client) | `40` | local mode: the most ghosts at once |
| `bgn_ghost_crowd` (server) | `0` | server mode |
| `bgn_ghost_crowd_max` (server) | `40` | server mode: the most ghosts at once, shared fairly between the players |

Settings window: **Crowd** (`bgn_menu crowd`) groups both switches and limits.
The client controls update while the page is open when the server ghost switch changes.

## Behaviour

- **Where:** in a ring from 0.35 to 1.5 × `bgn_spawn_radius` around the player, never inside that inner
  radius around any player (real actors live there, multiplayer included). They appear out of sight,
  with a fade-in. At the limit a ghost
  behind the player moves into view, so open areas don't look empty.
- **Looks:** model, skin and bodygroups of real actors you have seen; HL2 citizens until then.
  Models without a walk or an idle animation (vehicles, helicopters, some custom models) are skipped.
- **Mood:** taken from the real actors around you once a second. Panic when 20% or more of them are in the
  `danger` or `assault` state group, or retreating (one scared actor matters more than a dozen walkers), or
  when someone wanted is within the ghosts' ring. It lasts 10 s after the last cause; a new panic makes every
  ghost drop its goal and run (half of the ghosts run upright, the rest crouched, picked once per ghost). States are registered on the server only, so the actor sync sends the
  group too (`actor.state_group` on the client). Calm ghosts walk, some stand for a while (the share follows actors in `idle`).
- **Movement:** point to point (up to 700 units, a wall trace per step), feet on the ground (a trace down
  every 0.15 s, nav points often hang above it), never towards the player:
  sideways is allowed when calm, only away in panic. Ghosts don't enter the inner radius.
- **Leaving:** when the player gets inside the inner radius a ghost out of sight is removed at once, a seen one
  runs away; it fades out only when the player is very close or it has nowhere to go. Real actors spawn
  in that area instead.

## Server mode

- **Same for everyone:** a ghost walks segments `{ from, to, t0, speed }` (walk 75, run 190 units/s). The
  server sends a segment once (with the look when the ghost is new, in one message per 0.25 s for all
  changes); every client computes the position from `CurTime()` and scales the animation to that speed.
  A client that starts drawing (joined, switched it on, mode changed) asks for all ghosts at once.
- **Spawn, walk, leave:** the local rules, checked against every player: ring of each player, out of every
  player's inner radius, out of everybody's sight. Mood (panic,
  idle share) is counted per player from the server's actor states; a ghost follows its nearest player's.
  Looks (type, model, skin, bodygroups) come from real actors on foot with walk and idle animations.
- **Vehicle view:** the server checks the reported camera, the seat and, while driving, the view
  0.25 seconds ahead. The vehicle itself cannot hide a pedestrian. While camera direction is unavailable,
  the server checks cover in every direction.
- **Handoff:** when a player gets closer than 35% of `bgn_spawn_radius`, a ghost someone sees becomes a real actor of the same type
  and look on its spot (dropped to the ground), facing its way. Clients keep drawing the ghost until the
  entity arrives (at most 2 s). The server removes unseen ghosts immediately inside that radius.
  `bgn_spawn_block_radius` does not apply to handoffs.
  The handoff may exceed the type limit. Excess actors follow the [normal recycling rules](menu.md), including the driving exception, even during server overload. On an overloaded
  server, new handoffs stay within the type limit. When the type
  is off (or its limit is 0) or the spawn fails, the ghost runs away and fades like a local one.
- Not in server mode: the "ghost behind the player moves into view" at the limit.

- `systems/sh_ghost_crowd.lua`: rules of both modes (next point, sight, segments, radii).
- `systems/cl_ghost_crowd.lua`: ghosts, mood, movement (client); draws the server's ghosts in server mode.
- `systems/sv_ghost_crowd.lua`: answers `bgn_ghost_crowd_points` with the nav points around the player
  (once per 2 s per player, up to 1500 points). Answers are cached for 15 s per 1024-unit map cell and radius,
  so players near each other share one navigation query. Server mode: runs the ghosts (`bgn_ghost_crowd` /
  `bgn_ghost_crowd_sync` messages).

`bgNPC.Nav.GetPointsInRadius(center, radius, link_type, limit)` takes an optional `limit`; the navmesh
provider returns 64 points by default.

Self-test: `bgn_selftest` / `bgn_selftest_cl` → `ghost_crowd_rules`.

Carried ration boxes/suitcases/newspapers use the same actor `carry_items` config and per-type switch as real citizens.
Local mode chooses a supported item on the client; server mode chooses once and sends `carry` with each
segment/snapshot. Clients use matching walk/idle sequences and attached non-colliding models. Panic stows a
parcel/newspaper or drops a suitcase for `carry_items.drop_lifetime` seconds (default 30); local drops are client decoration. Server handoff preserves
a compatible selected/stowed item without another probability roll. HL2 NPC handoff discards parcels/newspapers and uses a client-only briefcase for a suitcase. See [carry configuration](../tutorials/Modification-of-Existing-NPCs.md#carried-items).

## Known limits

- Every ghost animates every frame; 100+ ghosts may cost noticeable FPS.
- On a navmesh the points come from about ±256 units of height around the player, hilly maps get fewer ghosts.
- The fade-out uses `render.SetBlend` in the opaque pass, which can show artifacts while fading.
