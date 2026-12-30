# Gameplay checklist

Run `./scripts/playtest.sh --check` from the repository root for an automated pass. It creates a fresh game and engine copy under `game/check.*`, briefly switches the window into fullscreen, then removes the disposable copy. The result and engine log stay in `logs/check.*/`. A failed run exits nonzero.

The check uses the game's New Game and Continue handlers, supplies menu selections and a test name, skips audio and dialogs, and runs an AI battle with the built-in debug scene. It also checks the missing healing-map fallback, the engine fullscreen flag, and a real save and reload. It cannot verify visuals, physical keyboard input or audio.

## Manual pass

Run `./scripts/playtest.sh` for a separate, persistent profile under `game/playtest/`. Use the same command after closing the game to test Continue. The first run copies distribution data without importing a save. To start over, close the test window and move `game/playtest/` aside.

- [ ] Choose **New Game**. Check both portraits, then type a name, correct a character and confirm. Check the trainer name.
- [ ] Pick up an item and confirm that the correct pocket and quantity appear in the bag.
- [ ] Start a battle, select a move and check damage, message text, animation and sound.
- [ ] Lose a battle. Confirm the party heals, the expected respawn map opens and movement works.
- [ ] Cross a map boundary in both directions. Check the player sprite, music and movement.
- [ ] Switch **Options → Screen Size** to Full and back to a smaller window. Check the 4:3 image, text and controls.
- [ ] Save. Close the game, relaunch the playtest, choose **Continue** and compare the name, party, bag and location.

For a bug report, note the first failed step and run `TGOM_PROFILE=playtest ./scripts/doctor.sh --redact`. Raw logs stay in `logs/playtest/`.
