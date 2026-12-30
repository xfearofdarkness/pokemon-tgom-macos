#!/usr/bin/env bash
# Persistent disposable profile for the gameplay checklist, including reloads.
set -euo pipefail
unset TGOM_PROFILE
# shellcheck source=env.sh
source "$(dirname "${BASH_SOURCE[0]}")/env.sh"
if [[ ! -s "$TGOM_GAME/Data/Scripts.rxdata" ]] || ! tg_runtime_ready; then
  echo "Install the game and run ./scripts/setup-mkxpz.sh first." >&2
  exit 1
fi
profile="$TGOM_ROOT/game/playtest"
if [[ ! -d "$MKXP_APP/Contents/MacOS" || "$MKXP_BIN" != "$MKXP_APP/Contents/MacOS/Z-universal" ]]; then
  echo "The disposable profile needs a Z-universal app bundle." >&2
  exit 1
fi
if [[ -f "$TGOM_ROOT/logs/playtest/mkxp.pid" ]]; then
  if TGOM_LOGS="$TGOM_ROOT/logs/playtest" tg_running; then
    echo "Close the playtest first." >&2
    exit 1
  fi
fi
case "${1:-}" in
  --check)
    profile="$(mktemp -d "$TGOM_ROOT/game/check.XXXXXX")"
    trap 'rm -rf "$profile"' EXIT
    tg_copy_game "$profile/Pokemon TGOM 4.2.3"
    export TGOM_SMOKE=1 TGOM_GAMEPLAY_CHECK=1
    ;;
  "")
    if [[ ! -d "$profile" ]]; then
      stage="$(mktemp -d "$TGOM_ROOT/game/.playtest.XXXXXX")"
      trap 'rm -rf "$stage"' EXIT
      tg_copy_game "$stage/Pokemon TGOM 4.2.3"
      mv "$stage" "$profile"
    fi
    ;;
  *) echo "Usage: playtest.sh [--check]" >&2; exit 2 ;;
esac
# Use a private app config so playing or reloading never repoints the main app.
mkdir -p "$profile/Z-universal.app"
rsync -a "$MKXP_APP/" "$profile/Z-universal.app/"
export TGOM_PROFILE="${profile##*/}" MKXP_APP="$profile/Z-universal.app"
unset MKXP_BIN
"$TGOM_ROOT/scripts/setup-game.sh"
"$TGOM_ROOT/scripts/play.sh"
