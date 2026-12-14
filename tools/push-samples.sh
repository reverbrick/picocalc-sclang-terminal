#!/usr/bin/env bash
# Copy sample banks to the Brick and reload them in picoterm. A bank is a folder
# of .wav/.aif/.aiff/.flac files; `bank:n` plays its n-th file in name order.
#   tools/push-samples.sh DIR        DIR holds bank folders: pushes each of them
#   tools/push-samples.sh DIR/808    DIR is one bank folder: pushes it as "808"
set -euo pipefail
DEST=/mnt/SDCARD/picoterm/samples
SRC=${1:?usage: $0 DIR}
[ -d "$SRC" ] || { echo "not a folder: $SRC" >&2; exit 1; }
adb get-state >/dev/null
adb shell "mkdir -p $DEST"
if find "$SRC" -maxdepth 1 -type f \( -iname '*.wav' -o -iname '*.aif' -o -iname '*.aiff' -o -iname '*.flac' \) | grep -q .; then
  adb push "$SRC" "$DEST/" | tail -1          # one bank
else
  adb push "$SRC/." "$DEST/" | tail -1        # a folder of banks
fi
adb shell "du -sh $DEST | cut -f1; /mnt/SDCARD/picoterm/picoterm.sh eval samples; sleep 2; grep '\[picoterm\] samples' /tmp/picoterm/sclang.log | tail -1"
