# Actor brains and bodies {#actor-brains}

**Why did a citizen run instead of fighting?** A weighted reaction can select fear even when the actor knows who attacked. The actor’s configuration determines its possible reactions. The brain chooses what to do. The body carries it out.

| I want to… | Where to look |
|---|---|
| Compare NPCs and NextBots | [Body selection](#bodies) |
| Inspect a decision in game | [Brain selection and debug command](#choosing-a-brain) |
| Understand who saw a weapon or a killing | [Vision](#actor-fov) · [Weapons](#lethal-weapons) · [Witnesses](#threat-search) |
| Explain a chase or a group fight | [Pursuit](#pursuing-an-occluded-target) · [Allies](#weapons-and-teams) · [Tactics](#goap-brain) |
| Find out why someone stopped walking | [Update intervals and walk limits](#lod) |

The server owns `actor.brain` and `actor.body`. All distances below are in Source units. Change server settings from the server console or through the [settings menu](menu.md) as an administrator.

## Choosing a brain {#choosing-a-brain}

Changing `bgn_brain` rebuilds the brains of existing actors immediately. You can compare modes on the same map.

| Server command | Decision rule |
|---|---|
| `bgn_brain fsm` | **Default.** Run the current state, such as walking or fleeing. |
| `bgn_brain goap` | Plan combat actions. Keep the usual states for everyday behavior. |
| `bgn_brain auto` | Use a registered `brain` from the actor config first. Otherwise select GOAP for a nonempty `weapons` list and FSM for everyone else. |

**Example.** In `auto`, a citizen with a weapon list can use GOAP even if the spawn roll left them unarmed.

### Inspect a plan in game {#inspect-plan}

1. Record the current `bgn_brain` value. Set `bgn_brain goap` on the server.
2. As an admin, look directly at a BGN actor and run `bgn_goap_debug` in your **player console**. The dedicated server console has no viewpoint.
3. Read the goal set, goal, plan and facts in chat. A dash can mean there is no active plan. If prompted to look at a GOAP actor, check the target and mode.
4. Restore the value from step 1.

### How the state machine reacts {#fsm-brain}

The finite state machine (FSM) runs the current state’s `update` in `bgNPC.States`. With no state it picks one from `at_random`.

- **Direct hit** → `GetReactionForDamage` draws from `at_damage`.
- **An ally needs help** → `GetReactionForProtect` draws from `at_protect`.

Both modes use these weights, including `ignore`. Learning about an enemy alone does not start a GOAP attack.

## Choosing a body {#bodies}

The body handles movement, engine schedules, relationships, weapons and animation. Choose it separately from the brain.

| `bgn_actor_body` | What spawns | Compatibility |
|---|---|---|
| `npc` (default) | Native HL2 NPC. The old `auto` value also selects this mode. | Supports integrations that expect `IsNPC` and `OnNPCKilled`. |
| `nextbot` | On [mapped routes](navigation.md), `npc_citizen`, `npc_metropolice` and `npc_combine_s` can spawn as `bgn_nextbot`. | NPC-only addons may miss these actors. |

### NextBot movement and hostility {#nextbot-movement}

- **Stuck on a route.** With `bgn_nextbot_jump 0` (default), the bot can wait and teleport to the next point outside the [combat radius](#pursuing-an-occluded-target). Set `1` to try a jump first.
- **Enemy overhead.** A defending bot stops following its route if a visible enemy in range is higher above it than the horizontal distance between them. Shots account for target height.
- **Missing animations.** Unarmed models without basic movement sequences use rifle or pistol animations instead.

In NextBot mode, `systems/sv_nextbot_hostility.lua` checks foreign HL2 NPCs within 2,500 units every second. Each NPC’s most frequent disposition toward players determines how it treats nearby bots. A tie or no players gives neutral (`D_NU`).

Peaceful mode and `bgn_ignore_another_npc` skip the periodic check. Native NPC bodies keep their [direct relationships](wanted.md#conflict-memory-and-witnesses).

## Perception {#perception}

<a id="actor-vision"></a>

### Who can see behind them? {#actor-fov}

**Walls still block sight.** The server checks the field of view separately for each player.

1. `bgn_actor_fov 1` (default) normally requires the player to be in front. Set `0` for all directions.
2. The [wanted exception](wanted.md) applies only to the wanted player.
3. Seeing a player, taking damage or receiving an allied report grants all-round attention for `bgn_actor_fov_memory` seconds (default 5, range 0–60, `0` disables it).

A fresh sighting renews attention. A report carries the original observation time. Adding an enemy alone grants no rear sight, and forgetting the player ends attention.

<a id="reaction-to-weapons-in-hands"></a>

### Holding a weapon or firing it {#lethal-weapons}

| Server setting (both default to `0`) | When enabled with `1` |
|---|---|
| `bgn_react_to_lethal_weapon` | Once a second, residents and police check visible players, NPCs and NextBots in front of them within 800 units for a learned weapon class. |
| `bgn_shot_sound_mode` | Experimental. A recognized player shot within 2,500 units can trigger a protection reaction even on a miss. The actor must see the shooter. |

**Why does a drawn gun get no reaction?**

- The list starts empty. Even with detection off, the server learns the active weapon class when its holder kills an actor. The last damage must match the attacker. Explosions, vehicle damage and players in vehicles are excluded.
- Allies, ignored players and players in friend mode are exempt. Peaceful mode suppresses the reaction.
- The actor rolls `at_damage`. With `ignore`, `none` or a rejected `AddEnemy`, nothing changes. A busy actor can accept an enemy without switching states.

Detection alone creates no damage, conflict record or wanted level. Holstering the weapon or switching detection off leaves existing enemies in memory.

**Server storage.** `systems/sv_lethal_weapons.lua` maps class names to `true` in `data/background_npcs/lethal_weapons.json` across maps. Only new classes trigger a rewrite. The cache survives script reloads, so apply offline edits at the next map or server start.

A malformed file is reported and protected from overwrites for that cache’s lifetime. A failed write leaves the class in memory. Clients receive only the setting.

<a id="panic-and-threat-search"></a>

### Witnesses who missed the killer {#threat-search}

Enable `bgn_threat_search 1` under **NPC behavior → Combat and reactions** (default `0`). One tick after `BGN_OnKilledActor`, the server checks calm, living allies on foot within 1,500 units who can see the death but cannot see the killer.

The trace runs from the victim to the observer’s eyes without a view cone. Existing enemies of the killer, ignored or noncombatant killers, deaths in vehicles and peaceful mode skip this search.

| Witness | Response | End |
|---|---|---|
| Resident other than police or medic | `panic` — scream, run to cover and crouch. | Return to a random state after 15–25 s. |
| Police or `bandits` | `search_threat` — approach within 200 of the incident’s recorded killer position, then patrol within 600. | After 45 s or when the killer dies. |

**An innocent bystander can be mistaken for the killer.**

1. A witness looks for the same active weapon class. With no weapon, a class in `bgn_arrest_safe_weapons` or a player in a vehicle, only the killer qualifies. Allies, ignored entities and friendly players are excluded.
2. The same suspect must be visible ahead within 500 units for three consecutive checks. Checks are at least 0.33 s apart and depend on brain updates.
3. A searcher rolls the damage reaction (`ignore` or `none` becomes `defense`). A panicking actor runs. Only the recognized player hears the alert. If `AddEnemy` refuses, the current state continues.

An attack or a new enemy from another system interrupts either state. The spawner cannot recycle or teleport actors during these states.

## Combat and allies {#weapons-and-teams}

### What happens when the target disappears? {#pursuing-an-occluded-target}

`GetEnemy` keeps a stable target and gives hostile players [priority](wanted.md#combat-continuation). The actor still checks other enemies for sightings.

| Situation | Decision |
|---|---|
| Last position known | `defense` advances to it. A squad forms a column without the usual 550-unit gap. Loss of sight ends cover. |
| No position known | Stop. The actor cannot track movement through walls. |
| An ally relays a sighting | Keep the original position and time. Neither a report nor an engine memory update restarts the 60 s search. |
| The body changes | Keep the selected enemy, last sighting and recent attacker. |

Police retain wanted players until pursuit ends. Always-visible targets have separate rules. A frightened actor uses a reported player position for up to 5 s, then rests if safe. After 20 s without contact, frightened non-police actors forget the player even during pursuit.

**Combat radius.** A living known enemy within 1,000 units protects a living fighter from ordinary population cleanup, recycling and NextBot recovery teleports. The server checks again before a delayed respawn. This fixed radius does not override death, administrative cleanup or disabling an actor type.

### Who joins a fight? {#sharing}

- **Direct attack.** The first hit can add a non-allied attacker even mid-fight. Hooks can veto the reaction. `bgn_team_damage 1` allows health loss between allies without retaliation. A collision does not remove `residents` membership.
- **Call for help.** Every `bgn_enemy_share_period` seconds (default 2, `0` disables), a fighter on foot tells allies within 1,000 who can see the fighter. A calm ally rolls `at_protect`. A busy ally only records the enemy. Only police accept reports while seated.
- **Player reports.** A sighting circulates for at most 5 s. Civilians must see the player themselves to react to periodic reports. See [gang exceptions](gangs.md).
- **Frightened ally.** On the same timer, a calm pedestrian must see both the frightened teammate and one of their enemies within 1,000. The scan only considers frightened actors within 2,500 of a living player.

### Theft and police intervention {#theft}

1. A thief runs after an attempt, even a staged one. In Sandbox the thief can hold one spare stolen weapon. A BGN NextBot only exposes its active weapon, so there is no spare to steal.
2. An NPC victim who sees the attempt can react immediately. A completed theft has a 30% chance of being noticed. The victim can call police, shout or chase the thief.
3. Only police intervene as bystanders. A free officer who sees the attempt or sees both the caller and the fleeing thief can pursue and arrest the thief.

Loot stays with the thief through vehicle changes. A player or police hit can release it. A failed weapon drop keeps the slot occupied. DarkRP wallet theft applies to players, and a missing nMoney2 drop entity leaves the amount with the thief.

### Delay between skirmishes {#delay-between-skirmishes}

The first `at_protect` response of `defense` can suppress new interventions against **another BGN attacker** within 2,500 units. `bgn_fight_cooldown` defaults to 60 s (`0` disables). Police, direct self-defense, players and external attackers are exempt. See [protection cooldown](gangs.md).

### Squads {#squads}

With `bgn_module_tactical_groups 1` (default), teammates in `defense` within 1,200 units regroup every second. Up to five follow the healthiest member’s target.

- No one sees the target → column. Four or more healthy members with a visible target → wedge. Otherwise → line.
- Members below 40% health stand behind. Inspect `actor.squad.slot` for position and `bgNPC.Squads.list` for active groups.

### Weapons and accuracy {#accuracy}

| Event | Result |
|---|---|
| Successful `getting_weapon_chance` roll | The actor starts armed. A frightened unarmed actor can seek a free weapon within 500 and fights with poor proficiency after pickup. |
| NextBot fires | `weapon_skill` scales spread from poor to perfect by ×1.4, ×1, ×0.67, ×0.33 or ×0.2. The bot drops its held weapon on death. |
| Actor fires at its current BGN enemy | Each volley has a 1% chance to aim at the center without spread. A hit on that enemy is lethal. Obstacles still intercept bullets. Players are exempt. |

#### NextBot pistol cadence {#nextbot-pistol-cadence}

The stock pistol fires 1–3 separate shots about 0.2 s apart, then rests 0.45–0.8 s. Each shot checks visibility and friendly fire. Reloading the 18-round magazine takes 1.8 s. A reload or change of weapon or target resets the burst.

## How GOAP plans a fight {#goap-brain}

Goal-oriented action planning (GOAP) starts in `defense` or `retreat`. A fleeing actor can borrow it solely to find a door. An unrelated state change ends the plan. The planner leaves an arrest or surrender alone.

1. **Observe.** Sensors refresh facts every second and on events such as damage, a new enemy or a state change.
2. **Pick a goal.** The team or a registered `goap_set` selects priorities. The planner looks for the highest-priority goal with a usable plan.
3. **Plan.** A* finds a low-cost sequence of actions. Each action runs an existing FSM state.

### Example plans {#plans}

| Situation | Possible plan |
|---|---|
| Visible armed enemy | `take_cover → attack`. Find a hidden route point within 1,000, crouch for 3 s, then fight with `in_cover` for 10 s. |
| Outnumbered police | `take_cover → call_backup → attack`. Without cover the officer can call in the open. |
| Wanted actor | `hide` runs `retreat`. The actor can fight back within 190 units and retreat again below half health beyond 300. |
| Gangster facing police | `surrender` can start `arrest_surrender` with [arrest mode](arrest.md) enabled and an eligible officer nearby. |

**Two different health checks.** Below 50% health, `can_surrender` permits a surrender attempt (8% per attempt). The `low_health` fact used for other priorities requires less than 35%.

**When do police call backup?** Within 2,000 units there must be at least two living enemies and more enemies than living officers, including the caller. Up to three free officers on foot within 4,000 can respond. Each officer can call once a minute. With wanted mode on, non-police enemies of the caller become wanted.

### Extending the planner on the server {#extending}

Start in `brain/goap/sv_goap_actions.lua`. These are internal extension points. To inspect the selected goal set after initialization, run this in a server script with an existing actor.

```lua
for _, actor in ipairs(bgNPC.Actors.GetAll()) do
    print(actor:GetNPC(), bgNPC.GOAP.SetFor(actor))
end
```

The result shows which set would apply, even to an FSM actor. Use [the debug command](#inspect-plan) to check the active brain.

| Mechanism | Contract |
|---|---|
| `bgNPC.GOAP.sensors` | A sensor receives `actor, npc, enemy` and returns a boolean. Handle missing enemies. |
| `bgNPC.GOAP.RegisterSet(name, priorities)` | Map goal names to priority functions of the world state. Built-in sets are `police`, `gangster` and `citizen`. |
| `bgNPC.GOAP.RegisterAction(name, def)` | Supply `state`, `pre`, `effects` and `cost`. The state needs positive weight in `at_damage` or `at_protect` unless `always = true`. |

A trait such as `call_police` is rolled once per actor. A failed action is blocked for 5 s independently of other actions. Cached plans and failed searches depend on the same ordered action instances.

## Doors and police tactics {#tactics}

### Door shelter and breaching {#door-shelter-and-breaching}

A non-police GOAP actor fighting or fleeing can seek shelter if health falls below 35%, an armed enemy threatens an unarmed actor, or enemies within 1,000 outnumber the actor and nearby armed allies combined.

| Stage | What to expect |
|---|---|
| `hold_door` | Find an open, unlocked, unclaimed rotating door within 400. Approach from the safe side (10 s), close and brace (4 s), hold up to 12 s. Retry after 20 s. |
| `breach_door` | Police within 800 can break the holder’s temporary lock. Map locks remain protected. Opening speed returns to normal after 0.4 s. |
| `knocked_down` | The original body stays hidden and registered. Shots at the temporary ragdoll reach the actor. The breach itself deals no damage. |
| Recovery | After 3 s the actor looks for standing room within 96 and retries if blocked. Removing the ragdoll also removes the hidden actor. |

Only upright, unparented `prop_door_rotating` and `func_door_rotating` doors qualify. The model needs a `doorbracer_*` sequence. Obstructions can cancel the attempt. Losing the enemy or letting them reach the same side releases the lock.

### Sieging a single-exit room {#sieging-a-single-exit-room}

**Requires a loaded NavMesh even with custom pedestrian routes.** A GOAP fighter of class `npc_metropolice` or `npc_combine_s` initiates the siege. FSM allies can follow. Officers negotiating with a player cannot participate.

1. **Locate.** Use a sighting at most 30 s old and an entrance within 1,000. Cutting the entrance must isolate a roofed area. Adjacent leaves count as one entrance. A narrow walled passage can also qualify.
2. **Verify.** Search at most 128 areas within 900 on one floor (80 vertical tolerance). If the target vanished within 300 of a door, try the far side too. An incomplete mesh can miss real exits.
3. **Position.** Up to five take the front. Other armed allies within 2,000 withdraw at least 650. They have 15 s to get into position before a 12 s wait without normal shooting.
4. **Open the entrance.** The operator opens the door or tries a kick (35%). Door settings and reservations still apply. Deployment requires a clear path and a supported animation. Blocked paths allow 1.5 s for retries.

| Operator | One deployment per attempt |
|---|---|
| `npc_metropolice`, `deploy` | `npc_manhack` flies inward for 2 s, then uses its AI. It attacks the operator’s enemies, spares allies and disappears after 30 s. |
| `npc_combine_s`, `grenThrow` | `npc_grenade_frag` has a 3.5 s fuse. The safety check covers non-enemy actors and players except the operator. |

The group holds for another 6 s. The attempt lasts at most 50 s, with a shared 60 s cooldown per target. Damage to a participant, loss of the operator or target, arrest, map cleanup or navigation reload can end it early. The server restores door settings and body control.

### Hostage negotiation {#hostage-negotiation}

Officers hold fire when a frightened non-police actor stands in their line of fire within 100 units of their player target. The first officer offers surrender.

- **During talks** — officers stop approaching within 600 and back away within 400. A warning comes 5 s before the 20 s deadline.
- **Release** — 3 s without a shield ends talks peacefully.
- **Failure** — a kill by the player or timeout resumes fire. Talks can resume after arrest, a wanted level drop, death or 120 s.

## Why actors pause {#lod}

Under **Performance → Server**, check distance first, then the walk quota. The server reports level of detail changes through `BGN_ActorLODChanged(actor, lod)`.

| Level | Brain interval | Movement interval |
|---|---|---|
| 1 — nearby or in view | 0.2 s | 0.1 s |
| 2 — distant and unseen | 1 s | 0.25 s |
| 3 — intermittent | 0.2 s while active | 0.25 s while active |

### Distance and pauses {#pauses}

Distant unseen unarmed pedestrians can pause. Nearby actors, visible actors, armed actors and occupants keep running. Damage or a new enemy wakes an actor for at least one second.

| Setting | Default | Effect |
|---|---|---|
| `bgn_lod_near_radius` | 2500 | Near updates take priority inside this radius. |
| `bgn_disable_logic_radius` | 500 | Distance threshold for pauses after the near check. |
| `bgn_logic_pause` | 2 s | Set `0` to disable pauses. |
| `bgn_logic_active` | 1 s | Active time per cycle, minimum 0.1 s. |
| `bgn_logic_stagger` | 0.25 s | Offset per actor ID. Active periods can overlap. |

### Walk quota {#walk-quota}

`bgn_walk_quota 1` (default) limits **new destinations** for calm actors using `WalkToPos` in `walk`. Existing walks, following an entity, combat and senses continue. Set `bgn_walk_quota 0` to disable the quota.

| `bgn_walk_limit` | Result |
|---|---|
| `-1` (default) | Measure up to 200 hull traces per navigation load. Below 0.02 ms on average there is no limit. Otherwise use `floor(0.8 / average_ms)` bounded to 4–64. |
| `0` | Unlimited. |
| Positive integer | Fixed number of simultaneous walks. |

Once a second the server grants free slots for 3 s. Actors visible to a player within 5,000 units and within 60° of the viewing direction go first, then the longest waiting. Admins see an applied automatic limit in the chat greeting.

## Body changes and animations {#body-lifecycle}

### Donor animations {#donor-animations}

`bgNPC.Animator` uses an invisible server model for gestures. Clients attach visual copies of the character and weapon to its bones. Skeletons must match. Static sequences play directly on the body.

- **Start.** `Animator.Play` normally needs a viewer in the potentially visible set (PVS). Sieges use `settings.require_pvs = false` to proceed behind closed doors.
- **Late arrival.** Every 0.25 s the server checks for new viewers. They see the remaining time. Appearance is copied at playback start. Loops continue until stopped.
- **Stop.** The animator releases its frozen NPC schedule only if still current and no static animation controls the body.

### Chairs {#chairs}

In `sit_to_chair` the route brings the actor within 300, the body finishes the approach and seating starts within 60. Custom seats use `sit_to_chair_2` and are reserved before approach.

Only the middle pose loops. Leaving releases the actor’s own reservation and restores motion and collision on the original objects. Replacement bodies keep their own settings.

### Cars {#cars}

[Decent Vehicle](vehicles.md) replaces the physical body with a seated entity. The actor keeps its identity. Exiting recreates the body and equipment. If no full-body exit is clear, the actor stays aboard.

| Situation | Decision |
|---|---|
| Return to a car | Every 2 s, check eligible cars within 1,000. Enemies within 1,500 delay return. Neutral players can delay civilians. Former crew may take free passenger seats. |
| Seizure | Police and bandits can seize another group’s car. A player or teammate at the wheel prevents seizure. |
| Police dismount | A live enemy or arrest target within 800 or car health at 20% or less can trigger an exit. A fleeing driver can delay it until leaving or stopping for about 6 s. |
| Pursuit falls behind | Beyond 2,800 and unseen by all players, a pursuing car can be rebuilt on a hidden road 600–2,200 from the wanted player. The crew retains its enemies. |

**Pursuit limits.** A replacement requires fewer than `1 + wanted level` nearby pursuing cars and can happen once every 8 s per player. See `spawner/sv_police_pursuit.lua`.

**NextBot collisions.** Cars moving faster than 150 units/s can hit and throw bots. The server checks the chassis and the space just ahead every 0.1 s. When an enemy rides in a car, the bot aims at the vehicle.

A NextBot killed by a vehicle gives a short Half-Life 2 death cry. Its ragdoll plays a body impact at the first hard contact during the fall.

### Death and removal {#death}

`BGN_OnKilledActor` runs before seat release and enemy list cleanup. A seated actor can already return `false` from `IsAlive()`. For NPC bases without `OnNPCKilled`, the fallback needs a valid attacker, removal within one second of the hit and a dying body or zero health.

Arrest, fading, explicit removal and map cleanup skip this fallback. A body left without a registered actor can be removed after 3 s even with `bgn_enable 0`.

### Police at a body {#police-at-a-body}

For a death outside a vehicle, nearby bodies within 150 units form one scene. An idle or walking officer without enemies within 2,000 can inspect it. The officer waits for a responding medic’s verdict. A new enemy interrupts inspection. Revival closes the case.

### Onlookers {#onlookers}

A death outside a car attracts attention for 45 s. After 5 s, up to four calm civilians within 1,500 can gather. They watch for 12–25 s. A shot can scare them away. `BGN_ActorRevived` ends the gathering.

## Related systems {#related-systems}

<a id="medics"></a>
<a id="bodies_1"></a>

- [Medics and bodies](medics.md) — who can be saved, dispatch deadlines, danger zones, cleanup and optional Artagdoll integration.

<a id="gangs"></a>

- [Gangs](gangs.md) — group movement, help from allies and membership.

<a id="police-weapon-choice-and-witnessed-harm"></a>

- [Police weapon choice and witnessed harm](arrest.md#police-weapon-choice-and-witnessed-harm) — how officers choose a weapon and remember victims.
- [Testing and diagnostics](testing.md) — `bgn_selftest` includes `tests/sv_lethal_weapons.lua` and `tests/sv_threat_search.lua`.
