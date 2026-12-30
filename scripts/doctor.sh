#!/usr/bin/env bash
# Local report, or a shareable allowlist of statuses and aggregate counts.
set -euo pipefail
# shellcheck source=env.sh
source "$(dirname "${BASH_SOURCE[0]}")/env.sh"
redact=0
case "${1:-}" in
  --redact) redact=1 ;;
  "") ;;
  *) echo "Usage: doctor.sh [--redact]" >&2; exit 2 ;;
esac
if [[ "${TGOM_PROFILE:-}" == playtest ]]; then
  MKXP_APP="$TGOM_ROOT/game/playtest/Z-universal.app"
  MKXP_BIN="$MKXP_APP/Contents/MacOS/Z-universal"
fi
echo "TGOM 4.2.3 diagnostics"
if (( ! redact )); then
  printf '%-14s %s\n' Game "$TGOM_GAME" Runtime "$TGOM_RUNTIME" Engine "$MKXP_BIN" \
    Kawariki "$TGOM_RUNTIME/kawariki" Soundfont "$TGOM_SOUNDFONT" Logs "$TGOM_LOGS" Backups "$TGOM_BACKUPS"
else
  echo "Redacted summary. Paths, names and raw messages omitted."
fi
issues=0
check() {
  local label="$1"
  shift
  if "$@"; then echo "OK     $label"; else echo "CHECK  $label"; issues=1; fi
}
check "Game archive" test -s "$TGOM_GAME/Data/Scripts.rxdata"
check "Engine executable" test -x "$MKXP_BIN"
check "Kawariki preload" test -s "$TGOM_RUNTIME/kawariki/preload.rb"
if [[ ! -s "$TGOM_SOUNDFONT" ]]; then echo "Optional soundfont unavailable"; fi
cfg="$TGOM_GAME/mkxp.json"
check "Game folder in config" grep -Fqs "\"$(tg_json_escape "$TGOM_GAME")\"" "$cfg"
check "Kawariki path in config" grep -Fqs "\"$(tg_json_escape "$TGOM_RUNTIME/kawariki/preload.rb")\"" "$cfg"
if [[ -d "$MKXP_APP/Contents" ]]; then
  check "App and game configs match" cmp -s "$cfg" "$MKXP_APP/Contents/Game/mkxp.json"
fi
for rel in libs/Win32API.rb libs/ruby18.rb ports/dummyPSystem_Utilities.rb; do
  check "$rel" cmp -s "$TGOM_ROOT/patches/${rel##*/}" "$TGOM_RUNTIME/kawariki/$rel"
done
for name in display_fix fonts_fix input_fix map_fix safety_net utilities_fix zz_smoke_boot; do
  file="$name.kawariki.rb"
  check "$file" cmp -s "$TGOM_ROOT/game-overlay/$file" "$TGOM_GAME/$file"
done
if (( issues )); then echo "Check the flagged files and rerun ./scripts/setup-mkxpz.sh"; fi

log="$TGOM_LOGS/mkxpz_run.log"
if [[ -s "$log" ]]; then
  LC_ALL=C awk -v redact="$redact" '
    BEGIN { stage = "unknown" }
    /\[tg-stage\] launcher ready/ { stage = "launcher ready" }
    /Path cache completed/ { stage = "engine path cache" }
    /\[tg-early\].*shims installed/ { stage = "Ruby compatibility" }
    /\[tg-input-fix\] preloadScript companion loaded/ { stage = "Kawariki preload" }
    /display_fix: screen/ { stage = "display" }
    /fonts_fix: Power/ { stage = "fonts" }
    /tg-input-fix: NATIVE/ { stage = "input" }
    /map_fix: charset/ { stage = "map" }
    /safety_net: MRI/ { stage = "safety checks" }
    /utilities_fix: fSpecies/ { stage = "utilities" }
    /TGOM boot complete/ { stage = "game boot" }
    /playtest: new game/ { stage = "trainer and pickup" }
    /playtest: battle/ { stage = "battle" }
    /playtest: respawn/ { stage = "map transfer" }
    /playtest: fullscreen/ { stage = "fullscreen" }
    /playtest: save/ { stage = "save and reload" }
    /smoke_boot: wrote / { stage = "boot test report" }
    /smoke_boot: FAIL/ { stage = "boot test failed" }
    /[Ww]arning:|ERROR:|\(STUB\)/ {
      if (!redact) key = $0
      else if (/Win32API not implemented/) key = "Unimplemented Windows API"
      else if (/\(STUB\)/) key = "Windows API stub"
      else if (/already initialized constant/) key = "Repeated Ruby constant"
      else if (/ERROR:/) key = "Boot error"
      else key = "Other warning"
      count[key]++
    }
    END {
      print "Last completed stage: " stage
      for (key in count) printf "%7dx %s\n", count[key], key
    }
  ' "$log"
else
  echo "No launch log yet."
fi
# Read only exception types from the most recent game error. Never echo
# a player-controlled message, filename or arbitrary class in shared output.
err="$TGOM_LOGS/errorlog-latest.txt"
for path in "$TGOM_GAME/errorlog.txt" "$TGOM_GAME/Game.rxdata.errorlog.txt"; do
  if [[ -f "$path" && ( ! -f "$err" || "$path" -nt "$err" ) ]]; then err="$path"; fi
done
if [[ -s "$err" ]]; then
  LC_ALL=C awk '
    /^Exception: / {
      kind = $2
      sub(/\r$/, "", kind)
      if (kind !~ /^(NoMethodError|NameError|TypeError|ArgumentError|RuntimeError|LoadError|Errno::ENOENT|Errno::EISDIR|RangeError|SyntaxError)$/)
        kind = "Other exception"
      count[kind]++
    }
    END { for (kind in count) print "Game error history: " count[kind] "x " kind }
  ' "$err"
fi
exit "$issues"
