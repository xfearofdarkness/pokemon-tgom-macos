#!/usr/bin/env bash
# Only player-facing command: install engine if needed, then launch.
# Contributor steps stay in setup-mkxpz.sh / setup-game.sh.
set -euo pipefail

_tg_dir="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
if [[ ! -f "$_tg_dir/env.sh" ]]; then
  echo "Missing $_tg_dir/env.sh" >&2
  exit 1
fi
# shellcheck source=env.sh
source "$_tg_dir/env.sh"
mkdir -p "$TGOM_LOGS"

smoke=false
case "${TGOM_SMOKE:-}" in
  1|[Tt][Rr][Uu][Ee]) smoke=true ;;
esac

if [[ ! -f "$TGOM_GAME/Data/Scripts.rxdata" ]]; then
  tg_missing_game_help
  exit 1
fi
if [[ ! -r "$TGOM_GAME/Data/Scripts.rxdata" || ! -s "$TGOM_GAME/Data/Scripts.rxdata" ]]; then
  echo "Unreadable or empty Data/Scripts.rxdata. Check the TGOM 4.2.3 extraction." >&2
  exit 1
fi

if [[ -f "$TGOM_LOGS/mkxp.pid" ]]; then
  old="$(tr -d '[:space:]' < "$TGOM_LOGS/mkxp.pid" 2>/dev/null || true)"
  if [[ "$old" =~ ^[1-9][0-9]*$ ]] && kill -0 -- "$old" 2>/dev/null; then
    echo "Game already running (PID $old). Bring the window to the front."
    if $smoke; then
      echo "Close the game before running the boot test." >&2
      exit 1
    fi
    exit 0
  fi
  rm -f "$TGOM_LOGS/mkxp.pid"
fi

# A previous setup may have stopped after installing just the app.
if [[ ! -x "$MKXP_BIN" || ! -s "$TGOM_SUPPORT/kawariki/preload.rb" ||
      ! -s "$TGOM_SUPPORT/kawariki/libs/Win32API.rb" ||
      ! -s "$TGOM_SUPPORT/kawariki/libs/ruby18.rb" ||
      ! -s "$TGOM_SUPPORT/kawariki/ports/dummyPSystem_Utilities.rb" ]]; then
  echo "Completing mkxp-z and Kawariki setup..."
  "$TGOM_ROOT/scripts/setup-mkxpz.sh"
fi

# Generated configs have absolute paths. Refresh them after a move.
tg_game_ready() {
  local cfg="$TGOM_GAME/mkxp.json" path f
  [[ -s "$cfg" && -s "$TGOM_GAME/Game.ini" ]] || return 1
  for path in "$TGOM_GAME" "$TGOM_SUPPORT/kawariki/preload.rb" \
      "$TGOM_ROOT/patches/early_compat.rb" "$TGOM_ROOT/patches/input_fix.rb" "$TGOM_SOUNDFONT"; do
    grep -Fq "\"$(tg_json_escape "$path")\"" "$cfg" || return 1
  done
  for f in "$TGOM_ROOT"/game-overlay/*.kawariki.rb; do
    [[ -s "$TGOM_GAME/${f##*/}" ]] || return 1
  done
}

if ! tg_game_ready; then
  echo "Applying game overlays..."
  "$TGOM_ROOT/scripts/setup-game.sh"
elif [[ -d "$MKXP_APP/Contents" ]] && ! cmp -s "$TGOM_GAME/mkxp.json" "$MKXP_APP/Contents/Game/mkxp.json"; then
  # Another checkout may have written the shared app config. Preserve local settings.
  tg_sync_app_config
fi

# Pokémon Essentials expects Windows-style TEMP (AnimatedBitmap Dir.chdir)
export TMPDIR="${TMPDIR:-/tmp}"
tg_require_abs TMPDIR "$TMPDIR"
export TEMP="${TEMP:-$TMPDIR}"
export TMP="${TMP:-$TMPDIR}"
tg_require_abs TEMP "$TEMP"
mkdir -p "$TEMP"

tg_copy_errorlog >/dev/null || true

report="$TGOM_LOGS/smoke_boot_result.txt"
if $smoke; then
  # A previous pass must never count for a new run.
  rm -f "$report"
fi
log="$TGOM_LOGS/mkxpz_run.log"
cd "$TGOM_GAME"
"$MKXP_BIN" "$TGOM_GAME" > "$log" 2>&1 &
pid=$!
echo "$pid" > "$TGOM_LOGS/mkxp.pid"

if $smoke; then
  # A modal engine error can leave the child alive indefinitely.
  deadline=$((SECONDS + 60))
  while kill -0 -- "$pid" 2>/dev/null; do
    if (( SECONDS >= deadline )); then
      echo "Boot test timed out. Check the game window and $log" >&2
      exit 1
    fi
    sleep 0.2
  done
  status=0
  wait "$pid" || status=$?
  rm -f "$TGOM_LOGS/mkxp.pid"
  if [[ -s "$report" ]]; then
    cat "$report"
    if [[ "$status" == 0 ]] && grep -Fxq 'failed=false' "$report"; then
      exit 0
    fi
  fi
  echo "Boot test failed or did not finish (engine exit $status). See $log" >&2
  tg_copy_errorlog || true
  exit 1
fi

# An error dialog also keeps the process alive. Only report a confirmed
# boot after the last overlay has run, and allow slow startup to continue.
for ((i=0; i<10; i++)); do
  kill -0 -- "$pid" 2>/dev/null || break
  if grep -Fq "TGOM boot complete" "$log"; then
    break
  fi
  sleep 1
done
if kill -0 -- "$pid" 2>/dev/null; then
  if grep -Fq "TGOM boot complete" "$log"; then
    echo "Running. Close the window to quit."
  else
    echo "Startup is unconfirmed. Check the game window for an error message." >&2
  fi
  echo "Log: $TGOM_LOGS/mkxpz_run.log"
  if [[ "${TGOM_VERBOSE:-}" == "1" ]]; then
    tail -n 40 "$TGOM_LOGS/mkxpz_run.log" || true
  fi
else
  rm -f "$TGOM_LOGS/mkxp.pid"
  echo "The game exited before a window stayed open." >&2
  echo "Last lines of $TGOM_LOGS/mkxpz_run.log:" >&2
  tail -n 30 "$TGOM_LOGS/mkxpz_run.log" >&2 || true
  if tg_copy_errorlog; then
    echo "Copied game error log to $TGOM_LOGS/errorlog-latest.txt" >&2
  fi
  echo "Include that log (and errorlog-latest.txt if present) in a bug report." >&2
  exit 1
fi
