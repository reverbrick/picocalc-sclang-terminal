#!/bin/sh
# Rustel (a native Strudel engine) on the Brick, as a JACK client of
# BrickCollider's jackd. It plays $D/score.strudel and reloads it when it changes.
#   rustel.sh start [CPS [ORBITS]]  start it, unless it's running; CPS: tempo (cycles
#                      per second) for a score that doesn't set one; ORBITS: "1:1,2:2"
#                      sends orbit 1 to the second stereo output, 2 to the third
#   rustel.sh stop     stop, letting the tail ring out
#   rustel.sh kill     stop now
#   rustel.sh status
# Messages are appended to $D/log, note events to $D/ui (JSON lines, see rustel's
# docs/integrations.md). rustel.scd reads both, and empties them when they get big.
# Rustel reads commands (sliders, tempo) from the fifo $D/ctl.
# Its sound goes into scsynth's inputs, where rustel.scd passes it on to
# BrickCollider's LEVEL, limiter and recorder; straight to the output if
# scsynth has no inputs (an older BrickCollider).
BIN=/mnt/SDCARD/rustel/rustel
BC=/mnt/SDCARD/BrickCollider
SAMPLES=/mnt/SDCARD/picoterm/samples
D=/tmp/picoterm/rustel

alive() { [ -f $D/pid ] && kill -0 "$(cat $D/pid)" 2>/dev/null; }
# how many audio inputs does scsynth have? 8: four groups, 2 (an older BrickCollider): the mix
inputs() { P=$(pidof scsynth) && tr '\0' ' ' < /proc/${P%% *}/cmdline | sed -n 's/.* -i \([0-9]*\) .*/\1/p'; }
fail() { echo "Error: $1" >> $D/log; echo "$1"; exit 1; }

mkdir -p $D
[ -p $D/ctl ] || { rm -f $D/ctl; mkfifo $D/ctl; }
case "$1" in
start)
  alive && exit 0
  [ -x $BIN ] || fail "rustel isn't installed ($BIN)"
  [ -f $D/score.strudel ] || fail "no score to play"
  pidof jackd >/dev/null || fail "no jackd: start BrickCollider"
  export LD_LIBRARY_PATH=$BC/lib:/usr/lib:/lib JACK_NO_AUDIO_RESERVATION=1
  export HOME=/mnt/SDCARD/rustel/home RUSTEL_NO_UPDATE_CHECK=1
  export RUSTEL_JACK_CONNECT=system:playback_1,system:playback_2
  N=$(inputs)
  if [ "${N:-0}" -ge 2 ]; then
    C=; i=1; while [ $i -le "$N" ] && [ $i -le 8 ]; do C=$C,SuperCollider:in_$i; i=$((i+1)); done
    export RUSTEL_JACK_CONNECT=${C#,}
  fi
  export RUSTEL_ORBIT_OUTPUTS=$3
  start-stop-daemon -S -b -m -p $D/pid -x /bin/sh -- -c \
    "exec $BIN play $D/score.strudel --cps ${2:-0.5} --watch --ui-events --plain --output jack --allow-local-samples $SAMPLES 0<> $D/ctl 2>> $D/log >> $D/ui"
  ;;
stop|kill)
  alive || { rm -f $D/pid; exit 0; }
  P=$(cat $D/pid); rm -f $D/pid
  # the first INT lets the tail ring out, a second one quits at once
  kill -INT "$P"
  [ "$1" = kill ] && { usleep 100000; kill -INT "$P" 2>/dev/null; }
  exit 0
  ;;
inputs) N=$(inputs); echo "${N:-0}" ;;   # for rustel.scd
status) if alive; then echo "rustel running"; else echo "rustel stopped"; fi ;;
*) sed -n 2,11p "$0"; exit 1 ;;
esac
