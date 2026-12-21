// The lanes of a Strudel score ("bass: ...", "$: ..."), for rustel.scd and gen.scd.
//
// Mutes on the bar: rustel plays a changed score as soon as it has read it, which is
// 0.4 s after the key. So a lane that has to change on bar 12 is sent right away with
// a condition: .filterWhen(t=>t<12) stops it there, t>=12 starts it there. rustel gets
// that text; the calc keeps the plain one with Strudel's marks (_ and S).
//
// Groups: rustel has four stereo outputs, one each for synths, kick, bass and percussion,
// so that BrickCollider's bc_score can mix them. An orbit goes to the output of its group.
//
// Blends: with the line "// blend: 1 2" in the score, lanes 1 and 2 don't stop and start at
// once: the one fades for a bar while the other comes up. For lanes with a note on every bar.
// "// cut: 1" makes it short when lane 1 comes in (an eighth), and with "// echo: 2" the lane
// that leaves for lane 2 is thrown into an echo after its first beat.
//
// Phrases: with "// phrase: 4" a scene key waits for the end of the 4 bars that play, and
// the new scene starts at its own first bar: from then on every lane is played so much later.
// Four numbers are for the scenes A to D. rustel.scd keeps when the scenes started (turn).
//
// Songs: the same, with all the bars where the scenes of a song change.
//
// Versions: a copy of each score that was played, in history/NAME/, for Ctrl+P and
// Ctrl+N on the calc.
(
var histDir = "/mnt/SDCARD/picoterm/history", keep = 50, maxNames = 500;
var label, lastLine, parse, audible, blends, phrase, barSecs, compile, groupOf, groupsOf, noOrbits, groupOrbit = [3, 1, 2, 6];   // the orbits that gen.scd uses too
var hist, load, write, same;

// [indentation, label] if the line starts a lane, else nil
label = { |l|
	var a = 0, i;
	while { a < l.size and: { l[a] == $  } } { a = a + 1 };
	i = a;
	while { i < l.size and: { l[i].isAlphaNum or: { l[i] == $_ } or: { l[i] == $$ } } } { i = i + 1 };
	if(i > a and: { i < l.size } and: { l[i] == $: }) { [a, l.copyRange(a, i - 1)] } { nil }
};

// the last line of the statement that starts on line n, or nil if it can't be
// continued by one more line (it ends in ; or its brackets don't close)
lastLine = { |lines, n|
	var depth = 0, quote, last, done = false, j = n, code;
	while { done.not and: { j < lines.size } } {
		var l = lines[j], i = 0, t = l.stripWhiteSpace;
		if(depth <= 0 and: { quote.isNil } and: { j > n } and: { t.notEmpty }
			and: { t.beginsWith("//").not } and: { ").],".includes(t[0]).not }) { done = true } {
			code = "";
			while { i < l.size } {
				var c = l[i];
				case
				{ quote.notNil } { if(c == $\\) { i = i + 1 } { if(c == quote) { quote = nil } }; code = code ++ "x" }
				{ c == $/ and: { l[i + 1] == $/ } } { i = l.size }
				{
					if("\"'`".includes(c)) { quote = c };
					if("([{".includes(c)) { depth = depth + 1 };
					if(")]}".includes(c)) { depth = depth - 1 };
					code = code ++ c;
				};
				i = i + 1;
			};
			code = code.stripWhiteSpace;
			if(code.notEmpty) { last = if(code.last == $;) { nil } { j } };
			j = j + 1;
		};
	};
	if(depth != 0 or: { quote.notNil }) { nil } { last }
};

// the lanes: line, indentation, label as written, mark, name without it, last line
parse = { |lines|
	var out = List.new;
	lines.do { |l, n|
		var x = label.(l), mark = "", name;
		if(x.notNil) {
			name = x[1];
			if(name.size > 1 and: { name[0] == $_ or: { name[0] == $S } }) { mark = name[0].asString; name = name.drop(1) };
			out.add((line: n, at: x[0], label: x[1], mark: mark, name: name, last: lastLine.(lines, n)));
		};
	};
	out
};

// which of them play
audible = { |lanes|
	var solo = lanes.any { |x| x[\mark] == "S" };
	lanes.collect { |x| if(solo) { x[\mark] == "S" } { x[\mark] != "_" } }.asArray
};

// The group a name belongs to: 0 synth, 1 kick, 2 bass, 3 perc (the order of rustel's
// outputs: what isn't assigned comes out of the first pair)
groupOf = { |name|
	var n = name.toLower.select(_.isAlpha);
	case
	{ n.contains("kick") or: { ["bd", "k", "bassdrum"].includesEqual(n) } } { 1 }
	{ n.contains("bass") or: { ["sub", "b"].includesEqual(n) } } { 2 }
	{ ["sd", "cp", "hh", "oh", "ch", "lt", "mt", "ht", "rs", "cr", "cb", "rd", "hc", "ho", "sn"].includesEqual(n)
		or: { ["snare", "clap", "hat", "dust", "air", "perc", "drum", "noise", "white", "pink", "shak", "ride", "crash", "rim", "tom",
			"click", "clak", "tink", "cymb", "break", "bell", "top", "cong", "bong", "tamb"].any { |w| n.contains(w) } } } { 3 }
	{ 0 }
};

// The group of each lane. An orbit comes out of one output with all its effects, so lanes
// that share one get the group of the first. Returns (lanes: the groups, routes: orbit ->
// group, free: the score has no orbits at all, and compile has to add one per group)
noOrbits = { |lines| lines.any { |l| l.findRegexp("\\.(orbit|o|duckorbit|duck)\\(").notEmpty }.not };
groupsOf = { |lines, lanes|
	var orbits = Dictionary.new, free = noOrbits.(lines), all;
	all = lanes.collect { |x|
		var text = if(x[\last].isNil) { lines[x[\line]] } { lines.copyRange(x[\line], x[\last]).join("\n") };
		var name = x[\name], g, orbit, m;
		if(name == "$") {
			m = (if(x[\line] > 0) { lines[x[\line] - 1] } { "" }).findRegexp("^ *// *([A-Za-z][A-Za-z0-9]*) *:");
			if(m.isEmpty) { m = text.findRegexp("[^a-z](s|sound)\\([\"'`][^A-Za-z]*([A-Za-z0-9_]+)"); if(m.notEmpty) { m = [nil, m[2]] } };
			name = if(m.isEmpty) { "" } { m[1][1] };
		};
		g = groupOf.(name);
		m = text.findRegexp("\\.(orbit|o)\\( *([0-9]+) *\\)");
		orbit = if(m.isEmpty) { 1 } { m[2][1].asInteger };
		if(free) { orbit = groupOrbit[g] };
		if(orbits[orbit].isNil) { orbits[orbit] = g };
		orbits[orbit]
	}.asArray;
	(lanes: all, routes: orbits, free: free)
};

// the lanes of "// blend: 1 2 3", counted from 0, and the length of a bar (setcps(134/240), or the clock's)
blends = { |lines, word = "blend"|
	var m = lines.collect { |l| l.findRegexp("^ *// *" ++ word ++ " *:([0-9 ]*)") }.detect(_.notEmpty);
	if(m.isNil) { [] } { m[1][1].split($ ).reject(_.isEmpty).collect { |x| x.asInteger - 1 } }
};
barSecs = { |lines|
	var m = lines.collect { |l| l.findRegexp("^ *setcps\\( *([0-9.]+) */ *([0-9.]+) *\\)") }.detect(_.notEmpty), cps;
	cps = if(m.notNil) { m[1][1].asFloat / m[2][1].asFloat } { ~ptmClock !? { ~ptmClock.tempo } ? 0.5 };
	cps.max(0.01).reciprocal
};

// bars in a phrase of a scene (0 to 3, or nil), nil if the score doesn't say
phrase = { |lines, scene|
	var m = lines.collect { |l| l.findRegexp("^ *// *phrase *:([0-9 ]*)") }.detect(_.notEmpty), n;
	if(m.notNil) {
		n = m[1][1].split($ ).reject(_.isEmpty).collect(_.asInteger).select { |x| x > 0 };
		if(n.isEmpty) { nil } { n.clipAt(scene ? 0) }
	}
};

// turn: [bars the scene that plays is late, nil or the bar where the next one starts]
// What rustel gets. plan: for each lane [plays now, [bar, bar, ...]], the bars where
// that changes. groups: the group of each lane if it needs an orbit for it, else nil. Returns (lines:, lineOf: the calc's line for each line or nil,
// fix: how much further to the right the calc has the text of that line)
compile = { |lines, lanes, plan, groups, turn|
	var out = List.new, lineOf = List.new, fix = List.new, starts = Dictionary.new, ends = Dictionary.new;
	var blend = blends.(lines), secs = barSecs.(lines), short = blends.(lines, "cut"), throws = blends.(lines, "echo");
	// how the blended lanes change on a bar: as the one that comes in wants it
	var wayAt = { |bar|
		var k = blend.detect { |j|
			var on = plan[j] !? { plan[j][0] }, hit = false;
			plan[j] !? { plan[j][1].do { |b| on = on.not; if(b == bar and: { on }) { hit = true } } };
			hit
		};
		case { k.isNil } { \blend } { short.includes(k) } { \cut } { throws.includes(k) } { \echo } { \blend }
	};
	turn = turn ? [0, nil];
	if(groups.isNil and: { turn == [0, nil] } and: { plan.every { |p| p[1].isEmpty } } and: { plan.collect(_[0]).asArray == audible.(lanes) }) {
		(lines: lines, lineOf: (0 .. lines.size - 1), fix: 0 ! lines.size)
	} {
		lanes.do { |x, i| starts[x[\line]] = i; if(x[\last].notNil) { ends[x[\last]] = i } };
		lines.do { |l, n|
			var i = starts[n], x, p, new, d = 0;
			if(i.notNil) {
				x = lanes[i]; p = plan[i];
				new = if(p[0] or: { p[1].notEmpty }) { x[\name] } { "_" ++ x[\name] };
				d = x[\label].size - new.size;
				l = l.keep(x[\at]) ++ new ++ l.drop(x[\at] + x[\label].size);
			};
			out.add(l); lineOf.add(n); fix.add(d);
			i = ends[n];
			if(i.notNil and: { turn != [0, nil] } and: { plan[i][0] or: { plan[i][1].notEmpty } }) {
				var to = turn[1], till;
				if(to.isNil) { out.add("  .late(" ++ turn[0] ++ ")") } {
					// a blended lane that leaves there plays one more bar as it was
					till = to; if(blend.includes(i)) { var o = plan[i][0]; plan[i][1].do { |b| if(b == to and: { o }) { till = to + 1 }; o = o.not } };
					out.add("  .layer(x=>x.late(" ++ turn[0] ++ ").filterWhen(t=>t<" ++ till ++ "),x=>x.late(" ++ to ++ ").filterWhen(t=>t>=" ++ till ++ "))");
				};
				lineOf.add(nil); fix.add(0);
			};
			if(i.notNil and: { plan[i][1].notEmpty }) {
				var on = plan[i][0], from, parts = List.new, soft = blend.includes(i), ins = List.new, outs = List.new, when;
				if(soft) { var o = on; plan[i][1].do { |bar| (if(o) { outs } { ins }).add(bar); o = o.not } };
				when = { |bars| "t=>" ++ bars.collect { |b| "(t>=" ++ b ++ "&&t<" ++ (b + 1) ++ ")" }.join("||") };
				plan[i][1].do { |bar|
					if(on) { parts.add(if(from.isNil) { "t<" ++ bar } { "(t>=" ++ from ++ "&&t<" ++ bar ++ ")" }) } { from = if(soft) { bar + 1 } { bar } };
					on = on.not;
				};
				if(on) { parts.add("t>=" ++ from) };
				if(soft) {
					// its first bar comes up, and it plays one more bar, which fades
					parts = ["x=>x.filterWhen(t=>" ++ parts.join("||") ++ ")"];
					[\blend, \cut, \echo].do { |way|
						var a = ins.select { |b| wayAt.(b) == way }, z = outs.select { |b| wayAt.(b) == way };
						if(a.notEmpty) { parts = parts.add("x=>x.filterWhen(" ++ when.(a) ++ ").attack("
							++ (secs * (blend: 0.6, cut: 0.005, echo: 0.2)[way]).round(0.001) ++ ")") };
						if(z.notEmpty) { parts = parts.add("x=>x.filterWhen(" ++ when.(z) ++ ").decay("
							++ (secs * (blend: 1.3, cut: 0.125, echo: 0.3)[way]).round(0.001) ++ ").sustain(0)"
							++ if(way == \echo) { ".hpf(250).delay(.45).delaytime(" ++ (secs * 0.1875).round(0.0001) ++ ").delayfeedback(.6)" } { "" }) };
					};
					out.add("  .layer(" ++ parts.join(",") ++ ")");
				} { out.add("  .filterWhen(t=>" ++ parts.join("||") ++ ")") };
				lineOf.add(nil); fix.add(0);
			};
			if(i.notNil and: { groups.notNil }) { out.add("  .orbit(" ++ groupOrbit[groups[i]] ++ ")"); lineOf.add(nil); fix.add(0) };
		};
		(lines: out.asArray, lineOf: lineOf.asArray, fix: fix.asArray)
	}
};

// The plan for a change. old: the plan so far (or nil), want: which lanes should play,
// cycle: where we are, bar: the bar to change on; nil: at once
~rsPlan = { |old, want, cycle, bar|
	want.collect { |w, i|
		var on = w, at = [], v;
		if(bar.notNil and: { old.notNil }) {
			on = old[i][0]; at = old[i][1];
			while { at.notEmpty and: { at[0] <= cycle } } { on = on.not; at = at.drop(1) };
			at = at.select { |b| b < bar };
			v = if(at.size.odd) { on.not } { on };
			if(v != w) { at = at ++ [bar] };
		};
		[on, at]
	}
};
~rsLanes = (parseLanes: { |self, lines| parse.(lines) }, whichPlay: { |self, lanes| audible.(lanes) },
	groupsFor: { |self, lines, lanes| groupsOf.(lines, lanes) },
	phraseOf: { |self, lines, scene| phrase.(lines, scene) },
	compileFor: { |self, lines, lanes, plan, groups, turn| compile.(lines, lanes, plan, groups, turn) });

// ---------------------------------------------------------------- songs
// "// song: A16 B32 C8 loop"           scenes for so many bars each
// "// move bed lpf: 500 3000 64 at 16" a slider goes from 500 to 3000 in 64 bars, from
//                                      bar 16 of the song on (without "at": from its start)
// "// move bed lpf: 500 3000 B"        the same over each scene B
// "// move synth_filt: 0 .4 B"         the same with a knob of BrickCollider's mixer, which
//                                      goes back to where "mix" has it afterwards
// "// mix: synth_fx .3 synth_duck .2"  settings of the mixer (and of its LFOs, mod1_dest...)
// "// mix B: synth_fx .6"              what is different while scene B plays
~rsSong = (
	// nil: neither in the score; a String: what is wrong; else
	// (parts: [(name:, on: [lane plays?, ...], at:, bars:)], len:, loop:, moves: [(name:, from:, to:, spans: [[bar, bars]])])
	parseSong: { |self, lines, n|
		var words = List.new, scenes = Dictionary.new, moves = List.new, parts = List.new, at = 0, loop = false, bad, song = false;
		var num = { |x| x.notEmpty and: { x.every { |c| c.isDecDigit or: { "-.".includes(c) } } } and: { x.any(_.isDecDigit) } };
		lines.do { |l|
			var m;
			l = l.toLower;
			m = l.findRegexp("^ *// *song *:(.*)$");
			if(m.notEmpty) { song = true; words.addAll(m[1][1].split($ ).reject(_.isEmpty)) };
			m = l.findRegexp("^ *// *scene +([a-d]) *:(.*)$");
			if(m.notEmpty) {
				m = [m[1][1], m[2][1].split($ ).reject(_.isEmpty).collect(_.asInteger)];
				scenes[m[0]] = (1 .. n).collect { |k| m[1].includes(k) };
			};
			m = l.findRegexp("^ *// *move +([^:]+):(.*)$");
			if(m.notEmpty) { moves.add([m[1][1].stripWhiteSpace, m[2][1].split($ ).reject(_.isEmpty)]) };
		};
		words.do { |w, i|
			var m = w.findRegexp("^([a-d])([0-9]{1,3})$");
			case
			{ bad.notNil } { }
			{ w == "loop" and: { i > 0 } and: { i == (words.size - 1) } } { loop = true }
			{ m.isEmpty or: { m.notEmpty and: { m[2][1].asInteger == 0 } } } { bad = "song: '" ++ w ++ "' isn't like A16" }
			{ scenes[m[1][1]].isNil } { bad = "song: no scene " ++ m[1][1].toUpper ++ " yet (Ctrl+K)" }
			{ parts.add((name: m[1][1].toUpper, on: scenes[m[1][1]], at: at, bars: m[2][1].asInteger)); at = at + m[2][1].asInteger };
		};
		if(song and: { bad.isNil } and: { parts.isEmpty }) { bad = "song: no scenes in it" };
		moves = moves.collect { |x|
			var a = x[1], spans;
			case
			{ a.size >= 3 and: { num.(a[0]) } and: { num.(a[1]) } and: { a[2].every(_.isDecDigit) } and: { a[2].asInteger > 0 }
				and: { a.size == 3 or: { a.size == 5 and: { a[3] == "at" } and: { a[4].every(_.isDecDigit) } } } } {
				spans = [[if(a.size == 5) { a[4].asInteger } { 0 }, a[2].asInteger]] }
			{ a.size == 3 and: { num.(a[0]) } and: { num.(a[1]) } and: { a[2].size == 1 } } {
				spans = parts.select { |p| p[\name].toLower == a[2] }.collect { |p| [p[\at], p[\bars]] }.asArray;
				if(spans.isEmpty) { bad = bad ? ("move " ++ x[0] ++ ": no " ++ a[2].toUpper ++ " in the song") } }
			{ bad = bad ? ("move " ++ x[0] ++ ": not like 500 3000 64") };
			(name: x[0], from: a[0].asString.asFloat, to: a[1].asString.asFloat, spans: spans)
		};
		case { bad.notNil } { bad } { song.not and: { moves.isEmpty } } { nil }
		{ (parts: parts.asArray, len: at, loop: loop, moves: moves.asArray) }
	},
	// the mixer settings of a score: (base: [[name, value], ...], a: ..., b: ...), and
	// scenes: name -> the lanes that play in it
	parseMix: { |self, lines, n|
		var mix = (base: List.new, scenes: Dictionary.new);
		lines.do { |l|
			var m, w, key = \base;
			l = l.toLower;
			m = l.findRegexp("^ *// *scene +([a-d]) *:(.*)$");
			if(m.notEmpty) { w = m[2][1].split($ ).reject(_.isEmpty).collect(_.asInteger); mix[\scenes][m[1][1].asSymbol] = (1 .. n).collect { |k| w.includes(k) } };
			m = l.findRegexp("^ *// *mix *:(.*)$");
			if(m.notEmpty) { w = m[1][1] } {
				m = l.findRegexp("^ *// *mix +([a-d]) *:(.*)$"); w = nil;
				if(m.notEmpty) { key = m[1][1].asSymbol; w = m[2][1] };
			};
			if(w.notNil) {
				w = w.replace(",", " ").split($ ).reject(_.isEmpty);
				mix[key] = mix[key] ? List.new;
				w.pairsDo { |name, v| if(v.notNil) { mix[key].add([name, v]) } };
			};
		};
		mix
	},
	isMixer: { |self, name| name.includes($_) or: { ["kick", "bass", "synth", "perc", "reverb", "amp", "filter"].includesEqual(name) } },
	// The settings while `scene` (or nil) plays, t bars after the start of song x (or nil):
	// [[name, value], ...]
	mixAt: { |self, mix, scene, x, t|
		var all = Dictionary.new, order = List.new;
		var put = { |p| if(all[p[0]].isNil) { order.add(p[0]) }; all[p[0]] = p[1] };
		mix[\base].do(put); (scene !? { mix[scene] }).do(put);
		if(x.notNil and: { t.notNil }) {
			if(x[\loop] and: { t >= 0 }) { t = t % x[\len] };
			x[\moves].do { |m|
				var span = m[\spans].detect { |s| t >= s[0] and: { t < (s[0] + s[1]) } };
				if(span.notNil and: { self[\isMixer].(self, m[\name]) }) {
					put.([m[\name], (m[\from] + ((m[\to] - m[\from]) * (t - span[0]) / span[1])).round(0.001).asString]) };
			};
		};
		order.collect { |n| [n, all[n]] }.asArray
	},
	// the bar after the last one, or nil if it repeats (or has no scenes)
	endBar: { |self, x, start| if(x[\loop] or: { x[\parts].isEmpty }) { nil } { start + x[\len] } },
	// The plan (see ~rsPlan) of a song that starts on bar `start`, as of `cycle`. hold: for
	// each lane true or false if it was switched by hand, else nil. Returns [plan, the bar
	// until which it's good (a song that repeats), or nil]
	planSong: { |self, x, start, cycle, hold|
		var marks = List.new, n = x[\len], end = self[\endBar].(self, x, start), first = 0, last = 0;
		if(end.isNil) { first = max(0, ((cycle - start) / n).floor.asInteger); last = first + (128 / n).ceil.asInteger };
		(first .. last).do { |pass| x[\parts].do { |p| marks.add([start + (pass * n) + p[\at], p[\on]]) } };
		if(end.notNil) { marks.add([end, false ! x[\parts][0][\on].size]) };
		[x[\parts][0][\on].collect { |no, i|
			var on = marks[0][1][i], at = List.new, was;
			if(hold[i].notNil) { [hold[i], if(hold[i] and: { end.notNil }) { [end] } { [] }] } {
				marks.do { |m| if(m[0] <= cycle) { on = m[1][i] } };
				was = on;
				marks.do { |m| if(m[0] > cycle and: { m[1][i] != was }) { at.add(m[0]); was = m[1][i] } };
				[on, at.asArray]
			}
		}, if(end.isNil) { start + ((last + 1) * n) }]
	},
	// the old plan until `bar`, then the new one
	joinPlans: { |self, old, new, cycle, bar|
		var stateAt = { |p, t| if(p[1].count { |b| b <= t }.odd) { p[0].not } { p[0] } };
		old.collect { |o, i|
			var now = stateAt.(o, cycle), at = o[1].select { |b| b > cycle and: { b < bar } };
			var before = if(at.size.odd) { now.not } { now };
			if(before != stateAt.(new[i], bar)) { at = at ++ [bar] };
			[now, at ++ new[i][1].select { |b| b > bar }]
		}
	},
	// which part plays: [its number, the part, pass], or nil
	partAt: { |self, x, start, cycle|
		var t = cycle - start, pass = 0, i;
		if(x[\parts].isEmpty or: { t < 0 } or: { x[\loop].not and: { t >= x[\len] } }) { nil } {
			pass = (t / x[\len]).floor.asInteger; t = t - (pass * x[\len]);
			i = x[\parts].detectIndex { |p| t < (p[\at] + p[\bars]) };
			[i, x[\parts][i], pass]
		}
	},
	// where a move is, t bars after the start. Filters move in octaves, the rest evenly
	moveAt: { |self, x, move, t|
		var span = move[\spans].select { |s| s[0] <= t }.last, pos = 0, a = move[\from], b = move[\to];
		if(x[\loop] and: { t >= 0 }) { t = t % x[\len]; span = move[\spans].select { |s| s[0] <= t }.last };
		if(span.notNil) { pos = ((t - span[0]) / span[1]).clip(0, 1) };
		if(move[\name].contains("pf") and: { a > 0 } and: { b > 0 }) { a * ((b / a) ** pos) } { a + ((b - a) * pos) }
	}
);

// ---------------------------------------------------------------- versions
// hist: the versions of one score, oldest first. live: the last one was made by
// changes while it played, and further ones replace it
same = { |a, b| a.join("\n") == b.join("\n") };
load = { |name|
	var dir = histDir +/+ name, files;
	if(hist.isNil or: { hist[\name] != name }) {
		~rsHist[\flush].value;
		files = if(File.exists(dir)) { PathName(dir).files.collect(_.fileName).select { |f| f.size == 13 and: { f.endsWith(".strudel") } }.sort } { [] };
		hist = (name: name, files: List.newFrom(files), live: false, dirty: false, pos: files.size - 1,
			texts: List.newFrom(files.collect { |f| File.readAllString(dir +/+ f).split($\n).drop(-1) }));
	};
	hist
};
write = { |h, i|
	File.use(histDir +/+ h[\name] +/+ h[\files][i], "w", { |f| h[\texts][i].do { |l| f.write(l ++ "\n") } });
};
~rsHist = (
	// keep these lines as a version. live: a change while it plays
	keepText: { |self, name, lines, live = false|
		var h = load.(name), i = h[\texts].detectIndex { |t| same.(t, lines) }, n;
		case
		{ i.notNil } {
			h[\pos] = i;
			// played again: it isn't among the oldest any more
			if(live.not) { h[\live] = false; ("touch '" ++ (histDir +/+ name) ++ "'").unixCmd(postOutput: false) };
		}
		{ live and: { h[\live] } and: { h[\pos] == (h[\files].size - 1) } } {
			h[\texts][h[\pos]] = lines.copy; h[\dirty] = true;
		}
		{
			~rsHist[\flush].value;
			if(h[\files].isEmpty) {
				("mkdir -p '" ++ (histDir +/+ name) ++ "'").systemCmd;
				// the scores not played for longest go
				("cd " ++ histDir ++ " && ls -t | tail -n +" ++ (maxNames + 1) ++ " | while read -r d; do rm -rf \"./$d\"; done").unixCmd(postOutput: false);
			};
			n = if(h[\files].isEmpty) { 1 } { h[\files].last.keep(5).asInteger + 1 };
			h[\files].add(n.asString.padLeft(5, "0") ++ ".strudel"); h[\texts].add(lines.copy);
			h[\pos] = h[\files].size - 1; h[\live] = live;
			write.(h, h[\pos]);
			while { h[\files].size > keep } {
				File.delete(histDir +/+ name +/+ h[\files].removeAt(0)); h[\texts].removeAt(0); h[\pos] = h[\pos] - 1;
			};
		};
	},
	// changes while it plays come fast: written every few seconds (from ~rsPoll)
	flush: { if(hist.notNil and: { hist[\dirty] }) { write.(hist, hist[\files].size - 1); hist[\dirty] = false } },
	// the version before or after the one on the calc: [number, of how many, lines], or nil
	stepText: { |self, name, lines, d|
		var h, i;
		self[\keepText].(self, name, lines);
		h = load.(name); i = h[\pos] + d;
		if(i < 0 or: { i >= h[\files].size }) { nil } { h[\pos] = i; h[\live] = false; [i + 1, h[\files].size, h[\texts][i]] }
	},
	// the last version of a score, nil if there is none
	has: { |self, name| name.asString.notEmpty and: { name.asString.includes($/).not } and: { name.asString.beginsWith(".").not } and: { File.exists(histDir +/+ name) } },
	lastText: { |self, name| if(self.has(name)) { load.(name)[\texts].last !? (_.copy) } },
	// the scores played last, newest first
	names: { (if(File.exists(histDir)) { ("ls -t " ++ histDir).unixCmdGetStdOut.split($\n).reject(_.isEmpty) } { [] }) },
	// are there versions after this one?
	hasNewer: { |self, name, lines|
		var h = load.(name), i = h[\texts].detectIndex { |t| same.(t, lines) };
		i.notNil and: { i < (h[\files].size - 1) }
	}
);
)
