# Medics and bodies

If a medic never responds, check the population cap, casualty eligibility and nearby danger. [Medic and vehicle troubleshooting](../troubleshooting.md#missing-voices-cars-or-medics)

Server owners: `systems/sv_medics.lua`, `systems/sv_corpses.lua`, states `sv_medic_revive.lua`, `sv_police_inspect_body.lua`; client fading: `systems/cl_corpses.lua`.

Eligible actor deaths create calls. A free medic responds, otherwise the system can spawn one; an ambulance is optional and requires DV, configured installed vehicles and road waypoints. A call is not a guarantee of revival: availability, danger and body lifetime still apply. Medics release completed/closed calls rather than remaining assigned forever.

The crew has 40 seconds from assignment to reach the patient. Driving, waiting for an exit and walking share that time. A blocked medic retries the exit before starting treatment. If neither responder reaches the patient, the call becomes available to other crews. Reloading the server scripts preserves assignments, patient deadlines and pending corpse cleanup. Map cleanup clears them.

The server applies the medic population limit (`bgn_npc_type_max_medic`, default 4) to dispatch, including partners, the healing scene, and reviving a dead medic. Medics in vehicles count toward the same limit. Manual spawns from the spawn menu still follow gamemode permissions and count toward subsequent automatic spawns.

The three `bgn_medic_*` settings below are in **Population → NPC types → Medic**. Corpse cleanup settings are in **NPC behavior → Bodies**.

| Server cvar | Default | Meaning |
|---|---|---|
| `bgn_medic_hopeless_chance` | `25` | Percent of ordinary deaths considered hopeless. |
| `bgn_medic_danger_time` | `60` | Avoid the area of a murdered colleague for this many seconds or until the killer dies; `0` disables. |
| `bgn_medic_danger_radius` | `1500` | Radius where the medic danger group blocks spawns and dispatch. |
| `bgn_corpse_cleanup` | `0` | Optional BGN corpse fading; disabled by default. |
| `bgn_corpse_cleanup_time` | `60` | Seconds after death before cleanup may begin. |

For ordinary deaths, a call is created only when a living ally of the victim (same team) sees the body at the moment of death. Only the innocent are saved: no call for an actor at war with the residents (it counted one of them as an enemy, or one of them counted it), nor for one whose teammate is fighting the residents at that moment; residents themselves always qualify. For ordinary deaths, explosions and bullet/buckshot hits within 150 units are always hopeless. Vehicle impacts use the normal chance and can be saved. A medic gives a verdict; police can run to inspect the body. A medic en route or an officer inspecting it postpones cleanup until the activity finishes. Reviving retires the matching body record. Server ragdolls fade server-side; client ragdolls receive removal events. When BGN cleanup is disabled, it does not block `npc_battle_cleanup`.

Medics/ambulances are protected from police enemy/wanted/offender handling and ambulance confiscation. These are targeted service-role rules, not general invulnerability.

For seated character death and physics limits see [vehicles](vehicles.md); for verification tools see [testing](testing.md).

## Artagdoll [WIP]

Enable `bgn_module_artagdoll` in Modules (default 0). Install [Artagdoll 3581080510](https://steamcommunity.com/sharedfiles/filedetails/?id=3581080510) and enable `ar_enabled` plus `ar_enabled_npcs` or `ar_enabled_players`. With integration off, ordinary actor calls remain available.

Witnesses react to attacks on a fallen actor even without a medic call. They must see the attacker. A finishing blow counts as a lethal threat to police. Hitting a corpse does not trigger another reaction.

BGN checks NPC innocence and requests a server ragdoll for each eligible casualty even without witnesses. At the initial fall and once per second until discovery, dispatch checks whether a living medic or ally sees the casualty within 1500 units of the body's current position. The first report stays active even if the witness leaves.

NPCs have 90 seconds from the initial fall, including time spent undiscovered. If a medic cannot reach the patient within 40 seconds, another medic can take over. The first medic can retry after 10 seconds. A six-second treatment started before the deadline may finish. Dispatch allows one extra tick after its scheduled completion. BGN then calls `DMS_Health:Die` for a surviving, unrescued NPC and checks that the controller and sound stop.

An open call protects the body from BGN cleanup. With `bgn_corpse_cleanup 1`, closing the call releases the body for the usual `bgn_corpse_cleanup_time` delay measured from the initial fall. If that delay has elapsed, cleanup starts on the next check once any police inspection ends.

For players, BGN checks innocence before wanted status resets. Wanted players, arrest targets, residents' enemies and players killed by police are ineligible. An independent respawn or body replacement cancels the call. Forced death at the deadline applies only to BGN NPCs.

Dispatch gives the controller up to two seconds to attach. Treatment requires an active controller and positive Artagdoll health. Stationary casualties remain eligible, and medics follow moving bodies. If Artagdoll records a death, an assigned medic can approach and announce the verdict. If all revival positions are blocked, the medic retries every two seconds within the rescue window. Success removes that exact body.

```lua
-- SERVER after map initialization. Inspect the role independently of the model.
for _, medic in ipairs(bgNPC.Actors.GetByType('medic')) do
  print(medic:GetNPC(), medic:GetState(), medic.medic_call ~= nil)
end
```

Off-call medics can walk or watch incidents. Successful spawns count against the cap even before registration on the next tick.
