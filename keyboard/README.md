# Keyboard firmware 1.F

The PicoCalc's keyboard has its own chip (an STM32F103R8T6) with its own firmware.
Version 1.F is ClockworkPi's 1.7 source with the changes below. picoterm works
without it, apart from the keys marked ¹ in the [main README](../README.md#all-key-combinations).

**The patch isn't here.** ClockworkPi's repository has no licence, so their code,
and a patch that quotes it, can't be put under this repo's GPL. This page describes
the changes, and has the recipe for building their source.

## What it changes

Based on `Code/picocalc_keyboard` of
[clockworkpi/PicoCalc](https://github.com/clockworkpi/PicoCalc), commit `4961fb9`.

Lost and wrong keys:

- **Ctrl works at once.** MMBasic counts Ctrl as down from the key's *hold* event,
  which came after 0.3 s. It is now sent with the press.
- Space, Backspace and other keys without a shifted symbol work while Shift is down.
- Alt + left Shift no longer switches on a lock that swallowed `,` `.` space and `b`.
- Shift, Ctrl and Alt are read before the other keys, so one pressed at the same
  moment applies.
- Keys are scanned about every 5 ms instead of 20 ms, so short taps count. A key is
  released after 12 ms open, so a bouncing contact doesn't type twice.
- The I2C interrupt can't disturb the key queue while a key is added to it, and the
  queue holds 64 events instead of 31.

New behaviour:

- Held arrows repeat faster: every 100 ms, then 65 ms, then 40 ms.
- A reader that falls behind (3 events waiting) gets no release and hold events of
  ordinary keys. MMBasic ignores those and reads one event every 32 ms or so.
- The version register says `0x1F`.

The charging and power code is not changed.

## Key codes

Sent as ordinary key presses, which MMBasic passes on unchanged. All are below 160,
because from 160 up picoterm takes a byte for text from the host.

| Code | Key |
|---|---|
| 155 | Ctrl+Enter |
| 156, 157, 158, 159 | Ctrl+Left, Right, Up, Down (repeat while held) |
| 138, then `1` to `9` | Alt+digit |
| 140, then `1` to `9` | Alt+Shift+digit |
| 141, then `1` to `9` | Ctrl+digit pressed |
| 142, then `1` to `9` | Ctrl+digit released, even if Ctrl was let go first |
| 143, then `1` or `2` | Shift+Left, Shift+Right |

## Building

The [Dockerfile](Dockerfile) has the versions ClockworkPi lists: STM32 core 2.10.0
and their branch of XPowersLib.

```
docker build -t picocalc-kbd-build keyboard
git clone https://github.com/clockworkpi/PicoCalc.git
git -C PicoCalc checkout 4961fb9
# make your changes in PicoCalc/Code/picocalc_keyboard, then:
docker run --rm -u $(id -u):$(id -g) -e HOME=/tmp -v $PWD/PicoCalc/Code:/w picocalc-kbd-build \
  arduino-cli compile -b STMicroelectronics:stm32:GenF1:pnum=GENERIC_F103R8TX \
  --output-dir /w/out /w/picocalc_keyboard
```

The result is `PicoCalc/Code/out/picocalc_keyboard.ino.bin`. Built from unchanged
source it isn't byte-identical to their released 1.7 file. Most of the difference is
in the serial, debug and interrupt-setup code.

## Flashing

This chip also controls power and charging. Make a backup first.

1. Set DIP switch 1 in the calc to ON and connect its USB-C port to the computer.
2. Back up: `stm32flash -r backup.bin -S 0x08000000:65536 /dev/ttyUSB0`
3. Write and verify: `stm32flash -w FILE.bin -v -S 0x08000000 /dev/ttyUSB0`
4. Set DIP switch 1 to OFF, and turn the calc off and on.

The chip's built-in bootloader can't be overwritten, so the backup can be written
back the same way.
