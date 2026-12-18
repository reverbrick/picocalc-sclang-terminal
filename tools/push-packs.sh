#!/usr/bin/env bash
# Put two of rustel's sample packs on the Brick's card, for gen: drum machines
# (tidal-drum-machines) and instruments (gm soundfonts). They are downloaded here first,
# because the Brick's WiFi disturbs its sound. About 350 MB. Needs rustel on this computer
# (RUSTEL=/path/to/rustel) and adb. Without the packs gen uses Dirt-Samples and synths only.
set -euo pipefail
RUSTEL=${RUSTEL:-rustel}
SRC=${XDG_CACHE_HOME:-$HOME/.cache}/picoterm/packs
DEST=/mnt/SDCARD/rustel/home/.rustel
mkdir -p "$SRC"
for p in tidal-drum-machines "gm soundfonts"; do
  HOME=$SRC "$RUSTEL" samples cache "$p" --no-update-check --plain
done
C=$SRC/.rustel/cache/samples
adb get-state >/dev/null
adb shell "rm -f $DEST/packs-ready; mkdir -p $DEST/cache/samples"
adb push --sync "$C/." "$DEST/cache/samples/" | tail -1
here=$(cd "$C" && find . -maxdepth 1 -type f | wc -l)
# this adb doesn't pass on exit codes, so compare names and sizes
(cd "$C" && find . -maxdepth 1 -type f -exec wc -c {} + | grep -v ' total$' | awk '{print $1, $2}' | sort) > "$SRC/here"
adb shell "cd $DEST/cache/samples && find . -maxdepth 1 -type f -exec wc -c {} +" | tr -d '\r' | grep -v ' total$' | awk '{print $1, $2}' | sort > "$SRC/there"
missing=$(comm -23 "$SRC/here" "$SRC/there" | wc -l)
if [ "$missing" != 0 ]; then echo "$missing of $here files are missing or cut short on the Brick: run this again"; exit 1; fi
adb shell "touch $DEST/packs-ready"
echo "$here files are on the Brick. Restart BrickCollider, so that gen sees them."
