// Strudel scores on the calc, played by rustel (see rustel.sh). Loaded by
// picoterm.scd after mini.scd.
//
// A score is pieces/NAME.strudel. `open NAME.strudel` shows it in the calc's
// piece view; playing it writes the whole text to /tmp/picoterm/rustel/score.strudel,
// which rustel reloads. A score that doesn't work leaves the last good one playing.
// mini.scd calls ~rsOpen, ~rsSave and ~rsStop; picoterm.scd calls ~rsTake for
// every block from the calc and ~rsPoll from its loop.
(
var dir = "/tmp/picoterm/rustel", pieces = "/mnt/SDCARD/picoterm/pieces";
var script = "/mnt/SDCARD/picoterm/rustel.sh", ext = ".strudel";
// what the calc can hold (picoterm.bas: LW - 4, LMAX, PNAME$)
var maxCols = 116, maxLines = 120, maxName = 12;
var logPath = dir +/+ "log", logPos, rest = "", lastLine;
var baseName, run, play, show, shorten, err, failed = false;

("mkdir -p " ++ dir ++ " " ++ pieces ++ "; touch " ++ logPath).systemCmd;
logPos = File.fileSize(logPath);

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
	("mv " ++ dir +/+ "new" ++ " " ++ dir +/+ "score.strudel").systemCmd;
	run.("start");
};

~rsStop = { |now = false| if(File.exists(dir +/+ "pid")) { run.(if(now) { "kill" } { "stop" }) } };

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
	a = msg.find("Expected "); b = msg.find(" but ");
	if(a.notNil and: { b.notNil } and: { b > a }) { msg = msg.keep(a) ++ "unexpected" ++ msg.drop(b + 4) };
	msg
};

// one line of rustel's output, in the calc's terms ("-> ", ERROR, WARNING)
show = { |line|
	var i, msg;
	line = line.select { |c| c.ascii >= 32 and: { c.ascii <= 126 } };
	msg = case
	{ line.stripWhiteSpace.isEmpty } { nil }
	{ ["no version information", "Audio out", "JackMessageBuffer", "Load: healthy"].any { |x| line.contains(x) } } { nil }
	{ line.beginsWith("Started ") } { failed = false; "-> playing" }
	{ line.beginsWith("Updated ") } { failed = false; "-> updated" }
	// nothing plays after a broken first score, and rustel keeps noticing
	{ failed and: { line.contains("fell behind") } } { nil }
	{ line.beginsWith("Playback stopped") } { "-> rustel stopped" }
	{ line.beginsWith("Update failed for ") } {
		i = line.find(": ");
		"ERROR: " ++ shorten.(line.copyToEnd((i ? -2) + 2)) }
	{ line.beginsWith("Error: ") } { if(lastLine == "-> playing") { failed = true }; "ERROR: " ++ shorten.(line.drop(7)) }
	{ line.beginsWith("warning: ") } { "WARNING: " ++ line.drop(9) }
	{ line };
	// rustel may repeat an error on every retry
	if(msg.notNil and: { msg != lastLine or: { msg.beginsWith("-> ") } }) { msg.keep(200).postln; lastLine = msg };
};

~rsPoll = {
	var size = File.fileSize(logPath), f, str, i;
	if(size < logPos) { logPos = 0; rest = "" };
	if(size > logPos) {
		f = File(logPath, "r"); f.seek(logPos, 0);
		str = String.newClear(size - logPos); f.read(str); f.close;
		logPos = size; rest = rest ++ str;
		while { (i = rest.indexOf($\n)).notNil } {
			show.(if(i > 0) { rest.copyRange(0, i - 1) } { "" });
			rest = rest.copyToEnd(i + 1);
		};
	};
};

// stop-all (F3) is for rustel too
if(~rsCmdPeriod.notNil) { CmdPeriod.remove(~rsCmdPeriod) };
~rsCmdPeriod = { ~rsStop.(true) };
CmdPeriod.add(~rsCmdPeriod);
"[picoterm] rustel ready: open NAME.strudel".postln;
)
