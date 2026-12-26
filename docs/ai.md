<a id="ai-entry-point-documentation-maintenance"></a>

# Maintaining the documentation

Start with the repository's [AGENTS.md](https://github.com/Shark-vil/background-citizens/blob/dev/AGENTS.md) and [mandatory documentation specification](https://github.com/Shark-vil/background-citizens/blob/dev/SPEC_DOCS.md). This page maps changes in Background NPCs to the pages that own their documentation.

<a id="source-of-truth"></a>

## Establish what changed

1. Check the working tree. Read `version.txt`, `lua/background_npcs_core/sh_init.lua` and [version history](history.md) to identify the source version and release boundary.
2. Start at the [architecture map](architecture.md). Trace the registration, caller and relevant realm or network handler. For menu instructions, verify the binding and both language files under `resource/localization/`.
3. Confirm what happens to saved values, existing actors and optional integrations. Keep branch changes distinct from tags and Workshop releases.

<a id="what-to-update-together"></a>

## Update the owning pages

| A change affects… | Update… |
| --- | --- |
| A setting, command or administrator workflow | Its system or configuration reference and the affected [player procedures](tutorials/Change%20basic%20configuration.md) or [troubleshooting](troubleshooting.md). |
| Actor configuration | [Actor fields](tutorials/Actor-Config-Settings.md) and the relevant [creation](tutorials/Creating-Custom-NPCs.md) or [editing](tutorials/Modification-of-Existing-NPCs.md) guide. |
| A GLua signature, hook or compatibility alias | The appropriate [realm reference](reference/shared.md), related examples and the historical URL if it points to obsolete guidance. |
| Initialization, ownership or lifecycle | [Architecture](architecture.md) and the owning system. Death handling also affects [medics](systems/medics.md), [actor lifecycle](systems/brains.md) and [verification](systems/testing.md). |
| A release boundary | [History](history.md), the entry pages and the README as applicable. |

<a id="validation-and-handoff"></a>

<a id="writing-rules"></a>

## Preview and validate

Follow [Building the docs](contributing.md) for locale link conventions and preview commands. Verify both locales, including links and example prerequisites. Record which checks were source-based, rendered or performed in game.
