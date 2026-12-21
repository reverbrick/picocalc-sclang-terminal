#!/usr/bin/env bash
# Copy the scores, pieces, their history, BrickCollider's sets and its recordings
# from the Brick to this computer, over adb.
#   tools/backup-scores.sh [FOLDER]     default: ~/picoterm-backup
# Run it whenever you like. Nothing is ever deleted here, also not what was deleted on
# the Brick. The folder is a local git repository with one commit per backup that found
# changes, so overwritten versions stay reachable (recordings are copied, but not kept
# in git). To put a score back:
#   adb push ~/picoterm-backup/pieces/NAME.strudel /mnt/SDCARD/picoterm/pieces/
set -euo pipefail
DEST=${1:-$HOME/picoterm-backup}
P=/mnt/SDCARD/picoterm B=/mnt/SDCARD/BrickCollider

[ "$(adb get-state 2>/dev/null)" = device ] || { echo "The Brick isn't connected (adb)"; exit 1; }
mkdir -p "$DEST"
if [ ! -d "$DEST/.git" ]; then
  git -C "$DEST" init -q
  echo "recordings/" > "$DEST/.gitignore"
fi
for d in $P/pieces $P/history $B/programs $B/recordings; do
  # this adb doesn't pass on exit codes, so the check prints its answer
  case "$(adb shell "[ -d $d ] && echo there || echo missing")" in
    *there*) adb pull "$d" "$DEST/" >/dev/null ;;
    *) echo "not on the Brick: $d"; continue ;;
  esac
  # compare every file with the Brick's
  n=$(basename "$d")
  adb shell "cd $d && find . -type f -exec md5sum {} +" | tr -d '\r' > "$DEST/.sums"
  if [ -s "$DEST/.sums" ]; then
    (cd "$DEST/$n" && md5sum --quiet -c ../.sums) || { echo "FAILED: $n differs from the Brick's, run it again"; rm -f "$DEST/.sums"; exit 1; }
  fi
  echo "$n: $(wc -l < "$DEST/.sums") files"
  rm -f "$DEST/.sums"
done
cd "$DEST"
git add -A
if git diff --cached --quiet; then
  echo "Nothing new since the last backup"
else
  git -c user.name=picoterm -c user.email=picoterm@localhost commit -q -m "Backup $(date '+%Y-%m-%d %H:%M')"
  echo "Saved in $DEST: $(git show --stat --format= HEAD | tail -1)"
fi
