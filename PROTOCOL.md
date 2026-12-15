# picoterm serial protocol, version 1

One link, 115200 baud 8N1: the PicoCalc's **mainboard USB-C**, which goes
through a CH340 (`1a86:7523`, `/dev/ttyUSB*` on Linux) to the Pico's UART0 on
GP0/GP1.

On PicoMite MMBasic with `OPTION PLATFORM PicoCalc`, that UART is also the
MMBasic console, and the platform keeps it there
(`OPTION SERIAL CONSOLE DISABLE` is accepted but has no effect). So the same
bytes reach either the picoterm program or, when it isn't running, the MMBasic
prompt. The rules below keep the two apart.

## Frames

Every message is a frame: `RS` (0x1E), one type letter, a payload, then `US`
(0x1F). The calc's keyboard can't produce RS or US.

### Calc to host

| Frame | Meaning |
|---|---|
| `RS H picoterm <ver> mm<MMBasic> kb<keyboard> bat<percent> US` | Heartbeat, every 2 s while the program runs. From 0.10 with the versions of MMBasic and of the keyboard's firmware (`?` if unknown), from 0.14 with the calc's battery (`-1` if unknown) |
| `RS C <code> US` | A code block to evaluate. Lines are separated by LF (0x0A). Any length. |
| `RS C piece NAME.strudel LF line LF line ... US` | Play a whole Strudel score through rustel (0.5). Older versions send `piece` without the name. From 0.14 a word follows the name: `play`, `live` (an edit or a mute while it plays: lanes change on the bar) `hold` (at once) or, from 0.15, `scene` (like `live`, and it ends the order of a song). |
| `RS C hist NAME.strudel back LF line ... US` | The version played before this text, or with `next` the one after. Comes back as an opened score, then `M` (0.14) |
| `RS C dice NAME.strudel <line> LF line ... US` | Write the lane around that line (from 0) anew. Comes back as `R` and `I` frames (0.14) |
| `RS W name LF line LF line ... US` | Save the piece view's text as piece `name` (0.4) |
| `RS B US` | The program is ending (the user pressed Ctrl+C) |
| `ACK` (0x06), not framed | The calc has processed one host frame |

Anything else from the calc is the MMBasic console itself: the program isn't
running, or an error stopped it.

### Host to calc

If the calc's version is 0.10 or later, add 128 to every byte between `RS` and
`US`, except the light values of a `T` frame, which are 160 and up already. Keys
are below 160, so the calc can tell them apart (see the last section). The table
shows the bytes without the 128.

| Frame | Meaning |
|---|---|
| `RS O <text> US` | One line of output for the output pane, at most 200 characters, printable ASCII only. The calc wraps it to 40 columns and colours it: lines from `ERROR` or `FAILURE` up to a `^^` line are errors (inverse, or red with `AMBER = 0`); `WARNING` and `-> ` lines are brighter. |
| `RS S <name> US` | Host status, shown in the status bar as `host:<name>` (up to 7 characters fit) if the calc's battery can't be read. The usual reply to a heartbeat. |
| `RS X US` | Clear the output pane |
| `RS E text US` | Replace the input with one line of text, for editing (0.3) |
| `RS G text US` | Add a line to the input and switch to block mode (0.3) |
| `RS P name US` | Open the piece view for piece `name`, empty (0.4) |
| `RS L text US` | Add a line to the piece being opened (0.4) |
| `RS T ... US` | Light parts of the open score (0.7): 6 bytes per light, each 160 + a value 0–93: line (2, base 94), column (2), length, time in 20 ms. No key has these codes, so the calc still sees keys pressed during this frame. |
| `RS R j n m US`, `RS I text US` | Replace `n` lines of the open score, from line `j` (counted from 0), by `m` lines, which follow as `I` frames (0.14). If the score plays, the calc then sends it again. |
| `RS M US` | What was just opened isn't in its file: show it as unsaved (0.14) |
| `RS V n old new US` | The `n`-th `slider(` of the open score moved (0.8): replace its value `old` with `new`. Ignored if the text there isn't `old`. |
| `RS A text US` | Add a line at the end of the open piece and mark it unsaved (0.4) |

## Host rules

1. **Send only while the link is up.** The link goes up when a heartbeat
   arrives. It goes down after 5 s without one, on a `B` frame, or when
   unframed console output appears (a `>` prompt or an `Error` line). Text sent
   while the link is down would be typed into the MMBasic prompt.
2. **Stop and wait.** Wait for the `ACK` after each frame before sending the
   next one, with a timeout of about 2 s. MMBasic's console receive buffer is
   small, and the calc can be busy redrawing the screen for up to 0.6 s.
3. **Sanitize.** Expand tabs. Replace anything outside 0x20–0x7E with `?`
   (this also keeps out 0x03, MMBasic's break character). Split long lines.
4. **Evaluate `C` payloads as one block.** For sclang's terminal REPL, write
   the code followed by ESC (0x1B) to its stdin.

`host/picoterm_host.py` follows these rules and is the reference for the
bridge.

## Keys during a frame

The keyboard and the serial port share MMBasic's single input queue, so a key
pressed while a frame is arriving (about 17 ms for 200 characters) ends up
inside it. From 0.10 the calc sorts these keys out by their code, below 160, and
handles them after the frame. Before that, a character key pressed during a text
frame was lost and showed up in the received text.
