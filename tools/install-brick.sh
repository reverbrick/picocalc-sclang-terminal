#!/usr/bin/env bash
# Install or update picoterm on the Brick over adb: the bridge, the mini grammar,
# the PicoCalc program, and the Pmini quark (fetched from upstream at a pinned,
# reviewed commit; it's GPL and not part of this repo).
#   tools/install-brick.sh            push files and (re)start picoterm
#   tools/install-brick.sh --no-start push only
set -euo pipefail
cd "$(dirname "$0")/.."
DEST=/mnt/SDCARD/picoterm
PMINI_REPO=https://github.com/j0py/Pmini
PMINI_REV=4bf4eaa
CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/picoterm/Pmini

if [ ! -d "$CACHE/.git" ]; then git clone -q "$PMINI_REPO" "$CACHE"; fi
git -C "$CACHE" fetch -q origin 2>/dev/null || true
git -C "$CACHE" -c advice.detachedHead=false checkout -q "$PMINI_REV"

adb get-state >/dev/null
adb shell "mkdir -p $DEST/Extensions/Pmini"
adb push brick/picoterm.scd brick/mini.scd brick/picoterm.sh brick/lanes.scd brick/rustel.scd brick/gen.scd brick/rustel.sh calc/picoterm.bas "$DEST/" | tail -1
adb push "$CACHE/pmini.sc" "$DEST/Extensions/Pmini/" | tail -1
adb shell "chmod +x $DEST/picoterm.sh $DEST/rustel.sh"
# the example pieces, unless one with that name is already there (never overwrite
# a piece). This adb doesn't pass on exit codes, so the check prints its answer.
adb shell "mkdir -p $DEST/pieces"
for f in demo.txt first.strudel silk.strudel tides.strudel undertow.strudel gravel.strudel; do
  case "$(adb shell "[ -e $DEST/pieces/$f ] && echo there || echo missing")" in
    *missing*) adb push "examples/$f" "$DEST/pieces/" | tail -1 ;;
  esac
done
if [ "${1:-}" != "--no-start" ]; then
  # restart so sclang recompiles its class library with Pmini
  adb shell "$DEST/picoterm.sh stop >/dev/null; $DEST/picoterm.sh start"
fi
