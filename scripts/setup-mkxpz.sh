#!/usr/bin/env bash
# Install pinned release assets side by side. Only activate a tested runtime.
set -euo pipefail
# shellcheck source=env.sh
source "$(dirname "${BASH_SOURCE[0]}")/env.sh"

# https://github.com/m5kro/mkxp-z/releases/tag/launcher (release 179015464)
# GitHub publishes digests for the engine and soundfont. The older Kawariki
# asset has no published digest. This is the project's verified archive pin.
engine_id=508356553
engine_sha=7bc1ef8ea8e4d5f2a75e3147289538677a4fc7600895494f6d0e2f66819079f9
kaw_id=221307931
kaw_sha=63acba9051437c51310507f7fd740e9abb7d27a58a78181273ecf347a95ac05d
sf_id=453264345
sf_sha=4b1b1e07eef830c395180a067a868d9c6b26d96fd568a68645f79cf874dd9773

if [[ -n "${TGOM_PROFILE:-}" ]] || tg_running; then
  echo "Close the game and run setup from the main checkout." >&2
  exit 1
fi
if [[ "${1:-}" != "" && "$1" != "--reinstall" ]]; then
  echo "Usage: setup-mkxpz.sh [--reinstall]" >&2
  exit 2
fi
support="$TGOM_SUPPORT"
mkdir -p "$support/downloads" "$TGOM_LOGS"
scratch="$(mktemp -d "$support/.install.XXXXXX")"
profile=""
cleanup() {
  rm -rf "$scratch"
  if [[ -n "$profile" ]]; then rm -rf "$profile"; fi
}
trap cleanup EXIT

verify() {
  local sum
  sum="$(/usr/bin/shasum -a 256 "$1")" || return 1
  [[ "${sum%% *}" == "$2" ]]
}

asset() {
  local id="$1" sha="$2" file="$support/downloads/$1"
  if [[ ! -f "$file" ]]; then
    echo "Downloading pinned release asset $id..."
    /usr/bin/curl -fsSL --retry 3 --connect-timeout 30 -H 'Accept: application/octet-stream' \
      "https://api.github.com/repos/m5kro/mkxp-z/releases/assets/$id" -o "$scratch/$id" || return 1
    if ! verify "$scratch/$id" "$sha"; then
      echo "Checksum mismatch on download $id" >&2
      return 1
    fi
    mv "$scratch/$id" "$file" || return 1
  elif ! verify "$file" "$sha"; then
    echo "Checksum mismatch. Move the invalid cached file aside and retry: $file" >&2
    return 1
  fi
}

extract() {
  local file="$support/downloads/$1" names
  asset "$1" "$2"
  names="$(/usr/bin/unzip -Z1 "$file")"
  if grep -Eq '(^|/)\.\.(/|$)|^/' <<< "$names"; then
    echo "Refusing unsafe archive member paths." >&2
    exit 1
  fi
  /usr/bin/unzip -q "$file" "$3/*" -d "$scratch"
  [[ -s "$scratch/$3/$4" ]] || { echo "Missing $4 in archive" >&2; exit 1; }
}

apply_ports() {
  local dest="$1/kawariki" f
  mkdir -p "$dest/libs" "$dest/ports"
  for f in Win32API.rb ruby18.rb; do
    tg_atomic_write "$dest/libs/$f" < "$TGOM_ROOT/patches/$f"
  done
  tg_atomic_write "$dest/ports/dummyPSystem_Utilities.rb" < "$TGOM_ROOT/patches/dummyPSystem_Utilities.rb"
}

if [[ "$TGOM_SOUNDFONT" == "$support/GMGSx.SF2" && ! -s "$TGOM_SOUNDFONT" ]]; then
  if asset "$sf_id" "$sf_sha"; then
    tg_atomic_write "$TGOM_SOUNDFONT" < "$support/downloads/$sf_id"
  else
    echo "Warning: optional MIDI soundfont unavailable." >&2
  fi
elif [[ ! -s "$TGOM_SOUNDFONT" ]]; then
  echo "Warning: custom soundfont missing or empty: $TGOM_SOUNDFONT" >&2
fi

if [[ "$MKXP_BIN" != "$TGOM_RUNTIME/Z-universal.app/Contents/MacOS/Z-universal" ]]; then
  # The user manages this external app. Never replace or upgrade its binary.
  [[ -x "$MKXP_BIN" ]] || { echo "Custom engine missing: $MKXP_BIN" >&2; exit 1; }
  if [[ ! -s "$TGOM_RUNTIME/kawariki/preload.rb" ]]; then
    extract "$kaw_id" "$kaw_sha" kawariki preload.rb
    if [[ -e "$TGOM_RUNTIME/kawariki" ]]; then
      echo "Incomplete custom Kawariki install. Move it aside before setup." >&2
      exit 1
    fi
    mv "$scratch/kawariki" "$TGOM_RUNTIME/kawariki"
  fi
  apply_ports "$TGOM_RUNTIME"
  if [[ -f "$TGOM_GAME/Data/Scripts.rxdata" ]]; then "$TGOM_ROOT/scripts/setup-game.sh"; fi
  exit 0
fi

# Reuse verified archives offline. A revision or port change gets a new
# directory, leaving the running version and its config completely alone.
revision="$engine_id-$kaw_id"
if [[ -z "${1:-}" ]] && tg_runtime_ready &&
   [[ -f "$TGOM_RUNTIME/revision" && "$(cat "$TGOM_RUNTIME/revision")" == "$revision" ]] &&
   cmp -s "$TGOM_ROOT/patches/Win32API.rb" "$TGOM_RUNTIME/kawariki/libs/Win32API.rb" &&
   cmp -s "$TGOM_ROOT/patches/ruby18.rb" "$TGOM_RUNTIME/kawariki/libs/ruby18.rb" &&
   cmp -s "$TGOM_ROOT/patches/dummyPSystem_Utilities.rb" "$TGOM_RUNTIME/kawariki/ports/dummyPSystem_Utilities.rb"; then
  if [[ -f "$TGOM_GAME/Data/Scripts.rxdata" ]]; then "$TGOM_ROOT/scripts/setup-game.sh"; fi
  exit 0
fi

extract "$engine_id" "$engine_sha" Z-universal.app Contents/MacOS/Z-universal
extract "$kaw_id" "$kaw_sha" kawariki preload.rb
if [[ ! -s "$TGOM_GAME/Data/Scripts.rxdata" ]]; then
  echo "Downloads verified and cached. Install TGOM and run play.sh to test and activate."
  exit 0
fi
chmod +x "$scratch/Z-universal.app/Contents/MacOS/Z-universal"
apply_ports "$scratch"
profile="$(mktemp -d "$TGOM_ROOT/game/check.XXXXXX")"
tg_copy_game "$profile/Pokemon TGOM 4.2.3"
candidate="$(mktemp -d "$support/runtime.XXXXXX")"
mv "$scratch/Z-universal.app" "$scratch/kawariki" "$candidate/"
echo "Testing the new runtime on a fresh game copy..."
if ! (
  unset MKXP_BIN MKXP_APP
  export TGOM_PROFILE="${profile##*/}" TGOM_SUPPORT="$candidate" TGOM_SMOKE=1
  exec "$TGOM_ROOT/scripts/play.sh"
); then
  if [[ ! -f "$TGOM_LOGS/${profile##*/}/mkxp.pid" ]]; then
    rm -rf "$candidate"
  fi
  echo "Boot failed. Previous runtime unchanged. See $TGOM_LOGS/${profile##*/}/mkxpz_run.log" >&2
  exit 1
fi
echo "$revision" > "$candidate/revision"
# Generate the real config only after the test. The next launch also repairs
# an old config if setup was interrupted before the pointer switch.
TGOM_SUPPORT="$candidate" "$TGOM_ROOT/scripts/setup-game.sh"
printf '%s\n' "${candidate##*/}" | tg_atomic_write "$support/active-runtime"
echo "Activated $candidate"
