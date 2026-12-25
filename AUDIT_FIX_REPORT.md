# Background NPCs pre-release remediation

**Reviewed baseline** `caa05333` on `dev` · **Remediated revision** `bf210fe5` · **Version marker** `2.7.1-pre.2`

## Executive summary

All eight findings were reproduced and addressed. The ten tracked Python scripts now complete successfully. Replaying the expanded server suite against the original production files produced 23 failures in 109 cases. The same cases pass on the corrected code. Independent QA passed 112 overlapping cases in a separate LuaJIT harness.

**Release verdict — ready for native release-candidate testing.** Hold publication until the in-game checklist passes. The isolated tests establish behavior under controlled hook orders and simulated engine conditions. Live Garry's Mod, multiplayer replication, vehicle physics and third-party addon behavior remain unverified.

## Findings and decisions

| Finding | Status | Cause and correction | Regression evidence |
|---|---|---|---|
| 1. Vehicle deaths | Fixed | A police witness scan called `IsAlive` after health reached zero and unregistered the occupant before `OnNPCKilled`. The lethal hit owns teardown. Observers see a dead, seated actor through dispatch. A missed engine listener falls back to the same death path without repeating the engine notification. | `death.vehicle_dispatch`, `missing_visual`, `duplicate_notice`, `nested_post_damage` and interception/error cases |
| 2. Enemy revival | Fixed | Removing the victim from observer lists erased one-sided hostility. Assistance and death listeners now run before enemy cleanup. Team combat checks also use player life state at zero HP. | `medics.death_before_enemy_cleanup`, `medics.only_innocent`, `pursuit.team_enemy_player_life` |
| 3. Removal credited as a kill | Fixed | A historical attacker alone could receive credit. The removal fallback checks the current binding, death evidence, attacker validity and hit age. Explicit removal, arrest, fade, cleanup and seat replacement are excluded. Rebinding clears prior damage attribution. | `death.removal_attribution`, `replaced_body`, `stale_credit`, `observed_before_notification` |
| 4. Ambulance monopolizes calls | Fixed | The old timeout started only after dismount. A crew now shares 40 seconds from assignment across driving, blocked exits and walking. A blocked responder stays seated. A partner already treating can take over. An unreachable passenger cannot restart the trip. A retry resets the return walk. | `medics.ambulance_deadline`, `ambulance_exit`, `retry_while_returning`, `stale_boarding`, treatment grace and route exclusion |
| 5. Reload abandons rescue | Fixed | Replacing local queues severed actor, patient and cleanup references. Reloaded timers reuse calls, pending spawns and corpse records. Map cleanup explicitly ends retained work. | `medics.ordinary_reload_and_cleanup`, `reload_active_crew`, existing Artagdoll expiry, controller, sound and cleanup tests |
| 6. Spawn danger lifetime | Fixed | Danger tracked a disposable entity. It now follows the actor across seat changes and reads stored health during visual loss. Player silent death clears matching areas immediately, including before rapid respawn. | `death.danger_tracks_character`, expanded `spawner.danger_groups` |
| 7. Stolen inventory loss | Fixed | A second strip overwrote the single recovery record. Sandbox leaves the next weapon alone until a valid drop restores both clips. The actor retains one shared inventory while seated, including both money balances. Recovery in the car updates that inventory. | `theft.rebind_and_recovery`, `theft.seated_recovery`, existing failed-creation, unsupported-victim and police recovery tests |
| 8. Incomplete regression execution | Fixed | Player, scheduler, damage, navigation and vehicle fixtures had fallen behind production. Restored missing interfaces, exercised scheduled sight checks, checked both current map bundles and older graph-only data, and translated selected GLua loops for LuaJIT. Traffic tests distinguish holding during planning from releasing a maneuver when both traces clear. | Both previously failing scripts now finish. The regression runner also executes eight server test files and collects failures across those cases. |

## Changes by owner

Paths below are relative to `lua/background_npcs_core/` unless prefixed by `tools/` or `docs/`.

| Responsibility | Files |
|---|---|
| Lifetime, death events, registry and police witnesses | `actor/sh_actor.lua`, `actor/components/sh_vehicle.lua`, `actor/events/sv_killed_actor.lua`, `spawner/sv_actor_remover.lua`, `api/sh_actors.lua`, `api/sv_combat.lua`, `api/sv_police_force.lua` |
| Dispatch, treatment, cleanup and spawn veto | `systems/sv_medics.lua`, `brain/fsm/states/sv_medic_revive.lua`, `systems/sv_corpses.lua`, `systems/sv_spawn_danger.lua` |
| Inventory and recovery | `brain/fsm/states/sv_steal.lua`, `systems/steal_money/sv_sandbox.lua`, `sv_darkrp.lua` and `sv_n2money.lua` in the same directory |
| New integration tests | `tests/sv_death_lifecycle.lua` runs the registry, actor, witness, removal, vehicle and selected subsystem hooks in an isolated environment. |
| Extended tests and runners | `tests/sv_engineering_audit.lua`, `tests/sv_medics.lua`, `tests/sv_pursuit.lua`, `tests/sv_spawn_danger.lua`, `tools/test_actor_debug.py`, `tools/test_regressions.py` |
| English and Russian documentation | `docs/ai`, `docs/architecture`, `docs/history`, `docs/systems/brains`, `docs/systems/medics`, `docs/systems/testing` with both `.md` and `.ru.md` extensions |

## Evidence and reproducibility

| Check | Before | After |
|---|---|---|
| All tracked Python test scripts | 8 of 10 passed. Debug stopped at missing `InVehicle`. Regressions stopped at missing `EntIndex`, concealing later fixture failures. | 10 of 10 passed, including 26 core audit cases. |
| Expanded server lifecycle suite | 86 passed and 23 failed against production files from `caa05333` using the repaired runner and current tests. | 109 of 109 passed, including 22 new named tests and the expanded danger test. |
| Independent QA | Reproduced all eight findings and identified additional edge cases. | 112 of 112 isolated cases across ten GLua files and eight read-only Python scripts passed. These overlap the primary runs. |
| Syntax and documentation | No baseline claim. | `glualint dump-ast` parsed 365 tracked current-version Lua files. Strict MkDocs build passed in a temporary output directory. Cumulative `git diff --check` passed. |

Run from the repository root with the documented Python dependencies, LuaJIT via Lupa, and GLuaLint installed. The baseline comparison loaded the old production sources with `git show` while keeping today's regression fixtures. It did not switch or reset the working tree.

```powershell
git ls-files 'tools/test_*.py' | ForEach-Object {
    python -B $_
    if ($LASTEXITCODE) { throw "Failed $_" }
}
$files = @(git ls-files 'lua/*.lua' ':!lua/background_npcs_legacy/**' ':!lua/weapons/gmod_tool/stools/bgn_legacy_*' ':!lua/entities/bgn_legacy_*')
for ($i = 0; $i -lt $files.Count; $i += 80) {
    $batch = $files[$i..([Math]::Min($i + 79, $files.Count - 1))]
    glualint dump-ast @batch > $null
    if ($LASTEXITCODE) { throw "GLua parse failure in batch $i" }
}
python -m mkdocs build --strict --site-dir (Join-Path $env:TEMP ('bgn-docs-' + [guid]::NewGuid()))
git diff --check caa05333 HEAD
```

The ten scripts cover actor debug, actor LOD, animation, packaging, carried items, core audit, gang skins, police force, general regressions and scenic behavior. The lifecycle runner loads death, medic, spawn danger, theft, pursuit, nMoney2, conflict and team-damage tests. LuaJIT uses engine stubs and selected loop translations. The independent harness additionally exercised police helicopter and vehicle view tests. Native-only tests were unavailable in the offline session.

## Independent QA and final corrections

- Reversed removal and death hook order. The registry can disappear before fallback attribution, so the bound actor is checked against its current body. A death listener no longer detaches a seat ahead of its peers.
- Replayed a two-minute-old hit, duplicate kill-feed delivery and a lethal hit nested in a nonlethal callback. Added a one-second removal-credit window, guarded repeated dispatch and made only the lethal invocation create the ragdoll.
- Tested a removed visual that rejects field writes, an early-returning engine hook and throwing damage and fallback listeners. Police reset now skips invalid entity writes. Protected callbacks report errors and allow seat teardown. A third-party exception can still stop later listeners within the same hook.
- Exercised a moving but unreachable crew, blocked passenger exit, stale ride callback, retry during the return walk, full medic and corpse module reload, and inventory recovery across entity replacement. The final independent pass reported no outstanding confirmed blocker.

## Compatibility and remaining risks

The patch preserves existing hook arguments, actor identity, public method signatures, settings, save formats and permission rules. It adds an internal SERVER fallback for missed vehicle notifications. There are no version, dependency, Legacy, generated-site or deployment changes.

The one-second fallback is a deliberate attribution limit for bases that omit `OnNPCKilled`. A base that only removes a body later, or invalidates it before death can be established, may miss fallback credit. Explicit death notifications have no such timeout. Validate unusual base-specific schedules in game. Reload preservation applies while the same Lua realm and retained tables survive. A process restart or records already discarded by earlier code cannot be recovered. Verify third-party death rewards separately because external addons control their own hook returns and accounting.

## Recommended native release checks

- [ ] Use a clean Sandbox test map. Run `bgn_selftest` on SERVER and `bgn_selftest_cl` on CLIENT. Repeat with a second client and inspect both consoles.
- [ ] Test NPC and NextBot drivers and passengers with police witnesses, bullets and explosions. Confirm one kill-feed entry, one statistic, correct driver replacement timing, one corpse when possible and no seated revival. Remove the DV visual just before lethal damage.
- [ ] Damage a living actor, then arrest, fade, remove and clean up the map separately. Confirm no kill rewards. Compare with a real lethal hit and a base that omits the engine death hook.
- [ ] Compare a witnessed innocent death with resident-only hostility and an actively hostile teammate. Check rescue eligibility, assistance and later enemy cleanup.
- [ ] Block each ambulance exit independently. Keep a crew moving away for 40 seconds, check handoff and retry an Artagdoll NPC after ten seconds. Start treatment near the 90-second patient deadline.
- [ ] Reload medic and corpse scripts during ordinary response, unseen Artagdoll injury and active treatment. Verify single expiry, controller and sound shutdown, enabled/disabled corpse cleanup, player respawn cancellation and map cleanup.
- [ ] Move a killer through boarding, visual loss and exit. Check the original zone until death or timeout. Silently kill and immediately respawn a player and check unrelated zones remain.
- [ ] Attempt two Sandbox thefts, force drop creation failure and recover after a seat change. Verify active weapon, both clips and one drop. Repeat money recovery in DarkRP and nMoney2 with the actual addons.

## Local commits

| Commit | Scope |
|---|---|
| `165138fb` | Repair baseline test fixtures and map compatibility coverage. |
| `0b213b47` | Coordinate seated death dispatch and removal attribution. |
| `8a92d052` | Preserve combat relationships through eligibility checks. |
| `dfda0be3` | Bound ambulance response and retain rescue and cleanup records. |
| `e294e265` | Follow the killer across body replacement and silent player death. |
| `4272f3a6` | Reserve the stolen weapon slot and carry loot across seat changes. |
| `b7227e1f` | Resolve QA findings and run the expanded server tests offline. |
| `bf210fe5` | Align architecture, maintenance and history pages in both languages. |

The report is a separate follow-up commit. Its hash is available with `git log -1 --format=%h -- AUDIT_FIX_REPORT.md`. No push or publication was performed.
