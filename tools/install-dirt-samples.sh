#!/usr/bin/env bash
# Put Tidal's sample library (Dirt-Samples, ~220 MB, 217 banks) on the Brick's
# SD card, at /mnt/SDCARD/picoterm/samples. Fetched from upstream at a pinned
# commit and pushed over adb; nothing is stored in this repo. Banks load into
# memory only when a track uses them.
set -euo pipefail
REPO=https://github.com/tidalcycles/Dirt-Samples
REV=c74fc80
CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/picoterm
DEST=/mnt/SDCARD/picoterm/samples

if [ ! -d "$CACHE/Dirt-Samples/.git" ]; then
  git clone -q --depth 1 "$REPO" "$CACHE/Dirt-Samples"
fi
if [ "$(git -C "$CACHE/Dirt-Samples" rev-parse --short=7 HEAD)" != "$REV" ]; then
  git -C "$CACHE/Dirt-Samples" fetch -q --depth 1 origin "$REV" 2>/dev/null || git -C "$CACHE/Dirt-Samples" fetch -q --unshallow origin
  git -C "$CACHE/Dirt-Samples" -c advice.detachedHead=false checkout -q "$REV"
fi
# stage the bank folders only (hard links, no copy): no .git, readme or json
STAGE="$CACHE/dirt-stage"; rm -rf "$STAGE"; mkdir -p "$STAGE"
for d in "$CACHE/Dirt-Samples"/*/; do cp -al "$d" "$STAGE/"; done
echo "pushing $(ls "$STAGE" | wc -l) banks ($(du -sh "$STAGE" | cut -f1)) to the Brick..."
adb get-state >/dev/null
adb shell "mkdir -p $DEST"
adb push "$STAGE/." "$DEST/" | tail -1
rm -rf "$STAGE"
adb shell "/mnt/SDCARD/picoterm/picoterm.sh eval samples; sleep 2; grep '\[picoterm\] samples\|-> \[picoterm\] samples' /tmp/picoterm/sclang.log | tail -1"
