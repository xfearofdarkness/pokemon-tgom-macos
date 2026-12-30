# TGOM macOS compatibility review

## Findings and fixes

| What could go wrong | What changed |
| --- | --- |
| The engine logged successful patch installation while still using the original Essentials methods. A directory passed the file check, and missing respawn maps and Windows downloads bypassed their guards. | Install replacements where Ruby looks for top-level methods. Boot tests now check the active implementations for file, respawn, network, font, player and species helpers. |
| A battery query generated 23,470 lines in one local run. A duplicate keyboard handler also warned on startup. | The battery query quietly returns unavailable. Raw keyboard polling handles booleans, integer arrays and packed bytes, including zero for a released key. |
| Formatting a missing quantity could turn “Potion x0” into “80 x0”. | The numeric fallback preserves adjacent labels and lets Ruby format each field separately. |
| An interrupted setup or moved checkout could leave absolute paths pointing at another installation. | The launcher checks required files, refreshes stale paths and keeps the selected engine bundle in sync. |
| A process sitting at an error dialog looked like a successful launch. Fast successful smoke runs could look like crashes. | Normal startup checks for a boot message. Smoke mode waits for completion and checks both the exit code and a fresh report. |
| A clean clone failed offline checks without a deployed Kawariki patch. Some tests ran copies of the code under test. | The suite exercises the repository's bag and species hooks, checks launcher failures with a fake engine, and skips installed-file comparisons when Kawariki is absent. |

## Remaining limits

The boot test exits before the main game starts. It exercises a temporary bag and reads game data. It does not load a player save or test an entire playthrough.

A disposable install under `/private/tmp` showed “Unable to load scripts from 'Data/Scripts.rxdata'”. The same archive booted from a project-local copy and the regular install. The cause of the temporary-directory failure is unresolved. Keep the checkout in a normal user folder. If the dialog recurs, check the extraction, run `./scripts/setup-game.sh` to rebuild both configs, then run `TGOM_SMOKE=1 ./scripts/play.sh` and inspect the log.

## Follow-up work

- [Save recovery](../README.md#saves-and-recovery) keeps five snapshots. The Map001 patch verifies a temporary file before renaming it. The offline suite simulates an interruption before replacement.
- [Runtime setup](DEVELOPMENT.md#runtime-installs) pins each download, checks its SHA-256 and tests a new managed runtime before activation. Each game version has a dedicated support folder.
- The [gameplay checklist](PLAYTEST.md) includes an automated round trip on a disposable save and a manual pass for presentation and controls.
- `./scripts/doctor.sh` checks deployed files and summarizes the last launch. Use `--redact` for a shareable summary.
