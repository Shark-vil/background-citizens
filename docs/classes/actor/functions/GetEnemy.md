# GetEnemy

Realm: **SHARED** (supported usage).

```lua
actor:GetEnemy()
```

Returns a living enemy or NULL. A hostile player takes priority over NPCs except for officers covering sustained fire. Within the same category the actor prefers a recent attacker (5 seconds), then a siege or squad target, its previous enemy and finally the nearest enemy. `GetNearEnemy()` still uses distance alone. SERVER selects combat targets. CLIENT only has its local snapshot.

Source: `lua/background_npcs_core/actor/components/sh_enemies.lua`.

[Realm reference](../../../reference/shared.md).
