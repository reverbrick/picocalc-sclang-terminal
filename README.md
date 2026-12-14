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
brick/picoterm.sh        Brick: start / stop / status / upload / eval / log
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

Install once, from a machine with adb:

```sh
adb shell mkdir -p /mnt/SDCARD/picoterm
adb push brick/picoterm.scd brick/picoterm.sh calc/picoterm.bas /mnt/SDCARD/picoterm/
adb shell chmod +x /mnt/SDCARD/picoterm/picoterm.sh
```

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
