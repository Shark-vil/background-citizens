# Hooks and extensions

A hook runs your function when the addon reaches an event. Put integration code in a separate addon. The [load sequence](../architecture.md#load-sequence) determines when the configuration, registry and optional modules are available.

Use a unique listener name with `hook.Add`. Let observation callbacks return `nil`. In GMod, even `false` can stop remaining listeners from running. Return a value only for the behavior described by that event. [Facepunch hook.Add](https://wiki.facepunch.com/gmod/hook.Add)

## Actor lifecycle

| Hook | Realm | Arguments and timing |
| --- | --- | --- |
| `BGN_PostLoadScripts()` | Shared | Runs after `custom_modules/postload` in each realm, including script reload. Register a callback during an earlier stage or from a postload file. |
| `BGN_InitActor(actor)` | Shared | Deferred initialization. For normal creation the actor is registered by this point. On a client, a local actor record represents received data. |
| `BGN_ActorEntityChanged(actor, old, new)` | Shared | Runs after the registry and references move to the new entity. `old` can be invalid. The actor and its UID stay the same. The client fires this when an existing local record receives a different body. |
| `BGN_OnEnterVehicle(actor, provider)`, `BGN_OnExitVehicle(actor, provider)` | Server | Post-transition notifications for [vehicle lifecycle](../systems/vehicles.md#character-identity-and-damage). Use the actor's current entity. |
| `BGN_OnKilledActor(actor, attacker)` | Server | Death notification before actor removal and cleanup of enemy references. `attacker` may be `NULL`. A seated death can still present a vehicle-bound actor. |
| `BGN_ActorFinishedWalk(actor, pos, move_type)` | Server usage | Signals completion at a movement destination. `move_type` defaults to `'walk'`. For normal completion, a truthy return skips the default stop so a handler can supply the next destination. The immediate already-in-range paths ignore the return. |

Return `nil` from lifecycle observers. A walk completion handler can supply the movement override described above. To test entity replacement, put this in `custom_modules/postload/sv_mytown_body.lua` and watch the server console when a [Decent Vehicle driver](../systems/vehicles.md) boards or exits. The UID stays constant as the entity changes. Remove the file and reload the map to remove the listener.

```lua
hook.Add('BGN_ActorEntityChanged', 'MyTown.TrackBody', function(actor, oldEntity, newEntity)
    print('Actor', actor.uid, 'now uses', newEntity)
end)
```

## Spawn pipeline

For [`bgNPC:SpawnActor`](server.md#namespaces-and-services), `actor_type` and `class` are strings, `data` is a configuration table and `pos` is a Vector.

| Server hook | Contract |
| --- | --- |
| `BGN_OnValidSpawnActor(actor_type, data, class, pos)` | Runs before body creation and before the owner permission hook. Return a truthy value to veto. Treat the resolved config as read-only. |
| `BGN_OverrideSpawnData(actor_type, data, class)` | Return spawn-stage data and an optional replacement class. Copy the input before editing it. Actor initialization resolves the registered type again, so this hook is for body setup, not persistent actor behavior. Return `nil` when your addon has no override. |
| `BGN_PreSpawnActor(entity, actor_type, data, class, pos)` | Receives the unspawned engine entity. A truthy return enters the current spawn-and-remove path and skips normal actor registration. Use the earlier veto for an ordinary refusal. |
| `BGN_PostSpawnActor(entity, actor_type, data)` | After entity spawn and the stuck check, before the remaining model and actor setup. Use `BGN_InitActor` when you need the actor record. |

The [spawn veto example](../examples.md) shows how to leave other listeners in control outside your own condition.

## State and combat

| Hook | Realm | Contract |
| --- | --- | --- |
| `BGN_PreSetState(actor, state, data)` | Server usage | Return `true` to veto, a state name to replace it or `{ state = ..., data = ... }` to override either field. The hook also runs for forced transitions that pass the initial guards. |
| `BGN_SetState(actor, state, data)` | Shared | On the server, after the state's start callback. On a client, a received state change has an empty data table. |
| `BGN_ConfirmedDamage(attacker, target, amount[, fallen])` | Server | Actual positive damage after initiator tracking and existing-arrest harm checks. Includes virtual seated damage. The optional Artagdoll record has `actor` and `fatal` fields; `target` is then the ragdoll. |
| `BGN_PostVehicleDamage(actor, attacker, amount)` | Server | After virtual seated health is updated and before death handling. |
| `BGN_PlayerArrest(target, officer)` | Server | Completed arrest; `target` can also be an NPC in the on-foot path. A truthy return handles the default outcome. Threat reset still follows. |

For custom FSM states, see [`bgNPC.States.Register`](shared.md#states) and the [brain lifecycle](../systems/brains.md#fsm-brain). The [server API](server.md#namespaces-and-services) covers combat helpers and the distinction between attempted and confirmed damage.

## Wanted events

`BGN_AddWantedTarget(entity)` and `BGN_RemoveWantedTarget(entity)` notify both realms as their respective records change. The server drives authoritative changes. `BGN_WantedLevelUp(entity, next_kill_update)` follows `LevelUp()` and passes the next kill threshold. `BGN_WantedLevelDown(entity, level)` follows `LevelDown()` and passes the new level, including `0` after removal. Those two hooks are for the respective methods, while the client receives level snapshots through the network. See [wanted records](../systems/wanted.md#integration).

**Source map.** Check `sh_init.lua`, `actor/sh_actor.lua`, `api/sh_actors.lua`, `spawner/sv_spawner.lua`, `actor/components/sh_state.lua`, `actor/components/sh_movement.lua`, `actor/components/sh_vehicle.lua`, `actor/events/sv_killed_actor.lua`, `systems/sv_first_attacker_found.lua` and the arrest modules under `lua/background_npcs_core/`.
