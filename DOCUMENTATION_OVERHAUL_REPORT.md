# Documentation overhaul report

## Executive summary

The English and Russian wiki now gives players, administrators, content creators and developers distinct entry points. A new player can install the addon, create a test actor, disable arrest, pause ordinary population, change crowd and sound settings, and diagnose an empty map without reading Lua. Creators have a complete custom actor tutorial, and developers have a cross-linked hook reference and one authoritative location for each documented actor method.

The audit describes Core source through `662918de`, which is newer than the `2.7.1-pre.2` tag at `bae852b5`. The work is documentation-only. The runtime tree, configuration defaults, public Lua interfaces and gameplay are identical to the pre-overhaul checkout.

## Initial audit

| Problem | What the audit found |
| --- | --- |
| Beginner tasks were hard to find | There were no dedicated arrest, pause or reset procedures. The previous quick start assumed familiarity with consoles and did not show manual spawn and Undo. |
| Tool and permission details were imprecise | The modern arrest switch sits on the Modules page. The navigation generator's `around` branch and map duplication need an in-game player, while several inspection commands accept the server console. |
| Independent settings were presented as bundles | The setup wizard exposes body, brain, ghosts and scenic scenes separately. The Classic preset and Legacy loader are different controls with different scope. |
| Settings coverage relied on names and help text | The population scale recalculates per-type limits. The button labeled “Reset all settings” only resets the covered defaults and three per-type settings. |
| Creator examples and reference duplicated each other | Some inheritance examples omitted the required `class`; the configuration guide confused resolved behavior with raw quota registration. |
| Implementation contracts diverged across pages | Ghost carry and vehicle method descriptions conflicted, and individual method pages repeated details from realm guides. |
| Russian coverage was uneven | The baseline had 128 English and 42 Russian source pages. Most old method URLs relied on English fallback, and several localized sections had less technical detail. |

The documentation standards in [AGENTS.md](AGENTS.md) and [SPEC_DOCS.md](SPEC_DOCS.md) guided the audit. Source registration, UI translations, callers, flags and tests supplied implementation evidence. The local Facepunch examples informed the use of task-based navigation, concise reference tables, examples and warnings. The online wiki supplied the engine context for realm and hook behavior. [Facepunch wiki](https://wiki.facepunch.com/gmod/) · [States and realms](https://wiki.facepunch.com/gmod/States) · [Hook registration](https://wiki.facepunch.com/gmod/hook.Add)

## New structure

| Audience | Primary pages |
| --- | --- |
| Players | [Quick start](docs/getting-started.md), [gameplay tutorials](docs/tutorials/Change%20basic%20configuration.md), [FAQ](docs/faq.md), [troubleshooting](docs/troubleshooting.md) |
| Server administrators | [Settings and commands](docs/reference/settings.md), [map routes](docs/systems/navigation.md), [diagnostics](docs/systems/testing.md) |
| Content creators | [Custom actor from a clean install](docs/tutorials/Creating-Custom-NPCs.md), [modifying built-in actors](docs/tutorials/Modification-of-Existing-NPCs.md), [actor configuration](docs/tutorials/Actor-Config-Settings.md) |
| Developers | [Architecture](docs/architecture.md), [Actor API](docs/classes/actor/index.md), [hooks and extensions](docs/reference/hooks.md), [GLua examples](docs/examples.md), [documentation workflow](docs/ai.md) |

Gameplay systems remain directly navigable. History and the historical Classic comparison have their own navigation group.

## Page and coverage changes

- Created the EN/RU FAQ, settings and commands reference, and hook reference. Added Russian counterparts to 85 historical Actor method pages and the `Instance` compatibility page.
- Rewrote the home pages, README, first-run and configuration tutorials, troubleshooting, creator guides, the actor-field reference and examples. Updated the server, client and shared references and the relevant system pages.
- Moved the maintained UI extension example and page builder contract into the Client API. Kept short compatibility pages for the individual Actor method URLs and linked them to their realm contracts.
- Preserved page paths in both locales. Retained old heading anchors with targeted aliases where relevant. No public pages were deleted or renamed.
- Added practical coverage for console context and permissions, manual spawn and Undo, arrest versus wanted status, factory reset scope, local sound, population quotas, generating and recovering a map route, diagnosing optional integrations, LOD and scheduler settings, actor body replacement and gameplay hooks.

## Major technical corrections

| Subject | Verified behavior | Source |
| --- | --- | --- |
| Population | `bgn_max_npc` is the base for percentage quotas. Automatic population checks each type's live cap. Fixed quotas can produce a different total, even when the scale is zero. | [Type defaults](lua/background_npcs_core/api/sh_config.lua) · [Recalculation](lua/background_npcs_core/cvars/sv_cvars.lua) · [Spawner](lua/background_npcs_core/spawner/sv_actor_spawner.lua) |
| Arrest and reset | Arrest is enabled by default and controlled independently of wanted status. A completed arrest has a built-in fallback. The reset is an admin client command and does not cover all archived settings. | [Menu bindings](lua/background_npcs_core/ui/menu/cl_menu_pages.lua) · [Arrest state](lua/background_npcs_core/brain/fsm/states/sv_arrest.lua) · [Reset](lua/background_npcs_core/cvars/cl_cvars.lua) |
| Type registration and models | Raw fields initialize the enable and cap settings. Resolved inheritance applies to the actor's behavior. `default_models` can retain the engine model on 20% of valid configured-model candidates. Multiple classes use model lists keyed by class. | [Configuration](lua/background_npcs_core/api/sh_config.lua) · [Registration](lua/background_npcs_core/cvars/sh_cvars.lua) · [Model selection](lua/background_npcs_core/spawner/sv_spawner.lua) |
| Ghosts and vehicle identity | Ghosts and materialized server ghosts have empty hands. A vehicle transition keeps the actor and UID while rebinding the engine entity. `ExitVehicle` accepts both `forced` and `squeeze`. | [Ghost handoff](lua/background_npcs_core/systems/sv_ghost_crowd.lua) · [Rebind](lua/background_npcs_core/api/sh_actors.lua) · [Vehicle component](lua/background_npcs_core/actor/components/sh_vehicle.lua) |
| Spawn and movement hooks | Spawn overrides affect body setup. Actor initialization resolves registered config again. Normal walking completion can use a truthy hook return to preserve a newly chosen destination. | [Spawner](lua/background_npcs_core/spawner/sv_spawner.lua) · [Actor initialization](lua/background_npcs_core/actor/sh_actor.lua) · [Movement](lua/background_npcs_core/actor/components/sh_movement.lua) |
| Target and state reads | `GetTarget()` searches for the first valid entry. A numbered argument reads that slot. Client state updates expose the received state name with an empty state-data table. | [Targets](lua/background_npcs_core/actor/components/sh_targets.lua) · [States](lua/background_npcs_core/actor/components/sh_state.lua) |

## Independent reviews

- **Initial source and usability review.** A read-only reviewer found the incorrect arrest and reset assumptions, clarified navigation privileges and the manual spawn flow, identified raw-field inheritance behavior, and found a contradictory ghost carry description and incorrect source paths. The rewrite incorporates those findings in both locales.
- **Post-rewrite review.** A second read-only reviewer explicitly evaluated all eight completion criteria in [SPEC_DOCS §11](SPEC_DOCS.md#11-validation-and-completion-criteria). It verified the tutorials against menu labels, registries and permission checks, found the aggregate population misconception, and identified incomplete contracts for model selection, spawn overrides, walk completion and vehicle exit. It also checked rendered locale links, found three malformed tables across the two languages, and compared old deep links. The final text corrects the contracts, restores the old fragments and fixes the table boundaries. The FAQ uses question headings to read in a narrow viewport.

## Validation

- Built both locales with `python -m mkdocs build --strict` and an external temporary output directory. Enabled anchor warnings in the project config. MkDocs i18n emits informational messages about the existing `.html` language URL format. The rendered locale links were verified with that format.
- Parsed all 262 content pages and checked 14,937 local link occurrences, including 2,206 with fragments, and 262 language selectors. Compared output against the baseline for old page URLs and section anchors. No missing targets or prior section anchors were found. Checked 118 rendered tables for literal pipe-table markup.
- Parsed 37 GLua fenced blocks with `glualint dump-ast --stdin`. Compared 264 documented Actor signatures across both languages with source definitions, and checked 24 literal setting rows against source registration. Checked dynamic type names and example-defined settings through their construction paths.
- Reviewed desktop and narrow Chrome renders, including the quick start, FAQ, settings, creator tutorial and hook reference. Navigation labels, table rendering, code blocks and language selection were checked. Ran `git diff --check` and `git diff --cached --check` and inspected the staged scope before each commit.

## Implementation issues and limits

The audit records these findings for future code work.

| Finding | Scope |
| --- | --- |
| In-game help text overstates or misstates several controls | `bgn_enable` help says its default is off even though it registers as `1`. The arrest help describes a limited Sandbox mode despite the built-in completion path. `bgn_max_npc` help and the diagnostics can imply an aggregate cap. [ConVars](lua/background_npcs_core/cvars/sh_cvars.lua) · [Diagnostics](lua/background_npcs_core/debug/sv_diag.lua) |
| Disabling ordinary population does not unload Core | Existing manual and special actors have separate paths. Medic dispatch and pursuit catch-up have their own gates. [Actor remover](lua/background_npcs_core/spawner/sv_actor_remover.lua) · [Medics](lua/background_npcs_core/systems/sv_medics.lua) · [Pursuit](lua/background_npcs_core/spawner/sv_police_pursuit.lua) |
| The generic spawn entry assumes a registered type | `SpawnActor` can dereference a missing config for an unknown type. Generic manual actor spawning also does not call the pedestrian auto-spawn `validator`. [Spawn entry](lua/background_npcs_core/spawner/sv_spawner.lua) · [Pedestrian loop](lua/background_npcs_core/spawner/sv_actor_spawner.lua) |
| Manual route generation announces completion before saving | `Done` describes completion of generation. It does not confirm that the save succeeded. Stopping an in-progress generation can leave partial changes in memory. [Generator](lua/background_npcs_core/nav/generator/sv_generator.lua) |

Verification was source-based, static and browser-rendered. Native Garry's Mod, dedicated-server behavior, third-party addon combinations, optional voice tooling and Workshop publication remain unverified. Obsolete Legacy runtime code was outside scope. Historical compatibility statements apply to their identified snapshots.

## Local commits

| Commit | Milestone |
| --- | --- |
| `99ce602b` | Organize the documentation by reader goals |
| `cc33f653` | Document setup, gameplay settings, and common troubleshooting |
| `c1a69dd7` | Clarify server population, route setup, and diagnostics |
| `6ed579d6` | Rebuild creator guides and consolidate the bilingual API reference |
| `Record documentation audit and validation results` | Report commit, identified by its subject |

All commits are local. The unrelated working-tree `.gitignore` edit, local presentation examples and generated site output are outside the committed scope.
