#!/bin/sh
# picoterm on the Brick: run the sclang daemon with the PicoCalc bridge.
#   picoterm.sh start            start sclang (if needed) and load picoterm.scd
#   picoterm.sh stop             stop the bridge and sclang
#   picoterm.sh status           daemon and link state
#   picoterm.sh upload FILE.bas  load FILE into the PicoCalc and RUN it
#   picoterm.sh eval 'CODE'      evaluate CODE in the daemon (output: log)
#   picoterm.sh log [N]          last N lines of sclang's output
# Install: copy this folder to /mnt/SDCARD/picoterm/. Needs BrickCollider's
# sclang and its scsynth running (Tools -> BrickCollider).
HERE=$(cd "$(dirname "$0")" && pwd)
SCLANG=/mnt/SDCARD/BrickCollider/bin/sclang
D=/tmp/picoterm

running() { [ -f $D/sclang.pid ] && kill -0 "$(cat $D/sclang.pid)" 2>/dev/null && pidof sclang >/dev/null; }
send() { printf '%s\f' "$1" >> $D/in; }   # \f = 0x0C: evaluate and print

case "$1" in
start)
  mkdir -p $D
  if running; then
    echo "sclang already running"
  else
    : > $D/in; : > $D/sclang.log
    # own class-library config: adds $HERE/Extensions (Pmini) without touching
    # BrickCollider's sclang setup
    mkdir -p "$HERE/Extensions"
    printf 'includePaths:\n    - %s/Extensions\nexcludePaths:\n    []\npostInlineWarnings: false\n' "$HERE" > $D/sclang_conf.yaml
    start-stop-daemon -S -b -m -p $D/sclang.pid -x /bin/sh -- \
      -c "exec tail -f $D/in | $SCLANG -u 57130 -l $D/sclang_conf.yaml > $D/sclang.log 2>&1"
    i=0; while [ $i -lt 60 ] && ! grep -q "Welcome to SuperCollider" $D/sclang.log; do sleep 0.5; i=$((i+1)); done
  fi
  send "\"$HERE/picoterm.scd\".load"
  i=0; while [ $i -lt 30 ] && ! grep -q "\[picoterm\] \(sclang ready\|WARNING\)" $D/sclang.log; do sleep 0.5; i=$((i+1)); done
  grep "\[picoterm\]" $D/sclang.log | tail -3
  ;;
stop)
  [ -x "$HERE/rustel.sh" ] && "$HERE/rustel.sh" kill
  running && send "~pt !? { ~pt[\\stop].value }" && sleep 0.5
  [ -f $D/sclang.pid ] && kill "$(cat $D/sclang.pid)" 2>/dev/null
  P=$(pidof sclang) && kill $P
  for p in $(ps | grep "tail -f $D/in" | grep -v grep | awk '{print $1}'); do kill $p; done
  rm -f $D/sclang.pid; echo stopped
  ;;
status)
  if running; then echo "sclang running"; send "~pt !? { ~pt[\\status].value }"; sleep 0.5
    grep "\[picoterm\]" $D/sclang.log | tail -1
  else echo "sclang not running"; fi
  ls /dev/ttyUSB* 2>/dev/null || echo "no PicoCalc on USB"
  ;;
upload)
  [ -f "$2" ] || { echo "usage: $0 upload FILE.bas"; exit 1; }
  running || { echo "sclang not running ($0 start)"; exit 1; }
  F=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
  ends() { grep -c "\[picoterm\] upload \(done\|stopped\)" $D/sclang.log; }
  n=$(ends)
  send "~pt[\\upload].(\"$F\")"
  i=0; while [ $i -lt 150 ] && [ "$(ends)" = "$n" ]; do sleep 1; i=$((i+1)); done
  grep "\[picoterm\] upload" $D/sclang.log | tail -4
  ;;
eval) send "$2" ;;
log) tail -n "${2:-30}" $D/sclang.log ;;
*) sed -n 2,9p "$0"; exit 1 ;;
esac
