// gen: writes new Strudel scores in which the parts make room for each other.
//   gen                 a new score, in any style
//   gen silk            styles: silk, broken, half, haze
//   gen same            a new score in the style of the last one
//   gen silk 4821b      the same score again (style and seed are in its first line)
//   gen like            a variation of the score last generated: same kick, key and
//                       bass notes, other chords, pulse and small sounds
//   gen back            the one before
// The score opens on the calc and isn't a file until Ctrl+S saves it. If a score
// is playing, the new one takes over.
//
// The bar is a grid of 16 steps, filled in order of importance. Later parts only
// take what earlier ones leave free:
//   1. kick    tuned to the key
//   2. snare
//   3. bass    never starts on a kick and ends before the next one. The two are an
//              octave apart, and one of them owns the sub
//   4. pulse   softest on the kick, fades into the next one
//   5. dust    small sounds, only on steps with no kick, snare or bass
//   6. bed     long chords without lows, may dip a little under the kick
// Everything except kick and bass is high-passed, and little is panned. The
// sliders open filters and levels, for a slow build.
(
var styles = [\silk, \broken, \half, \haze];
var names = #["c", "db", "d", "eb", "e", "f", "gb", "g", "ab", "a", "bb", "b"];
// bank:number, and the gain that brings it to the level of the others (measured)
var small = [["click", 0.6], ["click:1", 0.6], ["click:2", 0.3], ["tink:3", 3], ["glitch:2", 0.6], ["rs", 0.25],
	["perc", 0.4], ["perc:2", 0.7], ["clak:1", 0.8], ["can:1", 0.7], ["can:5", 0.5], ["bottle:1", 0.4], ["bottle:4", 0.5]];
var snares = [["realclaps", 0.3], ["realclaps:2", 0.3], ["cp:1", 0.5], ["rs", 0.35], ["sn", 0.45]];
var scales = (aeolian: #[0, 2, 3, 5, 7, 8, 10], dorian: #[0, 2, 3, 5, 7, 9, 10], phrygian: #[0, 1, 3, 5, 7, 8, 10]);
var kicks = (
	silk: [[0, 4, 8, 12]],
	broken: [[0, 6, 10], [0, 3, 10], [0, 7, 10], [0, 6, 11], [0, 5, 10], [0, 3, 9], [0, 10]],
	half: [[0, 10], [0, 7], [0, 6], [0, 3, 10], [0, 11]],
	haze: [[0], [0, 10], [0, 8]]
);
var snareAt = (silk: [], broken: [4, 12], half: [8], haze: []);
var tempos = (silk: [112, 122], broken: [124, 136], half: [84, 100], haze: [96, 116]);
var rng, nn, num, beats, build, show, parse, current, past = List.new;

// our own random numbers, so that a seed gives the same score everywhere
rng = { |seed|
	var x = seed.asInteger;
	var r = (
		next: { x = ((x * 1103515245) + 12345) bitAnd: 0x7fffffff; (x >> 8) / 8388608 },
	);
	r[\below] = { |self, n| (self[\next].value * n).floor.asInteger.min(n - 1) };
	r[\from] = { |self, list| list[self.below(list.size)] };
	r[\between] = { |self, a, b| a + (self[\next].value * (b - a)) };
	r[\chance] = { |self, p| self[\next].value < p };
	4.do { r[\next].value };
	r
};
nn = { |m| names[m % 12] ++ (m.div(12) - 1) };
num = { |x, step = 0.01|
	var t = x.round(step).round(0.001).asString;
	if(t.endsWith(".0")) { t = t.drop(-2) };
	if(t.beginsWith("0.")) { t = t.drop(1) };
	t
};
// 16 words as beats of 4, shorter where the beats repeat
beats = { |w|
	var g = w.clump(4).collect { |b| "[" ++ b.join(" ") ++ "]" };
	case
	{ g.every { |x| x == g[0] } } { g[0] ++ "*4" }
	{ g[0] == g[2] and: { g[1] == g[3] } } { "[" ++ g[0] ++ " " ++ g[1] ++ "]*2" }
	{ g.join(" ") }
};

build = { |style, seed, like, cps|
	var core = rng.(seed), det = rng.(seed * 31 + 7 + (like * 7919));
	var step = 1 / cps / 16, out = List.new, add = { |...l| out.addAll(l) };
	var scale, modeName, root, kick, snare, lowBass, kickNote, bassNote, tail, untilKick, afterKick;
	var bass, bassDur, bassLine, free, roots, chords, voices, pulse, dust, gains, duck, snd, bpm, follows, open;

	// -------- the plan: what a variation keeps
	modeName = core.from([\aeolian, \aeolian, \dorian, \phrygian]);
	scale = scales[modeName];
	root = 28 + core.below(7);   // E1 to Bb1
	kick = core.from(kicks[style]);
	snare = snareAt[style];
	// who owns the sub: the kick, with the bass an octave up; or the bass, with a
	// short kick an octave up
	lowBass = switch(style, \silk, { false }, \haze, { core.chance(0.4) }, { core.chance(0.7) });
	kickNote = if(lowBass) { root + 12 } { root };
	bassNote = if(lowBass) { root } { root + 12 };
	untilKick = (0..15).collect { |i| (1..16).detect { |d| kick.includes((i + d) % 16) } };
	afterKick = (0..15).collect { |i| (0..15).detect { |d| kick.includes((i - d) % 16) } };
	// the kick rings for about a step and a half at most
	tail = (step * 1.4).clip(0.1, if(lowBass) { 0.14 } { 0.19 });

	// bass: free steps, weighed by the style
	free = (0..15).select { |i| kick.includes(i).not and: { snare.includes(i).not } };
	bass = switch(style,
		\silk, { core.from([[1, 2, 3], [2, 3], [1, 2], [2], [1, 3]]).collect { |x| [0, 4, 8, 12] + x }.flat.sort },
		\haze, { var n = 1 + core.below(3); free.select { |i| i.even }.select { core.chance(n / 5) } },
		{ free.select { |i| core.chance(if(i.even) { 0.45 } { 0.22 }) } }
	);
	// not too few, and something in each half of the bar
	[[0, 8], [8, 16]].do { |h|
		if(style != \haze and: { bass.any { |i| i >= h[0] and: { i < h[1] } }.not }) {
			bass = bass.add(core.from(free.select { |i| i >= h[0] and: { i < h[1] } })) }
	};
	if(bass.isEmpty) { bass = [core.from(free.select { |i| i >= 2 })] };
	bass = bass.sort;
	// a note lasts until the next bass note or kick, whichever is first
	bassDur = bass.collect { |i, n|
		var next = if(n + 1 < bass.size) { bass[n + 1] - i } { 16 - i };
		min(min(next, untilKick[i]), switch(style, \silk, { 1 }, \haze, { 6 }, { 4 }))
	};
	// the chords' roots over 4 bars, as scale steps. The bass stays or follows
	roots = core.from([[0, 0, 0, 0], [0, 0, 5, 6], [0, 5, 2, 6], [0, 0, 3, 3], [0, 6, 5, 6], [0, 0, 0, 5]]);
	// the 6th step of dorian has no fifth in the scale: take the 4th
	if(modeName == \dorian) { roots = roots.collect { |x| if(x == 5) { 3 } { x } } };
	follows = roots.any { |x| x != 0 } and: { style != \silk or: { core.chance(0.5) } };
	// mostly the root; sometimes its octave or fifth, or another note of the scale
	// if the bass doesn't move with the chords
	bassLine = bass.collect { |i, n|
		if(n > 0 and: { core.chance(if(style == \silk) { 0.08 } { 0.3 }) }) { core.from([12, 7] ++ if(follows) { [] } { [scale[6], scale[2]] }) } { 0 }
	};

	// -------- the details: what a variation changes
	// chords: root, fifth and colour notes, each voice moving as little as it can
	voices = [53, 60, 67];
	chords = roots.collect { |deg|
		var pcs = [0, 2, 4, det.from([6, 1, 4])].collect { |x| (root + scale[(deg + x) % 7]) % 12 };
		var used = Set.new;
		voices = voices.collect { |v, n|
			var ok = pcs.reject { |p| used.includes(p) }, best;
			best = (v - 12 .. v + 12).select { |m| m >= 50 and: { m <= 76 } and: { ok.includes(m % 12) } }.minItem { |m| (m - v).abs };
			used.add(best % 12); best
		}.sort;
		voices.copy
	};
	// pulse: on the 16ths, or a pattern of 3s that moves against the beat
	pulse = switch(style,
		\silk, { det.from([(0..15), (0..15), (0, 3..15), (0..15).reject { |i| i % 4 == 0 }]) },
		\haze, { det.from([(0, 3..15), (2, 5..15), (0, 2..14)]) },
		{ det.from([(0, 3..15), [2, 5, 7, 10, 13, 15], [3, 6, 9, 14], (2, 4..14)]) }
	);
	// softest on the kick, loudest in the middle, softer again before the next one
	gains = { |i, top|
		var a = afterKick[i], b = untilKick[i];
		top * case { a == 0 } { 0.3 } { b == 1 } { 0.55 } { snare.includes(i) } { 0.5 } { a == 1 } { 0.85 } { 1 }
	};
	open = free.reject { |i| bass.includes(i) and: { style != \silk } };
	if(open.isEmpty) { open = free };
	dust = open.select { |i| det.chance(if(i.odd) { 0.4 } { 0.25 }) };
	if(dust.isEmpty) { dust = [det.from(open)] };
	dust = dust.keep(6).collect { |i| [i, det.from(small)] };   // step, sound
	duck = kick.size > 1 and: { det.chance(0.5) };

	bpm = tempos[style];
	add.(
		"// " ++ style ++ " " ++ seed ++ if(like > 0) { (like + 96).asAscii } { "" } ++ "  " ++ nn.(root).drop(-1) ++ " " ++ modeName,
		"// made for tempo " ++ bpm[0] ++ " to " ++ bpm[1],
		"samples(\"local:\")", "",
		if(lowBass) { "// kick: short, above the bass" } { "// kick: owns the sub" },
		"kick: note(\"" ++ beats.((0..15).collect { |i| if(kick.includes(i)) { nn.(kickNote) } { "~" } }) ++ "\")",
		"  .s(\"sine\").penv(" ++ core.from([24, 30, 36]) ++ ").pdecay(" ++ num.(core.between(0.025, 0.045), 0.005) ++ ")",
		"  .attack(.001).decay(" ++ num.(tail) ++ ").sustain(0)",
		"  .distort(\"" ++ num.(core.between(0.8, 1.6), 0.1) ++ ":.7\")" ++ if(lowBass) { ".hpf(60)" } { "" },
		"  .gain(slider(" ++ if(lowBass) { ".8" } { ".9" } ++ ",0,1,.01)).orbit(1)"
	);
	if(duck) { add.("  .duckorbit(4).duckonset(.004)", "  .duckattack(" ++ num.((step * 1.4).min(0.2)) ++ ").duckdepth(.25)") };

	if(snare.notEmpty) {
		snd = det.from(snares);
		add.("", "snare: s(\"" ++ beats.((0..15).collect { |i| if(snare.includes(i)) { snd[0] } { "~" } }) ++ "\")",
			"  .hpf(300).decay(" ++ num.((step * 1.2).min(0.16)) ++ ").sustain(0)",
			"  .gain(" ++ num.(snd[1]) ++ ").room(.12).orbit(5)")
	};

	add.("", "// bass: in the gaps, over before the kick",
		"bass: note(\"" ++ {
			var w = List.new, i = 0, n;
			if(bassDur.every { |d| d == 1 }) {
				beats.((0..15).collect { |i| (n = bass.indexOf(i)) !? { nn.(bassNote + bassLine[n]) } ? "~" })
			} {
				while { i < 16 } {
					n = bass.indexOf(i);
					if(n.isNil) {
						var gap = (bass.detect { |b| b > i } ? 16) - i;
						w.add(if(gap == 1) { "~" } { "~@" ++ gap }); i = i + gap
					} {
						w.add(nn.(bassNote + bassLine[n]) ++ if(bassDur[n] == 1) { "" } { "@" ++ bassDur[n] }); i = i + bassDur[n]
					}
				};
				w.join(" ")
			}
		}.value ++ "\")");
	// follow the chords, if they move
	if(follows) {
		add.("  .add(note(\"<" ++ roots.collect { |d| var x = scale[d]; if(x > 6) { x - 12 } { x } }.join(" ") ++ ">\"))")
	};
	add.("  .s(\"" ++ if(lowBass) { "triangle" } { "sawtooth" } ++ "\")" ++ if(lowBass) { "" } { ".hpf(60)" },
		"  .lpf(slider(" ++ if(lowBass) { 220 } { 180 } ++ ",100,1200,5)).lpenv(" ++ num.(core.between(1, 2), 0.1) ++ ")",
		"  .lpdecay(" ++ num.((step * 0.6).min(0.12)) ++ ").lpsustain(.2)",
		if(bassDur.every { |d| d == 1 }) { "  .attack(.003).decay(" ++ num.(step * 0.85) ++ ").sustain(0)" } {
			"  .clip(.9).attack(.004).release(" ++ num.((step * 0.2).min(0.03), 0.005) ++ ")" },
		"  .distort(\"" ++ if(lowBass) { "1.4:.5" } { "1:.5" } ++ "\")",
		"  .gain(\"" ++ beats.((0..15).collect { |i|
			if(bass.includes(i).not) { "0" } { num.(if(lowBass) { 0.8 } { 1 } * if(untilKick[i] == 1) { 0.5 } { if(afterKick[i] == 1) { 0.8 } { 0.9 } }) } }) ++ "\")",
		"  .orbit(2)");

	add.("", "// pulse: fades into the kick",
		"pulse: note(\"<" ++ chords.collect { |c| var p = c.keep(-2); "[" ++ p.collect(nn).join(",") ++ "]" }.join(" ") ++ ">\")",
		"  .struct(\"" ++ beats.((0..15).collect { |i| if(pulse.includes(i)) { "x" } { "~" } }) ++ "\")",
		"  .s(\"" ++ det.from(["sawtooth", "square", "triangle"]) ++ "\").hpf(250)",
		"  .lpf(slider(" ++ det.from([400, 450, 550]) ++ ",250,3000,10)).lpenv(" ++ num.(det.between(0.8, 2), 0.1) ++ ")",
		"  .lpdecay(" ++ num.(det.between(0.04, 0.08)) ++ ").lpsustain(.2)",
		"  .decay(" ++ num.((step * det.between(0.6, 1.1)).min(0.16)) ++ ").sustain(0)",
		"  .gain(\"" ++ beats.((0..15).collect { |i| if(pulse.includes(i)) { num.(gains.(i, 0.22)) } { "0" } }) ++ "\")",
		"  .delay(" ++ num.(det.between(0.1, 0.25)) ++ ").orbit(3)");

	add.("", "// bed: long, no lows",
		"bed: note(\"<" ++ chords.collect { |c| "[" ++ c.collect(nn).join(",") ++ "]" }.join(" ") ++ ">\")",
		"  .s(\"supersaw\").unison(3).detune(" ++ num.(det.between(0.08, 0.18)) ++ ")",
		"  .spread(.3).hpf(220)",
		"  .lpf(slider(" ++ det.from([450, 500, 600, 700]) ++ ",250,4000,10))",
		"  .attack(" ++ num.(det.between(0.2, 0.6), 0.1) ++ ").release(" ++ num.(det.between(0.5, 1), 0.1) ++ ")",
		"  .gain(slider(" ++ if(style == \haze) { ".09" } { ".06" } ++ ",0,.2,.005)).room(.4).orbit(4)");

	add.("", "// dust: only where nothing else is",
		"dust: s(\"" ++ beats.((0..15).collect { |i| dust.detect { |d| d[0] == i } !? { |d| d[1][0] } ? "~" }) ++ "\")",
		"  .hpf(1500).decay(" ++ num.(det.between(0.03, 0.06)) ++ ").sustain(0)",
		"  .late(.006).pan(\"<.4 .6 .45 .55>\")",
		"  .gain(\"" ++ beats.((0..15).collect { |i| dust.detect { |d| d[0] == i } !? { |d| num.(d[1][1], 0.05) } ? "0" }) ++ "\")",
		"  .postgain(slider(.4,0,1.5,.01)).orbit(6)",
		"air: s(\"white*16\").hpf(7000)",
		"  .decay(.02).sustain(0)",
		"  .gain(\"" ++ beats.((0..15).collect { |i| if(kick.includes(i) or: { snare.includes(i) }) { "0" } { if(i % 4 == 2) { ".06" } { ".03" } } }) ++ "\")",
		"  .postgain(slider(.4,0,1.5,.01)).orbit(6)");
	out.asArray
};
~genBuild = build;   // for tests

// "4821b" -> [4821, 2]
parse = { |str|
	var like = 0, last = str.last.toLower;
	if(last.isAlpha) { like = last.ascii - 96; str = str.drop(-1) };
	if(str.notEmpty and: { str.every(_.isDecDigit) } and: { str.size <= 4 }) { [str.asInteger, like] } { nil }
};
show = { |g|
	var name = g[0] ++ "-" ++ g[1] ++ if(g[2] > 0) { (g[2] + 96).asAscii } { "" };
	current = g;
	~rsShow.(name, build.(g[0], g[1], g[2], ~ptmClock.tempo))
};
~gen = { |words|
	var w = (words ? []).collect(_.asString), style, id, g;
	case
	{ ~rsShow.isNil } { "ERROR: gen needs rustel.scd".postln; "error" }
	{ w[0] == "back" } {
		if(past.isEmpty) { "ERROR: nothing before this one".postln; "error" } { show.(past.pop) }
	}
	{ w[0] == "like" } {
		if(current.isNil) { "ERROR: nothing generated yet: gen".postln; "error" } {
			if(current[2] >= 26) { "ERROR: no more variations of this one: gen".postln; "error" } {
				past.add(current); show.([current[0], current[1], current[2] + 1]) }
		}
	}
	{
		if(w[0] == "same") { w = w.drop(1); style = current !? { current[0] } };
		w.do { |x| if(styles.includes(x.asSymbol)) { style = x.asSymbol } { id = parse.(x) ?? { \bad } } };
		if(id == \bad) { ("ERROR: gen [" ++ styles.join("|") ++ "] [SEED], gen same, gen like, gen back").postln; "error" } {
			g = [style ?? { styles.choose }] ++ (id ?? { [1000 + 9000.rand, 0] });
			current !? { past.add(current) };
			while { past.size > 50 } { past.removeAt(0) };
			show.(g)
		}
	}
};
)
