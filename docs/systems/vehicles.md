# Vehicles and Decent Vehicle

DV is optional. Install Decent Vehicle, the car content used by your actor config, and DV waypoints for the map. Pedestrian navigation and DV roads are separate. Server providers own boarding and driving; clients render seated actors.

Actor configs can list registered Glide car entity classes in `vehicles`, for example `declasse_merit` from Liberty City // GLIDE. Install Glide // Styled's Vehicle Base and a Decent Vehicle version with Glide support. The server spawns cars derived from `base_glide_car` using the road heading and the actor's configured position and angle offsets.

With Glide installed, the default fleets include stock Glide vehicles alongside existing entries. Custom actor configs still override these lists. The spawner skips unavailable classes when choosing a vehicle.

An active Decent Vehicle controller reserves the Glide driver seat. When a living actor driver exits, the server applies the parking brake and reduces horizontal speed by 80% after releasing the controller. If the driver dies, the car can coast.

BGN-driven Glide cars have a 600 units/s speed cap. The Rhino uses 340 units/s. The driver lowers the cap toward 220 units/s when aligning with a waypoint or approaching a sharp turn. These limits apply only to Glide.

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

Police keep pursuing driving suspects, use ranged weapons against enemies in cars and avoid boarding loops. An officer steps out when a live enemy is within 800 units of the car and is not driving away (its car moved within the last 6 s), or the car is at 20% health or less. A seated officer has no NPC senses: once a second the server makes a hostile NPC (hostile to players) or a NextBot hunting a player/actor within 1000 units and in sight of the car its enemy, unless `bgn_ignore_another_npc` is on. Siren control has one owner and tolerates brief target loss. Native DV sensor timing is preserved; bounded local recovery handles blocked vehicles without replacing DV globally. Vehicle spawn distance and hidden cleanup have separate settings from pedestrians.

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
