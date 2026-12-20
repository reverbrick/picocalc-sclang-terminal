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
tools/backup-scores.sh   copy the scores, their history and the recordings from the Brick
tools/push-samples.sh    copy your own sample banks to the Brick and rescan
tools/install-dirt-samples.sh  put Tidal's Dirt-Samples on the Brick's card
tools/push-packs.sh      put drum machines and instruments for gen on the Brick's card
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

Your scores and pieces exist only on the Brick's SD card. Copy them to a computer now
and then:

```
tools/backup-scores.sh        # to ~/picoterm-backup
```

It takes the scores and pieces, their versions, BrickCollider's sets and its recordings,
and checks each copy. The folder is a local git repository; nothing in it is ever
deleted.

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
help                         the main commands; help gen, keys, mix, mini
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

### Pieces

A piece is one text file, `/mnt/SDCARD/picoterm/pieces/<name>.txt`: mini
lines, with blank lines between paragraphs. A paragraph that starts with
`scene NAME` is a scene. `//` lines are comments. See
[examples/demo.txt](examples/demo.txt).

**Open a piece** from BrickCollider's PROGRAMS → PATCHES list (pieces come
after the patches; A opens one), or type `open NAME` on the calc (a score doesn't need its `.strudel`). A new name
makes a new piece. The calc switches to its piece view: the piece fills the
screen, with the last output lines and a command line below it.

| Key (piece view) | Does |
|---|---|
| F1 | fire the line under the cursor |
| F2 | fire its paragraph (a `scene` paragraph replaces what plays) |
| F5 | fire the whole piece: every line plays, tracks not in it stop |
| Enter, arrows, PgUp/PgDn | edit and move, as a text editor |
| Shift+F1 or Ctrl+S | save the piece to the Brick (`*` in the status bar = unsaved) |
| Esc | to the command line below the piece, and back (next paragraph) |
| F3, F4 | stop-all, hush |

**The command line.** Esc goes from the piece or score to the line at the bottom of the
screen: type any command or SuperCollider code there and Enter runs it, while the score
stays open above. Up and Down bring back earlier commands, PgUp and PgDn scroll the
output. The F keys, the mutes and Ctrl+S work from there too. Esc, or Tab for the next
number, goes back to the score, where you left it. `close` closes the score and gives
the whole screen to the shell. `close`, `open` and `gen` ask once if it has unsaved changes.

Every combination is listed under [All key combinations](#all-key-combinations).

The screen is amber, like an old monochrome monitor: scenes are brighter,
comments and muted (`_`) lines darker, and errors inverse. For colours, set
`AMBER = 0` at the top of `calc/picoterm.bas` and upload it.

Ideas from Strudel, rustel and Tidal:

```
_d2 hh*8                     _ keeps a line but mutes it (Strudel's _$:)
mute d2 | unmute d2          Tidal-style, at the next cycle
solo bass | unsolo
scene groove                 play a scene of the open piece
keep fill                    add what plays now as a new scene at the end
                             (into the calc's view if the piece is open there)
song intro:4 groove:8 loop   scenes for N cycles each; `song` stops it
scenes | pieces              list the scenes of the piece | list the pieces
edit d1                      (outside the piece view) put a track's line on the input
```

- Firing a scene or the whole piece is all-or-nothing: if a line doesn't
  parse, nothing changes and what plays keeps playing (Strudel and rustel do
  the same).
- Changes land at the next cycle; stops line up with starts.
- Every change is logged to `pieces/<name>.log` with the time and cycle
  (rustel records sessions the same way).
- Pieces are plain text: write them on a computer and copy them with
  `adb push mypiece.txt /mnt/SDCARD/picoterm/pieces/`.
- F4 is `hush`.

### Numbers with the arrows

**Tab** selects the next number (after the last one it starts again from the
top), in pieces, in scores and on the input line:

| Key (number selected) | Does |
|---|---|
| Left, Right | one step down or up |
| Down, Up | a big step down or up |
| Ctrl+arrows | ten of those steps (patched keyboard firmware) |
| Tab | next number |
| a digit | type a new number over it |
| Esc, Enter | done (on the one-line input, Enter also sends) |

- Whole numbers step by 1 and 4, by 1 and 50 from 100, and by 10 and 500 from
  1000. Decimals step by 0.01 and 0.1, or finer if written with more digits.
- Numbers stop at 0, or at 1 after `*` and `/`. Only one written with a minus
  goes below 0.
- Note names (`c4`) and track names (`d1`) are skipped.
- While a score plays, changes are sent to rustel as you make them. In a piece
  of mini lines, F1 fires the changed line.

### Strudel scores (rustel)

With [rustel](https://github.com/tzfm/rustel) installed on the Brick at
`/mnt/SDCARD/rustel/rustel`, the piece view also edits and plays
[Strudel](https://strudel.cc) scores. Type `open NAME.strudel`: a new name makes
a new score, and `open first.strudel` opens the example. The same file plays on a
computer with rustel.

| Key (score open) | Does |
|---|---|
| F5 (also F1, F2) | play the whole score; while it plays, update it |
| Shift+F1 or Ctrl+S | save it to `/mnt/SDCARD/picoterm/pieces/NAME.strudel` |
| Shift+F5 or Ctrl+U | mute the lane around the cursor (`$:`, `bass:`), or unmute it |
| Ctrl+O | solo the lane, or take the solo off |
| Shift+F2, F3, F4 or Ctrl+G, Ctrl+L, Ctrl+B | generate: a new score, one like this, the one before (below) |
| F4 hush | stop, letting the tail ring out |
| F3 stop | stop now |

More, such as muting lanes by number, is listed under
[All key combinations](#all-key-combinations).

- The parts of the score that sound light up, as in rustel Studio. When you
  change the text the lights stop until you play it again.
- Functions, strings, numbers, lane names and comments each have their own shade.
- Playing doesn't save. A score with an error leaves the last good one playing,
  and the error shows in inverse below the score.
- `samples("local:")` gives the score the banks in `/mnt/SDCARD/picoterm/samples`.
  A score that names a bank from `/mnt/SDCARD/picoterm/own` gets that folder instead (your
  own recordings; one folder can hold at most 2047 files). One score can't use both, and
  changing between the two starts rustel again.
  F5 or a scene key on another score, when one of the two has own recordings: the old one
  gets no more notes and fades in 4 s (`fadeSecs` in rustel.scd), the new one starts at bar 0
  in a second player. Between ordinary scores nothing changes.
- The calc holds 120 lines of 116 plain ASCII characters. A bigger score isn't
  opened, because saving it would cut it short.
- Mute and solo are Strudel's own marks, written into the score: `_bass:` is
  muted, and while any lane is marked `Sbass:` only such lanes play. While a
  score plays, lanes start and stop on the next bar (the one after, if it is less
  than 0.7 s away). Ctrl+1 to 9 work at once.
- **Scenes.** Four sets of lanes, A to D, for switching on the bar. They are kept
  in the score as comments, `// scene A: 1 2 5`, with the lanes counted from the top:
  if you add or remove a lane, store them again.
- **Blends.** With the line `// blend: 1 2` in the score, lanes 1 and 2 fade into each
  other for a bar when a scene changes, and the rest still switches on the beat. For lanes
  with a note on every bar. `// cut: 1 3` makes the change short whenever lane 1 or 3 comes
  in, for sets with a kick. `// echo: 2 4` throws the old lane into an echo when lane 2 or
  4 comes in, for sets without one. Both only count for lanes that are in `blend`.
- **Phrases.** With the line `// phrase: 4` in the score, a scene key waits until the 4
  bars that play are over, and the new scene starts at its first bar. The same key once
  more: on the next bar. The key of the scene that still plays: it stays. `// phrase: 7 7 2 7`
  gives scenes A to D their own length.
- **Songs.** With the line `// song: A16 B32 C8 B32` in the score, F5 plays scene A
  for 16 bars, then B for 32, and so on, and stops after the last one. `loop` at the
  end repeats it. The calc shows each scene as it starts; the marks in the text don't
  change. A mute or solo during a song changes only the lanes whose mark changed, and
  they follow the song again when you take it back. A scene key takes over: the order
  ends, and F5 starts the song again from its first bar. F5 while the song plays sends
  your changes and the song goes on; for a new start, F4 and then F5.
- **Moving sliders.** `// move bed lpf: 500 3000 64` takes the slider `bed lpf` (the
  name on the Brick's SCORE page) from 500 to 3000 in 64 bars, from the first bar on;
  `// move bed lpf: 500 3000 64 at 16` from bar 16 on, and `// move bed lpf: 500 3000 B`
  over each scene B of the song. Filters move evenly in octaves, everything else in a
  straight line. The number in the text stays as it is. Turn the knob on the Brick and
  it's yours until the score is stopped. It works without a song, too.
- **Nothing you played is lost.** `recent` lists the scores played last, `recent dub` those
  whose names start so; `*` marks the ones never saved. `open NAME` opens them too, and
  Ctrl+S makes them files. The Brick keeps 500 scores.
- **Tempo.** A score from `gen` has a line `// tempo 84 (made for 78 to 92)`. F5 sets that
  tempo, unless mini tracks are playing. `tempo 88` puts the new number in the line, so
  Ctrl+S keeps it. `gen` stays at the tempo you have if it suits the style. A score with
  `setcps(...)` keeps its tempo there.
- **Versions.** The Brick keeps a copy each time you play or save a score, in
  `/mnt/SDCARD/picoterm/history/NAME` (the last 50; changes made while it plays
  count as one). Going back or forward keeps what is on the screen too, and if the
  score is playing, the other version takes over. Ctrl+S makes it the saved one.
- **A new lane.** In a score from `gen`, Ctrl+D replaces the lane around the cursor
  by a new one that fits the others as they are now. Its sliders and its mute stay.
  The kick and the snare keep their steps and get another sound.
- **Throw and fill.** Ctrl+T sends the group of the lane around the cursor (kick, bass,
  synth or percussion) into the delay until the end of the bar. Ctrl+F plays a fill in the
  last half of the bar: without kick and bass, the last beat repeated, or both; the next bar
  starts as always. Also `throw bass`, `fill drop`, `fill repeat`. Both need `bc_score`.
- **Keep some lanes, change the rest.** Ctrl+X writes new lanes for all but those in the line
  `// keep: kick bass`, and Ctrl+A puts the lane around the cursor into that line or takes
  it out. Without the line, kick and bass are kept. Ctrl+P brings the old lanes back.
- **Parts on the Brick.** With a score open, SELECT on the Brick shows its PARTS: the parts of
  the song with the one that plays and how many bars are left, and in the last row scenes A
  to D. A (or `part 3` on the calc) goes to a part from the next bar on, L1 and R1 to the
  one before or after. Knobs turned for a scene: START twice on it writes them into the
  score as its `// mix D:` line. X goes on to PATCHES and the mixer's own SETS.
- **Sliders on the Brick.** Each `slider(value, min, max, step)` of the playing
  score, such as `.lpf(slider(800, 100, 4000, 10))`, gets a cell on
  BrickCollider's SCORE page, named after its lane and what it controls (a `$:`
  lane takes its name from a comment above it, such as `// kick: four to the floor`).
  A move
  on the Brick also changes the number in the text on the calc, so Ctrl+S keeps
  it. It stays out of the text if you have since changed that number yourself.
- **Four groups on the Brick.** Rustel has four stereo outputs, and each lane plays
  into the one of its group: kick, bass, synth or percussion. The name decides: the
  label, for `$:` the name in the comment above it, else the sound (`bd`, `hh`, ...).
  Whatever isn't recognised is a synth. BrickCollider's mixer `bc_score`, which loads
  when a score is opened, has per group a level, filter, drive and effects send, and
  makes the kick duck the others. Lanes on the same `.orbit()` share their effects and
  so also the group, the first lane's. In a score without any orbits, rustel gets one
  added per group; the text on the calc doesn't change. It needs a BrickCollider with
  `bc_score` and eight inputs, and rustel with the `orbit_output` patch. Without them
  the score sounds the same, unmixed.
- **The mixer is part of the score.** With lines like these a score sets BrickCollider's
  `bc_score` itself:

  ```
  // mix: synth_fx .4 synth_duck .15 delay_time d8th
  // mix D: synth_fx .7 reverb .5
  // move synth_filt: -.45 0 D
  // mix: mod1_dest synth_filt mod1_shape drift mod1_rate .06 mod1_depth -.12
  ```

  `mix` is set when the score starts, `mix D` is what differs while scene D plays (in a
  song, or after its scene key), and `move` turns a knob over bars or over each scene D;
  after that it goes back to where `mix` has it. Names and values are the ones on the
  Brick's screen, so a filter goes from -1 (low-pass) over 0 (off) to 1 (high-pass).
  `mod1` to `mod4` are the LFOs of the MOD page. A knob you turn yourself is yours until
  the score starts again. A start puts everything that the score doesn't name on its
  default; a score without such lines leaves the mixer alone.
- **Tempo and bar are shared** with the mini tracks. `tempo 130` changes the
  playing score, and a `setcps(...)` in the score sets the tempo of the mini
  tracks each time it's played. If mini tracks are playing, a new score stays
  silent until their next bar. On a recording, a score and a mini track stayed
  within 6 ms of each other for 2 minutes. If the score was started first, a
  mini track can be up to 20 ms off for the first 10 seconds.
- Rustel's sound goes through BrickCollider's LEVEL, limiter and recorder. With
  an older BrickCollider, whose scsynth has no inputs, it goes straight to the
  output.
- BrickCollider's PATCHES list shows scores too; A opens one on the calc.
- Building rustel for the Brick (JACK output and a light reverb) is described in
  the sc-adat-appliance repo, `docs/audio/rustel-brick.md`.

### Generated scores

`gen` writes a new Strudel score and opens it on the calc. Press F5 to play it. If
a score is already playing, the new one takes over by itself.

```
gen                          a new score in any style
gen silk                     styles: silk, broken, half, haze
gen dub                      made for the Brick's mixer: dub, acid, wonk, steps,
                             garage (or `gen 2step`), techno, triphop
gen song dub                 a whole track: intro, build, drop, break, drop, end
gen same                     a new one in the same style        (Shift+F2)
gen like                     a variation: same kick, key and bass notes,
                             other chords, pulse and small sounds (Shift+F3)
gen back                     the one before                     (Shift+F4)
gen silk 4821b               this score again: its first line has style and seed
```

- It isn't a file until you save it with Ctrl+S. If you have changed it, the keys
  ask to be pressed twice.
- The parts are placed on a grid of 16 steps so that they leave room for each
  other, and the mix needs little or no ducking:
  1. The kick is tuned to the key.
  2. The bass never starts on a kick and ends before the next one. They are an
     octave apart, so only one of them has the sub.
  3. The pulse is softest on the kick and fades into the next one.
  4. Small sounds only take steps with no kick or snare on them, and in all styles
     but silk no bass either.
  5. Everything but kick and bass is high-passed.
- **Sounds.** Each score has one drum machine (909, 808, LinnDrum, SP-12 and 10 more) and
  one family of small sounds (wood, metal, glass, mouth or glitch). Chords, arpeggios,
  pulses, pads and voices come from a synth or from an instrument, such as an electric
  piano, an organ or a kalimba. All are set to the same level. Ctrl+D on a lane tries
  another sound too. The drum machines and instruments are two of rustel's packs, which
  `tools/push-packs.sh` puts on the card (350 MB); without them gen uses Dirt-Samples
  and synths only. A number from before this version has the same notes, other sounds.
- `dub`, `acid`, `wonk`, `steps`, `garage`, `techno` and `triphop` leave delay and reverb to the Brick and bring
  `// mix` lines with sends, a little ducking and a slow LFO:
  - `dub`: a short chord into a long delay, deep bass between the kicks.
  - `acid`: a line with its cutoff, resonance and envelope on sliders; the kick has the
    sub.
  - `wonk`: broken kick, an FM bass, an arpeggio against the beat and a vowel choir.
  - `steps`: half-time, long sub, and a break cut in 8 without its lows (needs
    Dirt-Samples).
  - `garage` (`gen 2step`): 2-step. No kick on the second beat, swung 16ths, an organ off
    the beat, a warm moving bass and a cut-up vowel voice. The line `const swing = .2` sets
    the swing of all lanes: 0 is straight, .33 is triplets. Tab to it and use the arrows.
  - `techno`: a distorted kick and a rumbling bass between the beats, a distorted chord into
    a dub delay close to its own feedback, and a sequence of 3 to 7 notes against the 16
    steps. Turn DELAY_FB, DELAY_DRIVE and the `fm` of the sequence.
  - `triphop`: 78 to 92. A break slowed down to the
    tempo, a worn snare, a sub, electric piano or strings, a lead of two short calls that
    the tape echo answers, and the crackle of a record.
  - `delay_drive`, `delay_wow` and `glue` need BrickCollider's bc_score with these controls:
    tape saturation in the feedback of the delay, the wobble of the tape, and compression
    with soft saturation on the whole mix.
- **Your taste.** Ctrl+Y on a score: you like it, Ctrl+V: you don't. `gen` then looks at five
  new scores and takes the one with more of the sounds and rhythms you liked, and every
  fifth time just any. A number still gives the same score. The file is
  `/mnt/SDCARD/picoterm/taste.txt`; delete it to start again.
- `gen song` works with every style. It adds four scenes, their order (about 4 to 6
  minutes) and moves. There are 15 orders: long builds for silk, dub, acid and techno,
  short parts for half, haze and triphop. What the intro, the build and the break leave out
  differs too, and so do the moves, such as the main filter that opens in the build. Scene keys take over at
  any time.
- Around seven sliders (filters and levels) are on BrickCollider's SCORE page, for a slow
  build.
- Note lengths are made for the tempo in the second line, which also says what suits the
  style. After a change of tempo, `gen` and the style and seed write the same score with
  fitting lengths.
- It is picoterm's own generator (`brick/gen.scd`); the idea comes from the
  generator in rustel's Studio. `examples/silk.strudel` is a hand-made score of the
  same kind.

### Showcase tracks

Three tracks in `examples/`, each a song of 4 to 5 minutes that uses scenes, moves, sends,
ducking and the LFOs. F5 plays them through; every lane has its knobs on the SCORE page.

| Score | |
|---|---|
| `tides` | 115 BPM, F minor. Straight kick, a bass in its gaps, a vowel voice; the break swims in the delay |
| `undertow` | 118 BPM, E minor. Dub techno: one chord, and the delay's feedback rises through the break |
| `gravel` | 126 BPM, G minor. Broken kick, a talking bass, rave stabs and a cut-up break (needs Dirt-Samples) |

### Samples

Drum tracks also play samples, Tidal/SuperDirt style: each folder in
`/mnt/SDCARD/picoterm/samples/` is a bank, and `bank:n` plays its n-th file
in name order (wrapping). A bank wins over a synth sound with the same name.

Tidal's own library, [Dirt-Samples](https://github.com/tidalcycles/Dirt-Samples)
(218 banks, 226 MB), goes on the card with one command. It's fetched at a
pinned commit and never stored in this repo:

```sh
tools/install-dirt-samples.sh            # about 40 s over adb
tools/push-samples.sh ~/samples          # your own banks: every folder inside
tools/push-samples.sh ~/samples/mykit    # or just one bank
```

```
d1 bd*2 [~ bd] sn:3 ~
d2 hh*8 # amp 0.3
d3 808 ~ 808:3 [808:5 808:5]
d4 breaks125 # speed 0.5 begin 0.25
banks 80                     list banks starting with "80" (with file counts)
sounds                       synths, loaded banks, how many are on the card
samples                      rescan the card after copying, unload all
```

- With Dirt-Samples installed, `bd sd hh cp lt mt ht cb` are its banks;
  `oh` and `rim` stay synths. Tidal names such as `sn`, `arpy`, `808`,
  `jvbass`, `breaks125` work as in Tidal.
- Banks load lazily: only the folder list is read at start, and a bank loads
  into the Brick's scsynth when a track first uses it, ready by the next cycle.
  At most 80 MB of files / 400 files are loaded at once. To make room, banks
  that no playing track uses are unloaded first.
- Formats: WAV, AIFF, FLAC; mono or stereo; any sample rate.
- Buffers come from picoterm's range (512–1023), keeping 900 free for
  BrickCollider's recorder.
- Measured on the Brick with three sample tracks (5 banks, 97 files) next to
  `bc_perf`: scsynth about 30%, 0 xruns.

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
- `s.boot` can't boot a remote server. It only prints a message.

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
| F4 | `hush`: stop all mini tracks and the song |
| F5 | Clear the output pane |
| Up / Down | Move between lines; at the top or bottom, step through history |
| Left / Right, Home / End | Move the cursor |
| Backspace / Del | Delete (joins lines at the edges) |
| Tab | Two spaces |
| PgUp / PgDn | Scroll back through the output (last 200 lines) |
| Esc | Clear the input |
| Ctrl+C | Quit picoterm and go back to the MMBasic prompt |

The input line also has the word and line jumps below, and Ctrl+Enter sends.

### All key combinations

Keys marked ¹ need the patched keyboard firmware 1.F (see below).

| Key | Where | Does |
|---|---|---|
| Ctrl+Enter ¹ | piece, score | play all, like F5 |
| Ctrl+Enter ¹ | input line | send the whole input, like F2 |
| Shift+F1, Ctrl+S | piece, score | save |
| Shift+F2, Ctrl+G | score | generate a new score in the same style |
| Shift+F3, Ctrl+L | score | generate a variation of this one |
| Shift+F4, Ctrl+B | score | back to the generated score before |
| Shift+F5, Ctrl+U | score | mute or unmute the lane around the cursor |
| Ctrl+O | score | solo that lane, or take the solo off |
| Alt+1 to 9 ¹ | score | mute or unmute lane 1 to 9, counted from the top |
| Alt+Shift+1 to 9 ¹ | score | solo lane 1 to 9, or take the solo off |
| Ctrl+1 to 9 ¹ | score | the same as Alt+1 to 9, without waiting for the bar |
| Esc | piece, score | to the command line, and back |
| Ctrl+Q, W, E, R | score | play scene A, B, C, D |
| Ctrl+K, then one of those | score | store which lanes play now as that scene |
| Ctrl+D | score from `gen` | write the lane around the cursor anew |
| Ctrl+A | score | keep the lane around the cursor, or don't |
| Ctrl+X | score from `gen` | new lanes for all that aren't kept |
| Ctrl+Y, Ctrl+V | score | I like it, I don't |
| Ctrl+T | score | throw the lane's group into the delay |
| Ctrl+F | score | a fill up to the next bar |
| Ctrl+P, Ctrl+N | score | the version played before, or after, this one |
| Ctrl+Z | everywhere | undo (up to 30 steps) |
| Ctrl+Up, Ctrl+Down ¹ | score | to the lane above or below |
| Ctrl+Up, Ctrl+Down ¹ | other pieces | to the paragraph above or below |
| Ctrl+Left, Ctrl+Right ¹ | everywhere | to the previous or next word |
| Shift+Left, Shift+Right ¹ | everywhere | to the start or end of the line |
| Shift+Tab, Shift+Del | everywhere | the same (Home, End) |
| Shift+Up, Shift+Down | everywhere | PgUp, PgDn |
| Ctrl+Left, Ctrl+Right ¹ | number selected | ten steps down or up |
| Ctrl+Down, Ctrl+Up ¹ | number selected | ten big steps down or up |
| Ctrl+C | everywhere | quit picoterm |

The keyboard itself handles these, in any program:

| Key | Does |
|---|---|
| Alt+, and Alt+. | screen darker, brighter |
| Alt+Space | next brightness of the keyboard light |
| Alt+B | battery level: the LED blinks once (under 33%), twice (under 66%) or three times |

Ctrl+1 to 9 take effect after about 0.1 s. A solo of a lane that is muted, a lane that
was already muted when you played the score, and any of these while a song plays take 0.2
to 0.3 s, because the whole score is sent again. Undo can't be undone; Ctrl+P may still have the text.

### Keyboard firmware

The keys marked ¹ come from a patched version (1.F) of the PicoCalc's keyboard
firmware. The official firmware doesn't send them. [keyboard/](keyboard/README.md)
says what was changed; the patch itself isn't in this repo.
Everything else works with both.

With the official firmware (checked in the 1.7 source), hold Ctrl for a third of
a second before the other key. It reports a key as held only after 0.3 s, and
MMBasic counts Ctrl from then, so a quick Ctrl+S types an `s`. The Shift+F keys
have no such delay.

## Screen

The status bar shows the calc's battery on the right: `+` while it charges, `LOW`
from 15% down, and `no host` if the Brick or PC doesn't answer. It's read once a
minute, when no key was pressed for 5 seconds.

40 × 26 characters (8 × 12 font, 320 × 320). Row 0 is the status bar (mode,
scrollback, host state). Rows 1–18 are output, row 19 shows key hints, and
rows 20–25 are the input. Scrolling by copying the screen takes about 700 ms
on this panel, so the output pane repaints only rows that changed, and only
once incoming text pauses (or every 500 ms). One text row takes about 10 ms.

## Licence

GPL-3.0-or-later (see [LICENSE](LICENSE)), the same family as SuperCollider
and the Pmini quark this builds on. Pmini isn't included here; `tools/install-brick.sh`
fetches it from its own repository.
