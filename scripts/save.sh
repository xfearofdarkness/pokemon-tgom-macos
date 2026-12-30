#!/usr/bin/env bash
# Keep the five most recent distinct pre-launch saves, newest number last.
set -euo pipefail
# shellcheck source=env.sh
source "$(dirname "${BASH_SOURCE[0]}")/env.sh"
umask 077
save="$TGOM_GAME/Game.rxdata"
dir="$TGOM_BACKUPS"
shopt -s nullglob
snapshots=("$dir"/Game-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].rxdata)
count=${#snapshots[@]}

backup() {
  local latest number=0 dest i
  [[ -e "$save" ]] || return 0
  if [[ ! -s "$save" || ! -f "$save" ]]; then
    echo "Empty or invalid Game.rxdata. Keeping previous backups." >&2
    return 0
  fi
  mkdir -p "$dir"
  if (( count )); then
    latest="${snapshots[count-1]}"
    if cmp -s "$save" "$latest"; then return 0; fi
    number="${latest##*-}"
    number=$((10#${number%.rxdata}))
  fi
  printf -v dest '%s/Game-%08d.rxdata' "$dir" "$((number+1))"
  tg_atomic_write "$dest" < "$save"
  cmp -s "$save" "$dest" || { echo "Save backup verification failed" >&2; exit 1; }
  for ((i=0; i<count-4; i++)); do
    rm -f "${snapshots[i]}"
  done
}

case "${1:-list}" in
  list)
    echo "Save backups in $dir (newest last)"
    if (( count )); then ls -l "${snapshots[@]}"; fi
    ;;
  backup|restore)
    if tg_running; then echo "Close the game first." >&2; exit 1; fi
    if [[ "$1" == backup ]]; then
      backup
    else
      [[ "${2:-}" =~ ^Game-[0-9]{8}\.rxdata$ && -s "$dir/$2" ]] || {
        echo "Choose a filename from ./scripts/save.sh list" >&2; exit 1;
      }
      # Stage first. The backup of the current save might rotate this one out.
      stage="$(mktemp "$TGOM_GAME/.restore.XXXXXX")"
      trap 'rm -f "$stage"' EXIT
      cat "$dir/$2" > "$stage"
      cmp "$dir/$2" "$stage"
      backup
      mv -f "$stage" "$save"
      echo "Restored $2"
    fi
    ;;
  *) echo "Usage: save.sh list | backup | restore Game-NNNNNNNN.rxdata" >&2; exit 2 ;;
esac
