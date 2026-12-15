#!/bin/sh
# Rustel (a native Strudel engine) on the Brick, as a JACK client of
# BrickCollider's jackd. It plays $D/score.strudel and reloads it when it changes.
#   rustel.sh start    start it, unless it's running
#   rustel.sh stop     stop, letting the tail ring out
#   rustel.sh kill     stop now
#   rustel.sh status
# Messages are appended to $D/log; rustel.scd forwards them to the calc.
BIN=/mnt/SDCARD/rustel/rustel
BC=/mnt/SDCARD/BrickCollider
SAMPLES=/mnt/SDCARD/picoterm/samples
D=/tmp/picoterm/rustel

alive() { [ -f $D/pid ] && kill -0 "$(cat $D/pid)" 2>/dev/null; }
fail() { echo "Error: $1" >> $D/log; echo "$1"; exit 1; }

mkdir -p $D
case "$1" in
start)
  alive && exit 0
  [ -x $BIN ] || fail "rustel isn't installed ($BIN)"
  [ -f $D/score.strudel ] || fail "no score to play"
  pidof jackd >/dev/null || fail "no jackd: start BrickCollider"
  # the log is in RAM: start over when it gets big
  [ -f $D/log ] && [ "$(wc -c < $D/log)" -gt 500000 ] && : > $D/log
  export LD_LIBRARY_PATH=$BC/lib:/usr/lib:/lib JACK_NO_AUDIO_RESERVATION=1
  export HOME=/mnt/SDCARD/rustel/home RUSTEL_NO_UPDATE_CHECK=1
  export RUSTEL_JACK_CONNECT=system:playback_1,system:playback_2
  start-stop-daemon -S -b -m -p $D/pid -x /bin/sh -- -c \
    "exec $BIN play $D/score.strudel --watch --plain --output jack --allow-local-samples $SAMPLES >> $D/log 2>&1"
  ;;
stop|kill)
  alive || { rm -f $D/pid; exit 0; }
  P=$(cat $D/pid); rm -f $D/pid
  # the first INT lets the tail ring out, a second one quits at once
  kill -INT "$P"
  [ "$1" = kill ] && { usleep 100000; kill -INT "$P" 2>/dev/null; }
  exit 0
  ;;
status) if alive; then echo "rustel running"; else echo "rustel stopped"; fi ;;
*) sed -n 2,9p "$0"; exit 1 ;;
esac
