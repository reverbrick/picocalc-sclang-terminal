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
//
// Sliders: the score's `slider(value, min, max)`s are listed in /tmp/picoterm/sliders
// for BrickCollider's SCORE page. It sends /picoterm/slider SERIAL INDEX VALUE; the
// value goes to rustel, and into the text on the calc.
//
// Tempo and bar: picoterm's clock and rustel follow each other, so mini tracks
// and a score play together (see sync).
//
// Sound: rustel plays into scsynth's inputs, and node 2801 passes it on, ahead of
// BrickCollider's bc_master (LEVEL, limiter).
(
var dir = "/tmp/picoterm/rustel", pieces = "/mnt/SDCARD/picoterm/pieces";
var script = "/mnt/SDCARD/picoterm/rustel.sh", ext = ".strudel";
// what the calc can hold (picoterm.bas: LW - 4, LMAX, PNAME$)
var maxCols = 116, maxLines = 120, maxName = 12;
var logPath = dir +/+ "log", uiPath = dir +/+ "ui", maxFile = 500000, follow, readLog, readUi, numAt, pairsAt;
var lastLine, field, tick = 0;
// the score rustel was given: its SHA-256 and where its lines start
var rev, starts, texts, offset, lastDev = 0, pending = List.new, litAt = 0, lightUp, base94;
// another song fades the one before: seconds, the number of the last fade, is one on?
var fadeSecs = 4, fades = 0, fadeFrom = 0, fading = false, same = false, fadeOld, startFade, endFade, usesOwn, own = "/mnt/SDCARD/picoterm/own";
var baseName, run, play, playText, show, shorten, err, failed = false;
var ended, ctl, ctlPath = dir +/+ "ctl", hasIn, node = 2801, amp;
var layout, wanted = Dictionary.new, askedAt = 0, waiting = false, serial = 0, slidersPath = "/tmp/picoterm/sliders";
var takeLayout, sliderName, sendSliders, writeBack, wroteAt = 0, dropSliders, numAfter;
var refire = false;
var ahead = 0.7;
// a score asked for before the calc reported in: opened when it does
var waitOpen, waitTill = 0;
// lanes.scd: the text rustel has (sent), where its lines are on the calc, and which
// lanes play until which bar
// turn: with "// phrase:" in the score, how late the scene that plays is, and where the next one starts
var turn = [0, nil], onPhrase;
var sent, lanes, plan, seenCycle, seenAt, seenCps, flushedAt = 0, barNow, hist, dice, rest;
// the song (lanes.scd) that plays: x: the song, start: its first bar, name: the score's,
// base: the lanes' marks when it started, part: what was announced, until: how far the plan goes
var song, pollSong, moveTo, sliderNames, setSlider, writeSliders, literal, shownAt = 0, touchedAt = 0;
// sliders that a song moves: number of the `slider(` in the text -> the value rustel has.
// grabbed: those moved by hand since the song started
var moved = Dictionary.new, grabbed = Set.new;
// Ctrl+1 to 9: lanes muted by command, without a new text. sentWant: the lanes that the
// marks of the last text let play, ids: rustel's number of each lane
var held = Set.new, sentWant, ids, holdFast, sameText, nIn, routes, route;
// what Ctrl+T and Ctrl+F play until which bar
var showParts, pollParts, partsHead, partsText, partsPath = "/tmp/picoterm/parts";
var setAt, clearFx, throwEnd = [0, 0, 0, 0], fillEnd = 0, fillKind = 0;
// the mixer settings in the score: mix: what ~rsSong.parseMix found, name: the score's,
// scene: the one that plays by hand, next: [bar, scene] that is to come, text: as written last
var mix, pollMix, mixSerial = 0, mixPath = "/tmp/picoterm/mix", mixWas = false;   // mixWas: the mixer holds settings of a score
var sync, align = \off, seen = 0, phase, sentTempo, sentTempoAt = -10, lead = -0.008, busy, pollTempo, restartAt = 0;
// rustel's notes sound this much later than its reports say, next to scsynth's (measured on
// a recording: 18.5 ms earlier)
var lag = -0.0185;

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

// The tempo in the text of a score (gen.scd writes it, `tempo 130` on the calc changes it):
// "// tempo 84 (made for 78 to 92)". An older score only says what suits it: the middle of
// that, if the tempo now is far off. In beats per minute, nil if it says nothing
~rsTempoOf = { |lines|
	var head = lines.keep(16), now = ~ptmClock.tempo * 240, m;
	if(lines.any { |l| l.beginsWith("setcps(") }) { nil } {
		m = head.collect { |l| l.findRegexp("^// tempo ([0-9]+(\\.[0-9]+)?)") }.detect(_.notEmpty);
		if(m.notNil) { m[1][1].asFloat.clip(20, 300) } {
			m = head.collect { |l| l.findRegexp("^// made for tempo ([0-9]+) to ([0-9]+)") }.detect(_.notEmpty);
			m !? { ~rsFitTempo.(m[1][1].asFloat, m[2][1].asFloat, now, { (m[1][1].asFloat + m[2][1].asFloat / 2).round }) }
		}
	}
};
// the tempo now, if it suits a style made for lo to hi; else what `other` says
~rsFitTempo = { |lo, hi, now, other| if(now >= (lo * 0.95) and: { now <= (hi * 1.05) }) { now } { other.value } };

// the cycle that sounds now
barNow = { if(seenCycle.notNil) { seenCycle + ((Main.elapsedTime - seenAt) * seenCps) } };

// how: \play, \live (a change while it plays: lanes start and stop on the next bar),
// \hold (they do so at once) or \scene (a scene key: on the next bar, and it ends a song)
play = { |lines, how = \play|
	var new = ~rsLanes.parseLanes(lines), bpm = if(how == \play and: { busy.().not }) { ~rsTempoOf.(lines) };
	// F5: the score's own tempo. Not under mini tracks that play
	if(bpm.notNil and: { absdif(bpm / 240, ~ptmClock.tempo) > 0.0002 }) {
		~ptmClock.tempo = bpm / 240; ("-> tempo " ++ bpm.round(0.1)).postln };
	if(how == \hold and: { holdFast.(lines, new, ~rsLanes.whichPlay(new)) }) { nil } { playText.(lines, how) }
};
// does the score name a bank of own recordings (as rustel.sh's folder())?
usesOwn = { |lines|
	var banks = (own +/+ "*/").pathMatch.collect { |p| p.basename };
	lines.any { |l|
		var i = l.find("//");
		(if(i.notNil) { l.keep(i) } { l }).findRegexp("[A-Za-z0-9_]+").any { |m| banks.includesEqual(m[1]) }
	}
};
// Another score, and one of the two has own recordings. Those are many bars long: rustel would
// let the old one ring to its end, and the new one be silent until its next round. So the
// old player plays on in pair 3, losing its low end, while a new one starts. At bar 0 of that
// the old one stops and its last beat echoes away. The new one stays out of pair 3 until then
fadeOld = { |reload = false|
	if(fading) { (script ++ " endfade").systemCmd };   // the one before that: gone now
	if(nIn >= 8) {
		16.do { |o| ctl.("\"kind\":\"orbit_output\",\"orbit\":" ++ o ++ ",\"pair\":3") };
		fading = true; fades = fades + 1;
		(script ++ " fade").systemCmd;
		// a reload: the same song, so the old one stays whole until the new one starts, then hands over at once
		same = reload; s.sendMsg("/n_set", node, \hand, 0, \old, 1, \sweep, if(reload) { 0 } { 1 }, \beat, (0.25 / (seenCps ? 0.5)).clip(0.2, 1));
		if(reload) { SystemClock.sched(0.15, { s.sendMsg("/n_set", node, \hand, 1); nil }) };
		{ |nr| SystemClock.sched(12, { { startFade.(nr) }.defer; nil }) }.(fades);   // if the new one doesn't play
	} { (script ++ " kill").systemCmd };
	mixWas = mixWas or: { mix.notNil and: { mix[\reset] != true } and: { mix[\used] or: { mix[\was] == true } } };   // the next song has to undo them
	refire = false; song = nil; plan = nil; mix = nil; moved.clear; held.clear; pending.clear; ids = nil;
};
startFade = { |nr, wait = 0|
	if(fading and: { nr == fades } and: { fadeFrom != nr }) {
		fadeFrom = nr;
		SystemClock.sched(wait, { if(fading and: { nr == fades }) { if(same.not) { s.sendMsg("/n_set", node, \old, 0, \t_drop, 1) } }; nil });
		SystemClock.sched(wait + fadeSecs + 0.3, { { endFade.(nr) }.defer; nil });
	}
};
endFade = { |nr|
	if(fading and: { nr == fades }) {
		fading = false;
		(script ++ " endfade").systemCmd;
		s.sendMsg("/n_set", node, \old, 1, \sweep, 0, \hand, 0);
		if(nIn >= 8 and: { File.exists(dir +/+ "pid") }) { route.().do { |g, o| ctl.("\"kind\":\"orbit_output\",\"orbit\":" ++ o ++ ",\"pair\":" ++ g) } };
	}
};
// The bar for a change in a score with phrases. bar: the next one that can be. A scene key
// waits for the end of the phrase; the same key once more means now
onPhrase = { |lines, how, want, old, cyc, bar|
	var scenes = ~rsSong.parseMix(lines, want.size)[\scenes], now, len, next, nameOf;
	nameOf = { |on| [\a, \b, \c, \d].indexOf([\a, \b, \c, \d].detect { |k| scenes[k] == on.asArray }) };
	if(turn[1].notNil and: { turn[1] <= cyc }) { turn = [turn[1], nil] };
	next = turn[1] !? { |b| if(bar.isNil or: { b >= bar }) { b } };
	case
	{ how != \scene } { next ? bar }    // a mute while a scene waits: together with it
	{
		now = old.collect { |p| var on = p[0]; p[1].do { |b| if(b <= cyc) { on = on.not } }; on };
		len = ~rsLanes.phraseOf(lines, nameOf.(now));
		len.isNil
	} { turn = [turn[0], nil]; bar }
	{ now == want } { if(next.notNil) { turn = [turn[0], nil]; "-> it stays".postln }; bar }
	{
		if(next.isNil or: { sentWant != want }) {
			next = turn[0] + (((bar - turn[0]) / len).ceil.asInteger * len);   // the next end of a phrase
		} { next = bar };
		turn = [turn[0], next];
		if(next > bar) { ("-> in " ++ (next - cyc).ceil.asInteger ++ " bars. Again: now").postln };
		next
	}
};
playText = { |lines, how|
	var other = if([\play, \scene].includes(how) and: { File.exists(dir +/+ "pid") }) {
		if(mix.notNil and: { mix[\name] != ~rsOnCalc } and: { usesOwn.(lines) or: { texts.notNil and: { usesOwn.(texts) } } }) { fadeOld.() } {
			// F5 after new recordings were sent: rustel has old copies, so a new one starts and the old one fades, as between songs
			if(how == \play and: { usesOwn.(lines) } and: { (script ++ " stale").systemCmd == 0 }) { "-> new recordings".postln; fadeOld.(true) }
		}
	};
	var running = File.exists(dir +/+ "pid"), new = ~rsLanes.parseLanes(lines), want = ~rsLanes.whichPlay(new), cyc = barNow.(), bar, old;
	var x = ~rsSong.parseSong(lines, new.size), same, start, hold, full, was = rev, fresh = running.not, found;
	// rustel still runs from before this file was loaded again: we don't know its bar, and
	// a song would start in the past. A new one starts at bar 0
	if(running and: { plan.isNil }) { (script ++ " kill").systemCmd; running = false; fresh = true; cyc = nil };
	if(x.isString) { err.(x); x = nil };
	if(x.notNil and: { new.any { |l| l[\last].isNil } }) { err.("song: a lane ends in ; or its brackets don't close"); x = nil };
	same = running and: { plan.notNil } and: { cyc.notNil } and: { new.every { |l| l[\last].notNil } }
		and: { new.collect(_[\name]).asArray == lanes.collect(_[\name]).asArray };
	if(same) {
		// lanes muted by command are silent already, and stay so until the new text has them
		old = plan.collect { |p, i| if(held.includes(i)) { [false, []] } { p } };
		// rustel needs `ahead` seconds to take a new text
		if(how != \hold) { bar = (cyc + (ahead * seenCps)).ceil.asInteger };
		// a played text with other marks starts at once, unless it is what we wait for
		if(how == \play and: { song.isNil } and: { want != old.collect { |p| if(p[1].size.odd) { p[0].not } { p[0] } } }) { bar = nil };
	};
	if(running.not) { turn = [0, nil] };
	if(same and: { song.isNil or: { song[\x][\parts].isEmpty } or: { how == \scene } }) { bar = onPhrase.(lines, how, want, old, cyc, bar) };
	// a song starts with F5, goes on after changes, and ends with a scene key
	// (its moves go on: sliders don't jump back)
	if(how == \scene and: { song.notNil } and: { song[\x][\parts].notEmpty }) { song[\off] = true; "-> song off: F5 starts it again".postln };
	if(song.notNil and: { song[\off] == true }) { if(how == \play) { song = nil } { x !? { x[\parts] = [] } } };
	if(running.not or: { song.notNil and: { song[\name] != ~rsOnCalc } }) { song = nil };
	if(x.isNil or: { song.isNil and: { how != \play } }) { song = nil } {
		if(song.isNil) {
			start = if(running and: { cyc.notNil }) { (cyc + (ahead * seenCps)).ceil.asInteger } { 0 };
			fresh = true;
			song = (start: start, name: ~rsOnCalc, base: want); moved.clear; grabbed.clear;
			if(x[\parts].notEmpty) { bar = start };
		};
		song[\x] = x;
		if(song[\base].size != want.size) { song[\base] = want };
	};
	if(song.isNil) { moved.clear };
	if(song.notNil and: { x[\parts].notEmpty }) {
		cyc = cyc ? 0;
		hold = want.collect { |w, i| if(w == song[\base][i]) { nil } { w } };
		full = ~rsSong.planSong(x, song[\start], if(running) { cyc } { 0 }, hold);
		song[\until] = full[1];
		plan = if(same) { ~rsSong.joinPlans(old, full[0], cyc, bar ? cyc) } { full[0] };
	} {
		plan = ~rsPlan.(old, want, cyc, bar);
	};
	lanes = new;
	// a start sets the whole mixer; changes while it plays only what is different
	if(mix.isNil or: { mix[\name] != ~rsOnCalc }) { fresh = true };
	found = ~rsSong.parseMix(lines, new.size); found[\name] = ~rsOnCalc;
	found[\used] = found[\base].notEmpty or: { [\a, \b, \c, \d].any { |k| found[k].notNil } }
		or: { x.notNil and: { x[\moves].any { |m| ~rsSong.isMixer(m[\name]) } } };
	mix !? { found[\scene] = mix[\scene]; found[\text] = mix[\text]; found[\was] = mix[\used] or: { mix[\was] == true } };
	// another song that names no settings, after one that did: one setting at its default makes
	// the mixer set everything else back too (the echo of the last song, knobs turned by hand)
	if((mix.isNil or: { mix[\name] != ~rsOnCalc }) and: { found[\used].not } and: { mixWas or: { found[\was] == true } }) {
		found[\base] = List[["low_cut", "0"]]; found[\used] = true; found[\reset] = true; mixWas = false } {
		if(found[\used]) { mixWas = true } };
	if([\play, \scene].includes(how)) {
		found[\next] = [if(running) { bar } { nil } ? 0, [\a, \b, \c, \d].detect { |k| found[\scenes][k] == want.asArray }] };
	mix = found;
	if(fresh) { mixSerial = mixSerial + 1 };
	// each group of lanes has its own output; only a score without orbits gets them added
	routes = if(nIn >= 8) { ~rsLanes.groupsFor(lines, lanes) };
	sent = ~rsLanes.compileFor(lines, lanes, plan, if(routes.notNil and: { routes[\free] }) { routes[\lanes] }, turn);
	sentWant = want;
	if(song.notNil) { moveTo.(lines, cyc ? 0) };
	showParts.(lines);
	// write, then rename: rustel never sees half a score
	File.use(dir +/+ "new", "w", { |f| sent[\lines].do { |l| f.write(l ++ "\n") } });
	pending.clear;
	texts = lines;
	starts = [0] ++ sent[\lines].collect { |l| l.size + 1 }.integrate;
	("cd " ++ dir ++ " && sha256sum new > rev && mv new score.strudel").systemCmd;
	rev = File.readAllString(dir +/+ "rev").keep(64);
	if(running and: { rev == was } and: { ids.notNil }) {
		// rustel has this very text, and won't list its lanes again
		held.do { |i| ids[i] !? { |id| ctl.("\"kind\":\"lane_mute\",\"lane\":" ++ id ++ ",\"muted\":false") } };
		held.clear;
	} { ids = nil };
	layout !? { layout[\sliders].do { |x| x[\cur] = x[\orig]; x[\next] = nil } };
	if(running.not) {
		seenCycle = nil;
		clearFx.();
		// a new start: rustel's bar has to be lined up with ours
		align = \start; seen = 0; phase = nil; offset = nil;
		sentTempo = ~ptmClock.tempo; sentTempoAt = -10;
		// silent until then, if mini tracks are playing
		amp.(if(busy.()) { 0 } { 1 });
	};
	run.("start " ++ ~ptmClock.tempo ++ " " ++ if(running.not) { route.().collect { |g, o| o.asString ++ ":" ++ g }.join(",") } { "" });
};
// the group of each of rustel's 16 orbits (0: the first output, also for what isn't assigned)
route = { (0 .. 15).collect { |o| var g = (routes !? { routes[\routes][o] }) ? 0; if(fading and: { g == 3 }) { 0 } { g } } };

~rsStop = { |now = false|
	refire = false; song = nil; moved.clear; held.clear; ids = nil; clearFx.();
	pending.clear; align = \off; dropSliders.();
	if(now and: { fading }) { fading = false; run.("endfade") };
	if(File.exists(dir +/+ "pid")) { run.(if(now) { "kill" } { "stop" }) }
};

// Mutes at once (Ctrl+1 to 9) need no new text: rustel mutes the lanes by command, and lets
// them play again at the next press. False if that isn't possible: a lane that is
// silent in rustel's text has to play, or something else changed
sameText = { |a, b|
	// without marks, and without the sliders' values: rustel has those already
	var plain = { |lines| var t = lines.copy;
		~rsLanes.parseLanes(lines).do { |x| t[x[\line]] = lines[x[\line]].keep(x[\at]) ++ x[\name] ++ lines[x[\line]].drop(x[\at] + x[\label].size) };
		t.join("\n").split($().inject([""], { |acc, p| if(acc.last.endsWith("slider")) { acc ++ [p.drop(p.find(",") ? 0)] } { acc ++ [p] } }).join("(") };
	plain.(a) == plain.(b)
};
holdFast = { |lines, new, want|
	var ok = File.exists(dir +/+ "pid") and: { ids.notNil } and: { sentWant.notNil } and: { want.size == sentWant.size }
		and: { want.every { |w, i| w.not or: { sentWant[i] } } }                         // none starts that wasn't playing
		and: { want.every { |w, i| w or: { sentWant[i].not } or: { ids[i].notNil } } }
		and: { sameText.(lines, texts) };
	if(ok) {
		want.do { |w, i|
			if(sentWant[i] and: { w == held.includes(i) }) {
				ctl.("\"kind\":\"lane_mute\",\"lane\":" ++ ids[i] ++ ",\"muted\":" ++ w.not);
				if(w) { held.remove(i) } { held.add(i) };
			};
		};
		pending.clear;
	};
	ok
};

// this may be the end of an earlier run, after a quick hush and play
ended = {
	if((script ++ " status").unixCmdGetStdOut.contains("running").not) {
		File.delete(dir +/+ "pid"); align = \off; dropSliders.(); song = nil; moved.clear; held.clear; ids = nil;
	};
};

~rsOpen = { |name|
	var base = baseName.(name), path = pieces +/+ base ++ ext, text, lines, old;
	waitOpen = nil;
	case
	{ base.isEmpty } { err.("open NAME.strudel") }
	{ base.size > maxName } { err.("at most " ++ maxName ++ " letters before .strudel") }
	{
		// played, but never saved: its last version
		if(File.exists(path).not) { old = ~rsHist.lastText(base) };
		if(File.exists(path).not and: { old.isNil }) {
			File.use(path, "w", { |f|
				f.write("// " ++ base ++ "\nsamples(\"local:\")\nsetcps("
					++ ((~ptmClock !? { ~ptmClock.tempo }) ? 0.5).round(0.001) ++ ")\n\n$: s(\"bd*4\")\n")
			})
		};
		text = (if(old.notNil) { old.join("\n") } { File.readAllString(path) }).replace("\t", "  ");
		lines = text.split($\n).collect { |l| l.reject { |c| c == $\r } };
		while { lines.notEmpty and: { lines.last.isEmpty } } { lines = lines.drop(-1) };
		// the calc would cut these, and saving would then damage the file
		case
		{ lines.size > maxLines } { err.(base ++ ext ++ " has over " ++ maxLines ++ " lines") }
		{ lines.any { |l| l.size > maxCols } } {
			err.("line " ++ (lines.detectIndex { |l| l.size > maxCols } + 1) ++ " has over " ++ maxCols ++ " characters") }
		{ lines.any { |l| l.any { |c| c.ascii < 32 or: { c.ascii > 126 } } } } {
			err.("line " ++ (lines.detectIndex { |l| l.any { |c| c.ascii < 32 or: { c.ascii > 126 } } } + 1) ++ " isn't plain ASCII") }
		{ ~pt.isNil or: { ~pt[\isUp].value.not } } {
			waitOpen = name; waitTill = Main.elapsedTime + 10;
			"waiting for the calc" }
		{
			~pt[\piece].(base ++ ext, lines);
			if(old.notNil) { ~pt[\unsaved].value };
			showParts.(lines);
			~rsOnCalc = base ++ ext; ~ptmOnCalc = nil;
			File.use("/tmp/picoterm/piece", "w", { |f| f.write(base ++ ext) });   // BrickCollider's PATCHES list marks it
			"open " ++ base ++ ext ++ ": " ++ lines.size ++ " lines"
				++ if(old.notNil) { " (not saved yet: Ctrl+S)" } { "" }
				++ if(~rsHist.hasNewer(base, lines)) { "\nWARNING: a later version wasn't saved: Ctrl+N" } { "" }
		}
	}
};

// recent, recent dub: the scores played last. * = not saved
~rsRecent = { |what|
	var names = ~rsHist.names.select { |n| what.isNil or: { n.beginsWith(what) } }.keep(12);
	if(names.isEmpty) { "nothing played yet" } {
		names.collect { |n| n ++ if(File.exists(pieces +/+ n ++ ext)) { "" } { "*" } }.join(" ").postln;
		"open NAME   (* = not saved)"
	}
};

// show a score that isn't a file yet (gen.scd). If one is playing, the new one
// takes over: press F5 on the calc once it has all the lines
~rsShow = { |name, lines|
	if(~pt.isNil or: { ~pt[\isUp].value.not }) { err.("the calc isn't connected") } {
		pending.clear;
		~pt[\piece].(name ++ ext, lines);
		showParts.(lines);
		~rsOnCalc = name ++ ext; ~ptmOnCalc = nil;
		File.use("/tmp/picoterm/piece", "w", { |f| f.write(name ++ ext) });
		refire = File.exists(dir +/+ "pid");
		name ++ if(refire) { "" } { ": F5 plays it" }
	}
};

// the version before or after the text on the calc, which is kept too
hist = { |name, lines, way|
	var v;
	if(lines.every(_.isEmpty)) { err.("nothing to go back from") } {
		v = ~rsHist.stepText(name, lines, if(way == "back") { -1 } { 1 });
		if(v.isNil) { if(way == "back") { "this is the oldest version" } { "this is the newest version" } } {
			pending.clear;
			~pt[\piece].(name ++ ext, v[2]); ~pt[\unsaved].value;
			refire = File.exists(dir +/+ "pid");
			name ++ ": version " ++ v[0] ++ " of " ++ v[1]
		}
	}
};

// new lanes for all but those in "// keep: kick bass" (without that line: these two). What was
// there is the version before: Ctrl+P
rest = { |name, lines|
	var all = ~rsLanes.parseLanes(lines), keep = lines.detect { |l| l.beginsWith("// keep:") }, now = lines, done = 0;
	keep = if(keep.isNil) { ["kick", "bass"] } { keep.drop(8).split($ ).reject(_.isEmpty) };
	case
	{ ~genLane.isNil } { err.("gen isn't loaded") }
	{ all.any { |x| x[\last].isNil } } { err.("a lane doesn't end: check its brackets") }
	{
		all.collect(_[\name]).do { |n|
			var ls = ~rsLanes.parseLanes(now), x = ls.detect { |y| y[\name] == n }, new;
			if(keep.includesEqual(n).not) {
				new = ~genLane.(now, ls, x);
				if(new.isString.not) { now = now.keep(x[\line]) ++ new ++ now.drop(x[\last] + 1); done = done + 1 };
			};
		};
		case
		{ done == 0 } { err.("no lane here that gen can write") }
		{ now.size > maxLines } { err.("no room: over " ++ maxLines ++ " lines") }
		{
			~rsHist.keepText(name, lines); ~rsHist.keepText(name, now);
			pending.clear;
			~pt[\piece].(name ++ ext, now); ~pt[\unsaved].value;
			refire = File.exists(dir +/+ "pid");
			"kept " ++ keep.join(" ") ++ ", " ++ done ++ " new (Ctrl+P: as before)"
		}
	}
};

// a new lane in place of the one around line `at` (gen.scd)
dice = { |lines, at|
	var all = ~rsLanes.parseLanes(lines), x = all.reverse.detect { |y| y[\line] <= at }, new;
	case
	{ ~genLane.isNil } { err.("gen isn't loaded") }
	{ x.isNil } { err.("no lane here") }
	{ x[\last].isNil } { err.("this lane doesn't end: check its brackets") }
	{
		new = ~genLane.(lines, all, x);
		if(new.isString) { err.(new) } {
			~pt[\lane].(x[\line], x[\last] - x[\line] + 1, new);
			"new " ++ x[\name] ++ " (Ctrl+Z: the old one)"
		}
	}
};

// ---------------------------------------------------------------- parts on the Brick
// BrickCollider shows the song's parts and the scenes of the open score (SELECT: PARTS), from
// /tmp/picoterm/parts: "PART PERCENT SCENE", a line per part and scene, "end"
showParts = { |lines|
	var n = ~rsLanes.parseLanes(lines).size, x = ~rsSong.parseSong(lines, n), m = ~rsSong.parseMix(lines, n);
	partsHead = if(x.isString or: { x.isNil }) { "" } { x[\parts].collect { |p| "part " ++ p[\name] ++ " " ++ p[\bars] ++ "\n" }.join }
		++ [\a, \b, \c, \d].collect { |k| m[\scenes][k] !? { |on| "scene " ++ k.asString.toUpper ++ " " ++ on.count { |y| y } ++ "\n" } ? "" }.join;
	pollParts.();
};
pollParts = {
	var cyc, part, t, text, cur = 0, percent = 0, scene = "-";
	if(partsHead.notNil) {
		cyc = if(File.exists(dir +/+ "pid")) { barNow.() };
		if(cyc.notNil) {
			if(song.notNil and: { song[\x][\parts].notEmpty }) {
				part = ~rsSong.partAt(song[\x], song[\start], cyc);
				part !? { t = cyc - song[\start] - (part[2] * song[\x][\len]); cur = part[0] + 1; scene = part[1][\name];
					percent = ((t - part[1][\at]) / part[1][\bars] * 100).clip(0, 100).round(2).asInteger };
			} { mix !? { mix[\scene] !? { |k| scene = k.asString.toUpper } } };
		};
		text = [cur, percent, scene].join(" ") ++ "\n" ++ partsHead ++ "end\n";
		if(text != partsText) { File.use(partsPath, "w", { |f| f.write(text) }); partsText = text };
	};
};
// part 3: the song goes on from there at the next bar, and starts if it doesn't play
~rsPart = { |n|
	var x, bar, part;
	if(File.exists(dir +/+ "pid").not or: { barNow.().isNil } or: { texts.isNil }) { err.("F5 first: no score plays") } {
		x = ~rsSong.parseSong(texts, ~rsLanes.parseLanes(texts).size);
		part = if(x.notNil and: { x.isString.not }) { x[\parts][n.asInteger - 1] };
		if(part.isNil or: { n.asInteger < 1 }) { err.("this song has no part " ++ n) } {
			if(song.isNil or: { song[\off] == true }) { play.(texts, \play) };
			if(song.isNil) { err.("the song can't start") } {
				bar = (barNow.() + (ahead * seenCps)).ceil.asInteger;
				song[\start] = bar - part[\at]; song[\part] = nil;
				play.(texts, \live);
				"part " ++ n ++ ": " ++ part[\name] ++ " from the next bar"
			}
		}
	}
};
// The mixer as it is now for scene D: what differs from the score's `// mix:` goes into its
// "// mix D:" lines. list: "name value default?" per line (from BrickCollider)
~rsKeepMix = { |scene, list|
	var now = texts, n, m, base = Dictionary.new, want = List.new, moving, pre, have, out = List.new, plain;
	scene = scene.asString.toUpper;
	plain = { |v| if(v.every { |c| c.isDecDigit or: { "+-.".includes(c) } }) { v = v.asFloat.round(0.01); if(v.frac.abs < 0.005) { v.round.asInteger.asString } { v.asString } } { v.toLower } };
	if(now.isNil) { err.("F5 first: no score plays") } {
		n = ~rsLanes.parseLanes(now).size; m = ~rsSong.parseMix(now, n);
		m[\base].do { |p| base[p[0]] = plain.(p[1]) };
		moving = ~rsSong.parseSong(now, n); moving = if(moving.isNil or: { moving.isString }) { [] } { moving[\moves].collect(_[\name]) };
		list.split($\n).do { |l|
			var w = l.split($ );
			if(w.size == 3 and: { moving.includesEqual(w[0]).not }) {
				w[1] = plain.(w[1]);
				if(if(base[w[0]].isNil) { w[2] == "0" } { base[w[0]] != w[1] }) { want.add(w[0] ++ " " ++ w[1]) };
			};
		};
		pre = "// mix " ++ scene ++ ":";
		have = now.count { |l| l.beginsWith(pre) };
		want.do { |w| if(out.isEmpty or: { out.last.size + w.size > 70 }) { out.add(pre) }; out[out.size - 1] = out.last ++ " " ++ w };
		while { out.size < have } { out.add(pre) };
		if(out.isEmpty) { "scene " ++ scene ++ " sounds like the score's own mix" } {
			out.do { |l, i| ~pt[\setLine].(i + 1, pre, l) };
			"the mix is in scene " ++ scene ++ " now: Ctrl+S keeps it"
		}
	}
};
OSCdef(\rsPart, { |msg| { ("-> " ++ ~rsPart.(msg[1])).postln }.defer }, '/picoterm/part').permanent_(true);
OSCdef(\rsMix, { |msg| { ("-> " ++ ~rsKeepMix.(msg[1], msg[2].asString)).postln }.defer }, '/picoterm/mix').permanent_(true);
OSCdef(\rsScene, { |msg| { ~pt[\scene].("ABCD".indexOf(msg[1].asString[0]) + 1) }.defer }, '/picoterm/scene').permanent_(true);

// ---------------------------------------------------------------- throw and fill
// They are played by bc_score (BrickCollider), which reads control buses 16025 on, so no
// knob moves and nothing has to be put back. Rustel sounds `lag` from what it reports.
setAt = { |cycle, bus, v| s.sendBundle(max(0, (cycle - barNow.()) / seenCps + lag), [\c_set, bus, v]) };

// throw 3, throw bass: the group of the lane (counted from the top) goes to the delay, to the
// end of the bar, and for at least half a bar
~rsThrow = { |what|
	var i, g, cyc = barNow.(), end;
	if(File.exists(dir +/+ "pid").not or: { cyc.isNil }) { err.("no score plays") } {
		what = (what ? "synth").asString;
		if(what == "0") { what = "synth" };   // the cursor is above the first lane
		g = [\synth, \kick, \bass, \perc].indexOf(what.asSymbol);
		if(g.isNil) {
			i = if(what.every(_.isDecDigit)) { what.asInteger - 1 } { lanes.detectIndex { |l| l[\name] == what } };
			g = if(i.notNil and: { routes.notNil }) { routes[\lanes][i] };
		};
		if(g.isNil) { err.("throw LANE, or synth kick bass perc") } {
			end = (cyc + 0.5).ceil; throwEnd[g] = end;
			s.sendMsg(\c_set, 16025 + g, 1);
			// a later throw of the same group takes over
			SystemClock.sched((end - cyc) / seenCps - 0.1, { if(throwEnd[g] == end) { setAt.(end, 16025 + g, 0) }; nil });
			"throw: " ++ [\synth, \kick, \bass, \perc][g]
		}
	}
};

// fill: the last half of a bar without kick and bass (drop), the same beat again and again
// (repeat), or one after the other; the next bar starts as always. No name: they take turns
~rsFill = { |kind|
	var cyc = barNow.(), from, end, kinds = [\drop, \repeat, \both];
	if(File.exists(dir +/+ "pid").not or: { cyc.isNil }) { err.("no score plays") } {
		kind = (kind ? "").asSymbol;
		if(kinds.includes(kind).not) { kind = kinds[fillKind]; fillKind = fillKind + 1 % 3 };
		end = cyc.floor + 1;
		if(end - cyc < 0.2 or: { end <= fillEnd }) { end = max(end, fillEnd) + 1 };
		fillEnd = end; from = max(end - 0.5, cyc);
		if(kind != \repeat) { setAt.(from, 16029, 1); setAt.(end - (0.015 * seenCps), 16029, 0) };
		if(kind == \repeat) { setAt.(from, 16030, 1/8); setAt.(end - 0.25, 16030, 1/16) };
		if(kind == \both) { setAt.(end - 0.25, 16030, 1/16) };
		if(kind != \drop) { setAt.(end - (0.006 * seenCps), 16030, 0) };
		"fill: " ++ kind
	}
};
// nothing of it stays on when a score ends
clearFx = { if(s.serverRunning) { s.sendMsg(\c_setn, 16025, 6, 0, 0, 0, 0, 0, 0) }; throwEnd.fill(0); fillEnd = 0 };

// body: "NAME.strudel\nline\nline..."
~rsSave = { |body|
	var lines = body.split($\n), base = baseName.(lines[0]);
	if(base.isEmpty) { "ERROR: save: no score name".postln } {
		File.use(pieces +/+ base ++ ext, "w", { |f| lines.drop(1).do { |l| f.write(l ++ "\n") } });
		~rsHist.keepText(base, lines.drop(1));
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
		// calc 0.14: "piece NAME.strudel play|live|hold"; from 0.15 also scene
		{
			play.(lines.drop(1), (head[2] ? "play").asSymbol);
			if(head.size > 1) { ~rsHist.keepText(baseName.(head[1]), lines.drop(1), (head[2] ? "play") != "play") };
		}.defer; true }
	{ lines.size > 1 and: { ["hist", "dice", "rest", "taste"].includesEqual(head[0]) } and: { head.size == 3 } and: { ~rsIs.(head[1]) } } {
		{ ("-> " ++ switch(head[0], "hist", { hist.(baseName.(head[1]), lines.drop(1), head[2]) }, "dice", { dice.(lines.drop(1), head[2].asInteger) },
			"rest", { rest.(baseName.(head[1]), lines.drop(1)) }, "taste", { if(~genTaste.isNil) { err.("gen isn't loaded") } { ~genTaste.(baseName.(head[1]), lines.drop(1), head[2]) } })).postln }.defer; true }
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
			if(status == "started") { failed = false; "-> playing" } { if(status == "stopped") { ended.(); "-> rustel stopped" } } }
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

// The number after "KEY": from character at on. parseJSON now and then builds the wrong
// thing from a good line of events (one's list in another's), so these are read by hand
numAt = { |line, key, at = 0|
	var i = line.find("\"" ++ key ++ "\":", offset: at);
	i !? { line.copyRange(i + key.size + 3, i + key.size + 26).asFloat }
};
// "[[12,15],[40,44]]" after "context": as pairs of numbers
pairsAt = { |line, at|
	var i = line.find("\"context\":[[", offset: at), end = i !? { line.find("]]", offset: i) };
	if(end.isNil) { [] } {
		line.copyRange(i + 12, end - 1).split($]).collect { |p|
			p.select { |c| c.isDecDigit or: { c == $, } }.split($,).reject(_.isEmpty).collect(_.asInteger)
		}.select { |p| p.size == 2 }
	}
};

readUi = follow.(uiPath, { |line|
	var dev, cps, cycle, at, time, dur, now = Main.elapsedTime;
	if(line.beginsWith("{\"ui_layout\"")) { takeLayout.(line) };
	if(rev.notNil and: { line.contains("{\"ui_events\"") } and: { line.contains(rev) }) {
		dev = numAt.(line, "device_time"); cps = numAt.(line, "cps"); cycle = numAt.(line, "cycle");
		if(dev.notNil and: { cps.notNil } and: { cycle.notNil }) {
			// device time to our time: the fastest delivery is the closest guess
			if(offset.isNil or: { dev < lastDev }) { offset = now - dev } { offset = min(offset + 0.0002, now - dev) };
			lastDev = dev;
			sync.(cps, cycle + ((now - dev - offset) * cps), now);
			at = line.find("\"onset_id\":");
			while { at.notNil } {
				time = numAt.(line, "target_time", at); dur = numAt.(line, "duration_seconds", at);
				if(time.notNil and: { dur.notNil }) { pending.add([time + offset, dur, pairsAt.(line, at)]) };
				at = line.find("\"onset_id\":", offset: at + 1);
			};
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
				if(line.notNil and: { line < sent[\lines].size } and: { sent[\lineOf][line].notNil } and: { bytes.size < 240 }) {
					col = c[0] - starts[line];
					len = min(c[1] - c[0], sent[\lines][line].size - col).clip(0, 93);
					col = col + sent[\fix][line];
					// a slider before it on this line may have changed length
					layout !? { layout[\sliders].do { |x|
						if(x[\from] < c[0] and: { x[\from] >= starts[line] }) { col = col + x[\cur].size - x[\orig].size } } };
					if(len > 0) { bytes.addAll(base94.(sent[\lineOf][line]) ++ base94.(col) ++ [len, (dur * 50).asInteger.clip(1, 93)]) };
				};
			};
			if(bytes.notEmpty) { ~pt[\light].(bytes.collect(_ + 160).asArray); litAt = now };
		};
	};
};

// ---------------------------------------------------------------- commands to rustel
// opened for reading too: a fifo nobody reads would block sclang
ctl = { |what|
	var f;
	if(File.exists(ctlPath)) {
		f = File(ctlPath, "r+");
		if(f.isOpen) { f.write("{\"ui_control\":{\"version\":1," ++ what ++ "}}\n"); f.close };
	}
};

// ---------------------------------------------------------------- sliders
// the number after "key": in a JSON line
numAfter = { |line, key|
	var i = line.find("\"" ++ key ++ "\":") + key.size + 3;
	line.copyRange(i, i + 20).asInteger
};

// a name of up to 12 letters for the slider at `from`: what it controls ("bass lpf")
sliderName = { |code, from|
	var i = from - 1, depth = 0, what, before, lane, after, sound, note, m;
	// back over "slider(" to the call it is in, or the variable it sets
	i = (code.keep(from).findBackwards("slider") ? from) - 1;
	while { i >= 0 and: { depth >= 0 } } {
		case { code[i] == $) } { depth = depth + 1 } { code[i] == $( } { depth = depth - 1 }
		{ depth == 0 and: { code[i] == Char.nl or: { code[i] == $= } } } { depth = -1 };
		i = i - 1;
	};
	before = code.keep(i + 1);
	m = before.findRegexp("([A-Za-z_][A-Za-z0-9_]*) *$");
	what = if(m.isEmpty) { "slider" } { m.last[1] };
	if(what == "postgain") { what = "level" };   // too long for a cell with the lane's name
	// the lane: its label, or for `$:` the name in the comment above it
	// ("// kick: four to the floor"), else its first sound
	m = code.keep(from).findRegexp("(^|\n) *([A-Za-z_$][A-Za-z0-9_$]*) *:");
	if(m.notEmpty) {
		lane = m[m.size - 1][1];
		after = code.drop(m[m.size - 3][0] + 1);
		lane = lane.reject { |c| c == $_ };
		if(lane.size > 1 and: { lane[0] == $S }) { lane = lane.drop(1) };
		if(lane == "$") {
			note = code.keep(m[m.size - 3][0]).split($\n).last.findRegexp("^ *// *([A-Za-z][A-Za-z0-9]*) *:");
			sound = after.keep((after.drop(1).findRegexp("\n *[A-Za-z_$][A-Za-z0-9_$]* *:").first ? [after.size])[0] + 1)
				.findRegexp("[^a-z](s|sound)\\([\"'`][^A-Za-z]*([A-Za-z0-9_]+)");
			lane = case { note.notEmpty } { note[1][1] } { sound.isEmpty } { "" } { sound[2][1] };
		};
	};
	what = what.keep(12);
	lane = (lane ? "").keep(max(0, 11 - what.size));
	if(lane.size > 1) { lane ++ " " ++ what } { what }
};

// the sliders of a score: where the value starts, and the name
sliderNames = { |code, at|
	var names = List.new;
	at.collect { |from|
		var name = sliderName.(code, from), n = 1;
		while { names.includesEqual(name) } { n = n + 1; name = name.keep(10).stripWhiteSpace; if(name.contains(" ") and: { name.last.isDecDigit }) { name = name.drop(-1).stripWhiteSpace }; name = name ++ " " ++ n };
		names.add(name);
		name
	}
};

// the value that starts at `from` in the text
literal = { |code, from| var i = from; while { i < code.size and: { ",)".includes(code[i]).not } } { i = i + 1 }; code.copyRange(from, i - 1) };

dropSliders = {
	layout = nil; wanted.clear; waiting = false;
	if(File.exists(slidersPath)) { File.delete(slidersPath) };
};

// rustel lists the sliders again after every change; that also tells us it took ours
takeLayout = { |line|
	var a = line.find("\"sliders\":"), b = line.find(",\"mini_locations\""), r = field.(line.keep(300), "source_revision"), list, code, names, i;
	if(r == rev) {
		// it plays the new text: its orbits may be other groups
		if(ids.isNil and: { nIn >= 8 }) { route.().do { |g, o| ctl.("\"kind\":\"orbit_output\",\"orbit\":" ++ o ++ ",\"pair\":" ++ g) } };
		// rustel's numbers of the lanes, by their line in the text it has
		i = line.find("\"lanes\":[");
		if(i.notNil) {
			list = ("{" ++ line.copyRange(i, line.find("]", offset: i)) ++ "}").parseJSON["lanes"] ? [];
			if(held.notEmpty and: { ids.isNil }) {
				// a new text has the marks in it: the mutes by command are over
				list.do { |x| ctl.("\"kind\":\"lane_mute\",\"lane\":" ++ x["id"] ++ ",\"muted\":false") }; held.clear;
			};
			ids = lanes.collect { |x| list.detect { |y| sent[\lineOf][y["line"].asInteger - 1] == x[\line] } !? { |y| y["id"].asInteger } }.asArray;
		};
	};
	if(a.notNil and: { b.notNil }) {
		list = ("{" ++ line.copyRange(a, b - 1) ++ "}").parseJSON["sliders"] ? [];
		if(layout.notNil and: { layout[\rev] == r }) {
			layout[\gen] = numAfter.(line, "generation");
			list.do { |x, i|
				var v = x["value"].asFloat;
				layout[\sliders][i] !? { |y|
					wanted[i] !? { |t| if(absdif(t.asFloat, v) < (y[\step] * 0.01)) { wanted.removeAt(i) } } };
			};
			waiting = false;
		} {
			if(r == rev) {
				code = sent[\lines].join("\n"); serial = serial + 1;
				names = sliderNames.(code, list.collect { |x| x["from"].asInteger });
				wanted.clear; waiting = false;
				layout = (gen: numAfter.(line, "generation"), rev: r, sliders: list.collect { |x, i|
					var from = x["from"].asInteger, orig = code.copyRange(from, x["to"].asInteger - 1), nth = code.keep(from).findAll("slider(").size, cur = orig;
					// the calc still has the value from before the song moved it
					if(moved[nth].notNil) { cur = literal.(texts.join("\n"), (texts.join("\n").findAll("slider(")[nth - 1]) + 7) };
					(id: x["id"], from: from, orig: orig, cur: cur, name: names[i], step: x["step"].asFloat,
						val: x["value"], range: [x["min"], x["max"], x["step"]],
						// which `slider(` of the text it is, for the calc
						nth: nth)
				});
				writeSliders.();
			};
		};
	};
};

// the list for BrickCollider. "end": a reader can tell a half-written file
writeSliders = {
	File.use(slidersPath, "w", { |f|
		f.write(serial.asString ++ "\n");
		layout[\sliders].do { |x| f.write(([x[\val]] ++ x[\range] ++ [x[\name]]).join(" ") ++ "\n") };
		f.write("end\n") });
};

// rustel takes a slider only for the generation it reported last, and each change
// makes a new one: send, wait for the new layout, then send what came in meanwhile
sendSliders = { |now|
	if(wanted.notEmpty and: { layout.notNil } and: { waiting.not or: { now - askedAt > 0.4 } }) {
		wanted.keysValuesDo { |i, v|
			ctl.("\"kind\":\"slider\",\"generation\":" ++ layout[\gen] ++ ",\"source_revision\":\"" ++ layout[\rev]
				++ "\",\"id\":\"" ++ layout[\sliders][i][\id] ++ "\",\"value\":" ++ v) };
		waiting = true; askedAt = now;
	};
};

// the new value also goes into the text on the calc, one change at a time
writeBack = { |now|
	var x;
	if(layout.notNil and: { now - wroteAt > 0.1 } and: { ~pt[\idle].value }) {
		x = layout[\sliders].detect { |y| y[\next].notNil };
		if(x.notNil) {
			~pt[\slider].(x[\nth], x[\cur], x[\next]);
			x[\cur] = x[\next]; x[\next] = nil; wroteAt = now;
		};
	};
};

OSCdef(\rsSlider, { |msg|
	var i = msg[2].asInteger, v = msg[3].asString, x;
	if(layout.notNil and: { msg[1] == serial } and: { v.notEmpty } and: { v.every { |c| c.isDecDigit or: { "-.".includes(c) } } }) {
		x = layout[\sliders][i];
		if(x.notNil) {
			wanted[i] = v; x[\val] = v; x[\next] = if(v == x[\cur]) { nil } { v }; touchedAt = Main.elapsedTime;
			// a hand on the knob wins over the song's move
			if(moved[x[\nth]].notNil) { moved.removeAt(x[\nth]); grabbed.add(x[\name]); ("-> " ++ x[\name] ++ " is yours now").postln };
		};
	};
}, '/picoterm/slider').permanent_(true);

// ---------------------------------------------------------------- songs
// put the values of a song's moves into the text for rustel
moveTo = { |lines, cyc|
	var code = sent[\lines].join("\n"), at = code.findAll("slider(") ? [], names = sliderNames.(code, at + 7), shift = 0;
	moved.clear;
	names.do { |name, i|
		var m = song[\x][\moves].detect { |m| m[\name] == name.toLower }, from = at[i] + 7 + shift, old, step, v;
		if(m.notNil and: { grabbed.includes(name).not }) {
			old = literal.(code, from);
			step = code.copyRange(from, from + 60).findRegexp("^[^,)]*,[^,)]*,[^,)]*,([0-9.]+)");
			step = if(step.isEmpty) { 0.001 } { step[1][1].asFloat };
			v = setSlider.(~rsSong.moveAt(song[\x], m, cyc - song[\start]), step);
			code = code.keep(from) ++ v ++ code.drop(from + old.size); shift = shift + v.size - old.size;
			moved[i + 1] = v;
		};
	};
	song[\x][\moves].do { |m| if(~rsSong.isMixer(m[\name]).not and: { names.any { |n| n.toLower == m[\name] }.not } and: { song[\told] != m[\name] }) {
		song[\told] = m[\name]; ("WARNING: move: no slider " ++ m[\name]).postln } };
	sent[\lines] = code.split($\n);
};
// a value on a step, as text
setSlider = { |v, step| v = v.round(max(step, 0.0001)).round(0.0001); if(v == v.round(1)) { v.asInteger.asString } { v.asString } };

// a few times a second while a song plays
pollSong = { |now|
	var cyc = barNow.(), x, part, end, did = false;
	if(song.notNil and: { cyc.notNil } and: { align == \on }) {
		x = song[\x];
		part = ~rsSong.partAt(x, song[\start], cyc);
		if(part.notNil and: { [part[0], part[2]] != song[\part] }) {
			song[\part] = [part[0], part[2]];
			("-> song: " ++ part[1][\name] ++ " for " ++ part[1][\bars] ++ " bars, " ++ (part[0] + 1) ++ " of " ++ x[\parts].size).postln;
		};
		if(layout.notNil and: { layout[\rev] == rev } and: { waiting.not }) {
			layout[\sliders].do { |y, i|
				var m, v;
				if(moved[y[\nth]].notNil) {
					m = x[\moves].detect { |m| m[\name] == y[\name].toLower };
					v = m !? { setSlider.(~rsSong.moveAt(x, m, cyc - song[\start]), y[\step]) };
					if(v.notNil and: { v != moved[y[\nth]] }) { moved[y[\nth]] = v; y[\val] = v; wanted[i] = v; did = true };
				};
			};
			// BrickCollider shows where they are, but not while a knob is turned
			if((did or: { song[\stale] == true }) and: { now - shownAt > 1 }) {
				if(now - touchedAt > 1.5) { writeSliders.(); shownAt = now; song[\stale] = false } { song[\stale] = true };
			} { if(did) { song[\stale] = true } };
		};
		end = ~rsSong.endBar(x, song[\start]);
		case
		{ end.notNil and: { cyc >= end } } {
			song = nil; "-> end of the song".postln;
			// F4 on the calc, so that it knows; mini tracks go on
			if(busy.() or: { ~pt[\isUp].value.not }) { ~rsStop.() } { ~pt[\keys].([148]) };
		}
		// a song that repeats: send the next passes in time
		{ song[\until].notNil and: { song[\until] - cyc < 48 } and: { held.isEmpty } } { play.(texts, \live) };
	};
};

// The settings of the score for BrickCollider's mixer, in a file that it looks at ten
// times a second. A bit early, so that a new scene sounds new from its first beat
pollMix = {
	var cyc = barNow.(), part, scene, t, text, on = mix.notNil and: { cyc.notNil } and: { File.exists(dir +/+ "pid") };
	if(on) {
		cyc = cyc + (0.15 * (seenCps ? 0.5));
		// also for a score without mixer settings: PARTS shows the scene that plays
		if(mix[\next].notNil and: { cyc >= mix[\next][0] }) { mix[\scene] = mix[\next][1]; mix[\next] = nil };
	};
	if(on and: { mix[\used] or: { mix[\was] == true } }) {
		scene = mix[\scene];
		if(song.notNil) {
			t = cyc - song[\start];
			// the song's scene, also just before its first bar
			if(song[\x][\parts].notEmpty) { part = ~rsSong.partAt(song[\x], song[\start], max(cyc, song[\start])); part !? { scene = part[1][\name].toLower.asSymbol } };
		};
		text = mixSerial.asString ++ "\n" ++ if(mix[\used]) { ~rsSong.mixAt(mix, scene, song !? { song[\x] }, t).collect { |p| p[0] ++ " " ++ p[1] ++ "\n" }.join } { "" } ++ "end\n";
		if(text != mix[\text]) {
			File.use(mixPath, "w", { |f| f.write(text) });   // "end" tells the reader it's whole
			mix[\text] = text;
		};
	};
};

// ---------------------------------------------------------------- tempo and bar
busy = { ~ptmSong.notNil or: { (~ptmTracks ? ()).keys.any { |n| Pdef(("pt_" ++ n).asSymbol).isPlaying } } };

// `tempo 130` on the calc changes the score's tempo too
pollTempo = { |now|
	if(align != \off and: { ~ptmClock.tempo != sentTempo }) {
		sentTempo = ~ptmClock.tempo; sentTempoAt = now; phase = nil;
		ctl.("\"kind\":\"tempo\",\"cps\":" ++ sentTempo);
	};
};

// Called with each report from rustel: its tempo and the cycle that sounds now.
// A tempo set by the score (setcps) becomes picoterm's. Then the bar: if no mini
// tracks play, our clock jumps to rustel's; else rustel restarts on our next bar.
// What's left, and drift, is taken away a few milliseconds at a time.
sync = { |cps, cycle, now|
	var off, wait;
	seenCycle = cycle; seenAt = now; seenCps = cps;
	// a long sample is one report in many bars: this may be the only one for a while
	if(fading) { startFade.(fades, cycle.neg.max(0) / cps) };
	if(align != \off) {
		seen = seen + 1;
		if(absdif(cps, ~ptmClock.tempo) > 0.0002 and: { now - sentTempoAt > 1.5 }) {
			~ptmClock.tempo = cps; sentTempo = cps; phase = nil;
			("-> tempo " ++ (cps * 240).round(0.1)).postln;
		};
		if(absdif(cps, ~ptmClock.tempo) < 0.0002 and: { cycle > 0 } and: { now > restartAt }) {
			// mini events sound s.latency after their beat
			off = (cycle - (lag * cps) - ~ptmClock.secs2beats(now - s.latency)).wrap(-0.5, 0.5);
			phase = if(phase.isNil or: { absdif(phase, off) > 0.1 }) { off } { phase + (0.2 * (off - phase)) };
			case
			{ busy.().not } {
				if(phase.abs > 0.002) { ~ptmClock.beats = ~ptmClock.secs2beats(thisThread.seconds) + phase; phase = 0 };
				if(align == \start) { amp.(1); align = \on };
			}
			{ align == \start } {
				if(seen > 3) {
					// cycle 0 starts `lead` after the command
					wait = (~ptmClock.secs2beats(now - s.latency) + (lead * cps)).neg.mod(1) / cps;
					if(wait < 0.05) { wait = wait + cps.reciprocal };
					align = \restarting; restartAt = now + wait + lead + 0.4; phase = nil; pending.clear;
					SystemClock.sched(wait, { if(align == \restarting) { ctl.("\"kind\":\"transport\",\"action\":\"restart\""); amp.(1) }; nil });
				}
			}
			{ align == \restarting } {
				// remember how far off it was for the next time
				lead = (lead - (phase / cps)).clip(-0.1, 0.5); align = \on;
			}
			{ phase.abs > 0.001 } {
				off = phase.clip2(0.005 * cps); ~ptmClock.beats = ~ptmClock.secs2beats(thisThread.seconds) + off; phase = phase - off;
			};
			~rsPhase = phase;   // in cycles, for tests
		};
	};
};

// ---------------------------------------------------------------- sound
// rustel's four stereo outputs arrive on scsynth's inputs. Their sum goes to the output,
// and each group to a bus of its own, from where BrickCollider's bc_score takes it
// (see there: audio 1012 + 2g, g: 0 synth, 1 kick, 2 bass, 3 perc; mini.scd reserves them)
nIn = (script ++ " inputs").unixCmdGetStdOut.stripWhiteSpace.asInteger;
hasIn = nIn >= 2;
amp = { |x| if(hasIn) { s.sendMsg("/n_set", node, \amp, x) } };
if(hasIn) {
	SynthDef(\ptm_rustel, { |amp = 1, old = 1, sweep = 0, beat = 0.5, t_drop = 0, hand = 0|   // all but amp: pair 3, while a song leaves
		// hand: a reload of the same song. The old one stays whole until the new one (pairs 0-2) is heard, then goes in 80 ms
		var raw = (nIn div: 2).min(4).collect { |g| In.ar(2 + (2 * g), 2) };
		var heard = SetResetFF.kr((Amplitude.kr(raw.keep(3).sum.sum, 0.001, 0.1) > 0.01) * hand, 1 - hand);
		var leave = { |x|
			var thin = HPF.ar(x, EnvGen.kr(Env([20, 350, 20], [3, 0.1], \exp, 1), sweep)), on = Lag.kr(sweep, 0.05);
			// the last beat once more, and its echoes
			var last = DelayC.ar(thin, 1, beat) * EnvGen.ar(Env([0, 1, 1, 0], [0.005, 1, 0.02]), t_drop, timeScale: beat * 0.97);
			(((x * (1 - on)) + (thin * on)) * Lag.kr(old, 0.02) * (1 - Lag.kr(heard, 0.08))) + (LPF.ar(CombC.ar(last, 1, beat * 0.75, 3), 5000) * 0.6 * on)
		};
		var ins = raw.collect { |x, g| if(g == 3) { leave.(x) } { x } } * Lag.kr(amp, 0.005);
		Out.ar(0, ins.sum);
		if(nIn >= 8) { ins.do { |x, g| Out.ar(1012 + (2 * g), x) } };
	}).send(s);
	fork {
		s.sync;
		// at the head of the root group: stop-all leaves it alone. One from an earlier run may be there
		s.sendBundle(nil, ["/error", -1], ["/n_free", node], ["/error", -2]);
		s.sendMsg("/s_new", \ptm_rustel, node, 0, 0);
	};
};

~rsPoll = {
	var now = Main.elapsedTime, name;
	tick = tick + 1;
	if(waitOpen.notNil) {
		if(~pt[\isUp].value) {
			name = waitOpen; waitOpen = nil;
			{ ("-> " ++ ~rsOpen.(name)).postln }.defer;
		} {
			if(now > waitTill) { waitOpen = nil; err.("the calc isn't connected") };
		};
	};
	if(refire and: { ~pt[\idle].value }) { refire = false; ~pt[\keys].([149]) };   // K_F5
	if(tick % 3 == 0) { readUi.(); sendSliders.(now); writeBack.(now); pollTempo.(now) };
	if(tick % 10 == 0) { readLog.() };
	if(tick % 12 == 0) { pollSong.(now); pollMix.(); pollParts.() };
	if(now - flushedAt > 3) { flushedAt = now; ~rsHist[\flush].value };
	lightUp.();
};

// stop-all (F3) is for rustel too
if(~rsCmdPeriod.notNil) { CmdPeriod.remove(~rsCmdPeriod) };
~rsCmdPeriod = { ~rsStop.(true) };
CmdPeriod.add(~rsCmdPeriod);
dropSliders.();
if(File.exists(mixPath)) { File.delete(mixPath) };
"[picoterm] rustel ready: open NAME.strudel".postln;
)
