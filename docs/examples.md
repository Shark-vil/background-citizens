<a id="practical-examples"></a>

# GLua integration examples

These examples extend the current Core from a separate addon. Put the files in that addon's `lua/background_npcs_core/custom_modules/postload/` directory, with the `sv_` prefix for server code. Reload the map after installing a file. Remove it and reload to undo the integration. [Load order](architecture.md#load-sequence) · [Hook reference](reference/hooks.md)

- <a id="reduce-load"></a>[Change crowd density](tutorials/Change%20basic%20configuration.md#change-the-crowd)
- <a id="russian-interface-english-voices"></a>[Choose a voice language](systems/voices.md)
- <a id="citizens-with-one-model-and-simple-behaviour"></a>[Edit actor models and behavior](tutorials/Modification-of-Existing-NPCs.md)
- <a id="two-armed-guards"></a>[Use the Town guard template](tutorials/Creating-Custom-NPCs.md)

## Find an actor and change its name

Put this in server-side `custom_modules/postload/sv_mytown_inspect.lua`. Only admins or the server console can run it:

```lua
concommand.Add('mytown_inspect', function(ply)
    if IsValid(ply) and not (ply:IsAdmin() or ply:IsSuperAdmin()) then return end
    local actor = bgNPC.Actors.GetFirst()
    if not actor or not actor:IsValid() then
        print('No actors spawned yet')
        return
    end
    local npc = actor:GetNPC()
    if not IsValid(npc) then return end
    actor:SetName('Town resident')
    print(actor:GetType(), npc:GetPos())
end)
```

## Watch a driver change bodies

In your addon's `lua/background_npcs_core/custom_modules/postload/sv_fleet.lua`, log a stable identity across boarding and exit. On a server with [DV vehicles](systems/vehicles.md), the same UID should appear with different entities.

```lua
hook.Add('BGN_ActorEntityChanged', 'TownFleet.Body', function(actor, old, new)
    -- The old entity can already be NULL.
    if not IsValid(new) then return end
    print(actor.uid, old, new:GetClass())
end)
```

## Veto one spawn

In the same SERVER file, keep citizens out of a 256-unit sphere around the map origin. Return nil elsewhere so the weather and other handlers can still run. A refused `bgNPC:SpawnActor` returns nil.

```lua
hook.Add('BGN_OnValidSpawnActor', 'TownFleet.KeepClear', function(kind, data, class, pos)
    if kind == 'citizen' and pos:DistToSqr(vector_origin) <= 256 * 256 then
        return true -- Cancel before entity creation.
    end
end)
```
