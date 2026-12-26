# Wanted levels and offenders

Sources: `systems/wanted/`, `config/states/sh_wanted.lua`. The server owns wanted state and reactions; clients receive records and render the HUD/halos.

| Server cvar | Default | Purpose |
|---|---|---|
| `bgn_enable_wanted_mode` | `1` | Enables wanted behavior; changing it clears existing wanted entries. |
| `bgn_wanted_share_position` | `1` | Officers on foot in `defense` approach the position of a wanted player seen by any `residents` actor within detection range. After a scan finds no witnesses, officers fall back on normal enemy memory. Reports do not grant line of sight for shooting. |
| `bgn_wanted_ignore_fov` | `0` | Allows detection from any direction for each player while wanted. |
| `bgn_wanted_time` | `30` | Base wanted duration in seconds. |
| `bgn_wanted_level` | `1` | Allows level escalation (up to level 5). |
| `bgn_wanted_level_up_period` | `60` | Seconds between automatic level-ups of a wanted NPC/actor (never a player); needs `bgn_wanted_level`; `0` disables. |
| `bgn_wanted_police_instantly` | `1` | Enables immediate police response handling. |
| `bgn_wanted_impunity_limit` | `5` | Impunity threshold used by wanted actions. |
| `bgn_wanted_impunity_reduction_period` | `10` | Seconds between impunity reductions. |

With Glide, Decent Vehicle support and road waypoints, the server can deploy one Rhino crew at wanted level 5. Once deployed, the crew pursues its nearest living enemy at any wanted level, including attackers it identifies through the usual witness and teammate help rules. A respawned player can become an enemy again by attacking allies. The crew ceases fire when it has no eligible target. Normal vehicle cleanup handles the tank and crew.

The Rhino uses road waypoints when the direct path is blocked. It can turn the hull in place and fires when the turret is aligned and the shot is clear. The server cvar `bgn_glide_tank_miss_chance` (0–100, default 60) is the chance per shell that the crew aims to either side. A shell can damage nearby targets on impact. Its splash cannot damage its own Rhino or that vehicle's occupants.

Kills, witnesses, police calls and arrest refusal feed wanted handling. Ignored/arrested players and resident/medic actors are excluded from new wanted entries. Actor wanted identity survives DV body replacement.

**Players.** Confirmed outgoing damage or a sighting by a living non-allied resident (including police) refreshes the timer. Sightings follow [actor vision rules](brains.md#actor-fov) within `bgn_wanted_detection_radius` (default 1500 units). Walls and floors block sight at any distance. Engine-transparent windows allow sightings even when only the head is visible above a sill. Arrests still require a clear approach. A trace hitting the target vehicle counts as a sighting. Incoming damage, radio backup and following a reported position do not extend the timer.

Once per second the server queries nearby entities with `ents.FindInBox` and checks exact distances. The `bgNPC.Tasks` scheduler spreads each player scan across ticks. Memory and alerts can reuse a trace for up to 0.35 seconds when both endpoints stay still. Each check re-evaluates whether facing is required. Firing and arrest checks remain independent.

**Reinforcements.** When officers summoned by wanted level lose their last enemy, their normal unseen interval starts again (`bgn_actor_unseen_time`, default 30 seconds). Seeing any pedestrian’s feet, chest or head through a window protects them from removal and relocation. The usual [cleanup rules](menu.md) apply, including the fast travel exception.

**Other targets.** Residents still detect them within 600 units through cover or within the configured radius with line of sight. A non-player target leaves the wanted list after 15 consecutive seconds outside every living player’s view zone without police detection or active pursuit. The zone uses player field of view and half of `bgn_spawn_radius_visibility`, ignoring obstacles. An officer in `defense` with that combat target resets this grace period. Pursuit alone does not refresh the normal wanted timer.

Residents and police sharing a team cannot become enemies through an ordinary hit or kill. Friendly hits do not start fear, help, arrest or crime reporting; `bgn_team_damage` controls health damage only. A police witness can pursue an allied driver locally for a [traffic collision](vehicles.md). Automatic wanted assignment excludes resident actors, and regular cleanup removes stale resident entries. `SetTeam`/`AddTeam` reconcile mutual enemy lists immediately; becoming a resident clears wanted, and joining the primary officer's team clears that actor's arrest.

Nothing in the addon removes a civilian's `residents` team. Vehicle collisions are no exception: running over a civilian or ramming an officer or a police car never turns the driver into an offender. Police in a car ignore a civilian driver's ram and take no damage from it; a ram by a non-civilian actor keeps the 10% reaction chance. See [brains](brains.md) and [arrest](arrest.md).

<a id="police-helicopter"></a>

**Police helicopter.** With the Apache NPC addon installed, BGN can dispatch a police Apache at wanted level 5. It checks visibility and hull clearance at the raised spawn point and requires at least 1200 horizontal units from every living player. When BGN registers the aircraft, it applies the police livery to the main fuselage using the Apache's `models/blackapache/hunter` material slot.

With the Apache version that supports retreat, the helicopter keeps flying while it has a living assigned enemy or an eligible wanted target, even when the target is out of sight. Five seconds after the last target is lost, it climbs where there is clearance and fades out over four seconds. A new target during the fade restores normal flight and visibility. A shot-down Apache follows its own crash and wreck sequence. Helicopters placed directly through Sandbox retain the Apache addon's behavior.

## Integration

Wanted cleanup checks the player's engine life state on the server and client. A living player at 0 HP, for example in god mode, can still be detected and pursued. Death clears wanted status and ends that pursuit. After respawn a new offense can interrupt an officer's [return to a patrol car](vehicles.md#driving-and-verification).

SERVER detection requires both a living Actor and a valid current entity. A seated observer awaiting body replacement cannot refresh the wanted timer until its entity is restored; `Actor:IsAlive()` alone does not guarantee an engine entity exists.

Obtain `local wanted = bgNPC.Modules.Get('wanted')` after systems load; it may be nil before then or in a different realm. Query `wanted:HasWanted(entity)`, `GetWanted(entity)` and `GetAllWanted()`. Change state on SERVER with `AddWanted(entity, time)` and `RemoveWanted(entity)`; adding an existing target does not reset or extend its timer. Automatic wanted rules filter protected actors. Direct `AddWanted` bypasses that selection path; callers must honor those restrictions. Regular cleanup drops resident actors. The returned wanted record supports `UpdateWanted(time)`, `SetLevel(level)`, `LevelUp()` and `LevelDown()`; nonpositive SetLevel removes wanted, levels above 5 are capped.

See [wanted hooks](../reference/hooks.md#wanted-events) for arguments and timing. The server sends existing records to a player on `BGN_PlayerReady`. Client UI options do not disable the authoritative server system.

## Helping a side in a fight

SERVER treats a hit on a shared enemy as assistance under the witness rules below. A confirmed kill can earn a temporary alliance with the side that saw the player kill its enemy. A street gang speaks only for its own members. A lone thief speaks only for himself. Helping residents this way does not add to the crime counter. A wanted player cannot join their side.

Armed allies can defend the player against visible attackers, including reinforcements. A stray hit does not break membership. Killing a temporary ally ends the pact with that side. Otherwise it ends after five quiet seconds when the side has no enemies and nobody considers the player an enemy. Death, arrest and disconnect also clear it. DarkRP jobs and user group assignments remain independent.

## Conflict memory and witnesses

SERVER keeps one directed record per pair in the existing `first_attacker` module. Only confirmed positive damage creates a record; vehicles resolve to their driver. Retaliation refreshes the timestamp without reversing the initiator. A defender can still initiate a separate conflict against someone else. Same-team actors and the existing consensual brawl are excluded. Residents/police do not blame a retaliating victim unless it is already a threat to their team. A player attacking a foreign NPC/NextBot with `Disposition(player) == D_HT` is defending against that entity; missing `Disposition` is safe.

Before blaming an initiator, every actor applies the common-enemy rule: if the damaged target is already in that observer's enemy list, the hit does not make its attacker an enemy. This exception is refused when observer and attacker already list one another as enemies in either direction, or there is `D_HT` between observer and attacker in either direction (configured relationships, body dispositions and available entity `Disposition` methods). It creates no permanent alliance and clears no enemy entries. For example, a neutral gangster shooting a player already hunted by police is not blamed for the first hit, even without wanted status. Factual pair initiator memory is still kept; a later attack on an uninvolved ally is a separate offense. `IsEnemyOfTeam` includes the observer's own enemy list as well as its teammates.

Damage witnesses must see the attacker within 2500 units, with LOS and, for attacking actors, FOV. Seeing only the victim or knowing wanted status does not bypass this. Other teams protect their allies; residents/police also resolve conflicts between outsiders. Enemy assignment and wanted status are separate. `CallForHelp` shares a threat with teammates within 1000 units who see the caller, even when those teammates cannot see the enemy. The caller must personally see a player to report them.

Calm witnesses and newly spawned pedestrians awaiting their first activity can react to a known enemy. They register the enemy before entering fear or starting a police call. Busy witnesses skip the repeat reaction roll for a known enemy.

When a player kills an ally in sight of civilian pedestrians and police begin a protected arrest, the ceasefire removes the player from combat. Witnesses without other enemies cower for five seconds before resuming ordinary activity. This reaction excludes medics and requires no new police report.

Records expire after 60 seconds without damage or LOS between the participants (either direction, no FOV). Death, completed arrest and wanted removal clear every record involving that entity in either role. DV body replacement transfers both roles and the impunity counter. This memory is server-only, not a client snapshot.

## Initial wanted assignment

With wanted enabled and peaceful mode off, players and actors not currently in residents share the main kill handler's witnessed-kill impunity threshold (`>= bgn_wanted_impunity_limit`, `0` disables), reduced by one each `bgn_wanted_impunity_reduction_period` seconds (`0` disables decay). Counts concern killed actors. Instant wanted for killing a police actor additionally requires another living police actor to see the killer with LOS and FOV within 2500 units; the dying officer and killer cannot be witnesses. Ordinary threshold kills also require a witness with LOS/FOV.

A foreign entity (neither player nor actor) becomes wanted without a witness if it kills any residents/police actor, or has `Disposition(actor) == D_HT` towards any living residents/police actor. Hostility is polled once per second; `bgn_ignore_another_npc` disables this polling. For local enemy detection, a hostile foreign entity must be within 2500 units and LOS; FOV is not required. Foreign NPC dispositions towards ordinary actor bodies are preserved instead of being replaced from player relations; the existing NextBot player-disposition adapter remains in use. There is no guessed hostility for entities without `Disposition`.

Completed witness calls and police radio backup remain wanted sources. Resident/medic and existing ignored/arrested exclusions remain protected. Arrest escalation is described on the [arrest page](arrest.md#escalation-during-an-arrest). Wanted assignment still informs all police immediately.

Once wanted status starts, subsequent actor kills count toward higher stars even without witnesses. Kills already recorded when wanted status was assigned contribute no progress toward the next star.

<a id="behavior-decision-tree"></a>

## Behavior decision tree

The optional [held-weapon reaction](brains.md#lethal-weapons) is a separate SERVER input, without damage:

```text
Actor killed → inspect last damage and the killer's current active weapon
├─ Explosion / vehicle damage / player killing from a vehicle → do not learn
└─ Same attacker + valid active weapon + new class → cache it, rewrite DATA (even with checkbox off)

Once per second: bgn_react_to_lethal_weapon = 1, non-peaceful mode
├─ Living player/NPC/NextBot holds a class from the cache
└─ Living residents/police observer; not self or teammate
   ├─ Ignored player / player in friend mode / beyond 800 / outside FOV / blocked LOS → skip
   ├─ Existing enemy → police update weapon choice; no new reaction
   └─ New target → pick at_damage reaction
      ├─ ignore/none or AddEnemy rejected → no new state
      └─ Enemy accepted → store reaction; if calm, clear targets and change state
         └─ Holstering/disabling does not clear enemies; normal memory applies
```

This input assigns no wanted level directly. Existing police calls and sharing can propagate the threat.

This is the implemented **SERVER** tree in the local 2.5.1 implementation on `dev`; it does not establish a Workshop release. CLIENT receives wanted records but does not determine guilt. `O` is the observer, `A` the attacker and `V` the damaged target. LOS checks obstacles; the damage-witness FOV check requires the attacker to be strictly in front of the observer's eye/forward direction (including NextBot bodies).

```text
Damage attempt
├─ Resolve siege payload owner (attacker, then inflictor) before reaction/team checks
│  └─ Vehicle resolution then follows the existing driver rules; hook order does not choose the team
├─ Shared team → no combat reaction; health damage follows bgn_team_damage
├─ Existing personal/team/mode/protection hooks may block damage
│  └─ The victim's own reaction can happen here, before health changes
└─ Positive actual damage (engine or virtual seated health)
   ├─ Invalid participant/ignored attacker, self-hit, shared team or consensual brawl → stop this notification
   ├─ Living pair (except same-team ACTOR pairs) → record first A → V, or refresh time
   │  └─ Response V → A never reverses the saved roles
   ├─ Friend mode with a player involved → keep its separate reaction override
   ├─ A already under arrest → evaluate confirmed-harm escalation first
   └─ Emit BGN_ConfirmedDamage
      ├─ Police handler → try to start/continue arrest
      ├─ Witness handler → determine a local enemy and reaction
      └─ Wanted handler → refresh the attacker’s timer, otherwise the victim’s if the victim is not a player
```

The last three items are subscribers, not a guaranteed order between hook handlers. Pair recording and existing-arrest harm checks precede that notification. Fatal hits need not create a new live-pair record; death/wanted callbacks have their own paths. See the [arrest tree](arrest.md#arrest-decision-tree).

```text
Damage witness O
├─ O is A/V, dead, too far (>2500), or cannot see A through LOS → skip
├─ A is an ACTOR outside O's FOV → skip (players/foreign entities need no FOV)
├─ Both sides share O's team → skip
├─ Neither side shares O's team, and O is not residents/police → skip
└─ Eligible witness
   ├─ If only A is a teammate, swap A/V for the resolver
   │  └─ Visibility above was checked against the actual attacker before this swap
   ├─ ResolveEnemy(O, V, A) → no choice → no new enemy/reaction for this hit
   └─ ResolveEnemy returns a side
      ├─ Protection cooldown / hook veto → no enemy
      ├─ Calm O picks ignore/none → no enemy
      └─ Choose configured reaction and request AddEnemy
         └─ Final guards can refuse: peaceful mode, team, mechanics,
            ignored entity, arrest/medic protections or another hook
```

For a direct resolver call, `A`/`V` are the supplied sides; the witness normalization above is not performed inside `ResolveEnemy`. The first matching rule wins:

| Priority | Condition | Resolver result |
|---|---|---|
| 1 | Unsupported participant type, or ACTOR A and V share a team | None. |
| 2 | Both sides are teammates of O, or A is an actor and both A and O already consider player V an enemy | None. |
| 3 | Only V is O's teammate | A. |
| 4 | Only A is O's teammate | V. |
| 5 | V is already O's enemy; A and O have no enemy-list hostility or `D_HT` in either direction; V is not O itself | None: the common-enemy exception. |
| 6 | O is residents/police and V was first to attack A | If A is a threat to O's team, choose A; otherwise choose V. |
| 7 | Player A attacks foreign NPC/NextBot V | V if its available `Disposition(A)` is `D_HT`; otherwise A. |
| 8 | Foreign non-player A attacks player V | A. |
| 9 | A is wanted, otherwise V is wanted | A first, otherwise V. |
| 10 | O is residents/police and A was first to attack V | A. |
| 11 | V is a threat to O's team, otherwise A is | V first, otherwise A. Includes O's own enemy list and existing team conflict evidence. |
| 12 | ACTOR A does not list V as an enemy, otherwise ACTOR V does not list A | V first, otherwise A. |
| 13 | A player participates and the pair has a saved initiator | The saved initiator. |
| 14 | No rule matched | None. |

`D_HT` disables the common-enemy exception; it does not force the resolver to choose A ahead of every later rule. Existing enemy lists are never cleared by the exception. The personal victim reaction, wanted broadcasts, help and scripted enemy assignments are separate entry points, not globally filtered by this resolver.

```text
Other ways to learn an enemy
├─ Foreign entity has direct D_HT towards a living ACTOR
│  ├─ Within 2500 + LOS, without FOV → local enemy/reaction request
│  └─ That ACTOR is residents/police → wanted request without a witness
│     (poll every second; peaceful/ignore-other-NPC modes stop the poll)
├─ CallForHelp → living teammates within 1000 who see the caller, no FOV
│  └─ Help mechanics, arrest veto, protection cooldown and AddEnemy guards still apply
├─ Periodic sharing → existing source/team/gang visibility rules
└─ Wanted broadcast / police backup → independent police notification
```

```text
Initial wanted request from built-in gameplay
├─ Arrest refusal/escape/harm/kill → follow the arrest tree
├─ Completed witness phone call → report eligible known enemies
│  └─ Police already know the enemy or it is already wanted / hook veto / failed call → no new report
├─ Police radio backup → a new player pursuit requires visual contact
└─ An ACTOR was killed
   ├─ Peaceful mode, wanted disabled, or invalid killer → stop this kill handler
   ├─ Killer is still a residents ACTOR → stop; ordinary kills do not remove this team
   ├─ Killer already wanted → refresh timer / evaluate level-up
   ├─ Killer is neither player nor ACTOR
   │  └─ Victim is residents/police → wanted, no witness required
   └─ Player / other ACTOR killer
      ├─ No other living ACTOR sees the killer with LOS + FOV within 2500 → stop
      ├─ Instant-police-kill enabled + police victim + police witness → wanted
      ├─ Enabled impunity threshold reached (>=, default 5) → wanted
      └─ Otherwise → retain the witnessed-kill count if threshold counting is enabled
```

New entries still pass through `AddWanted` exclusions for ignored/arrested entities and resident/medic actors. Assignment informs all police; it does not imply each officer witnessed the crime. Manual API calls and third-party hooks are outside this built-in trigger tree.

### Consequences of the priority order

| Situation | Current outcome |
|---|---|
| Neutral gangster hits a player already in the observer's enemies | No new enemy or arrest solely for this hit; player wanted status is unnecessary. Another observer without that knowledge can decide differently. |
| The gangster is already hostile to the observer | A hit on a shared player enemy does not erase or escalate the existing rivalry. |
| A previously protected shooter attacks an uninvolved ally | Re-evaluate this new pair; the shared opponent gave no lasting immunity. |
| A non-hostile suspect hurts the primary officer's known enemy during arrest | Excluded from non-police injury/victim limits; killing still escalates separately. |
| First-attacker memory expires | It removes pair evidence, not all enemy lists or an active wanted record. Those have separate lifetimes. |

Sources: `api/sv_combat.lua`, `actor/events/sv_self_damage.lua`, `actor/events/sv_damage_reaction.lua`, `systems/sv_first_attacker_found.lua`, `systems/sv_relationship.lua`, `systems/wanted/sv_wanted_actions.lua`, `systems/wanted/sh_wanted_class.lua`. See [conflict memory](#conflict-memory-and-witnesses) for resets and [arrest](arrest.md) for weapon choice.

<a id="combat-continuation"></a>

### Combat decisions after an enemy is accepted

Hostile players have priority. When an actor fighting a player accidentally hits a non-target actor, health damage still applies without starting another fight. A fatal police hit can provoke the victim’s allies. Armed residents can defend themselves and their allies against the player even when officers join.

Civilian bystanders ignore an unarmed pedestrian actor when police share the suspect, when the civilian detects the suspect through wanted status, or when they see an officer land a nonfatal hit. The check uses the active weapon on the NPC or NextBot body. Civilians still react to an actual attack. Zombies and occupants of vehicles remain eligible threats without an active weapon.

Repeated attacks on police within five seconds divert about a quarter of nearby pursuing officers (within 1200 units, at least one out of two). A lone officer stays on the player. The assignment lasts five seconds after the last qualifying hit. Other wanted records remain active.

This SERVER flow applies after the entry paths above. FSM runs the state; GOAP may plan an existing fight. Full tactic limits belong to [brains](brains.md).

```text
Accepted enemy
├─ Observe all visible known enemies; share positions with original observation times
│  ├─ Hidden ordinary enemy: more than 60 s without a sighting/report → forget
│  │  └─ Engine pursuit writes do not refresh this timer; see actor brains for wanted, always-visible and fear exceptions
│  └─ Body replaced → move position/time, combat target and recent-attacker references
├─ Prefer hostile players. Within a tier: attacker within 5 s → siege → squad → previous target → nearest living enemy
│  ├─ Metrocop equipment uses this target; no combat enemy → arrest-target fallback
│  ├─ Hidden → last observed position / squad column; no position → stop
│  └─ Visible → combat movement; GOAP may choose cover, backup, breach or siege
├─ Police holding negotiation fire → cannot start or join siege
│  └─ Already in siege → negotiation cannot acquire its weapon capabilities
└─ Fighting with a living known enemy within 1000 inclusive
   ├─ Ordinary population recycling/respawn → blocked
   └─ NextBot HandleStuck / PullOut teleport → blocked; movement/jump attempts remain
```

These are cooperating state/timer paths, not a single atomic tick. They do not bypass existing state hooks or admin/death cleanup. Negotiation still uses the current radius/fear/relative-distance hostage rule, without LOS or firing-line alignment.

## Completing a police call

SERVER rejects a new call without a valid selected enemy or when police already know it (including an active wanted entry). Damage/protection reaction selection also checks the event's enemy before `AddEnemy`, so a newly reported wanted attacker cannot bypass the entry check. The reaction becomes `fear`.

Once `calling_police` has started, losing LOS, the target becoming wanted or belonging to police do not abort its 7–15 second countdown. Starting a call about a player requires sight or an attack by that player within the last 5 seconds. The same condition applies when a player approaches within strictly less than 300 units and interrupts a call. For other targets distance alone suffices. Allied `CallForHelp` can add enemy knowledge without changing the caller's state, and GOAP leaves the active call to the FSM. Missing enemies/invalid targets and disabling wanted still end the state safely. Entry limits remain: at most two callers near a player, no new call when the selected enemy is already wanted or police already know it, and wanted mode must be enabled. Completion excludes teammates before filtering enemies through police knowledge and `BGN_PreCallingPolice`, then normally enters `fear`; finishing the animation does not guarantee a new wanted entry.
