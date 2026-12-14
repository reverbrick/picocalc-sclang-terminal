# picocalc-sclang-terminal

A SuperCollider (`sclang`) terminal for the ClockworkPi PicoCalc. It's an
MMBasic program that runs on the PicoCalc's stock PicoMite firmware, so the
PicoCalc needs no new firmware. You type code on the PicoCalc, the code goes
over the mainboard USB-C to a host that feeds `sclang`, and `sclang`'s output
comes back to the PicoCalc's screen.

Part of the plan in `sc-adat-appliance/docs/roadmap/picocalc-sclang-terminal.md`:
Phase 1 (the terminal), Phase 2 (the development bridge on a Linux host) and
Phase 3 (the PicoCalc plugged into the Brick, with no other computer).

## Layout

```
calc/picoterm.bas        the PicoCalc program (PicoMite MMBasic 6.x)
brick/picoterm.scd       Brick: server setup + serial bridge, inside sclang
brick/mini.scd           Brick: one-line track grammar (Tidal mini-notation) + sound kit
brick/picoterm.sh        Brick: start / stop / status / upload / eval / log
tools/install-brick.sh   push everything to the Brick over adb, with Pmini
tools/push-samples.sh    copy sample banks to the Brick and reload them
host/picoterm_host.py    Linux host: bridge, test host, uploader; reference protocol implementation
PROTOCOL.md              the serial protocol
```

## Requirements

- PicoCalc with PicoMite MMBasic 6.x (tested: V6.00.02 RC23, RP2040,
  `OPTION PLATFORM PicoCalc`).
- A **data** USB-C cable to the PicoCalc's mainboard port. Charge-only cables
  don't work. The PicoCalc shows up as a CH340 (`/dev/ttyUSB0`). The Pico's own
  micro-USB isn't used: MMBasic doesn't put the console on it on this
  platform.
- On the host: Python 3 (standard library only), and access to the serial port
  (group `dialout`).

## Run on the Brick (PicoCalc plugged into the Brick)

The Brick has two USB ports. The PicoCalc's USB-C goes in one (it shows up as
`/dev/ttyUSB0`; the Brick's kernel has the CH341 driver), and adb can stay on
the other. BrickCollider has to be running (Tools → BrickCollider).

Install or update, from a machine with adb and git:

```sh
tools/install-brick.sh        # pushes to /mnt/SDCARD/picoterm/ and restarts picoterm
```

It also fetches the [Pmini](https://github.com/j0py/Pmini) quark (Tidal
mini-notation for SuperCollider, by j0py, GPL) at a pinned, reviewed commit and
puts it in `/mnt/SDCARD/picoterm/Extensions/`. picoterm's sclang adds that
folder with its own `-l` config, so BrickCollider's sclang isn't affected. Pmini
isn't part of this repo.

BrickCollider's Tools launcher starts picoterm by itself when
`/mnt/SDCARD/picoterm/picoterm.sh` exists (BrickCollider PR #2).

Then on the Brick (`adb shell`):

```sh
/mnt/SDCARD/picoterm/picoterm.sh start     # sclang daemon + bridge
/mnt/SDCARD/picoterm/picoterm.sh status
/mnt/SDCARD/picoterm/picoterm.sh log 30    # sclang's output
/mnt/SDCARD/picoterm/picoterm.sh stop
```

- The bridge runs **inside sclang** (`picoterm.scd`), so it needs nothing beyond
  BrickCollider's bundled sclang: no Python, no `stty`. It uses sclang's
  `SerialPort`, evaluates blocks the way sclang's terminal does
  (`interpretPrintCmdLine`, on AppClock), and forwards sclang's output by
  following its own log, `/tmp/picoterm/sclang.log`.
- Stop-all (F3) empties every TempoClock's queue, permanent clocks included,
  so it also stops the bridge's routine. The bridge restarts it right after
  each stop-all, from a CmdPeriod hook that schedules on SystemClock. It
  reopens the port every 2 s if the PicoCalc is unplugged.
- Every code block received is appended to `/tmp/picoterm/frames.log` on the
  Brick, for debugging lost input.
- It's started with `start-stop-daemon`, so it keeps running when adb is
  unplugged.

**Updating the PicoCalc program from the Brick:**

```sh
adb push calc/picoterm.bas /mnt/SDCARD/picoterm/
adb shell /mnt/SDCARD/picoterm/picoterm.sh upload /mnt/SDCARD/picoterm/picoterm.bas
```

The steps are the same as `--upload` below (Ctrl+C, `AUTOSAVE`, list back and
compare, `RUN`), done by the bridge itself. It pauses while uploading and
reconnects when picoterm's heartbeat comes back.

## Live coding with one-line tracks (mini)

Typing SuperCollider on the PicoCalc is slow, so picoterm adds a short
grammar in the style of Tidal/Strudel. Each line is one track, written in
[mini-notation](https://tidalcycles.org/docs/reference/mini_notation/) and
parsed by Pmini. Any line that isn't a mini line is plain SuperCollider, as
before.

```
tempo 120                    BPM; one cycle = one bar = 4 beats
d1 bd ~ sd ~                 drum track d1..d9: sound names
d2 hh*8 # amp 0.2            options after #
d3 ~ cp ~ [cp cp]
bass 0 ~ 3 <5 7>             melodic track named after its sound: scale degrees
lead2 0 2 4 [7 9] # oct 6    a second lead
scale minor | root 2         for all melodic tracks
stop d2 | play d2 | hush     stop / restart / stop all tracks
tracks | sounds              list them
set cutoff 0.4               /n_set on BrickCollider's patch (group 1), raw value
```

- Changes land at the next cycle. Up-arrow history is the quickest way to edit.
- Sounds (synths, no samples): drums `bd sd hh oh cp rim lt mt ht cb`, where
  `bd:1`, `bd:2`, ... are variations; notes `bass lead pad pluck bell`.
- Options: `amp`, `oct`, `cut` (filter Hz), `res`, `rel`, `pan`, `legato`;
  for samples also `speed` (negative plays backwards), `begin`, `end` (0–1).
- Mini-notation: `~` rest, `[a b]` group, `a*2` faster, `<a b>` alternate,
  `[a,b]` together, `a?` sometimes, `bd(3,8)` euclid, `a!2` repeat, `a _` hold.
  Pmini is lenient: a typo may give an odd rhythm instead of an error.
- F3 (stop-all) stops the tracks too. `play NAME` restarts one.

### Samples

Drum tracks also play samples, Tidal/SuperDirt style: each folder in
`/mnt/SDCARD/picoterm/samples/` is a bank, and `bank:n` plays its n-th file
in name order (wrapping). A bank wins over a synth sound with the same name.

```sh
tools/push-samples.sh ~/samples          # every bank folder inside ~/samples
tools/push-samples.sh ~/samples/808      # just the 808 bank
```

```
d1 808 ~ 808:3 [808:5 808:5]
d2 break:2 # speed 0.5 begin 0.25
samples                      rescan after copying files by other means
sounds                       lists synths and banks with their file counts
```

- Formats: WAV, AIFF, FLAC; mono or stereo; any sample rate.
- Samples load into the Brick's scsynth as buffers from picoterm's range
  (512–1023), keeping 900 free for BrickCollider's recorder. Loading stops at
  150 MB of files or 400 files, and the rest is skipped with a message.
  16-bit files take about twice their size in memory.
- Measured with a 16th-note sample track next to `bc_perf`: 0 xruns in 30 s,
  and scsynth's load unchanged at about 25%. One xrun was seen once, while a
  track was being started.
- How it works: `mini.scd` sets sclang's interpreter `preProcessor`. A block
  made only of mini lines becomes a call to `~ptmRun`. Each track is a `Pdef`
  (`pt_d1`, `pt_bass`, ...) on its own TempoClock with one-cycle quant.
- Load measured on the Brick with three tracks (drums, a chord layer and a
  bass) running next to `bc_perf`: scsynth about 25% (from 19.5%), 0 xruns.

## Run with a Linux host in between (development bridge)

The PicoCalc's USB-C goes to the Debian host (`lab`). The Brick is on adb over
USB with BrickCollider running (Tools → BrickCollider). Then:

```sh
python3 host/picoterm_host.py --brick --upload calc/picoterm.bas   # load, check, RUN, bridge
python3 host/picoterm_host.py --brick                              # bridge only (picoterm already running)
python3 host/picoterm_host.py --brick-stop                         # stop the Brick-side sclang
```

- sclang runs **on the Brick** (BrickCollider's bundled headless sclang 3.11.2) as
  a daemon reading `/tmp/picoterm/in`, with its log at
  `/tmp/picoterm/sclang.log`. The bridge appends each block to the input file
  and tails the log back over adb. The Brick's adb has no shell protocol v2 and
  the Brick has no `stty`, so piping through `adb shell` isn't possible. The
  daemon outlives the bridge, so sclang's state survives a bridge restart.
- `s` is a remote `Server` for BrickCollider's scsynth (127.0.0.1:57110).
  sclang logs in as client 1, so it has its own node IDs and its own default
  group (67108865) at the head of the root group. Synths run **before
  `bc_master`**, so they pass through BrickCollider's limiter and LEVEL.
- **Stop-all is made safe.** Stock `CmdPeriod` would free every node on the
  server (127.0.0.1 counts as a local server), including BrickCollider's patch
  and `bc_master`. The bridge sets `CmdPeriod.freeServers = false` and makes
  stop-all (F3, `CmdPeriod.run`) empty only sclang's own default group.
  Don't use `s.freeAll` or free group 0 or 1 by hand.
- Blocks are evaluated with 0x0C, so results are printed (`-> ...`).
- `s.boot` (F4) can't boot a remote server. It only prints a message.

Other hosts: `--exec "sclang -u 57130"` runs any local sclang command,
`--echo` answers without SuperCollider, and with no option, lines you type are
sent to the PicoCalc.

## Updating the PicoCalc program

`--upload FILE` (with or without `--brick`) sends Ctrl+C (picoterm quits;
any other program stops), waits for the `>` prompt, loads the file with
`AUTOSAVE`, **lists it back and compares it** with the file (ignoring case and
whitespace), and runs it only if they match. Keys pressed on the PicoCalc
during an upload end up inside the program, so don't type while it runs
(about 10 s). If the check fails, just upload again. Lines are paced 30 ms
apart. At 10 ms the PicoCalc drops lines.

To keep picoterm across power-off: `SAVE "picoterm.bas"` on the PicoCalc's
flash drive, and optionally `OPTION AUTORUN ON` to start it at power-on.

## Keys

| Key | Action |
|---|---|
| Enter | Line mode: send the line. Block mode: new line, keeping the indentation |
| F1 | Switch between line mode and block mode |
| F2 | Send the whole input (any mode) |
| F3 | Stop all sound (`CmdPeriod.run;`) |
| F4 | Boot the server (`s.boot;`) |
| F5 | Clear the output pane |
| Up / Down | Move between lines; at the top or bottom, step through history |
| Left / Right, Home / End | Move the cursor |
| Backspace / Del | Delete (joins lines at the edges) |
| Tab | Two spaces |
| PgUp / PgDn | Scroll back through the output (last 200 lines) |
| Esc | Clear the input |
| Ctrl+C | Quit picoterm and go back to the MMBasic prompt |

Ctrl+Enter can't be the send key: the PicoCalc keyboard sends it as a plain
Enter (13).

## Screen

40 × 26 characters (8 × 12 font, 320 × 320). Row 0 is the status bar (mode,
scrollback, host state). Rows 1–18 are output, row 19 shows key hints, and
rows 20–25 are the input. Scrolling by copying the screen takes about 700 ms
on this panel, so the output pane repaints only rows that changed, and only
once incoming text pauses (or every 500 ms). One text row takes about 10 ms.

## Licence

GPL-3.0-or-later (see [LICENSE](LICENSE)), the same family as SuperCollider
and the Pmini quark this builds on. Pmini isn't included here; `tools/install-brick.sh`
fetches it from its own repository.
