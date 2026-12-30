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

## Suggested improvements, in priority order

1. **Protect saves and patched data.** Keep a rotating backup of `Game.rxdata` before launch. Write the optional Map001 edit to a temporary file, verify it, then rename it. Test recovery from an interrupted write using disposable files.
2. **Make engine installs reproducible.** Pin the engine and Kawariki downloads to specific releases and verify their published checksums before extraction. Keep the previous working install until the new one passes a boot test.
3. **Run offline checks on every pull request.** Start with a clean macOS runner and run ShellCheck and `./scripts/test-smoke.sh`. Keep the game files, engine and saves out of CI.
4. **Add a short gameplay checklist.** Use a disposable save to test New Game, name entry, item pickup, a battle, defeat and respawn, map travel, fullscreen switching, saving and reloading.
5. **Isolate each game's runtime.** Give this project its own support directory so other launcher installs cannot replace its ports or config. Add a diagnostic command that reports the active paths and any outdated patch copies.
6. **Make failures easier to report.** Record the last completed boot stage and summarize repeated warnings. Include an option to remove local paths and player names before sharing logs.
