# Medics and bodies

Server owners: `systems/sv_medics.lua`, `systems/sv_corpses.lua`, states `sv_medic_revive.lua`, `sv_police_inspect_body.lua`; client fading: `systems/cl_corpses.lua`.

Eligible actor deaths create calls. A free medic responds, otherwise the system can spawn one; an ambulance is optional and requires DV, configured installed vehicles and road waypoints. A call is not a guarantee of revival: availability, danger and body lifetime still apply. Medics release completed/closed calls rather than remaining assigned forever.

The server applies the medic population limit (`bgn_npc_type_max_medic`, default 4) to dispatch, including partners, the healing scene, and reviving a dead medic. Medics in vehicles count toward the same limit. Manual spawns from the spawn menu still follow gamemode permissions and count toward subsequent automatic spawns.

The three `bgn_medic_*` settings below are in **Actors → Medic**. Corpse cleanup settings are in **Behavior → Bodies**.

| Server cvar | Default | Meaning |
|---|---|---|
| `bgn_medic_hopeless_chance` | `25` | Percent of ordinary deaths considered hopeless. |
| `bgn_medic_danger_time` | `60` | Avoid the area of a murdered colleague for this many seconds or until the killer dies; `0` disables. |
| `bgn_medic_danger_radius` | `1500` | Radius where the medic danger group blocks spawns and dispatch. |
| `bgn_corpse_cleanup` | `0` | Optional BGN corpse fading; disabled by default. |
| `bgn_corpse_cleanup_time` | `60` | Seconds after death before cleanup may begin. |

A call is created only when a living ally of the victim (same team) sees the body at the moment of death. Only the innocent are saved: no call for an actor at war with the residents (it counted one of them as an enemy, or one of them counted it), nor for one whose teammate is fighting the residents at that moment; residents themselves always qualify. For ordinary deaths, explosions and bullet/buckshot hits within 150 units are always hopeless. Vehicle impacts use the normal chance and can be saved. A medic gives a verdict; police can run to inspect the body. A medic en route or an officer inspecting it postpones cleanup until the activity finishes. Reviving retires the matching body record. Server ragdolls fade server-side; client ragdolls receive removal events. When BGN cleanup is disabled, it does not block `npc_battle_cleanup`.

Medics/ambulances are protected from police enemy/wanted/offender handling and ambulance confiscation. These are targeted service-role rules, not general invulnerability.

For seated character death and physics limits see [vehicles](vehicles.md); for verification tools see [testing](testing.md).

## Artagdoll [WIP]

Enable `bgn_module_artagdoll` in Modules (default 0). Install [Artagdoll 3581080510](https://steamcommunity.com/sharedfiles/filedetails/?id=3581080510) and enable `ar_enabled` plus `ar_enabled_npcs` or `ar_enabled_players`. With integration off, ordinary actor calls remain available.

BGN NPCs retain the witness and innocence rules above. Artagdoll health determines whether the casualty can be treated. BGN requests a server ragdoll for that casualty. For players, BGN checks innocence before wanted status resets. Wanted players, arrest targets, residents' enemies and players killed by police are ineligible.

Dispatch gives the controller up to two seconds to attach. Treatment requires an active controller and positive Artagdoll health. Stationary casualties remain eligible, and medics follow the body if it moves. If Artagdoll records a death, an assigned medic reaches the body and announces the verdict. An independent respawn or body replacement cancels the call. If all revival positions are blocked, the medic retries every two seconds while the call is active. An unreachable patient can be handed off to another medic. BGN delays corpse cleanup while the call is active. Success removes that exact body.

```lua
-- SERVER after map initialization. Inspect the role independently of the model.
for _, medic in ipairs(bgNPC.Actors.GetByType('medic')) do
  print(medic:GetNPC(), medic:GetState(), medic.medic_call ~= nil)
end
```

Off-call medics can walk or watch incidents. Successful spawns count against the cap even before registration on the next tick.
