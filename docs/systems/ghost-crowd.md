# Ghost crowd (experimental)

Garry's Mod can't afford hundreds of real NPCs. The ghost crowd fills the far distance with cheap
client-side figures (`ClientsideModel`) that look and behave like the real actors near you, in the spirit
of the "Legion" system from Serious Sam 4. Local mode only requests navigation points from the server; server mode also runs and synchronizes ghost movement.

Two modes:

The ghost crowd is **off by default** (`bgn_ghost_crowd 0`, `bgn_cl_ghost_crowd 0`). Turn it on in the menu or choose the *New* mode.

- **Server** (`bgn_ghost_crowd 1`): the server runs the ghosts, every player sees the same ones, and a
  nearby ghost can become a real actor on its spot. The client settings then do nothing (locked for everyone).
- **Local** (`bgn_ghost_crowd 0` and `bgn_cl_ghost_crowd 1`): every client may invent its own ghosts. They change nothing in the game,
  players see different ones, and a ghost can't be caught: it runs away or fades.

| Cvar | Default | Meaning |
|---|---|---|
| `bgn_cl_ghost_crowd` (client) | `0` | local mode: enable the ghost crowd |
| `bgn_cl_ghost_crowd_max` (client) | `40` | local mode: the most ghosts at once |
| `bgn_ghost_crowd` (server) | `0` | server mode |
| `bgn_ghost_crowd_max` (server) | `40` | server mode: the most ghosts at once, shared fairly between the players |

Settings window: **Population** (`bgn_menu crowd`) groups both switches and limits.
The client controls update while the page is open when the server ghost switch changes.

## Behaviour

Both modes place figures on walkable points **1,200 to 12,000 units** from the player, independently
of `bgn_spawn_radius`. Looking down from a bridge, you can still see figures beyond 12,000 units.
They stay while visible, even if they have to stand still at the end of a route.

Each placement samples up to 16 points and favours less crowded 1,024-unit cells.
The preferred location varies with each attempt. These weights allow other streets to fill when a map lacks a distant view.

| Preferred location | Weight |
| --- | ---: |
| Visible background from 6,000 units | 50% |
| Streets ahead from 3,000 to under 6,000 units, preferably behind cover | 30% |
| Nearby streets ahead below 3,000 units | 10% |
| Other locations, including behind the player | 10% |

Within 4,500 units of the camera new figures must be out of sight. Farther away they can fade into view
over four seconds. At capacity, once a second the system can move one unseen figure to a street ahead.
Server mode rotates between observers and protects figures seen by any living player.

### Local mode

- **Looks:** model, skin and bodygroups of real actors you have seen; HL2 citizens until then.
  Models without a walk or an idle animation (vehicles, helicopters, some custom models) are skipped.
- **Mood:** taken from the real actors around you once a second. Panic when 20% or more of them are in the
  `danger` or `assault` state group, or retreating (one scared actor matters more than a dozen walkers), or
  when someone wanted is within 1.5 × `bgn_spawn_radius`. It lasts 10 s after the last cause; a new panic makes every
  ghost drop its goal and run (half of the ghosts run upright, the rest crouched, picked once per ghost). States are registered on the server only, so the actor sync sends the
  group too (`actor.state_group` on the client). Calm ghosts walk, some stand for a while (the share follows actors in `idle`).
- **Movement:** ghosts walk up to 700 units per step and check for walls. A trace down
  every 0.15 seconds keeps their feet on the ground.
- **Leaving:** within 1,000 units a local ghost disappears when unseen or fades if it cannot escape.
  The ordinary spawner supplies real actors.

## Server mode

- **Same for everyone:** the server batches changes to position, destination, start time, speed, facing
  and panic status. It sends the look with the first segment and flushes a successful handoff immediately.
  Clients compute the position from `CurTime()` and scale the animation to the segment speed.
  A client that starts drawing (joined, switched it on, mode changed) asks for all ghosts at once.
- **Placement:** a new figure must stay at least 1,200 units from every living player and pass the close
  visibility check for each of them. Mood follows the nearest player and uses actors and wanted targets
  within 1.5 × `bgn_spawn_radius` of that player.
  Looks (type, model, skin, bodygroups) come from real actors on foot with walk and idle animations.
- **Vehicle view:** the server checks the reported camera, the seat and, while driving, the view
  0.25 seconds ahead. The vehicle itself cannot hide a pedestrian. While camera direction is unavailable,
  the server checks cover in every direction.
- **Handoff:** inside 1,000 units, the server removes unseen ghosts immediately. Visible ghosts
  can become real actors of the same type, appearance and facing at their current ground position.
  A standing actor starts idle. A moving actor immediately requests the remaining destination at a walk
  or run. This replaces the random initial state. Explicit startup settings, state hooks and route
  restrictions take precedence. If the walking quota delays the first step, the actor keeps its destination.
  The actor's controller determines its actual speed and animation.
  Clients draw the ghost until the entity arrives (up to 2 seconds). `bgn_spawn_block_radius` does not apply.

### Implementation

- `systems/sh_ghost_crowd.lua`: rules of both modes (next point, sight, segments, radii).
- `systems/cl_ghost_crowd.lua`: ghosts, mood, movement (client); draws the server's ghosts in server mode.
- `systems/sv_ghost_crowd.lua`: answers `bgn_ghost_crowd_points` with the nav points around the player
  (once per 2 s per player, up to 1500 points). Answers are cached for 15 s per 1024-unit map cell and radius,
  so players near each other share one navigation query. Server mode: runs the ghosts (`bgn_ghost_crowd` /
  `bgn_ghost_crowd_sync` messages).

`bgNPC.Nav.GetPointsInRadius(center, radius, link_type, limit, actor, height)` accepts an optional
vertical search range in units for the navmesh provider. The crowd requests 13,200 units up and down
for placement. Ordinary navmesh queries retain the defaults of 256 units and 64 points.

Self-test: `bgn_selftest` / `bgn_selftest_cl` → `ghost_crowd_rules`.

Ghosts in either mode and actors materialized from server ghosts have empty hands. See [carried items](../tutorials/Modification-of-Existing-NPCs.md#carried-items).

## When a player enters a crowd

Both modes sample real pedestrians once a second. Three or more within 384 units make a spot crowded.
New ghosts avoid these spots. Existing ones try to leave or disappear when unseen.
Walking speed is normally 75 units/s. Approaching a ghost or blocking its conversion never triggers
the crouched run. Only a threat can trigger that animation. A crowded spot prompts at least a normal run.

| Distance to the nearest player | Behaviour of a visible ghost |
| --- | --- |
| 2,000–3,200 units | Walk briskly away at 115 units/s. |
| 1,200–2,000 | Run at 210 units/s and prefer longer routes away. |
| 200–1,200 | Run at 275 units/s and prefer a turn out of sight. Below 1,000 the server can hand off if the spot is not crowded. |
| Below 200 | The server prioritizes a handoff even among real pedestrians. |

The server attempts up to two handoffs per update across all players, one under overload.
Updates are at least 0.25 seconds apart. After immediate contact, priority goes to ghosts within
96 units of the next 0.25 seconds of player travel, including falls and vehicle movement.
Visible server ghosts remain non-solid and can wait if trapped. A failed spawn starts an escape
with retries at most once per second while nearby and visible. Without an escape route after failure, the ghost fades.

When a type is full, the server can skip `bgn_actor_unseen_time` and remove a pedestrian of that type
outside **every** player's spawn radius. Cover must hide the body from everyone, even from players facing away.
An open road behind a driver does not qualify. This also works immediately after a teleport.
Combat, conversations, protected patrols, other removal protections and `BGN_PreRemoveNPC` still apply.
The server checks cover for at most two such pedestrians per update (one under overload).
The [normal recycling rules](menu.md) continue independently.

Below 200 units, if cleanup cannot free a slot, the server can use **two extra slots shared across all
active types**. Existing excess and actors awaiting registration count toward this allowance.
Overload, reduced weather limits and medics disable this exception. Disabled types, zero limits
and spawn restrictions still apply.

## Known limits

- Every ghost animates every frame; 100+ ghosts may cost noticeable FPS.
- Streets without sampled walkable points can stay empty. A wide view does not guarantee coverage of every street.
- The fade-out uses `render.SetBlend` in the opaque pass, which can show artifacts while fading.
