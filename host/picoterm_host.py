#!/usr/bin/env python3
"""Host side of the picoterm protocol (see PROTOCOL.md). Standard library only.

  picoterm_host.py [-p /dev/ttyUSB0]          interactive: code blocks from the calc
                                               are printed; lines you type are sent
                                               back to the calc's output pane
  picoterm_host.py --echo                      reply to every code block automatically
  picoterm_host.py --brick                     bridge: run the Brick's sclang over adb
  picoterm_host.py --exec "sclang -u 57130"    bridge: run any sclang command
  picoterm_host.py --brick --upload calc/picoterm.bas
                                               load the calc program, RUN it, then bridge
  picoterm_host.py --brick-stop                stop the Brick-side sclang daemon

Frames are only sent while the calc's program is running (a heartbeat arrived in
the last 5 s and no MMBasic prompt or error was seen since), so host text is never
typed into the MMBasic prompt.
"""
import argparse, os, re, select, subprocess, sys, termios, threading, time, queue

RS, US, ACK = 0x1E, 0x1F, 0x06
MAXLINE = 200

# On the Brick, sclang runs as a daemon reading /tmp/picoterm/in through tail -f.
# Its adb has no shell protocol v2 and the Brick has no stty, so stdin through
# `adb shell` would pass a cooked, echoing pty. Instead each block is appended
# to the input file (base64 over the command line), and the log is tailed back.
BRICK_DIR = "/tmp/picoterm"
BRICK_ENSURE = f"""D={BRICK_DIR}; mkdir -p $D
if [ -f $D/sclang.pid ] && kill -0 $(cat $D/sclang.pid) 2>/dev/null && pidof sclang >/dev/null; then echo reuse; else
  : > $D/in; : > $D/sclang.log
  start-stop-daemon -S -b -m -p $D/sclang.pid -x /bin/sh -- -c "exec tail -f $D/in | /mnt/SDCARD/BrickCollider/bin/sclang -u 57130 > $D/sclang.log 2>&1"
  echo fresh
fi"""
BRICK_STOP = f"""D={BRICK_DIR}
[ -f $D/sclang.pid ] && kill $(cat $D/sclang.pid) 2>/dev/null
P=$(pidof sclang) && kill $P
for p in $(ps | grep "tail -f $D/in" | grep -v grep | awk '{{print $1}}'); do kill $p; done
rm -f $D/sclang.pid; echo stopped"""
READY = "__picoterm_ready__"
# Run once when sclang starts. The Brick's scsynth is already running
# (BrickCollider), so `s` becomes a remote Server for it instead of booting one.
# sclang logs in as client 1 (scsynth runs with -l 2), so its node IDs and its
# default group (67108865, head of root) are its own, clear of BrickCollider's
# group 1 (patch), 2800 (bc_master, root tail) and 2900 (recorder). Synths
# therefore run before bc_master and pass through its limiter and LEVEL.
# Safe to run again on a reused daemon.
INIT = """
if(Server.default.name != \\brick) {
  Server.default = s = Server.remote(\\brick, NetAddr("127.0.0.1", 57110), ServerOptions.new.initialNodeID_(100000).maxLogins_(2));
  // Stock CmdPeriod runs Server.freeAll on local servers, and 127.0.0.1 counts
  // as local: /g_freeAll 0 would free BrickCollider's patch, bc_master and
  // recorder. With clientID 1, sclang has its own default group (67108865) at
  // the head of the root group, before bc_master; stop-all empties only that.
  // Patterns and routines still stop as usual.
  CmdPeriod.freeServers = false;
  ~ptFree = { s.defaultGroup.freeAll };
  CmdPeriod.add(~ptFree);
  ~ptFresh = true;
};
// Say "ready" only after the login with scsynth has finished, so its notices
// (including advice to release group 1, which would stop BrickCollider's
// patch) stay in the bridge log instead of reaching the calc.
// A fresh sclang reuses node IDs from 100000, so clear what an earlier sclang
// left in this client's group. A reused daemon keeps its sounds playing.
s.doWhenBooted({ 0.5.wait; if(~ptFresh == true) { ~ptFree.value; ~ptFresh = false }; "%s".postln }, 50, {
  "WARNING: no scsynth on 127.0.0.1:57110 - start BrickCollider".postln; "%s".postln });
""" % (READY, READY)


def open_port(dev):
    fd = os.open(dev, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    a = termios.tcgetattr(fd)
    a[0] = 0; a[1] = 0; a[2] = termios.CS8 | termios.CREAD | termios.CLOCAL; a[3] = 0
    a[4] = a[5] = termios.B115200
    termios.tcsetattr(fd, termios.TCSANOW, a)
    return fd


def sanitize(line):
    """Make one host line safe for the calc: printable ASCII only, tabs expanded,
    split into chunks. Never lets RS, US or Ctrl-C (0x03) through."""
    line = line.replace("\t", "  ")
    line = "".join(c if 32 <= ord(c) <= 126 else "?" for c in line)
    return [line[i:i + MAXLINE] for i in range(0, len(line), MAXLINE)] or [""]


class Link:
    def __init__(self, fd, mode, on_code, log):
        self.fd, self.mode, self.on_code, self.log = fd, mode, on_code, log
        self.up = False
        self.last_hb = 0.0
        self.version = ""
        self.acks = threading.Semaphore(0)
        self.skip_acks = 0   # the calc ACKs every frame, S replies included
        self.out = queue.Queue()
        self.wlock = threading.Lock()

    # ---- receive
    def reader(self):
        frame, raw = None, b""
        while True:
            r, _, _ = select.select([self.fd], [], [], 0.2)
            if self.up and time.time() - self.last_hb > 5:
                self.set_up(False, "no heartbeat")
            if not r:
                continue
            try:
                data = os.read(self.fd, 4096)
            except BlockingIOError:
                continue
            for b in data:
                if frame is not None:
                    if b == US:
                        self.frame(frame.decode(errors="replace")); frame = None
                    elif b == RS:
                        frame = b""
                    else:
                        frame += bytes([b])
                elif b == RS:
                    frame = b""
                elif b == ACK:
                    if self.skip_acks > 0:
                        self.skip_acks -= 1
                    else:
                        self.acks.release()
                else:
                    raw += bytes([b])
                    if b in (10, 13) or raw.endswith(b"> "):
                        self.console(raw.decode(errors="replace")); raw = b""

    def console(self, text):
        """Bytes outside frames: the MMBasic console itself (program not running)."""
        t = text.strip()
        if not t:
            return
        if self.up and (t == ">" or t.startswith("Error")):
            self.set_up(False, "MMBasic prompt seen")
        self.log(f"[calc console] {t}")

    def frame(self, f):
        kind, body = f[:1], f[1:]
        if kind == "H":
            self.last_hb = time.time()
            self.version = body
            if not self.up:
                self.set_up(True, body)
            self.skip_acks += 1
            self.send_frame("S" + self.mode, wait_ack=False)
        elif kind == "C":
            self.on_code(body.replace("\r", ""))
        elif kind == "B":
            self.set_up(False, "program ended")

    def set_up(self, up, why):
        self.up = up
        self.log(f"[link {'up' if up else 'down'}: {why}]")

    # ---- send
    def send_frame(self, payload, wait_ack=True):
        if not self.up:
            return False
        with self.wlock:
            os.write(self.fd, bytes([RS]) + self.encode(payload) + bytes([US]))
            if wait_ack and not self.acks.acquire(timeout=2.0):
                self.log("[no ack from calc]")
        return True

    def encode(self, payload):
        """calc 0.10: text + 128, which no key has. Plain text for older ones."""
        data = payload.encode("ascii", "replace")
        m = re.match(r"picoterm (\d+)\.(\d+)", self.version)
        wide = m is not None and (int(m[1]), int(m[2])) >= (0, 10)
        return bytes(b + 128 for b in data) if wide else data

    def writer(self):
        while True:
            line = self.out.get()
            while not self.up:
                time.sleep(0.2)
            for chunk in sanitize(line):
                self.send_frame("O" + chunk)

    def send_line(self, line):
        self.out.put(line)


class Sclang:
    """A sclang REPL process run locally. Code goes to stdin ending in 0x0C
    (evaluate and print the result as `-> ...`; ESC would evaluate silently).
    Output lines go to the calc once the init code has run; the startup chatter
    before that is only logged."""

    def __init__(self, cmd, link, log):
        self.cmd, self.link, self.log = cmd, link, log
        self.proc = None
        self.ready = threading.Event()
        self.pending = []

    def start(self):
        self.ready.clear()
        self.log(f"[starting: {' '.join(self.cmd)}]")
        self.proc = subprocess.Popen(self.cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                     stderr=subprocess.STDOUT, bufsize=0)
        threading.Thread(target=self.read, args=(self.proc,), daemon=True).start()
        self.write(INIT)

    def write(self, code):
        try:
            self.proc.stdin.write(code.encode() + b"\x0c")
            self.proc.stdin.flush()
        except (BrokenPipeError, OSError):
            pass

    def eval(self, code):
        if self.ready.is_set():
            self.write(code)
        else:
            self.pending.append(code)
            self.link.send_line("(sclang is starting, queued)")

    def read(self, proc):
        buf = b""
        while True:
            d = os.read(proc.stdout.fileno(), 4096)
            if not d:
                break
            buf += d
            while b"\n" in buf:
                line, buf = buf.split(b"\n", 1)
                self.line(line.decode(errors="replace").rstrip("\r"))
        self.log("[sclang exited]")
        self.link.send_line("ERROR: sclang exited, restarting")
        self.link.send_line("^^")
        time.sleep(2)
        self.start()

    def line(self, text):
        self.log(f"[sclang] {text}")
        if not self.ready.is_set():
            if text.strip() == READY:
                self.ready.set()
                self.link.send_line("sclang ready, s = Brick scsynth")
                for c in self.pending:
                    self.write(c)
                self.pending.clear()
            return
        if text.strip() == "" or READY in text or text.startswith("sc3>"):
            return
        self.link.send_line(text)


class BrickSclang(Sclang):
    """sclang as a daemon on the Brick, driven over adb (see BRICK_ENSURE)."""

    def __init__(self, link, log):
        super().__init__(["adb"], link, log)

    def start(self):
        self.ready.clear()
        r = subprocess.run(["adb", "shell", BRICK_ENSURE], capture_output=True, text=True)
        state = r.stdout.strip().splitlines()[-1] if r.stdout.strip() else r.stderr.strip()
        self.log(f"[brick sclang: {state}]")
        self.proc = subprocess.Popen(["adb", "shell", f"tail -n 0 -f {BRICK_DIR}/sclang.log"],
                                     stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                     stderr=subprocess.STDOUT, bufsize=0)
        threading.Thread(target=self.read, args=(self.proc,), daemon=True).start()
        time.sleep(0.5)
        self.write(INIT)

    def write(self, code):
        import base64
        b = base64.b64encode(code.encode() + b"\x0c").decode()
        subprocess.run(["adb", "shell", f"echo {b} | base64 -d >> {BRICK_DIR}/in"],
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def upload(fd, path, run=True, log=print):
    """Load a .bas into the calc's program memory through the MMBasic console,
    then RUN it. Ctrl+C first: picoterm treats it as quit, anything else as
    break. Works whatever state picoterm is in, as long as MMBasic answers."""
    def drain(t, until=None):
        out, end = b"", time.time() + t
        while time.time() < end:
            r, _, _ = select.select([fd], [], [], 0.02)
            if r:
                try:
                    out += os.read(fd, 4096)
                except BlockingIOError:
                    pass
                if until and until in out:
                    break
        return out

    lines = open(path).read().splitlines()
    os.write(fd, b"\x03"); drain(1.0)
    os.write(fd, b"\r")
    if b">" not in drain(2.0, b">"):
        raise SystemExit("upload: no MMBasic prompt")
    os.write(fd, b"AUTOSAVE\r"); drain(0.5)
    for ln in lines:
        os.write(fd, ln.encode() + b"\r\n"); drain(0.03)   # 10 ms drops lines
    os.write(fd, b"\x1a")
    out = drain(5.0, b"> ").decode(errors="replace")
    if "Saved" not in out:
        raise SystemExit(f"upload failed: {out.strip()}")
    log("[upload: " + next(l for l in out.splitlines() if "Saved" in l).strip() + "]")
    # Keys typed on the calc during AUTOSAVE end up inside the program, so read
    # it back. LIST wraps at 40 columns and recases keywords: compare without
    # whitespace and case.
    os.write(fd, b"LIST ALL\r")
    listed = drain(10.0, b"\r\n> ").decode("latin-1").split("LIST ALL", 1)[-1]
    listed = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", listed)
    norm = lambda t: re.sub(r"\s+", "", t).upper()
    got, want = norm(listed).rstrip(">"), norm("\n".join(lines))
    if got != want:
        i = next((i for i, (x, y) in enumerate(zip(got, want)) if x != y), min(len(got), len(want)))
        raise SystemExit(f"upload: program on the calc differs from {path} near ...{want[max(0, i-40):i+20]}... "
                         "(keys pressed during upload?). Not running it; upload again.")
    log("[upload: verified]")
    if run:
        os.write(fd, b"RUN\r"); drain(0.5)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("-p", "--port", default="/dev/ttyUSB0")
    ap.add_argument("--echo", action="store_true", help="answer each code block automatically")
    ap.add_argument("--brick", action="store_true", help="bridge to the Brick's sclang over adb")
    ap.add_argument("--exec", dest="exec_cmd", help="bridge to this sclang command (split on spaces)")
    ap.add_argument("--upload", metavar="FILE", help="load FILE into the calc and RUN it before starting")
    ap.add_argument("--brick-stop", action="store_true", help="stop the Brick's picoterm sclang and exit")
    args = ap.parse_args()

    if args.brick_stop:
        print(subprocess.run(["adb", "shell", BRICK_STOP], capture_output=True, text=True).stdout.strip())
        return

    fd = open_port(args.port)
    log = lambda s: print(s, flush=True)
    if args.upload:
        upload(fd, args.upload, log=log)

    sc = None

    def on_code(code):
        if sc:
            log(f"[calc code] {code!r}")
            sc.eval(code)
            return
        print("----- code from calc -----", flush=True)
        print(code, flush=True)
        print("--------------------------", flush=True)
        if args.echo:
            lines = code.split("\n")
            link.send_line(f"-> got {len(lines)} line(s), {len(code)} chars")
            for ln in lines:
                link.send_line("echo: " + ln)
            if "error" in code.lower():
                link.send_line("ERROR: pretend error (echo mode)")
                link.send_line("^^ end of pretend error")

    cmd = args.exec_cmd.split() if args.exec_cmd else None
    mode = "brick" if args.brick else "sclang" if cmd else "echo" if args.echo else "tty"
    link = Link(fd, mode, on_code, log)
    threading.Thread(target=link.reader, daemon=True).start()
    threading.Thread(target=link.writer, daemon=True).start()
    if args.brick:
        sc = BrickSclang(link, log)
        sc.start()
    elif cmd:
        sc = Sclang(cmd, link, log)
        sc.start()
    log(f"[listening on {args.port}; start picoterm on the calc]")
    try:
        for line in sys.stdin:
            link.send_line(line.rstrip("\n"))
        while True:
            time.sleep(3600)
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
