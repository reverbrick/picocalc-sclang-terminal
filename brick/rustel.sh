#!/bin/sh
# Rustel (a native Strudel engine) on the Brick, as a JACK client of
# BrickCollider's jackd. It plays $D/score.strudel and reloads it when it changes.
#   rustel.sh start [CPS [ORBITS]]  start it, unless it's running; CPS: tempo (cycles
#                      per second) for a score that doesn't set one; ORBITS: "1:1,2:2"
#                      sends orbit 1 to the second stereo output, 2 to the third
#   rustel.sh stop     stop, letting the tail ring out
#   rustel.sh kill     stop now
#   rustel.sh fade     let this one ring on while another starts; endfade quits it
#   rustel.sh stale    exit 0 if recordings were sent (study push) since it started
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
# Banks cut from own recordings. They can't go into $SAMPLES: rustel refuses a folder
# with more than 2047 files. A score that names one of these banks gets this folder.
OWN=/mnt/SDCARD/picoterm/own
D=/tmp/picoterm/rustel

alive() { [ -f $D/pid ] && kill -0 "$(cat $D/pid)" 2>/dev/null; }
# how many audio inputs does scsynth have? 8: four groups, 2 (an older BrickCollider): the mix
inputs() { P=$(pidof scsynth) && tr '\0' ' ' < /proc/${P%% *}/cmdline | sed -n 's/.* -i \([0-9]*\) .*/\1/p'; }
# the sample folder for the score: $OWN if it names a bank from there (comments don't count)
folder() {
  for w in $(sed 's://.*$::' $D/score.strudel | grep -o '"[^"]*"' | tr -c 'A-Za-z0-9_\n' '\n' | sort -u); do
    [ -d "$OWN/$w" ] && { echo $OWN; return; }
  done
  echo $SAMPLES
}
fail() { echo "Error: $1" >> $D/log; echo "$1"; exit 1; }

mkdir -p $D
[ -p $D/ctl ] || { rm -f $D/ctl; mkfifo $D/ctl; }
case "$1" in
start)
  [ -f $D/score.strudel ] && F=$(folder)
  if alive; then
    [ "$F" = "$(cat $D/folder 2>/dev/null)" ] && exit 0
    # rustel can't change its sample folder while it runs: start it again
    P=$(cat $D/pid); kill -INT "$P"; usleep 100000; kill -INT "$P" 2>/dev/null
    i=0; while kill -0 "$P" 2>/dev/null && [ $i -lt 30 ]; do usleep 100000; i=$((i+1)); done
    rm -f $D/pid
  fi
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
  echo $F > $D/folder
  # rustel reads samples once: remember which recordings it got ($OWN/.changed is new after each push)
  cat $OWN/.changed > $D/seen 2>/dev/null || : > $D/seen
  # it watches a link to the score, so that `fade` can leave it the text it has
  [ -f $D/link.old ] && O=$(cat $D/link.old) || O=
  N=$D/a.strudel; [ "$N" = "$O" ] && N=$D/b.strudel
  ln -sf score.strudel $N; echo $N > $D/link
  start-stop-daemon -S -b -m -p $D/pid -x /bin/sh -- -c \
    "exec $BIN play $N --cps ${2:-0.5} --watch --ui-events --plain --output jack --allow-local-samples $F 0<> $D/ctl 2>> $D/log >> $D/ui"
  ;;
stop|kill)
  alive || { rm -f $D/pid; exit 0; }
  P=$(cat $D/pid); rm -f $D/pid
  # the first INT lets the tail ring out, a second one quits at once
  kill -INT "$P"
  [ "$1" = kill ] && { usleep 100000; kill -INT "$P" 2>/dev/null; }
  exit 0
  ;;
fade)   # no more notes, but ring on, beside a new one: endfade quits it
  alive || { rm -f $D/pid; exit 0; }
  # its lanes are muted by command (rustel.scd). It keeps its text and its ctl; the new one
  # gets others. A stopped one would end too soon: when its first output is silent, or after 8 s
  mv $D/pid $D/pid.old; L=$(cat $D/link 2>/dev/null)
  [ -n "$L" ] && cp $D/score.strudel $L.tmp && mv -f $L.tmp $L && echo $L > $D/link.old
  rm -f $D/ctl; mkfifo $D/ctl ;;
endfade)
  [ -f $D/pid.old ] || exit 0
  P=$(cat $D/pid.old); rm -f $D/pid.old
  # two at once count as one, and it would ring on
  i=0; while kill -INT "$P" 2>/dev/null && [ $i -lt 5 ]; do usleep 150000; i=$((i+1)); done
  L=$(cat $D/link.old 2>/dev/null); rm -f "$L" $D/link.old; exit 0 ;;
inputs) N=$(inputs); echo "${N:-0}" ;;   # for rustel.scd
stale) alive && [ "$(cat $OWN/.changed 2>/dev/null)" != "$(cat $D/seen 2>/dev/null)" ] ;;
status) if alive; then echo "rustel running"; else echo "rustel stopped"; fi ;;
*) sed -n 2,12p "$0"; exit 1 ;;
esac
