# TGOM on macOS

Unofficial compatibility layer for **[Pokémon This Gym of Mine](https://www.pokecommunity.com/) 4.2.3** on Apple Silicon / macOS.

Built on **[mkxp-z](https://github.com/mkxp-z/mkxp-z)** (Metal) and Kawariki-style runtime patches for RPG Maker XP / Pokémon Essentials ~18.

Install TGOM 4.2.3 separately under [`game/`](game/README.md).

## Status: experimental

The game can start on macOS. Later content can still crash or behave oddly, including cases a single playthrough would miss.

For bug reports, describe what you did and include the output of `./scripts/doctor.sh --redact`. It omits paths, player names and raw messages. Review `logs/mkxpz_run.log` and `logs/errorlog-latest.txt` for private details before sharing either file.

## Requirements

- macOS (Apple Silicon tested)
- TGOM **4.2.3** from the original release
- Network access for the first launch

## Setup

Extract TGOM 4.2.3 to:

```text
game/Pokemon TGOM 4.2.3/
```

Then from the repo root:

```bash
./scripts/play.sh
```

The first launch verifies the downloads and briefly opens a test window on a fresh game copy. Once the test passes, the launcher activates the engine and starts the game. Close the game window with the usual macOS controls.

If the game folder is missing, Finder opens `game/` so you can drop the extract there.

### Controls

| Action  | Keys              |
|---------|-------------------|
| Move    | Arrow keys        |
| Confirm | Z / Enter / Space |
| Cancel  | X / Esc           |

## Saves and recovery

Before each normal launch, the launcher backs up a changed `Game.rxdata` to `backups/`. It keeps the latest five versions. These are local files, so copy them elsewhere before removing the checkout.

With the game closed, run `./scripts/save.sh list`. Restore a listed filename with a command like `./scripts/save.sh restore Game-00000001.rxdata`. This backs up your current save first. Run `./scripts/save.sh backup` to take a snapshot between launches.

## Layout

```text
patches/        Preload shims and Kawariki ports
game-overlay/   Runtime fixes applied into the game folder
scripts/        Setup and launch
docs/           Development notes
game/           Local game install (see game/README.md)
logs/           Launch log and last copied game errorlog
backups/        Private rotating save copies
```

TGOM keeps its engine under `~/Library/Application Support/TGOM/4.2.3/`. Existing RPGM-Launcher installs stay in place. Run `./scripts/doctor.sh` to see the active paths and check for outdated patches.

## Development

See the [development guide](docs/DEVELOPMENT.md), [gameplay checklist](docs/PLAYTEST.md) and [review findings](docs/REVIEW.md).

## Credits

- **Pokémon This Gym of Mine**: original authors and distributors
- **mkxp-z** / launcher builds and Kawariki-style ports: respective maintainers
- **Pokémon**: trademark of Nintendo / Creatures Inc. / GAME FREAK

Unofficial project. Obtain the game from its authors. Provided as-is, without warranty.
