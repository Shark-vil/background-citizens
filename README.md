# Background NPCs

Background NPCs populates Garry's Mod maps with civilians, police, bandits and medics. Actors use map navigation to walk around, talk and react to events. Automatic population depends on the map, enabled actor types and available spawn locations.

## Install and play

1. Subscribe to [Background NPCs on Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=2341497926) or install this repository as one addon under `garrysmod/addons/`.
2. Start a Sandbox map such as `gm_construct` and open **Background NPCs** in the context menu or run `bgn_menu` from the in-game console.
3. Check the [quick start](docs/getting-started.md) for setup and your first manual spawn.

The current Core requires no separate SLibrary installation. For AI-driven cars, install [Decent Vehicle](https://steamcommunity.com/sharedfiles/filedetails/?id=1587455087) and provide vehicle models and compatible waypoints. [Vehicle setup](docs/systems/vehicles.md)

## Documentation

- [English wiki](https://shark-vil.github.io/background-citizens/) · [Документация на русском](https://shark-vil.github.io/background-citizens/ru/)
- [Player settings](docs/tutorials/Change%20basic%20configuration.md) · [Troubleshooting](docs/troubleshooting.md) · [Navigation and routes](docs/systems/navigation.md)
- [Create an actor](docs/tutorials/Creating-Custom-NPCs.md) · [Architecture](docs/architecture.md) · [Actor API](docs/classes/actor/index.md)

This checkout carries version string **2.7.1-pre.2**, including work after the tag of the same name. Workshop availability can differ from the source. See the [version history](docs/history.md).

Contributors start with [AGENTS.md](AGENTS.md) and the [documentation specification](SPEC_DOCS.md). See [Building the docs](docs/contributing.md) for local preview and checks.

[Community Discord](https://discord.gg/wZwtQTU) · [Patreon](https://www.patreon.com/shark_vil)
