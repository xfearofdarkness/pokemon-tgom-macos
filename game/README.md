# Game install location

Put a local copy of **Pokémon This Gym of Mine 4.2.3** here. Game assets stay on your machine.

## Expected layout

```text
game/Pokemon TGOM 4.2.3/Game.exe
game/Pokemon TGOM 4.2.3/Data/Scripts.rxdata
game/Pokemon TGOM 4.2.3/Graphics/
…
```

Obtain **4.2.3** from the original TGOM release (for example via PokeCommunity or the authors’ download).

Saves are `Game.rxdata` next to `Game.exe`. The launcher keeps five changed versions under `backups/` at the repository root. See [save recovery](../README.md#saves-and-recovery). The optional `playtest/` folder holds a separate test profile.

## Launch

From the repository root:

```bash
./scripts/play.sh
```
