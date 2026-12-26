# Vehicles and Decent Vehicle

DV is optional. Install Decent Vehicle, the car content used by your actor config, and DV waypoints for the map. Pedestrian navigation and DV roads are separate. Server providers own boarding and driving; clients render seated actors.

On a fresh installation, `gm_bigcity_improved` starts with 1,215 DV waypoints, 19 signals at five junctions and 12 named DV taxi stations. Opposing approaches share a light pattern and cross traffic uses the other pattern. BGN preserves an existing `data/decentvehicle/gm_bigcity_improved.txt`. To install the bundled layout on an existing server, stop the server, move that file to a backup and reload the map. This replaces any local route edits until the backup is restored.

With `bgn_enable_dv_support` enabled, the server module `lua/background_npcs_core/modules/dv/sv_signal_poles.lua` mounts these 19 signals on non-solid poles. DV still controls timing and removes each pole with its signal. To opt in another map, add its exact map name and DV approach IDs to `mounts`, with a ground position for each pole. Only signal centers within two units of the original height (19 units above the anchor) or mounted height (120 units) at that location qualify. Other maps and relocated signals keep their DV placement.

BGN drivers estimate whether they can reach the next waypoint and clear it before yellow ends. They brake before the approach if time is short. Drivers beyond the stop point or nearer their next waypoint keep going unless traffic blocks them. A red-light violation requires a forward crossing of the DV approach while red. Only a police driver who sees the crossing responds. Rhino crews ignore red-light violations. The violation alone adds no kills or citywide wanted level.

Use a DV taxi sign or board a free taxi to choose a destination. Cycle with the arrows, then confirm with Enter or cancel with Escape. The preview renders a separate view without moving the player or changing server visibility. Distant dynamic objects may be absent. DV handles dispatch and fares. The caller sees the pickup route, then the passenger sees the destination and direction of travel. Disable **Taxi route hologram** under **Modules & integrations → Decent Vehicle → Client** or set `bgn_cl_taxi_route 0` (default `1`).

The BGN destination menu requires a registered DV taxi with a valid vehicle. If a straight link is too short to cross and merge back, a Glide taxi can stop on its own side within 420 units of the destination when the crossing is clear and level.

BGN taxis use directed DV lanes and can stop alongside a sign on either side of the road, including between waypoints. A BGN Glide taxi can cross to a nearby stop on the opposite side of a straight road at low speed. The route requires a clear crossing with room to return to the original lane. Signal and obstacle checks still apply. The server keeps an active cab running even beyond the spawn radius. On dispatch it can advance an empty Glide cab once along its route if the cab is far away, every player is out of sight of both locations and the landing area is clear. If a summoned Glide taxi makes less than 96 units of progress for 25 seconds, it can also advance to a clear point on its existing route. Waiting at a red light or for pickup resets the timer. Both locations must be hidden from every player. The hologram follows the road and is hidden by solid objects. A thin static line starts beneath the cab. Both the line and HUD disappear within 320 units of the stop on final approach.

After a BGN driver dies, a nearby idle or walking actor from the same vehicle group can try to take the car. The server checks every two seconds within 1,000 units. The actor walks to the vehicle and rechecks the lock, condition and driver seat before boarding. Set `bgn_vehicle_takeover_delay` to change the delay (15 seconds by default, 0 to disable).

Actor configs can list registered Glide car entity classes in `vehicles`, for example `declasse_merit` from Liberty City // GLIDE. Install Glide // Styled's Vehicle Base and a Decent Vehicle version with Glide support. The server spawns cars derived from `base_glide_car` using the road heading and the actor's configured position and angle offsets.

With Glide installed, the default fleets include stock Glide vehicles alongside existing entries. Custom actor configs still override these lists. The spawner skips unavailable classes when choosing a vehicle.

An active Decent Vehicle controller reserves the Glide driver seat. When a living actor driver exits, the server applies the parking brake and reduces horizontal speed by 80% after releasing the controller. If the driver dies, the car can coast.

BGN-driven Glide cars have a 600 units/s speed cap. The Rhino uses 340 units/s. Glide road cars begin slowing for corners up to 900 units ahead. Their cap drops toward 170 units/s on sharp turns or when off heading. Other Glide vehicles retain the 220 units/s turn target. BGN limits how fast throttle rises and sets a minimum DV acceleration estimate of 180.

On SERVER, `sv_road_sensors.lua` replaces native DV obstacle scans for BGN simfphys, Glide and LVS road cars when tracing and pedestrian stops are enabled. Actor `vehicles` lists accept registered `lvs_base_wheeldrive` subclasses such as `lvs_wheeldrive_2108`. Install the corresponding vehicle pack and a DV version with LVS support.

Every 0.1 seconds two adjoining sweeps cover the physical chassis width. Near a turn the driver also checks the outgoing link. Stopping distance grows with the square of speed. A pedestrian beside the car only triggers braking when their collision bounds enter the travel corridor. A sudden step into traffic can still cause a collision.

Moving drivers approaching a shared node claim priority for 0.8 seconds. On long straight links opposing drivers can move right for up to 10 seconds. Each follower checks its own clearance. In tighter jams `sv_vehicle_traffic.lua` tests passing arcs and reserves the remaining maneuver path. When the lead car needs reversing space, the request travels back through the queue so the tail can move first.

After 30 seconds blocked near the same waypoint, even a queued driver can attempt one low-speed push toward the waypoint against a stationary BGN vehicle without player occupants. If that fails or the target is off to the side, the driver looks for a clear straight run forward or backward, including off the lane. Attempts last up to six seconds and start at least eight seconds apart. Waiting for a signal or taxi passenger does not count as a jam.

For player-driven and DV vehicles, the server checks NextBot impacts against the swept vehicle bounds. Below 150 units/s an embedded BGN NextBot uses the same grounded clearance checks as a passenger leaving the car. If both sides are blocked it retries after half a second.

When a player runs over an NPC or NextBot who never attacked them, witnesses react as they would to weapon damage, including a fatal hit. The ordinary self-defense rules still apply.

When an NPC driver hits an NPC or NextBot and neither is wanted, only nearby police who have a clear line of sight to the driver respond as witnesses. They can pursue the driver locally even when team protection prevents damage. Police never start a pursuit for a collision or a red light if the driver belongs to the `medics` team. An NPC driver who is clear of wanted status and hits a wanted NPC does not start a new traffic pursuit. Wanted NPC drivers use the standard witness reactions. Victims keep their own damage reactions.

Actors inside a Rhino take no damage while its chassis has health. Damage to the tank itself still applies.

Armed occupants in a police pursuit update their aim and check line of sight for every shot. The next burst can start half a second after the preceding burst ends.

## Character identity and damage

On SERVER, a bullet or buckshot hit on the chassis transfers damage only to the living occupant whose visible body is closest to the impact. Blasts and collisions can still affect multiple occupants.

Boarding preserves Actor/UID but replaces its entity; exit restores the saved body at a free seat-specific position. A blocked exit keeps the actor aboard. Use actor health accessors and BGN_ActorEntityChanged for integrations.
SERVER also preserves the registered Actor/UID during forced ejection when another actor seizes a car, so the restored body continues its normal AI instead of becoming an orphan.
SERVER also gives an actor that steps out of a moving car 3 seconds of immunity to damage from that same car.

On SERVER, a living seated Actor may temporarily outlive its DV visual entity. Removing that entity attempts a forced exit using the chassis position/orientation when seat data is unavailable; stored health and Actor/UID survive a successful exit. If no safe exit exists, the removal handler retires the actor. Vehicle cleanup never restores bodies. Lethal damage can still place a corpse beside a valid car after its occupant visual has gone.

## Driving and verification

[Emergency routing](navigation.md#emergency-cars-decent-vehicle), [traffic recovery and developer fixtures](testing.md#dv-traffic-developer-checks), [arrest in a car](arrest.md#car-break-in).

Shooters remember the occupant as their enemy and aim at the vehicle body while a player or actor is seated.

Police keep pursuing driving suspects, use ranged weapons against enemies in cars and avoid boarding loops. An officer steps out when a live enemy is within 800 horizontal units of the car and is not driving away (its car moved within the last 6 s), or the car is at 20% health or less. A seated officer has no NPC senses: once a second the server makes a hostile NPC (hostile to players) or a NextBot hunting a player/actor within 1000 units and in sight of the car its enemy, unless `bgn_ignore_another_npc` is on. Siren control has one owner and tolerates brief target loss. Native DV sensor timing is preserved; bounded local recovery handles blocked vehicles without replacing DV globally. Vehicle spawn distance and hidden cleanup have separate settings from pedestrians.

On SERVER, an officer who dismounts from patrol with a known enemy enters combat and prepares a weapon. Officers returning to a car still receive reports and react to attacks. A live enemy within 800 horizontal units of the officer interrupts boarding unless the enemy is driving away. Former crew can rejoin a driver only while a passenger seat is free and the car moves at most 25 units/s. The server checks again after the actor turns toward the car.

Steep ramps and unusual axle layouts require separate live calibration. Stub regressions do not prove every vehicle model or map.

Cars farther than 1500 units from every player (3500 when in view) and not in a chase, recovery or flight think every 0.05 s, scan every 0.25 s and do not start recovery planning (`bgn_vehicle_lod`, default 1; `modules/dv/sv_vehicle_lod.lua`). They return to native timing as soon as a player comes near. In a 12-car test this cut DV think time from 151 to 96 ms/s.

Friendly police hits do not activate the seated-driver execution timer. Friendly hits do not force occupants to exit or turn a citizen into an offender. Vehicle collisions do not remove civilian team protection either: running over a civilian or ramming police keeps the driver allied ([wanted](wanted.md)).

## Player access on SERVER

With `bgn_enable_dv_support 1`, test both values of `decentvehicle_lock`. BGN controllers leave the provider's lock untouched, including on removal. Standalone DV keeps its own preference.

* Ordinary use on a civilian or taxi Glide selects a free passenger pod. A full car refuses entry. An AI passenger counts as occupied. Seat 1 remains reserved even when its physical driver is NULL.
* Police and ambulance controllers (`npc_dvbgn_police`) refuse all new player entries. The entry hooks also cover direct pod use and prevent a denied Glide switch before the old seat is vacated. Occupants can leave.
* When the controller goes away, a remaining passenger does not hold the service lock. A human may take a vacant driver's seat subject to external locks. While they drive a service car, other seats stay closed.
* `actor:EnterVehicle(car, animate)` schedules boarding. A replaced body, occupied driver pod or failed controller can cancel it. Observe `BGN_OnEnterVehicle(actor, provider)` for success. [Watch the rebind](../examples.md) to refresh entity references.

The client draws the DV controller as the seated body. Glide’s HUD reads physical pods and can show an AI seat as empty. To verify a free third seat from the client console, run `glide_switch_seat 3`. If initial boarding never succeeds, the server removes the empty spawned car after three seconds.
