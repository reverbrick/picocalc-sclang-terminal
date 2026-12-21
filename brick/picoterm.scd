// picoterm on the Brick: server setup and the serial bridge, inside the
// picoterm sclang daemon (started by picoterm.sh, stdout -> /tmp/picoterm/sclang.log).
//
// The bridge reads frames from the PicoCalc on /dev/ttyUSB* (CH340), evaluates
// code blocks the way sclang's terminal does, and forwards sclang's output by
// following its own log file. Protocol: PROTOCOL.md. Stop-all (CmdPeriod)
// empties every TempoClock's queue, so the bridge's routine is restarted after
// each one (see startBridge).
//
// Control (append to /tmp/picoterm/in, or via picoterm.sh):
//   ~pt[\upload].("/path/picoterm.bas")   load a program into the PicoCalc and RUN it
//   ~pt[\stop].value                       stop the bridge
//   ~pt[\status].value                     post link state
(
var dev = "/dev/ttyUSB0", logPath = "/tmp/picoterm/sclang.log", ready = "__picoterm_ready__";
var clock, port, up = false, lastHB = -100, acks = 0, skipAcks = 0, paused = false;
var queue = List.new, awaiting = false, sentAt = 0, logPos = 0, rest = "", frame = nil, raw = "";
var ticks = 0, lastOpen = -100, task, say, open, sendFrame, clean, enqueue, handle, evalCode;
var wide = false;
var lights, typed = List.new, pollSerial, pollLog, pump, upload, startBridge, runTask;

// ---------------------------------------------------------------- server
// Same setup as the development bridge (host/picoterm_host.py, INIT):
// client 1 of BrickCollider's scsynth, own default group at the head of the
// root group (before bc_master), and stop-all that frees only that group.
if(Server.default.name != \brick) {
	Server.default = s = Server.remote(\brick, NetAddr("127.0.0.1", 57110),
		ServerOptions.new.initialNodeID_(100000).maxLogins_(2));
	CmdPeriod.freeServers = false;
	~ptFree = { s.defaultGroup.freeAll };
	CmdPeriod.add(~ptFree);
	~ptFresh = true;
};

// ---------------------------------------------------------------- bridge
if(~pt.notNil) { ~pt[\stop].value };

say = { |msg| ("[picoterm] " ++ msg).postln };

open = {
	if(port.notNil) { try { port.close } };
	// after a replug the calc may have another number: the newest one is it
	dev = "/dev/ttyUSB*".pathMatch.sort.last ? dev;
	port = try { SerialPort(dev, 115200, crtscts: false) } { nil };
	lastOpen = Main.elapsedTime;
	port.notNil
};

// calc 0.10: what we send is 160 and up (text + 128), so the calc can tell it from
// a key pressed at that moment. Older ones get plain text
sendFrame = { |payload| port.putAll([30] ++ (payload.ascii + if(wide) { 128 } { 0 }) ++ [31]) };

// printable ASCII only; never RS, US or Ctrl+C
clean = { |line|
	line.replace("\t", "  ").collect { |c| if(c.ascii >= 32 and: { c.ascii <= 126 }) { c } { $? } }
};

enqueue = { |line|
	var s = clean.(line), i = 0;
	while { i < s.size } { queue.add("O" ++ s.copyRange(i, min(i + 199, s.size - 1))); i = i + 200 };
	// too much output: drop the oldest of it, never the lines of a piece
	while { queue.size > 100 and: { (i = queue.detectIndex { |q| q[0] == $O }).notNil } } { queue.removeAt(i) };
};

evalCode = { |code|
	// AppClock, not the bridge's clock: an error in user code can't stop the bridge
	{
		thisProcess.interpreter.cmdLine = code;
		thisProcess.interpreter.interpretPrintCmdLine;
	}.defer;
};

handle = { |f|
	var kind = f[0], body = f.copyToEnd(1);
	case
	{ kind == $H } {
		lastHB = Main.elapsedTime;
		wide = (body.split($ )[1] ? "0.0").split($.).collect(_.asInteger);
		wide = wide[0] > 0 or: { (wide[1] ? 0) >= 10 };
		if(up.not) { up = true; say.("link up: " ++ body) };
		skipAcks = skipAcks + 1;  // the calc ACKs every frame, this one included
		sendFrame.("Sbrick");
	}
	{ kind == $C } {
		// every block received, for debugging (not shown on the calc)
		File.use("/tmp/picoterm/frames.log", "a", { |f| f.write(Date.getDate.stamp ++ " " ++ body.cs ++ "\n") });
		// a Strudel score goes to rustel (rustel.scd), the rest to sclang
		if((~rsTake !? { ~rsTake.(body) }) != true) { evalCode.(body) };
	}
	// Tab after open or gen (calc 0.18): the line so far, to complete (mini.scd)
	{ kind == $Q } { { ~ptmComplete !? { ~ptmComplete.(body) } }.defer }
	{ kind == $B } { up = false; say.("link down: picoterm ended") }
	// a piece saved from the calc's piece view: "name\nline\nline..."
	{ kind == $W } { if(~ptmSave.notNil) { { ~ptmSave.(body) }.defer } { say.("can't save: mini isn't loaded") } };
};

pollSerial = {
	var b, n = 0;
	if(port.isNil) {
		if(Main.elapsedTime - lastOpen > 2) { open.() };
	} {
		while { n < 2048 and: { (b = port.next).notNil } } {
			n = n + 1;
			if(frame.notNil) {
				case
				{ b == 31 } { handle.(frame); frame = nil }
				{ b == 30 } { frame = "" }
				{ if(frame.size < 20000) { frame = frame ++ b.asAscii } };   // a whole piece fits
			} {
				case
				{ b == 30 } { frame = "" }
				{ b == 6 } { if(skipAcks > 0) { skipAcks = skipAcks - 1 } { acks = acks + 1 } }
				{ b == 10 or: { b == 13 } } { if(raw.contains("Error")) { say.("MMBasic: " ++ raw.keep(200)) }; raw = "" }
				{
					raw = raw ++ b.asAscii;
					// unframed text: the MMBasic console, picoterm isn't running
					if(up and: { raw.beginsWith(">") or: { raw.beginsWith("Error") } }) {
						up = false; say.("link down: MMBasic prompt");
					};
				};
			};
		};
	};
	if(up and: { Main.elapsedTime - lastHB > 5 }) { up = false; say.("link down: no heartbeat") };
};

pollLog = {
	var size = File.fileSize(logPath) ? 0, f, str, i, line;
	if(size < logPos) { logPos = 0 };
	if(size > logPos) {
		f = File(logPath, "r");
		f.seek(logPos, 0);
		str = String.newClear(size - logPos);
		f.read(str);
		f.close;
		logPos = size;
		rest = rest ++ str;
		while { (i = rest.indexOf($\n)).notNil } {
			line = rest.copyRange(0, i - 1).reject { |c| c == $\r };
			rest = rest.copyToEnd(i + 1);
			if(line.size > 0 and: { line.contains(ready).not } and: { line.beginsWith("sc3>").not }) {
				enqueue.(line);
			};
		};
	};
};

// one frame in flight: wait for the calc's ACK (or 2 s) before the next
pump = {
	if(awaiting and: { acks > 0 or: { Main.elapsedTime - sentAt > 2 } }) { awaiting = false };
	if(awaiting.not and: { up } and: { port.notNil } and: { typed.notEmpty }) { port.putAll(typed.removeAt(0)) };
	// lights go before text, but never into the middle of a piece
	if(awaiting.not and: { up } and: { port.notNil } and: { lights.notNil } and: { queue.every { |q| q[0] == $O } }) {
		acks = 0;
		port.putAll([30, $T.ascii + if(wide) { 128 } { 0 }] ++ lights ++ [31]);
		lights = nil; awaiting = true; sentAt = Main.elapsedTime;
	};
	if(awaiting.not and: { up } and: { port.notNil } and: { queue.notEmpty }) {
		acks = 0;
		sendFrame.(queue.removeAt(0));
		awaiting = true; sentAt = Main.elapsedTime;
	};
};

runTask = {
	task.stop;
	awaiting = false;
	task = Routine {
		loop {
			ticks = ticks + 1;
			if(paused.not) {
				try { pollSerial.() } { |e|
					// unplugged. Closed, so that the calc gets the same name again
					say.("the calc was unplugged"); try { port.close }; port = nil };
				if(~rsPoll.notNil) { try { ~rsPoll.value } { |e| e.reportError } };
				try { pollLog.(); pump.() } { |e| e.reportError };
			};
			0.01.wait;
		}
	}.play(clock);
};

startBridge = {
	clock = TempoClock.new(1).permanent_(true);
	logPos = File.fileSize(logPath) ? 0;
	open.();
	runTask.();
	// Stop-all empties every TempoClock's queue, permanent ones included, so
	// the bridge's routine is gone after F3. CmdPeriod clears SystemClock before
	// running its hooks, so a restart scheduled here survives.
	if(~ptRearm.notNil) { CmdPeriod.remove(~ptRearm) };
	~ptRearm = { SystemClock.sched(0.05, { if(paused.not) { runTask.() }; nil }) };
	CmdPeriod.add(~ptRearm);
	say.("bridge on " ++ dev ++ if(port.isNil) { " (not connected yet)" } { "" });
};

// ---------------------------------------------------------------- upload
// Same steps as host/picoterm_host.py --upload: Ctrl+C, AUTOSAVE, lines 30 ms
// apart, Ctrl+Z, LIST ALL compared with the file, then RUN.
upload = { |path, run = true|
	Routine {
		var lines, got, want, norm, drain, err = nil, out, i, putStr;
		putStr = { |str| port.putAll(str.ascii) };
		drain = { |secs, until|
			var bytes = List.new, t = Main.elapsedTime, b, tail, done = false;
			while { done.not and: { Main.elapsedTime - t < secs } } {
				b = port.next;
				if(b.notNil) {
					bytes.add(b);
					if(until.notNil and: { bytes.size >= until.size }) {
						tail = bytes.copyRange(bytes.size - until.size, bytes.size - 1);
						done = tail.collect(_.asAscii).join == until;
					};
				} { 0.005.wait };
			};
			bytes.collect(_.asAscii).join
		};
		norm = { |t| t.reject(_.isSpace).toUpper };
		if(File.exists(path).not) { err = "no file " ++ path };
		if(err.isNil and: { port.isNil } and: { open.().not }) { err = dev ++ " not available" };
		if(err.isNil) {
			paused = true; up = false; frame = nil; raw = "";
			lines = File.readAllString(path).split($\n).collect { |l| l.reject { |c| c == $\r } };
			say.("upload: " ++ path ++ " (" ++ lines.size ++ " lines)");
			port.put(3); drain.(1.0);
			putStr.("\r");
			if(drain.(2.0, ">").contains(">").not) { err = "no MMBasic prompt" };
		};
		if(err.isNil) {
			putStr.("AUTOSAVE\r"); drain.(0.5);
			lines.do { |l| putStr.(l ++ "\r\n"); drain.(0.03) };
			port.put(26);
			out = drain.(15.0, "> ");
			if(out.contains("Saved").not) { err = "AUTOSAVE failed: " ++ out };
		};
		if(err.isNil) {
			putStr.("LIST ALL\r");
			got = drain.(40.0, "\r\n> ");   // ends at the prompt; a long program takes over 10 s
			got = got.copyToEnd((got.find("LIST ALL") ? -8) + 8);
			i = got.indexOf(27.asAscii);  // colour codes before the prompt
			if(i.notNil) { got = got.copyRange(0, i - 1) };
			got = norm.(got);
			if(got.endsWith(">")) { got = got.drop(-1) };
			want = norm.(lines.join("\n"));
			if(got != want) {
				File.use("/tmp/picoterm/upload.got", "w", { |f| f.write(got) });
				File.use("/tmp/picoterm/upload.want", "w", { |f| f.write(want) });
				err = "program on the PicoCalc differs from the file (keys pressed during upload?). Not running it; upload again." };
		};
		if(err.isNil) {
			say.("upload: verified");
			if(run) { putStr.("RUN\r"); drain.(0.5) };
		};
		paused = false;
		if(err.isNil) { say.("upload done") } { say.("upload: " ++ err); say.("upload stopped") };
	}.play(clock)
};

~pt = (
	stop: { if(~ptRearm.notNil) { CmdPeriod.remove(~ptRearm); ~ptRearm = nil }; task.stop; if(port.notNil) { try { port.close } }; port = nil; up = false; say.("bridge stopped") },
	upload: upload,
	// put lines on the calc's input for editing (calc 0.3): E sets the first, G adds (frame types are distinct letters: MMBasic's SELECT CASE ignores case)
	edit: { |lines| lines.do { |l, i| queue.add(if(i == 0) { "E" } { "G" } ++ clean.(l).keep(200)) } },
	// open a piece in the calc's piece view (calc 0.4): P name, then L per line
	piece: { |name, lines| queue.add("P" ++ clean.(name)); lines.do { |l| queue.add("L" ++ clean.(l).keep(200)) } },
	// add lines at the end of the piece open on the calc
	append: { |lines| lines.do { |l| queue.add("A" ++ clean.(l).keep(200)) } },
	// type on the calc: its program reads serial bytes as keys (for tests; codes in picoterm.bas)
	keys: { |codes| typed.add(codes) },
	// light parts of the score on the calc: bytes of a T frame (calc 0.7). A newer set replaces a waiting one
	light: { |bytes| if(up) { lights = bytes } },
	// a slider of the score moved: put its new value into the text (calc 0.8)
	slider: { |nth, old, new| queue.add("V" ++ nth ++ " " ++ old ++ " " ++ new) },
	// what was just opened isn't in its file (calc 0.14)
	unsaved: { queue.add("M") },
	// `tempo 130`: put it into the text of the score, if that names a tempo (calc 0.17)
	// from BrickCollider: a scene key (1 to 4), and the n-th line that starts with `pre` in a new
	// version; without such a line it goes to the end (calc 0.17)
	scene: { |n| queue.add("K" ++ n) },
	setLine: { |n, pre, line| queue.add("Y" ++ n ++ " " ++ pre.size ++ " " ++ clean.(line).keep(116)) },
	tempo: { |bpm| queue.add("N" ++ bpm) },
	// put these lines in place of n lines of the score, from line j on (calc 0.14)
	lane: { |j, n, lines| queue.add("R" ++ [j, n, lines.size].join(" ")); lines.do { |l| queue.add("I" ++ clean.(l).keep(200)) } },
	// nothing waits to be sent to the calc
	idle: { up and: { awaiting.not } and: { queue.isEmpty } },
	isUp: { up },
	status: { say.("link " ++ if(up) { "up" } { "down" } ++ ", port " ++ if(port.isNil) { "closed" } { "open" } ++ ", queue " ++ queue.size ++ ", loop " ++ ticks) }
);

// Start the bridge only after the login with scsynth, so its notices stay out
// of the calc's screen. A fresh sclang first clears its own group (it reuses
// node IDs from 100000).
s.doWhenBooted({
	var mini = "/mnt/SDCARD/picoterm/mini.scd", rustel = "/mnt/SDCARD/picoterm/rustel.scd", gen = "/mnt/SDCARD/picoterm/gen.scd";
	0.5.wait;
	if(~ptFresh == true) { ~ptFree.value; ~ptFresh = false };
	// the one-line track grammar, if Pmini is installed (see mini.scd)
	// a broken mini.scd only turns mini off; the bridge still starts
	if(\Pmini.asClass.notNil and: { File.exists(mini) }) { try { mini.load } { |e| e.reportError }; s.sync } {
		"[picoterm] mini off: Pmini not installed".postln };
	// Strudel scores, if rustel is installed (see rustel.scd)
	if(File.exists(rustel) and: { File.exists("/mnt/SDCARD/rustel/rustel") }) { try { ("/mnt/SDCARD/picoterm/lanes.scd").load; rustel.load } { |e| e.reportError } };
	// the score generator (see gen.scd); it needs rustel.scd
	if(~rsShow.notNil and: { File.exists(gen) }) { try { gen.load } { |e| e.reportError } };
	startBridge.();
	say.("sclang ready, s = Brick scsynth");
}, 50, {
	startBridge.();
	say.("WARNING: no scsynth on 127.0.0.1:57110 - start BrickCollider");
});
)
