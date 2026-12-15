// Strudel scores on the calc, played by rustel (see rustel.sh). Loaded by
// picoterm.scd after mini.scd.
//
// A score is pieces/NAME.strudel. `open NAME.strudel` shows it in the calc's
// piece view; playing it writes the whole text to /tmp/picoterm/rustel/score.strudel,
// which rustel reloads. A score that doesn't work leaves the last good one playing.
// mini.scd calls ~rsOpen, ~rsSave and ~rsStop; picoterm.scd calls ~rsTake for
// every block from the calc and ~rsPoll from its loop (every 10 ms).
//
// Lights: rustel reports each note up to 0.5 s ahead, with the characters of the
// score it comes from. They go to the calc when the note sounds.
(
var dir = "/tmp/picoterm/rustel", pieces = "/mnt/SDCARD/picoterm/pieces";
var script = "/mnt/SDCARD/picoterm/rustel.sh", ext = ".strudel";
// what the calc can hold (picoterm.bas: LW - 4, LMAX, PNAME$)
var maxCols = 116, maxLines = 120, maxName = 12;
var logPath = dir +/+ "log", uiPath = dir +/+ "ui", maxFile = 500000, follow, readLog, readUi;
var lastLine, field, tick = 0;
// the score rustel was given: its SHA-256 and where its lines start
var rev, starts, texts, offset, lastDev = 0, pending = List.new, litAt = 0, lightUp, base94;
var baseName, run, play, show, shorten, err, failed = false;

("mkdir -p " ++ dir ++ " " ++ pieces ++ "; touch " ++ logPath ++ " " ++ uiPath).systemCmd;

// "my song.strudel" -> "mysong"
baseName = { |name|
	name = name.asString;
	if(name.endsWith(ext)) { name = name.drop(ext.size.neg) };
	name.select { |c| c.isAlphaNum or: { "_-".includes(c) } }
};
err = { |msg| ("ERROR: " ++ msg).postln; "error" };
run = { |what| (script ++ " " ++ what).unixCmd(postOutput: false) };

~rsIs = { |name| name.asString.endsWith(ext) };

play = { |lines|
	// write, then rename: rustel never sees half a score
	File.use(dir +/+ "new", "w", { |f| lines.do { |l| f.write(l ++ "\n") } });
	pending.clear;
	texts = lines;
	starts = [0] ++ lines.collect { |l| l.size + 1 }.integrate;
	("cd " ++ dir ++ " && sha256sum new > rev && mv new score.strudel").systemCmd;
	rev = File.readAllString(dir +/+ "rev").keep(64);
	run.("start");
};

~rsStop = { |now = false| pending.clear; if(File.exists(dir +/+ "pid")) { run.(if(now) { "kill" } { "stop" }) } };

~rsOpen = { |name|
	var base = baseName.(name), path = pieces +/+ base ++ ext, text, lines;
	case
	{ base.isEmpty } { err.("open NAME.strudel") }
	{ base.size > maxName } { err.("at most " ++ maxName ++ " letters before .strudel") }
	{
		if(File.exists(path).not) {
			File.use(path, "w", { |f|
				f.write("// " ++ base ++ "\nsamples(\"local:\")\nsetcps("
					++ ((~ptmClock !? { ~ptmClock.tempo }) ? 0.5).round(0.001) ++ ")\n\n$: s(\"bd*4\")\n")
			})
		};
		text = File.readAllString(path).replace("\t", "  ");
		lines = text.split($\n).collect { |l| l.reject { |c| c == $\r } };
		while { lines.notEmpty and: { lines.last.isEmpty } } { lines = lines.drop(-1) };
		// the calc would cut these, and saving would then damage the file
		case
		{ lines.size > maxLines } { err.(base ++ ext ++ " has over " ++ maxLines ++ " lines") }
		{ lines.any { |l| l.size > maxCols } } {
			err.("line " ++ (lines.detectIndex { |l| l.size > maxCols } + 1) ++ " has over " ++ maxCols ++ " characters") }
		{ lines.any { |l| l.any { |c| c.ascii < 32 or: { c.ascii > 126 } } } } {
			err.("line " ++ (lines.detectIndex { |l| l.any { |c| c.ascii < 32 or: { c.ascii > 126 } } } + 1) ++ " isn't plain ASCII") }
		{ ~pt.isNil or: { ~pt[\isUp].value.not } } { err.("the calc isn't connected") }
		{
			~pt[\piece].(base ++ ext, lines);
			~rsOnCalc = base ++ ext; ~ptmOnCalc = nil;
			"open " ++ base ++ ext ++ ": " ++ lines.size ++ " lines"
		}
	}
};

// body: "NAME.strudel\nline\nline..."
~rsSave = { |body|
	var lines = body.split($\n), base = baseName.(lines[0]);
	if(base.isEmpty) { "ERROR: save: no score name".postln } {
		File.use(pieces +/+ base ++ ext, "w", { |f| lines.drop(1).do { |l| f.write(l ++ "\n") } });
		("-> saved " ++ base ++ ext ++ ": " ++ (lines.size - 1) ++ " lines").postln;
	}
};

// A block from the calc: true if it was for rustel. calc 0.5 plays a score as
// "piece NAME.strudel\n<text>"; older ones send "piece\n<text>".
~rsTake = { |code|
	var lines = code.split($\n), head = lines[0].split($ ).reject(_.isEmpty);
	case
	{ lines.size > 1 and: { head[0] == "piece" } and: {
		if(head.size == 1) { ~rsOnCalc.notNil } { ~rsIs.(head[1]) } } } {
		{ play.(lines.drop(1)) }.defer; true }
	{ ~rsOnCalc.notNil and: { code.beginsWith("$") } } { "WARNING: F5 plays the whole score".postln; true }
	{ false }
};

// the long list of what the parser expected doesn't fit on the calc
shorten = { |msg|
	var a, b;
	msg = msg.replace("javascript: ", "").replace("TypeError: Error converting from js 'string' into type 'Pattern': ", "");
	// "... (NAME is not loaded - ...": the name is what matters
	b = msg.find(" is not loaded");
	if(b.notNil) { msg = msg.keep(b).split($().last.split($ ).last ++ " is not loaded" };
	a = msg.find("Expected "); b = msg.find(" but ");
	if(a.notNil and: { b.notNil } and: { b > a }) { msg = msg.keep(a) ++ "unexpected" ++ msg.drop(b + 4) };
	msg
};

// the text of "key":"..." in a JSON line, or nil
field = { |line, key|
	var i = line.find("\"" ++ key ++ "\":\""), out = "", c, done = false;
	if(i.isNil) { nil } {
		i = i + key.size + 4;
		while { done.not and: { i < line.size } } {
			c = line[i];
			case
			{ c == $" } { done = true }
			{ c == $\\ } { i = i + 1; out = out ++ if(line[i] == $n) { $  } { line[i] } }
			{ out = out ++ c };
			i = i + 1;
		};
		out
	}
};

// one line of rustel's output, in the calc's terms ("-> ", ERROR, WARNING)
show = { |line|
	var kind, status, text, msg, i;
	line = line.select { |c| c.ascii >= 32 and: { c.ascii <= 126 } };
	if(line.beginsWith("{\"")) {
		kind = line.copyRange(2, (line.find("\":") ? 3) - 1);
		line = line.keep(3000);   // status records are long; what we read comes first
		status = field.(line, "status");
		text = field.(line, "message");
		msg = case
		{ ["live_load", "session_recording", "audio", "local_samples", "sample_warmup", "device_settle", "score_active"].includesEqual(kind) } { nil }
		{ kind == "live" } {
			if(status == "started") { failed = false; "-> playing" } { if(status == "stopped") { "-> rustel stopped" } } }
		{ kind == "reload" } {
			case
			{ status == "rejected" } { "ERROR: " ++ shorten.(text ? "") }
			// <ipc>: rustel went back to the last good score by itself
			{ status == "installed" and: { field.(line, "path") != "<ipc>" } } { failed = false; "-> updated" } }
		{ kind == "live_error" } { if(lastLine == "-> playing") { failed = true }; "ERROR: " ++ shorten.(text ? "") }
		// nothing plays after a broken first score, and rustel keeps noticing
		{ kind == "live_recovered" } { if(failed.not) { "WARNING: " ++ (text ? "") } }
		{ kind == "log" } { text }
		{ text.notNil and: { text.contains("tail ring out") } } { nil }   // after hush
		{ text.notNil } { "WARNING: " ++ text };
	} {
		msg = case
		{ line.stripWhiteSpace.isEmpty or: { line.contains("no version information") } or: { line.beginsWith("Jack") } } { nil }
		{ line.beginsWith("Playback stopped") } { nil }
		{ line.beginsWith("Error: ") } { "ERROR: " ++ shorten.(line.drop(7)) }
		{ line };
	};
	// rustel may repeat an error on every retry
	if(msg.notNil and: { msg != lastLine or: { msg.beginsWith("-> ") } }) { msg.keep(200).postln; lastLine = msg };
};

// calls what with each new line of a growing file; empties the file when it's big
follow = { |path, what|
	var pos = File.fileSize(path), rest = "";
	{
		var size = File.fileSize(path), f, str, i, from = 0;
		if(size < pos) { pos = 0; rest = "" };
		if(size > pos) {
			f = File(path, "r"); f.seek(pos, 0);
			str = String.newClear(size - pos); f.read(str); f.close;
			pos = size; rest = rest ++ str;
			while { (i = rest.find("\n", offset: from)).notNil } {
				if(i > from) { what.(rest.copyRange(from, i - 1)) };
				from = i + 1;
			};
			rest = rest.copyToEnd(from);
		} {
			if(size > maxFile and: { rest.isEmpty }) { (": > " ++ path).systemCmd; pos = 0 };
		};
	}
};
readLog = follow.(logPath, show);

readUi = follow.(uiPath, { |line|
	var e, dev, now = Main.elapsedTime;
	if(rev.notNil and: { line.contains("{\"ui_events\"") } and: { line.contains(rev) }) {
		e = line.parseJSON["ui_events"];
		dev = e["device_time"].asFloat;
		// device time to our time: the fastest delivery is the closest guess
		if(offset.isNil or: { dev < lastDev }) { offset = now - dev } { offset = min(offset + 0.0002, now - dev) };
		lastDev = dev;
		e["events"].do { |x|
			pending.add([x["target_time"].asFloat + offset, x["duration_seconds"].asFloat, x["context"].collect { |c| c.collect(_.asInteger) }]);
		};
		while { pending.size > 400 } { pending.removeAt(0) };
	};
});

base94 = { |n| [n div: 94, n % 94] };
lightUp = {
	var now = Main.elapsedTime, due, spans = Dictionary.new, bytes = List.new;
	// at most 14 times a second, so the calc has time for its keys
	if(pending.notEmpty and: { now - litAt > 0.07 }) {
		due = pending.select { |p| p[0] <= (now + 0.03) };
		if(due.notEmpty) {
			pending = pending.reject { |p| p[0] <= (now + 0.03) };
			due.do { |p|
				if(now - p[0] < 0.2) {
					// shorter than the note, so a repeated one blinks
					p[2].do { |c| spans[c] = max(spans[c] ? 0, (p[1] * 0.6).clip(0.08, 1.8)) };
				};
			};
			spans.keysValuesDo { |c, dur|
				var line = (starts.indexOfGreaterThan(c[0]) !? (_ - 1)), col, len;
				if(line.notNil and: { line < texts.size } and: { bytes.size < 240 }) {
					col = c[0] - starts[line];
					len = min(c[1] - c[0], texts[line].size - col).clip(0, 93);
					if(len > 0) { bytes.addAll(base94.(line) ++ base94.(col) ++ [len, (dur * 50).asInteger.clip(1, 93)]) };
				};
			};
			if(bytes.notEmpty) { ~pt[\light].(bytes.collect(_ + 160).asArray); litAt = now };
		};
	};
};

~rsPoll = {
	tick = tick + 1;
	if(tick % 3 == 0) { readUi.() };
	if(tick % 10 == 0) { readLog.() };
	lightUp.();
};

// stop-all (F3) is for rustel too
if(~rsCmdPeriod.notNil) { CmdPeriod.remove(~rsCmdPeriod) };
~rsCmdPeriod = { ~rsStop.(true) };
CmdPeriod.add(~rsCmdPeriod);
"[picoterm] rustel ready: open NAME.strudel".postln;
)
