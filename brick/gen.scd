// gen: writes new Strudel scores in which the parts make room for each other.
//   gen                 a new score, in any style
//   gen silk            styles: silk, broken, half, haze
//                       with sends, ducking and LFOs on BrickCollider: dub, acid, wonk, steps,
//                       garage (also "gen 2step": kick on 1 and 3-and, swung 16ths),
//                       techno (distorted, a dub delay near its feedback), triphop (slow
//                       break, tape echoes)
//   gen rick           ReverbRick, from the measured habits of the player's own tracks: one key,
//                       odd kicks (5+5+6, 3+3+10), parts on their own cycles, sub between the
//                       kicks and none without them, four sets A-D in one score (scene keys:
//                       A groove, B the beat under slowly moving pad chords, C peak, D float),
//                       tape echo on the figure and pad, more of it in B and D
//   gen song dub        the same with an intro, a build, a drop and a break: F5 plays it through
//   gen same            a new score in the style of the last one
//   gen silk 4821b      the same score again (style and seed are in its first line)
//   gen like            a variation of the score last generated: same kick, key and
//                       bass notes, other chords, pulse and small sounds
//   gen back            the one before
// Ctrl+D on the calc writes one lane anew, to fit the others as they are now.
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
// The sounds of a score: one drum machine, one family of small sounds from Dirt-Samples, and
// for the chords either a synth or an instrument (the packs tidal-drum-machines and gm
// soundfonts, see tools/push-packs.sh). [name, the gain that brings it to the level of
// the others], measured in the lane where it plays. Sounds that start late are left out. small: at most 13 letters, as a line has to fit on the calc. hh and oh: against white noise
var kits = [
	(name: "tr909", hh: ["tr909_hh", 0.97], oh: ["tr909_oh", 0.67], cp: ["tr909_cp", 0.56], sd: ["tr909_sd", 0.44], rim: ["tr909_rim", 0.14], small: [["tr909_rim", 0.21]]),
	(name: "tr808", hh: ["tr808_hh", 1.62], oh: ["tr808_oh", 0.76], cp: ["tr808_cp", 0.42], sd: ["tr808_sd", 1], rim: ["tr808_rim", 0.31], small: [["tr808_rim", 0.31], ["tr808_perc", 0.22], ["tr808_cb", 0.52], ["tr808_sh", 0.54]]),
	(name: "tr707", hh: ["tr707_hh", 0.64], oh: ["tr707_oh", 0.6], cp: ["tr707_cp", 0.25], sd: ["tr707_sd", 0.44], rim: ["tr707_rim", 0.14], small: [["tr707_rim", 0.17], ["tr707_cb", 0.24], ["tr707_tb", 0.13]]),
	(name: "LinnDrum", hh: ["LinnDrum_hh", 0.64], oh: ["LinnDrum_oh", 0.56], cp: ["LinnDrum_cp", 0.2], sd: ["LinnDrum_sd", 0.47], rim: ["LinnDrum_rim", 0.13], small: [["LinnDrum_rim", 0.17], ["LinnDrum_perc", 0.73], ["LinnDrum_cb", 0.37], ["LinnDrum_sh", 0.3], ["LinnDrum_tb", 0.2]]),
	(name: "mpc60", hh: ["mpc60_hh", 0.77], oh: ["mpc60_oh", 0.54], cp: ["mpc60_cp", 0.31], sd: ["mpc60_sd", 0.18], rim: ["mpc60_rim", 0.23], small: [["mpc60_rim", 0.3], ["mpc60_perc", 0.75]]),
	(name: "sp12", hh: ["sp12_hh", 0.79], oh: ["sp12_oh", 0.6], cp: ["sp12_cp", 0.58], sd: ["sp12_sd", 0.47], rim: ["sp12_rim", 0.13], small: [["sp12_rim", 0.15], ["sp12_perc", 0.16], ["sp12_cb", 0.32]]),
	(name: "drumulator", hh: ["drumulator_hh", 0.77], oh: ["drumulator_oh", 0.78], cp: ["drumulator_cp", 0.23], sd: ["drumulator_sd", 0.48], rim: ["drumulator_rim", 0.18], small: [["drumulator_cb", 0.17]]),
	(name: "r8", hh: ["r8_hh", 0.81], oh: ["r8_oh", 0.58], cp: ["r8_cp", 0.32], sd: ["r8_sd", 0.61], rim: ["r8_rim", 0.34], small: [["r8_rim", 0.34], ["r8_perc", 0.23], ["r8_cb", 0.25], ["r8_sh", 0.28], ["r8_tb", 0.22]]),
	(name: "sr16", hh: ["sr16_hh", 1.24], oh: ["sr16_oh", 0.81], cp: ["sr16_cp", 0.45], sd: ["sr16_sd", 0.35], rim: ["sr16_rim", 0.23], small: [["sr16_rim", 0.26], ["sr16_perc", 0.28], ["sr16_cb", 0.22], ["sr16_tb", 0.22]]),
	(name: "xr10", hh: ["xr10_hh", 0.76], oh: ["xr10_oh", 0.72], cp: ["xr10_cp", 0.33], sd: ["xr10_sd", 0.55], rim: ["xr10_rim", 0.33], small: [["xr10_rim", 0.35], ["xr10_perc", 0.25], ["xr10_cb", 0.31]]),
	(name: "rx5", hh: ["rx5_hh", 0.72], oh: ["rx5_oh", 0.77], sd: ["rx5_sd", 0.53], rim: ["rx5_rim", 0.22], small: [["rx5_rim", 0.3], ["rx5_cb", 0.18], ["rx5_sh", 0.25], ["rx5_tb", 0.19]]),
	(name: "tr606", hh: ["tr606_hh", 0.69], oh: ["tr606_oh", 0.52], sd: ["tr606_sd", 0.45], small: []),
	(name: "dr110", hh: ["dr110_hh", 0.61], oh: ["dr110_hh", 0.61], cp: ["dr110_cp", 0.42], sd: ["dr110_sd", 0.46], small: []),
	(name: "compurhythm78", hh: ["compurhythm78_hh", 0.43], oh: ["compurhythm78_oh", 0.54], sd: ["compurhythm78_sd", 0.53], small: [])
];
var families = (
	wood: [["can", 0.43], ["can:6", 0.68], ["can:8", 0.54], ["can:9", 0.42], ["tabla:10", 0.86], ["tabla:18", 0.8], ["drumtraks:8", 0.11], ["dr:24", 0.43]],
	metal: [["can:5", 0.6], ["tink:3", 1.5], ["industrial:13", 0.34], ["metal", 0.25], ["metal:4", 0.22], ["metal:8", 0.38], ["hh27:2", 0.51], ["peri:13", 0.68], ["clak:1", 0.76]],
	glass: [["bottle:1", 0.68], ["bottle:2", 0.37], ["bottle:3", 0.44], ["bottle:4", 0.41], ["bottle:5", 0.41], ["bottle:7", 0.29], ["bottle:9", 0.59], ["glasstap:2", 1.12], ["coins", 0.31]],
	mouth: [["mouth:1", 0.32], ["mouth:3", 0.57], ["mouth:6", 0.46], ["mouth:7", 0.35], ["mouth:8", 0.69], ["mouth:9", 0.61], ["mouth:10", 0.4], ["mouth:13", 0.35], ["hand", 0.28], ["hand:6", 0.5], ["hand:8", 0.8]],
	glitch: [["glitch:2", 1.04], ["glitch:3", 0.11], ["glitch:7", 0.63], ["feel:1", 0.31], ["hh27:9", 0.62], ["peri:2", 0.26], ["peri:12", 0.43], ["ul", 0.48], ["dr2:5", 0.39], ["click:2", 0.75], ["bleep", 1.64]]
);
var voices = (
	keys: [["gm_epiano1", 1.04], ["gm_epiano2", 3.13], ["gm_vibraphone", 2], ["gm_piano", 1.36], ["gm_orchestral_harp", 0.97], ["gm_acoustic_guitar_nylon", 1.27], ["gm_electric_guitar_jazz", 1.53], ["gm_drawbar_organ", 2.79], ["gm_string_ensemble_2", 1.78]],
	lead: [["gm_muted_trumpet", 4.2], ["gm_electric_guitar_jazz", 1.48], ["gm_flute", 1.78], ["gm_harmonica", 2.14], ["gm_vibraphone", 0.9], ["gm_clarinet", 1.32], ["gm_acoustic_guitar_nylon", 1.32], ["gm_ocarina", 1.17], ["gm_oboe", 1.7]],
	tstab: [["gm_orchestra_hit", 1.2], ["gm_synth_brass_1", 1.29], ["gm_rock_organ", 2.54], ["gm_distortion_guitar", 1.7], ["gm_overdriven_guitar", 1.74], ["gm_lead_5_charang", 0.94]],
	chord: [["gm_epiano1", 0.85], ["gm_epiano2", 2.32], ["gm_drawbar_organ", 3.13], ["gm_percussive_organ", 1.74], ["gm_synth_brass_1", 1.68], ["gm_vibraphone", 1.19], ["gm_clavinet", 1.19]],
	stab: [["gm_epiano1", 0.85], ["gm_synth_brass_2", 1.68], ["gm_vibraphone", 1.19], ["gm_orchestral_harp", 0.98], ["gm_piano", 1.1], ["gm_pizzicato_strings", 0.94]],
	organ: [["gm_percussive_organ", 1.91], ["gm_percussive_organ", 1.91], ["gm_drawbar_organ", 4.03], ["gm_rock_organ", 4.07], ["gm_epiano1", 0.85], ["gm_epiano2", 2.43], ["gm_piano", 1.11]],
	arp: [["gm_kalimba", 2.02], ["gm_marimba", 2.07], ["gm_music_box", 1.27], ["gm_vibraphone", 1.57], ["gm_celesta", 1.55], ["gm_pizzicato_strings", 1.4], ["gm_koto", 2.32], ["gm_orchestral_harp", 1.32], ["gm_steel_drums", 1.46], ["gm_fx_crystal", 1.97], ["gm_dulcimer", 2.32]],
	pulse: [["gm_kalimba", 1.97], ["gm_marimba", 2.51], ["gm_pizzicato_strings", 1.3], ["gm_koto", 1.97], ["gm_clavinet", 1.64], ["gm_acoustic_guitar_nylon", 1.53], ["gm_shamisen", 2.37], ["gm_epiano1", 1.11]],
	bed: [["gm_pad_warm", 1.41], ["gm_pad_new_age", 1.04], ["gm_pad_poly", 1.54], ["gm_pad_choir", 2.46], ["gm_pad_bowed", 3.6], ["gm_pad_metallic", 1.67], ["gm_pad_halo", 0.93], ["gm_pad_sweep", 1.57], ["gm_string_ensemble_1", 1.67], ["gm_synth_strings_1", 1.57], ["gm_choir_aahs", 1.89], ["gm_fx_atmosphere", 1.57]],
	vox: [["gm_choir_aahs", 2.75], ["gm_voice_oohs", 1.19], ["gm_synth_choir", 1.16], ["gm_lead_6_voice", 2.11], ["gm_shakuhachi", 1.22], ["gm_pan_flute", 2.11]]
);
// the two packs are there
var tempoLine, tempoFor, kitOf, voice, pack = File.exists("/mnt/SDCARD/rustel/home/.rustel/packs-ready");
var scales = (aeolian: #[0, 2, 3, 5, 7, 8, 10], dorian: #[0, 2, 3, 5, 7, 9, 10], phrygian: #[0, 1, 3, 5, 7, 8, 10]);
var kicks = (
	silk: [[0, 4, 8, 12]],
	broken: [[0, 6, 10], [0, 3, 10], [0, 7, 10], [0, 6, 11], [0, 5, 10], [0, 3, 9], [0, 10]],
	half: [[0, 10], [0, 7], [0, 6], [0, 3, 10], [0, 11]],
	haze: [[0], [0, 10], [0, 8]]
);
var snareAt = (silk: [], broken: [4, 12], half: [8], haze: []);
var tempos = (silk: [112, 122], broken: [124, 136], half: [84, 100], haze: [96, 116],
	dub: [116, 122], acid: [126, 134], wonk: [120, 130], steps: [132, 140], garage: [128, 134],
	techno: [128, 136], triphop: [78, 92], rick: [115, 126]);
var rng, nn, num, beats, build, show, parse, current, past = List.new, grid, stepsOf;
var newStyles, order, bars4, pat, lev, voiced, chordText, dirty, make, swung, mixes, plainMix, shapes, arrange, buildAny, taste, tastePath = "/mnt/SDCARD/picoterm/taste.txt", marksOf, judge, pick, rick;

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
// the tempo goes into the second line; F5 sets it (rustel.scd)
tempoLine = { |cps, range| var t = (cps * 240).round(0.1); "// tempo " ++ if(t.frac < 0.05) { t.round.asInteger } { t } ++ " (made for " ++ range[0] ++ " to " ++ range[1] ++ ")" };
// the tempo now if it suits the style, else one that the number chooses
tempoFor = { |style, seed| var t = tempos[style]; ~rsFitTempo.(t[0], t[1], ~ptmClock.tempo * 240, { t[0] + rng.((seed * 17) + 5).below(t[1] - t[0] + 1) }) / 240 };
// what the score with this number has. The small sounds change in a variation, the machine stays
kitOf = { |seed, like|
	var a = rng.((seed * 131) + 17), b = rng.((seed * 131) + 59 + (like * 7919)), kit = a.from(kits), other = a.from(kits), third = a.from(kits), has;
	if(pack.not) { kit = (); other = (); third = () };
	has = { |key| [kit, kit, other, third].collect { |k| k[key] }.reject(_.isNil) };
	(hh: kit[\hh], oh: kit[\oh],
		clap: has.(\cp) ++ [["realclaps", 0.3], ["realclaps:2", 0.3], ["cp:1", 0.8]],
		snare: has.(\sd) ++ [["sn", 0.43], ["rs", 0.35], ["realclaps:2", 0.3]],
		rim: has.(\rim) ++ [["rs", 0.25], ["click", 0.6]] ++ (kit[\small] ? []),
		small: families[b.from(families.keys.asArray.sort)] ++ (kit[\small] ? []))
};
// the sound of a lane: one of `synths` (text), or an instrument. share: how often a synth
voice = { |rnd, kind, synths, share = 0.4|
	var synth = rnd.from(synths), x = rnd.from(voices[kind]);
	if(rnd.chance(share) or: { pack.not }) { synth } { ".s(\"" ++ x[0] ++ "\").postgain(" ++ num.(x[1]) ++ ")" }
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

// roll: to write one lane anew: (role:, rng:, and the steps that the others have now:
// kick:, snare:, bass:, dust:)
build = { |style, seed, like, cps, roll|
	var core = rng.(seed), det = rng.(seed * 31 + 7 + (like * 7919));
	var step = 1 / cps / 16, out = List.new, add = { |...l| out.addAll(l) };
	var scale, modeName, root, kick, snare, lowBass, kickNote, bassNote, tail, untilKick, afterKick;
	var dice = { |role, usual| if(roll.notNil and: { roll[\role] == role }) { roll[\rng] } { usual } };
	var now = { |role, usual| if(roll.notNil) { roll[role] ? usual } { usual } };
	var airOn = if(roll.notNil and: { roll[\role] == \air }) { roll[\rng].from([[2, 6], [2, 5], [1, 4, 7], [3, 6], [2, 6, 7], [3, 7]]) } { [2, 6] };
	var newBass, newLine, newChords, newPulse, bedChords;
	var bass, bassDur, bassLine, free, roots, chords, vs, pulse, dust, gains, duck, snd, bpm, follows, open, kit = kitOf.(seed, like), hat, sound;
	// its own numbers, so that the notes don't depend on the sounds
	sound = { |role| dice.(role, rng.((seed * 53) + (role.asString.size * 977) + role.asString[0].ascii + (like * 7919))) };

	// -------- the plan: what a variation keeps
	modeName = core.from([\aeolian, \aeolian, \dorian, \phrygian]);
	scale = scales[modeName];
	root = 28 + core.below(7);   // E1 to Bb1
	kick = now.(\kick, core.from(kicks[style]));
	snare = now.(\snare, snareAt[style]);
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
	newBass = { |rnd, room|
		var bass;
		bass = switch(style,
			\silk, { rnd.from([[1, 2, 3], [2, 3], [1, 2], [2], [1, 3]]).collect { |x| [0, 4, 8, 12] + x }.flat.sort },
			\haze, { var n = 1 + rnd.below(3); room.select { |i| i.even }.select { rnd.chance(n / 5) } },
			{ room.select { |i| rnd.chance(if(i.even) { 0.45 } { 0.22 }) } }
		);
		// not too few, and something in each half of the bar
		[[0, 8], [8, 16]].do { |h|
			if(style != \haze and: { bass.any { |i| i >= h[0] and: { i < h[1] } }.not }) {
				bass = bass.add(rnd.from(room.select { |i| i >= h[0] and: { i < h[1] } })) }
		};
		if(bass.isEmpty) { bass = [rnd.from(room.select { |i| i >= 2 })] };
		bass.sort
	};
	bass = newBass.(core, free);
	if(roll.notNil) {
		bass = if(roll[\role] == \bass) {
			// not where the small sounds are, if that leaves enough
			var room = if(style == \silk) { free } { free.reject { |i| (roll[\dust] ? []).includes(i) } };
			newBass.(roll[\rng], if([(0..7), (8..15)].every { |h| h.any { |i| i >= 2 and: { room.includes(i) } } }) { room } { free })
		} { roll[\bass] ? bass };
	};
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
	newLine = { |rnd| bass.collect { |i, n|
		if(n > 0 and: { rnd.chance(if(style == \silk) { 0.08 } { 0.3 }) }) { rnd.from([12, 7] ++ if(follows) { [] } { [scale[6], scale[2]] }) } { 0 }
	} };
	bassLine = newLine.(dice.(\bass, core));

	// -------- the details: what a variation changes
	// chords: root, fifth and colour notes, each voice moving as little as it can
	newChords = { |rnd| vs = [53, 60, 67]; roots.collect { |deg|
		var pcs = [0, 2, 4, rnd.from([6, 1, 4])].collect { |x| (root + scale[(deg + x) % 7]) % 12 };
		var used = Set.new;
		vs = vs.collect { |v, n|
			var ok = pcs.reject { |p| used.includes(p) }, best;
			best = (v - 12 .. v + 12).select { |m| m >= 50 and: { m <= 76 } and: { ok.includes(m % 12) } }.minItem { |m| (m - v).abs };
			used.add(best % 12); best
		}.sort;
		vs.copy
	} };
	chords = newChords.(det);
	bedChords = if(dice.(\bed).notNil) { newChords.(roll[\rng]) } { chords };
	// pulse: on the 16ths, or a pattern of 3s that moves against the beat
	newPulse = { |rnd| switch(style,
		\silk, { rnd.from([(0..15), (0..15), (0, 3..15), (0..15).reject { |i| i % 4 == 0 }]) },
		\haze, { rnd.from([(0, 3..15), (2, 5..15), (0, 2..14)]) },
		{ rnd.from([(0, 3..15), [2, 5, 7, 10, 13, 15], [3, 6, 9, 14], (2, 4..14)]) }
	) };
	pulse = newPulse.(det);
	if(dice.(\pulse).notNil) { pulse = newPulse.(roll[\rng]) };
	// softest on the kick, loudest in the middle, softer again before the next one
	gains = { |i, top|
		var a = afterKick[i], b = untilKick[i];
		top * case { a == 0 } { 0.3 } { b == 1 } { 0.55 } { snare.includes(i) } { 0.5 } { a == 1 } { 0.85 } { 1 }
	};
	open = free.reject { |i| bass.includes(i) and: { style != \silk } };
	if(open.isEmpty) { open = free };
	[det, dice.(\dust)].do { |rnd|
		if(rnd.notNil) {
			dust = open.select { |i| rnd.chance(if(i.odd) { 0.4 } { 0.25 }) };
			if(dust.isEmpty) { dust = [rnd.from(open)] };
			dust = dust.keep(6).collect { |i| [i, rnd.from(kit[\small])] };
		};
	};   // step, sound
	duck = kick.size > 1 and: { det.chance(0.5) };

	bpm = tempos[style];
	add.(
		"// " ++ style ++ " " ++ seed ++ if(like > 0) { (like + 96).asAscii } { "" } ++ "  " ++ nn.(root).drop(-1) ++ " " ++ modeName,
		tempoLine.(cps, bpm),
		"samples(\"local:\")", "",
		if(lowBass) { "// kick: short, above the bass" } { "// kick: owns the sub" },
		"kick: note(\"" ++ beats.((0..15).collect { |i| if(kick.includes(i)) { nn.(kickNote) } { "~" } }) ++ "\")",
		"  .s(\"sine\").penv(" ++ dice.(\kick, core).from([24, 30, 36]) ++ ").pdecay(" ++ num.(dice.(\kick, core).between(0.025, 0.045), 0.005) ++ ")",
		"  .attack(.001).decay(" ++ num.(tail) ++ ").sustain(0)",
		"  .distort(\"" ++ num.(dice.(\kick, core).between(0.8, 1.6), 0.1) ++ ":.7\")" ++ if(lowBass) { ".hpf(60)" } { "" },
		"  .gain(slider(" ++ if(lowBass) { ".8" } { ".9" } ++ ",0,1,.01)).orbit(1)"
	);
	if(duck) { add.("  .duckorbit(4).duckonset(.004)", "  .duckattack(" ++ num.((step * 1.4).min(0.2)) ++ ").duckdepth(.25)") };

	if(snare.notEmpty) {
		snd = dice.(\snare, det).from(kit[\clap] ++ kit[\snare]);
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
		"  .lpf(slider(" ++ if(lowBass) { 220 } { 180 } ++ ",100,1200,5)).lpenv(" ++ num.(dice.(\bass, core).between(1, 2), 0.1) ++ ")",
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
		"  " ++ { var t = dice.(\pulse, det).from(["sawtooth", "square", "triangle"]); voice.(sound.(\pulse), \pulse, [".s(\"" ++ t ++ "\")"]) }.value ++ ".hpf(250)",
		"  .lpf(slider(" ++ dice.(\pulse, det).from([400, 450, 550]) ++ ",250,3000,10)).lpenv(" ++ num.(dice.(\pulse, det).between(0.8, 2), 0.1) ++ ")",
		"  .lpdecay(" ++ num.(dice.(\pulse, det).between(0.04, 0.08)) ++ ").lpsustain(.2)",
		"  .decay(" ++ num.((step * dice.(\pulse, det).between(0.6, 1.1)).min(0.16)) ++ ").sustain(0)",
		"  .gain(\"" ++ beats.((0..15).collect { |i| if(pulse.includes(i)) { num.(gains.(i, 0.22)) } { "0" } }) ++ "\")",
		"  .delay(" ++ num.(dice.(\pulse, det).between(0.1, 0.25)) ++ ").orbit(3)");

	add.("", "// bed: long, no lows",
		"bed: note(\"<" ++ bedChords.collect { |c| "[" ++ c.collect(nn).join(",") ++ "]" }.join(" ") ++ ">\")",
		"  " ++ { var t = num.(dice.(\bed, det).between(0.08, 0.18)); voice.(sound.(\bed), \bed, [".s(\"supersaw\").unison(3).detune(" ++ t ++ ").spread(.3)"]) }.value ++ ".hpf(220)",
		"  .lpf(slider(" ++ dice.(\bed, det).from([450, 500, 600, 700]) ++ ",250,4000,10))",
		"  .attack(" ++ num.(dice.(\bed, det).between(0.2, 0.6), 0.1) ++ ").release(" ++ num.(dice.(\bed, det).between(0.5, 1), 0.1) ++ ")",
		"  .gain(slider(" ++ if(style == \haze) { ".09" } { ".06" } ++ ",0,.2,.005)).room(.4).orbit(4)");

	hat = if(kit[\hh].notNil and: { sound.(\air).chance(0.6) }) { kit[\hh] } { ["white", 1] };
	add.("", "// dust: only where nothing else is",
		"dust: s(\"" ++ beats.((0..15).collect { |i| dust.detect { |d| d[0] == i } !? { |d| d[1][0] } ? "~" }) ++ "\")",
		"  .hpf(1500).decay(" ++ num.(dice.(\dust, det).between(0.03, 0.06)) ++ ").sustain(0)",
		"  .late(.006).pan(\"<.4 .6 .45 .55>\")",
		"  .gain(\"" ++ beats.((0..15).collect { |i| dust.detect { |d| d[0] == i } !? { |d| num.(d[1][1], 0.05) } ? "0" }) ++ "\")",
		"  .postgain(slider(.4,0,1.5,.01)).orbit(6)",
		"air: s(\"" ++ hat[0] ++ "*16\").hpf(" ++ if(dice.(\air).isNil) { 7000 } { roll[\rng].from([5000, 6000, 8000, 9000]) } ++ ")",
		"  .decay(" ++ if(dice.(\air).isNil) { ".02" } { roll[\rng].from([".012", ".02", ".03", ".045"]) } ++ ").sustain(0)",
		"  .gain(\"" ++ beats.((0..15).collect { |i| if(kick.includes(i) or: { snare.includes(i) }) { "0" } { num.(hat[1] * if(airOn.includes(i % 8)) { 0.06 } { 0.03 }, 0.005) } }) ++ "\")",
		"  .postgain(slider(.4,0,1.5,.01)).orbit(6)");
	out.asArray
};

// ---------------------------------------------------------------- styles for the mixer
// Notes that overlap cost the Brick most, and too many are dropouts. So chords have
// three notes and the bed two. All of them leave the delay and reverb to BrickCollider's bc_score: the
// score has the sends, the ducking and the LFOs in its "// mix" lines. Each lane has random
// numbers of its own, so that one can be written anew without the others.
newStyles = [\dub, \acid, \wonk, \steps, \garage, \techno, \triphop];
order = (dub: [\kick, \bass, \chord, \hats, \rim, \air, \bed], acid: [\kick, \clap, \bass, \acid, \hats, \dust, \air, \bed],
	wonk: [\kick, \clap, \bass, \arp, \vox, \hats, \dust, \bed], steps: [\kick, \snare, \bass, \breaks, \chord, \arp, \air, \bed],
	garage: [\kick, \clap, \rim, \bass, \chord, \vox, \hats, \air, \bed],
	techno: [\kick, \clap, \bass, \chord, \seq, \hats, \rim, \air, \bed], triphop: [\kick, \snare, \bass, \breaks, \keys, \lead, \dust, \noise, \bed]);
bars4 = (dub: [0, 4, 8, 12], acid: [0, 4, 8, 12], techno: [0, 4, 8, 12]);
pat = { |steps, word| beats.((0..15).collect { |i| if(steps.includes(i)) { if(word.isFunction) { word.(i) } { word } } { "~" } }) };
lev = { |f, step = 0.01| beats.((0..15).collect { |i| num.(f.(i), step) }) };
// chords over 4 bars: root, third, fifth and a colour, each voice moving as little as it can
voiced = { |rnd, root, scale, roots, lo = 50, hi = 76|
	var voices = [53, 58, 62, 67] + (lo - 50);
	roots.collect { |deg|
		var pcs = [0, 2, 4, rnd.from([6, 6, 1])].collect { |x| (root + scale[(deg + x) % 7]) % 12 }, used = Set.new;
		voices = voices.collect { |v|
			var ok = pcs.reject { |p| used.includes(p) };
			var best = (v - 12 .. v + 12).select { |m| m >= lo and: { m <= hi } and: { ok.includes(m % 12) } }.minItem { |m| (m - v).abs };
			used.add(best % 12); best
		}.sort;
		voices.copy
	}
};
chordText = { |c| "\"<" ++ c.collect { |v| "[" ++ v.collect(nn).join(",") ++ "]" }.join(" ") ++ ">\"" };
// "AMOUNT:LEVEL" for distort, so that more of it isn't louder (measured: at amount `from` the
// level is `top`, and above it falls by the power `fall`)
dirty = { |amount, from, top, fall| amount = amount.round(0.1); num.(amount, 0.1) ++ ":" ++ num.(top * ((from / amount) ** fall)) };
make = { |style, seed, like, cps, roll|
	var step = 1 / cps / 16, out = List.new, add = { |...l| out.addAll(l) };
	var role = { |r, keep = false|   // the numbers of a lane. keep: a variation has the same
		if(roll.notNil and: { roll[\role] == r }) { roll[\rng] } {
			rng.((seed * 31) + (([\plan, \kick, \clap, \snare, \bass, \chord, \acid, \arp, \vox, \breaks, \hats, \rim, \dust, \air, \bed, \seq, \keys, \lead, \noise].indexOf(r) + 1) * 977)
				+ if(keep) { 0 } { like * 7919 }) } };
	var now = { |r, usual| (roll !? { if(roll[\role] == r) { nil } { roll[r] } }) ? usual };
	var kit = kitOf.(seed, like), sound = { |r| if(roll.notNil and: { roll[\role] == r }) { roll[\rng] } { rng.((seed * 53) + (r.asString.size * 977) + r.asString[0].ascii + (like * 7919)) } };
	var plan = role.(\plan, true), modeName, scale, root, kick, snare, low, kickNote, bassNote, roots, untilKick, afterKick, bass, dur, line, free, soft, r, x, y, q, hat;
	modeName = plan.from(if(style == \acid) { [\aeolian, \phrygian, \phrygian] } { if(style == \techno) { [\aeolian, \phrygian] } { [\aeolian, \aeolian, \dorian] } });
	scale = scales[modeName]; root = 28 + plan.below(7);
	low = [\wonk, \steps, \garage, \triphop].includes(style);   // the bass has the sub, the kick is an octave up
	kickNote = root + if(low) { 12 } { 0 }; bassNote = root + if(low) { 0 } { 12 };
	roots = plan.from(switch(style, \dub, { [[0, 0, 0, 0], [0, 0, 0, 6], [0, 0, 3, 3]] }, \acid, { [[0, 0, 0, 0], [0, 0, 0, 1], [0, 0, 6, 0]] },
		\techno, { [[0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 1]] }, \triphop, { [[0, 0, 5, 5], [0, 0, 3, 3], [0, 5, 3, 4], [0, 0, 0, 5]] },
		{ [[0, 0, 3, 6], [0, 2, 6, 3], [0, 0, 2, 6], [0, 6, 2, 3]] }));
	r = role.(\kick, true);
	kick = now.(\kick, bars4[style] ?? { r.from(switch(style, \wonk, { [[0, 6, 10], [0, 3, 10], [0, 7, 10], [0, 3, 6, 11], [0, 5, 8, 14]] },
		// 2-step: no kick on the 2nd and 3rd beat
		\garage, { [[0, 10], [0, 10], [0, 7, 10], [0, 10, 13], [0, 3, 10], [0, 10, 15]] },
		\triphop, { [[0, 10], [0, 7, 10], [0, 2, 10], [0, 10, 11], [0, 7, 9], [0, 6, 10]] }, { [[0, 10], [0, 3, 10], [0, 7, 10], [0, 6]] })) });
	snare = now.(if([\steps, \triphop].includes(style)) { \snare } { \clap }, switch(style, \dub, { [] }, \steps, { [8] }, { [4, 12] }));
	untilKick = (0..15).collect { |i| (1..16).detect { |d| kick.includes((i + d) % 16) } };
	afterKick = (0..15).collect { |i| (0..15).detect { |d| kick.includes((i - d) % 16) } };
	soft = { |i, top| top * case { afterKick[i] == 0 } { 0.3 } { untilKick[i] == 1 } { 0.6 } { snare.includes(i) } { 0.6 } { 1 } };
	free = (0..15).select { |i| kick.includes(i).not and: { snare.includes(i).not } };

	// the bass: never on the kick, over before the next one
	x = role.(\bass, true);
	bass = now.(\bass, switch(style, \dub, { x.from([[2, 3, 10, 11], [3, 6, 11], [2, 6, 7, 14], [3, 10, 11], [6, 11, 14]]) }, \acid, { x.from([[2, 6, 10, 14], [2, 6, 10, 13, 14]]) },
		// the rumble: what a distorted kick leaves between the beats
		\techno, { x.from([[2, 3, 6, 7, 10, 11, 14, 15], [2, 3, 6, 10, 11, 14], [2, 6, 7, 10, 14, 15], [2, 3, 6, 7, 10, 14], [1, 2, 6, 9, 10, 14]]) },
		\triphop, { x.from([[2, 6, 8, 14], [3, 6, 8, 13], [1, 2, 8, 9, 14], [5, 8, 11, 14], [2, 3, 8, 13, 15], [1, 6, 8, 15]]).select { |i| free.includes(i) } },
		\steps, { [x.from(free.select { |i| i < 8 })] ++ free.select { |i| i > 10 and: { x.chance(0.35) } } },
		\garage, { x.from([[2, 3, 6, 11, 14], [3, 6, 11, 13], [2, 7, 11, 14], [3, 5, 9, 14], [1, 6, 11, 14], [2, 5, 13, 14]]).select { |i| free.includes(i) } }, { [0, 8].collect { |h| free.select { |i| i >= h and: { i < (h + 8) } and: { x.chance(0.45) } } }.flat }));
	if(bass.isEmpty) { bass = [x.from(free)] };
	dur = bass.collect { |i, n| min(min(if(n + 1 < bass.size) { bass[n + 1] - i } { 16 - i }, untilKick[i]), switch(style, \dub, { 2 }, \acid, { 1 }, \techno, { 1 }, \triphop, { 4 }, \steps, { 6 }, \garage, { 2 }, { 3 })) };
	line = bass.collect { |i, n| if(n > 0 and: { x.chance(if(style == \techno) { 0.08 } { 0.3 }) }) { x.from([12, 7, scale[6]]) } { 0 } };

	add.("// " ++ style ++ " " ++ seed ++ if(like > 0) { (like + 96).asAscii } { "" } ++ "  " ++ nn.(root).drop(-1) ++ " " ++ modeName,
		tempoLine.(cps, tempos[style]), "samples(\"local:\")", "",
		"kick: note(\"" ++ pat.(kick, nn.(kickNote)) ++ "\")",
		"  .s(\"sine\").penv(" ++ r.from(if(style == \dub) { [20, 24, 28] } { [28, 32, 36] }) ++ ").pdecay(" ++ num.(r.between(0.025, 0.04), 0.005) ++ ")",
		"  .attack(.001).decay(" ++ num.((step * 1.5).clip(0.1, if(low) { 0.14 } { 0.2 })) ++ ").sustain(0)",
		"  .distort(\"" ++ if(style == \techno) { dirty.(r.between(2.5, 5), 2.5, 0.34, 0.5) } { num.(r.between(0.8, if(style == \dub) { 1 } { 1.8 }), 0.1) ++ ":.7" } ++ "\")" ++ if(low) { ".hpf(55)" } { "" },
		"  .gain(slider(" ++ if(low) { ".8" } { ".9" } ++ ",0,1,.01)).orbit(1)");
	if(snare.notEmpty) {
		x = if([\steps, \triphop].includes(style)) { \snare } { \clap }; r = role.(x); y = r.from(kit[x]);
		add.("", x ++ ": s(\"" ++ pat.(snare, y[0]) ++ "\")", "  .hpf(" ++ if(style == \triphop) { 180 } { 300 } ++ ").decay(" ++ num.((step * 1.3).min(0.17)) ++ ").sustain(0)" ++ if(style == \triphop) { ".lpf(5000)" } { "" },
			"  .gain(slider(" ++ num.(y[1]) ++ ",0,1,.01)).orbit(5)");
	};
	x = role.(\bass, true);
	add.("", "bass: note(\"" ++ { var w = List.new, i = 0, n, gap;
		if(dur.every { |d| d == 1 }) { pat.(bass, { |i| nn.(bassNote + line[bass.indexOf(i)]) }) } {
			while { i < 16 } { n = bass.indexOf(i);
				if(n.isNil) { gap = (bass.detect { |b| b > i } ? 16) - i; w.add(if(gap == 1) { "~" } { "~@" ++ gap }); i = i + gap } {
					w.add(nn.(bassNote + line[n]) ++ if(dur[n] == 1) { "" } { "@" ++ dur[n] }); i = i + dur[n] } };
			w.join(" ") } }.value ++ "\")");
	if(roots.any { |d| d != 0 }) { add.("  .add(note(\"<" ++ roots.collect { |d| y = scale[d]; if(y > 6) { y - 12 } { y } }.join(" ") ++ ">\"))") };
	switch(style,
		\wonk, { add.("  .s(\"sawtooth\").fm(" ++ num.(x.between(0.5, 1.6), 0.1) ++ ").fmh(" ++ x.from([".5", "1", "1.5"]) ++ ")",
			"  .lpf(slider(" ++ x.from([260, 320, 380]) ++ ",100,2500,10)).lpq(6)", "  .lpenv(" ++ num.(x.between(1.5, 3), 0.1) ++ ").lpdecay(" ++ num.(x.between(0.07, 0.14)) ++ ").lpsustain(.1)",
			"  .clip(.9).attack(.003).release(.02)", "  .distort(\"1.5:.45\").gain(slider(.65,0,1,.01)).orbit(2)") },
		\steps, { add.("  .s(\"triangle\").lpf(slider(240,80,1500,5))", "  .clip(.95).attack(.006).release(.03)", "  .distort(\"" ++ num.(x.between(1.2, 2.4), 0.1) ++ ":.5\")", "  .gain(slider(.5,0,1,.01)).orbit(2)") },
		\garage, { add.("  .s(\"" ++ x.from(["square", "sawtooth", "triangle"]) ++ "\").fm(" ++ num.(x.between(0.3, 1), 0.1) ++ ").fmh(1)", "  .lpf(slider(" ++ x.from([240, 280, 340]) ++ ",80,2500,10)).lpq(4)",
			"  .lpenv(" ++ num.(x.between(1.2, 2.4), 0.1) ++ ").lpdecay(" ++ num.(x.between(0.08, 0.14)) ++ ").lpsustain(.2)", "  .clip(.8).attack(.004).release(.02)", "  .distort(\"1.2:.5\").gain(slider(.6,0,1,.01)).orbit(2)") },
		\techno, { add.("  .s(\"" ++ x.from(["sawtooth", "square", "triangle"]) ++ "\").hpf(45)", "  .lpf(slider(" ++ x.from([160, 190, 220]) ++ ",60,1500,5)).lpq(" ++ x.from([2, 4, 6]) ++ ")",
			"  .clip(.95).attack(.01).release(.03)", "  .distort(\"" ++ dirty.(x.between(2, 4), 2, 0.39, 0.86) ++ "\")", "  .gain(slider(.5,0,1,.01)).orbit(2)") },
		\triphop, { add.("  .s(\"triangle\").lpf(slider(" ++ x.from([220, 260, 320]) ++ ",80,1500,5))", "  .clip(.92).attack(.008).release(.05)", "  .distort(\"" ++ num.(x.between(0.8, 1.6), 0.1) ++ ":.6\")", "  .gain(slider(.6,0,1,.01)).orbit(2)") },
		{ add.("  .s(\"" ++ if(style == \dub) { "triangle" } { "square" } ++ "\").hpf(50)", "  .lpf(slider(" ++ if(style == \dub) { 260 } { 220 } ++ ",80,1200,5))",
			"  .clip(.85).attack(.004).release(.03)", "  .distort(\"1:.5\").gain(slider(" ++ if(style == \dub) { ".8" } { ".5" } ++ ",0,1,.01)).orbit(2)") });

	if(style == \garage) {
		r = role.(\chord); x = r.from([[3, 6, 11], [2, 5, 11, 14], [3, 9, 14], [6, 11, 15], [1, 6, 11], [3, 6, 9, 14]]);
		add.("", "// chord: an organ, off the beat", "chord: note(" ++ chordText.(voiced.(r, root, scale, roots, 53, 79).collect { |c| c.drop(1) }) ++ ")", "  .struct(\"" ++ pat.(x, "x") ++ "\")",
			"  " ++ { var t = ".s(\"" ++ r.from(["sine", "triangle"]) ++ "\").fm(" ++ num.(r.between(0.8, 2), 0.1) ++ ").fmh(" ++ r.from([2, 2, 3]) ++ ")"; voice.(sound.(\chord), \organ, [t], 0.35) }.value ++ ".hpf(250)", "  .lpf(slider(" ++ r.from([900, 1200, 1600]) ++ ",200,6000,10))",
			"  .decay(" ++ num.(r.between(0.09, 0.16)) ++ ").sustain(0)", "  .gain(slider(.28,0,.6,.01)).orbit(3)");
	} { if(order[style].includes(\chord)) {
		r = role.(\chord); x = r.from(if(style == \techno) { [[3], [3, 11], [2], [6, 9], [3, 14], [11]] } { if(style == \dub) { [[3, 11], [3, 6, 11], [2, 5, 11], [3, 10], [6, 9, 14]] } { [[2, 5], [3, 13], [6, 12, 14], [2, 7, 13]] } });
		add.("", if([\dub, \techno].includes(style)) { "// chord: short; the delay on the Brick makes it long" } { "// chord: into the delay" }, "chord: note(" ++ chordText.(voiced.(r, root, scale, roots).collect { |c| c.drop(1) }) ++ ")",
			"  .struct(\"" ++ pat.(x, "x") ++ "\")", "  " ++ { var t = num.(r.between(0.06, 0.16)); voice.(sound.(\chord), if(style == \techno) { \tstab } { if(style == \dub) { \chord } { \stab } }, [".s(\"supersaw\").unison(3).detune(" ++ t ++ ")"], 0.35) }.value ++ ".hpf(220)",
			"  .lpf(slider(" ++ r.from([600, 700, 900]) ++ ",200,5000,10)).lpq(" ++ r.from([2, 4, 6]) ++ ")", "  .lpenv(" ++ num.(r.between(1, 2.2), 0.1) ++ ").lpdecay(" ++ num.(r.between(0.06, 0.12)) ++ ").lpsustain(.1)",
			"  .decay(" ++ num.(r.between(0.12, 0.22)) ++ ").sustain(0)" ++ if(style == \techno) { ".distort(\"" ++ dirty.(r.between(1.5, 3.5), 1.5, 0.56, 1.72) ++ "\")" } { "" }, "  .gain(slider(.28,0,.6,.01)).orbit(3)");
	} };
	if(style == \techno) {
		r = role.(\seq); q = r.from([3, 5, 6, 7]);
		y = r.from([[0, 0, 1, 0, 6, 0, 0], [0, 0, 12, 0, 4, 0, 1], [0, 6, 0, 0, 1, 0, 0], [0, 0, 0, 2, 0, 0, 6]]).keep(q).collect { |d| nn.(root + 36 + if(d == 12) { 12 } { scale[d] }) };
		x = (0..15).select { |i| i % 4 != 0 and: { r.chance(0.6) } }; if(x.size < 4) { x = [2, 3, 6, 10, 11, 14] };
		add.("", "// seq: " ++ q ++ " notes over 16 steps. fm makes it scream", "seq: note(\"{" ++ y.join(" ") ++ "}%16\")", "  .struct(\"" ++ pat.(x, "x") ++ "\")",
			"  .s(\"" ++ r.from(["sine", "triangle"]) ++ "\").fm(slider(" ++ num.(r.between(1, 3), 0.1) ++ ",0,12,.1)).fmh(" ++ r.from(["1.41", "2.5", "3.5", "1.5"]) ++ ").hpf(300)",
			"  .lpf(slider(" ++ r.from([900, 1200, 1600]) ++ ",200,8000,10)).lpq(5)", "  .decay(" ++ num.(r.between(0.05, 0.09)) ++ ").sustain(0).distort(\"1.5:.4\")", "  .pan(\"<.4 .6>\").gain(slider(.3,0,.8,.01)).orbit(3)");
	};
	if(style == \triphop) {
		r = role.(\keys); x = r.from([[0, 7], [2, 10], [0, 6, 11], [3, 11], [2, 7, 14]]);
		add.("", "// keys: an old tape of them", "keys: note(" ++ chordText.(voiced.(r, root, scale, roots, 50, 74).collect { |c| c.drop(1) }) ++ ")", "  .struct(\"" ++ pat.(x, "x") ++ "\")",
			"  " ++ voice.(sound.(\keys), \keys, [".s(\"triangle\").fm(1).fmh(2)"], 0.2) ++ ".hpf(200)", "  .lpf(slider(" ++ r.from([800, 1000, 1300]) ++ ",200,5000,10))",
			"  .attack(.005).decay(" ++ num.(r.between(0.5, 0.8)) ++ ").sustain(0).vib(" ++ num.(r.between(3, 4.5), 0.1) ++ ").vibmod(.12)", "  .gain(slider(.26,0,.6,.01)).orbit(3)");
		r = role.(\lead); q = [0, 2, 3, 4, 6].collect { |d| root + 36 + scale[d] }; x = r.below(4);
		y = 2.collect { pat.(r.from([[2, 5, 6], [6, 9, 11], [10, 13, 14], [2, 3, 7], [6, 7, 10, 14]]), { x = (x + r.from([-1, -1, 1, 1, 2, -2])).fold(0, 4).asInteger; nn.(q[x]) }).replace("[~ ~ ~ ~]", "~") };
		add.("", "// lead: two short calls, the tape answers", "lead: note(\"<[" ++ y[0] ++ "] ~ [" ++ y[1] ++ "] ~>\")",
			"  " ++ voice.(sound.(\lead), \lead, [".s(\"triangle\")", ".s(\"sawtooth\").vowel(\"<a o>\").postgain(.5)"], 0.2) ++ ".hpf(300)", "  .lpf(slider(" ++ r.from([1400, 1800, 2200]) ++ ",300,7000,10))",
			"  .clip(1.5).attack(.01).decay(.4).sustain(.4).release(.12)", "  .vib(5).vibmod(.15).gain(slider(.22,0,.6,.01)).orbit(4)");
	};
	if(style == \acid) {
		r = role.(\acid);
		x = (0..15).select { |i| r.chance(if(i % 4 == 0) { 0.5 } { 0.8 }) }; if(x.size < 6) { x = (1, 3..15) };
		y = [0, 0, 0, 0, 12, 12, scale[2], scale[6], scale[1]];
		add.("", "// acid: turn lpf and lpq", "acid: note(\"" ++ pat.(x, { |i| nn.(root + 24 + r.from(y)) }) ++ "\")", "  .s(\"" ++ r.from(["sawtooth", "sawtooth", "square"]) ++ "\").hpf(130)",
			"  .lpf(slider(" ++ r.from([350, 420, 500]) ++ ",150,4000,10)).lpq(slider(" ++ r.from([10, 12, 14]) ++ ",0,24,.5))", "  .lpenv(slider(" ++ num.(r.between(1.8, 2.8), 0.1) ++ ",0,5,.1)).lpdecay(" ++ num.(r.between(0.07, 0.12)) ++ ").lpsustain(0)",
			"  .decay(" ++ num.((step * 1.1).min(0.14)) ++ ").sustain(0).distort(\"1.2:.4\")", "  .gain(\"" ++ lev.({ |i| if(x.includes(i)) { soft.(i, r.from([0.22, 0.22, 0.34])) } { 0 } }) ++ "\").orbit(3)");
	};
	if(order[style].includes(\arp)) {
		r = role.(\arp); y = voiced.(r, root, scale, roots, 62, 86); x = r.from([(0, 3..15), (1, 4..15), (0, 2..14), [1, 3, 6, 7, 9, 12, 14, 15], [2, 5, 7, 10, 13, 15]]); q = r.from([[0, 2, 1, 3], [3, 1, 2, 0], [0, 1, 2, 3], [2, 0, 3, 1]]);
		add.("", "// arp: against the beat", "arp: note(\"<" ++ y.collect { |c| "[" ++ c[q].collect(nn).join(" ") ++ "]*4" }.join(" ") ++ ">\")", "  .struct(\"" ++ pat.(x, "x") ++ "\")",
			"  " ++ { var t = r.from(["triangle", "square", "sawtooth"]); voice.(sound.(\arp), \arp, [".s(\"" ++ t ++ "\")"]) }.value ++ ".hpf(350)", "  .lpf(slider(" ++ r.from([900, 1200, 1500]) ++ ",300,7000,10)).lpenv(1).lpdecay(.06)", "  .decay(" ++ num.(r.between(0.07, 0.12)) ++ ").sustain(0)",
			"  .pan(\"<.35 .6 .45 .65>\").gain(slider(.4,0,1,.01)).orbit(3)");
	};
	if(style == \wonk) {
		r = role.(\vox); y = voiced.(r, root, scale, roots);
		add.("", "// vox: a choir of one", "vox: note(" ++ chordText.(y.collect { |c| c[[1, 3]] }) ++ ")", "  .struct(\"" ++ r.from(["~@6 x@4 ~@6", "~@2 x@3 ~@5 x@3 ~@3", "~@10 x@5 ~"]) ++ "\")",
			"  " ++ { var t = r.from(["a o e o", "o a o e", "e a a o"]); voice.(sound.(\vox), \vox, [".s(\"sawtooth\").vowel(\"<" ++ t ++ ">\")"]) }.value ++ ".hpf(300)", "  .attack(.03).release(.12).vib(5).vibmod(.12)", "  .gain(slider(.15,0,.6,.01)).orbit(4)");
	};
	if(style == \garage) {
		r = role.(\vox); y = voiced.(r, root, scale, roots, 57, 81);
		add.("", "// vox: cut short, up an octave at the end", "vox: note(" ++ chordText.(y.collect { |c| c[[1, 3]] }) ++ ")", "  .struct(\"" ++ pat.(r.from([[7, 9], [2, 3, 13], [6, 7, 14], [5, 9, 11], [1, 3, 14]]), "x") ++ "\")",
			"  .add(note(\"<0 0 0 [0@3 12]>\"))", "  " ++ { var t = r.from(["a o e o", "o a o e", "e a a o"]); voice.(sound.(\vox), \vox, [".s(\"sawtooth\").vowel(\"<" ++ t ++ ">\")"]) }.value ++ ".hpf(350)", "  .clip(.8).attack(.008).release(.04)", "  .gain(slider(.22,0,.6,.01)).orbit(4)");
	};
	if(order[style].includes(\breaks)) {
		r = role.(\breaks); x = r.from(if(style == \triphop) { ["breaks165", "breaks125", "breaks157"] } { ["breaks165", "breaks125", "breaks152", "breaks157"] });   // splice needs one bar
		y = (0..7).collect { |i| if(r.chance(0.35)) { r.below(8) } { i } }; y = y.collect { |v, i| if(i % 2 == 1 and: { r.chance(0.25) }) { "[" ++ v ++ " " ++ v ++ "]" } { v.asString } };
		if(style == \triphop) {
			add.("", "// breaks: slowed down to the tempo, and worn", "breaks: s(\"" ++ x ++ "\").splice(8, \"" ++ y.join(" ") ++ "\")", "  .hpf(slider(" ++ r.from([200, 250, 320]) ++ ",60,4000,10)).lpf(slider(" ++ r.from([3000, 3800, 4600]) ++ ",500,12000,50))",
				"  .clip(1).release(.01).distort(\"" ++ r.from(["1:.42", "1.5:.3", "2:.22"]) ++ "\")", "  .gain(slider(.35,0,1,.01)).orbit(6)") } {
		add.("", "// breaks: cut in 8, without its lows", "breaks: s(\"" ++ x ++ "\").slice(8, \"" ++ y.join(" ") ++ "\")", "  .hpf(slider(400,100,4000,10)).clip(1).release(.01)", "  .gain(slider(.25,0,1,.01)).orbit(6)") };
	};
	if(order[style].includes(\hats)) {
		r = role.(\hats); x = if([\wonk, \garage].includes(style)) { (0..15).select { |i| i % 4 == 2 or: { r.chance(0.35) } } } { [2, 6, 10, 14] };
		hat = if(kit[\hh].notNil and: { sound.(\hats).chance(0.8) }) { if([\acid, \dub, \techno].includes(style)) { kit[\oh] } { kit[\hh] } } { ["white", 1] };
		add.("", "hats: s(\"" ++ if(hat[0] == "white") { pat.(x, "white") } { hat[0] ++ "\").struct(\"" ++ pat.(x, "x") } ++ "\").hpf(" ++ (r.from([6500, 7500, 8500]) * if(hat[0] == "white") { 1 } { 0.6 }).asInteger ++ ")", "  .decay(" ++ num.(r.between(0.04, 0.08)) ++ ").sustain(0)" ++ if(style == \wonk) { ".late(\"[0 .014]*8\")" } { "" },
			"  .gain(\"" ++ lev.({ |i| hat[1] * if(x.includes(i)) { if(i % 4 == 2) { if(style == \garage) { 0.22 } { 0.14 } } { if(style == \garage) { 0.1 } { 0.07 } } } { 0 } }) ++ "\")", "  .postgain(slider(.7,0,1.5,.01)).orbit(6)");
	};
	[\rim, \dust].do { |n| if(order[style].includes(n)) {
		r = role.(n); y = free.reject { |i| bass.includes(i) }; if(y.isEmpty) { y = free };
		// small snare hits on the 16ths that swing
		if(style == \garage and: { y.any(_.odd) }) { y = y.select(_.odd) };
		x = y.select { r.chance(0.35) }; while { x.size < min(2, y.size) } { x = (x ++ [r.from(y)]).asSet.asArray.sort }; x = x.keep(if(n == \rim) { 3 } { 5 }).collect { |i| [i, r.from(if(n == \rim) { kit[\rim] } { kit[\small] })] };
		add.("", n ++ ": s(\"" ++ pat.(x.collect(_[0]), { |i| x.detect { |d| d[0] == i }[1][0] }) ++ "\")", "  .hpf(900).decay(" ++ num.(r.between(0.04, 0.08)) ++ ").sustain(0)", "  .pan(\"<.4 .6 .45 .55>\")",
			"  .gain(\"" ++ lev.({ |i| x.detect { |d| d[0] == i } !? { |d| d[1][1] } ? 0 }) ++ "\")", "  .postgain(slider(.45,0,1.5,.01)).orbit(6)");
	} };
	if(order[style].includes(\air)) {
		r = role.(\air); x = r.from([[2, 6], [2, 5], [1, 4, 7], [3, 6]]); hat = if(kit[\hh].notNil and: { sound.(\air).chance(0.5) }) { kit[\hh] } { ["white", 1] };
		add.("", "air: s(\"" ++ hat[0] ++ "*16\").hpf(" ++ r.from([7000, 8000, 9000]) ++ ")", "  .decay(" ++ r.from([".015", ".02", ".03"]) ++ ").sustain(0)",
			"  .gain(\"" ++ lev.({ |i| hat[1] * if(kick.includes(i) or: { snare.includes(i) }) { 0 } { if(x.includes(i % 8)) { 0.06 } { 0.03 } } }, 0.005) ++ "\")", "  .postgain(slider(.4,0,1.5,.01)).orbit(6)");
	};
	if(style == \triphop) {
		r = role.(\noise);
		// not s("crackle"): that costs a quarter of what the Brick has
		x = (0..15).select { r.chance(0.5) }; if(x.size < 5) { x = [0, 3, 6, 7, 11, 14] };
		add.("", "// noise: the crackle of a record", "noise: s(\"" ++ pat.(x, "white") ++ "\")", "  .late(rand.mul(.05)).hpf(2500).decay(.002).sustain(0).gain(rand.mul(.5)).pan(rand)", "  .postgain(slider(1.5,0,6,.1)).orbit(6)");
	};
	r = role.(\bed);
	add.("", "bed: note(" ++ chordText.(voiced.(r, root, scale, roots).collect { |c| c[[0, 2]] }) ++ ")", "  " ++ { var t = num.(r.between(0.08, 0.18)); voice.(sound.(\bed), \bed, [".s(\"supersaw\").unison(3).detune(" ++ t ++ ")"]) }.value ++ ".hpf(220)", "  .lpf(slider(" ++ r.from([400, 500, 600]) ++ ",200,4000,10))",
		"  .attack(" ++ num.(r.between(0.2, 0.6), 0.1) ++ ").release(" ++ num.(r.between(0.2, 0.4), 0.1) ++ ")", "  .gain(slider(" ++ if(style == \dub) { ".07" } { ".08" } ++ ",0,.2,.005)).orbit(4)");
	if(style == \garage) { swung.(out.asArray) } { out.asArray }
};
// One number for the swing of the whole score: each second 16th comes later, .2 by a fifth of a
// 16th. The clap is on the beat and the bed is long, so they don't need it
swung = { |lines|
	var n = lines.indexOfEqual("samples(\"local:\")") + 1;
	~rsLanes.parseLanes(lines).reverse.do { |x|
		if(["clap", "bed"].includesEqual(x[\name]).not) { lines = lines.insert(x[\last] + 1, "  .swingBy(swing,8)") } };
	lines.keep(n) ++ ["// swing: 0 straight, .2 garage, .33 triplets", "const swing = .2"] ++ lines.drop(n)
};
// the mixer for each style: sends, a little ducking, the delay, one slow LFO
mixes = (
	dub: ["synth_fx .6 perc_fx .35 synth_duck .2 glue .3", "delay_time d8th delay_fb .6 delay_tone .4 delay_mix .5", "reverb .4 rev_size .8", "mod1_dest delay_tone mod1_shape drift mod1_rate .08 mod1_depth .3"],
	acid: ["synth_fx .3 perc_fx .25 synth_drive .15 synth .6 glue .3", "synth_duck .2 delay_time d8th delay_fb .4", "reverb .25 rev_size .5", "mod1_dest synth_fx mod1_shape sine mod1_rate .06 mod1_depth .2"],
	wonk: ["synth_fx .4 perc_fx .25 bass_drive .15 bass .6 glue .25", "synth_duck .25 delay_time 8th delay_fb .35", "reverb .3 rev_size .55", "mod1_dest synth_filt mod1_shape drift mod1_rate .1 mod1_depth -.15"],
	steps: ["synth_fx .5 perc_fx .3 bass_drive .1 bass .6 glue .25", "synth_duck .2 perc_duck .15 delay_time d4th delay_fb .5", "reverb .35 rev_size .75", "mod1_dest perc_filt mod1_shape drift mod1_rate .1 mod1_depth .15"],
	garage: ["synth_fx .35 perc_fx .25 bass_drive .1 bass .6 glue .25", "synth_duck .15 delay_time d8th delay_fb .35", "reverb .3 rev_size .5", "mod1_dest synth_filt mod1_shape drift mod1_rate .1 mod1_depth .12"],
	techno: ["synth_fx .6 perc_fx .35 kick_drive .1 synth_drive .2 glue .4", "synth_duck .35 bass_duck .25 perc_duck .15 synth .6", "delay_time d8th delay_fb .75 delay_drive .5 delay_wow .2", "delay_tone .5 delay_mix .5 reverb .3 rev_size .75",
		"mod1_dest delay_fb mod1_shape drift mod1_rate .07 mod1_depth .25", "mod2_dest delay_tone mod2_shape tri mod2_rate .04 mod2_depth .3"],
	triphop: ["synth_fx .55 perc_fx .2 bass_drive .1 synth_duck .15 glue .4", "delay_time d8th delay_fb .55 delay_drive .4 delay_wow .75", "delay_tone .35 delay_mix .5 reverb .3 rev_size .6", "mod1_dest synth_filt mod1_shape drift mod1_rate .08 mod1_depth -.12"]
);
plainMix = ["synth_fx .3 perc_fx .2 reverb .3 rev_size .7 glue .2", "delay_time d8th delay_fb .4"];
// A song for the lanes of a score: four scenes, an order and moves. The number chooses one of
// several shapes: long builds for techno, dub, acid and silk, shorter parts for the others
shapes = (
	long: ["A16 B16 C32 D16 C32 A16", "A32 B16 C32 B8 D16 C48 A16", "B16 C32 D8 B16 C32 D16 C32 A16", "A16 B32 C32 D32 C32 A16", "D16 A16 B16 C48 D16 C32 A16"],
	club: ["A16 B16 C32 D16 B8 C32 A16", "A8 B8 C32 D16 B16 C32 B8 A8", "B16 C32 D16 A8 C32 B8 A8", "A16 B16 C16 D8 C32 D16 B8 C32 A8", "D8 B16 C32 A8 D16 B8 C32 A16"],
	slow: ["A8 B8 C16 D8 C16 B8 C16 A8", "D8 B8 C16 D8 C32 D8 A8", "A16 B16 C32 D16 C32 A16", "A8 C16 B8 C16 D16 C24 A8", "B8 C16 A4 C16 D8 B8 C24 D8"]
);
arrange = { |style, lines, seed = 0, like = 0|
	var names = ~rsLanes.parseLanes(lines).collect { |x| x[\name].asSymbol }, has = { |n| names.includes(n) }, rnd = rng.((seed * 89) + 23 + (like * 7919));
	// the crackle rests while the break plays: it can't be heard under it, and costs a quarter of triphop
	var scene = { |n, what| "// scene " ++ n ++ ": " ++ names.collect { |x, i| if(what.(x) and: { (x == \noise and: { what.(\breaks) } and: { has.(\breaks) }).not }) { i + 1 } }.reject(_.isNil).join(" ") };
	var main = [\acid, \chord, \arp, \keys, \pulse].detect(has), from, pos, parts, intro, build, rest;
	var drums = [\kick, \clap, \snare, \hats, \rim, \dust, \air, \breaks], soft = [\bed, \noise, \dust, main];
	parts = rnd.from(shapes[case { [\dub, \techno, \acid, \silk].includes(style) } { \long } { [\half, \haze, \triphop].includes(style) } { \slow } { \club }]);
	// what the main lane's filter starts from
	pos = ~rsLanes.parseLanes(lines).detect { |x| x[\name].asSymbol == main };
	from = lines.copyRange(pos[\line], pos[\last]).join.findRegexp("\\.lpf\\(slider\\(([0-9]+)")[1][1].asInteger;
	// the intro: the beat, or the chords alone
	intro = rnd.from([
		{ |x| [\kick, \hats, \rim, \air, \dust, \bed, \noise].includes(x) or: { [\dub, \techno].includes(style) and: { x == \chord } } or: { x == \keys } },
		{ |x| soft.includes(x) or: { [\hats, \air].includes(x) } },
		{ |x| [\kick, \clap, \snare, \hats, \air, \dust, \noise, \breaks].includes(x) }]);
	// the build: all but the bass, or all but the kick
	build = rnd.from([{ |x| [\bass, \vox, \lead].includes(x).not }, { |x| [\bass, \vox, \lead].includes(x).not }, { |x| [\kick, \bass].includes(x).not }]);
	// the break: no beat; sometimes the bass stays
	rest = rnd.from([{ |x| drums.includes(x).not and: { x != \bass } or: { x == \dust } or: { x == \rim } }, { |x| [\kick, \clap, \snare, \breaks, \air].includes(x).not }, { |x| soft.includes(x) or: { [\vox, \lead, \arp, \seq].includes(x) } }]);
	// the pad of techno is a fifth of its load: it rests in C, and the break brings it back
	[scene.("A", intro), scene.("B", build), scene.("C", { |x| style != \techno or: { x != \bed } }), scene.("D", rest),
		"// song: " ++ parts,
		"// mix B: perc_fx .5",
		"// mix D: synth_fx .75 reverb .5 delay_fb " ++ switch(style, \techno, { ".95" }, \triphop, { ".75" }, { ".65" }),
		"// move " ++ main ++ " lpf: " ++ from ++ " " ++ (from * rnd.from([2, 2.5, 3])).round(10).asInteger ++ " B",
		"// move perc_filt: .5 0 A"]
	++ rnd.from([["// move kick_filt: 0 .35 B", "// move synth_filt: -.45 0 D"], ["// move synth_filt: .35 0 B", "// move synth_filt: -.45 0 D"], ["// move kick_filt: 0 .35 B", "// move synth_filt: 0 .4 D"], ["// move low_cut: 0 .4 B", "// move synth_filt: -.5 0 D"]])
};

// any style; song: with scenes, an order and moves after the first lines
buildAny = { |style, seed, like, cps, song = false|
	var l = case { style == \rick } { rick.(seed, like, cps) } { newStyles.includes(style) } { make.(style, seed, like, cps) } { build.(style, seed, like, cps) };
	var mix = if(style == \rick) { [] } { mixes[style] ? if(song) { plainMix } { [] } };   // rick writes its own
	// rick has its own sets: a song is an order of them (in bars that its phrases fit) and the figure opening at the peak
	var rickSong = { var r = rng.((seed * 89) + 23 + (like * 7919)), f = l.join("\n").findRegexp("figure: [^\n]*\n[^\n]*lpf\\(slider\\(([0-9]+)");
		["// song: " ++ r.from(["A12 C24 B12 C24 D12 A12", "A24 B12 C24 D12 C24", "D12 A24 C24 B12 C24 D12", "A12 B12 C24 D12 C24 A12"])]
		++ if(f.notEmpty) { var x = f[1][1].asInteger; ["// move figure lpf: " ++ x ++ " " ++ (x * 2) ++ " C"] } { [] } };
	l.keep(2) ++ mix.collect { |x| "// mix: " ++ x } ++ if(song) { if(style == \rick) { rickSong.value } { arrange.(style, l, seed, like) } } { [] } ++ l.drop(2)
};
~genBuild = buildAny;   // for tests
~genStyles = styles ++ newStyles ++ [\rick];   // for Tab after gen

// ---------------------------------------------------------------- taste
// Ctrl+Y and Ctrl+V keep what a score is made of as liked or not, in taste.txt: "+ NAME mark
// mark ...". A number always gives the same score. What changes is which number `gen` takes: it
// looks at some, and prefers those with more of what was liked
marksOf = { |lines|
	var style = lines[0].asString.drop(3).split($ )[0], out = List[style];
	// the key and mode of the first line ("// rick 4016  f aeolian")
	lines[0].asString.split($ ).reject(_.isEmpty).drop(3).do { |w| if(w.every(_.isAlpha)) { out.add("key=" ++ w) } };
	~rsLanes.parseLanes(lines).do { |x|
		var t = lines.copyRange(x[\line], x[\last] ? x[\line]).join(" "), lane = x[\name];
		var c = if(x[\line] > 0) { lines[x[\line] - 1].asString } { "" }, notes;
		// what the comment over the lane says it is ("// 5 figure: round in 7 steps"), and how many notes it plays
		if(c.beginsWith("//") and: { c.includes($:) }) { c = c.copyToEnd(c.indexOf($:) + 1).collect { |ch| if(ch.isAlphaNum) { ch } { $_ } };
			while { c.contains("__") } { c = c.replace("__", "_") }; if(c.beginsWith("_")) { c = c.drop(1) };
			if(c.size > 1) { out.add(lane ++ "#" ++ c.keep(32)) } };
		notes = t.findRegexp("note\\(\"([^\"]*)").clump(2).collect { |m| m[1][1].split($ ).collect { |w| w.select { |ch| ch.isAlphaNum } }.select { |w| w.size > 1 and: { "abcdefg".includes(w[0]) } and: { w.last.isDecDigit } } }.flatten;
		if(notes.notEmpty) { out.add(lane ++ "^" ++ notes.asSet.size.min(4)) };
		// its sounds, and for the beat its steps
		t.findRegexp("(^|[^a-z])s\\(\"([^\"]*)\"\\)").clump(3).do { |m| m[2][1].split($ ).collect { |w| w.select { |c| c.isAlphaNum or: { "_:".includes(c) } } }.do { |w|
			if(w.size > 1 and: { w[0].isAlpha }) { out.add(lane ++ "=" ++ w) } } };
		if(["kick", "bass", "chord", "rim"].includesEqual(lane)) {
			t.findRegexp("\"([^\"]*[~x][^\"]*)\"").clump(2).keep(1).do { |m| out.add(lane ++ "|" ++ m[1][1].inject("", { |a, c| if(" []~*@".includes(c)) { a ++ if(c == $ ) { $_ } { c } } { if(a.notEmpty and: { a.last == $x }) { a } { a ++ "x" } } })) } };
	};
	out.asSet.asArray.sort
};
taste = List.new;   // [name, 1 or -1, marks]
if(File.exists(tastePath)) {
	File.readAllString(tastePath).split($\n).do { |l| var w = l.split($ ); if(w.size > 2 and: { ["+", "-"].includesEqual(w[0]) }) { taste.add([w[1], if(w[0] == "+") { 1 } { -1 }, w.drop(2)]) } }
};
~genTaste = { |name, lines, what|
	var v = if(what == "yes") { 1 } { -1 }, l = lines.reject(_.isEmpty);
	if(l.isEmpty or: { ~rsLanes.parseLanes(l).isEmpty }) { "ERROR: no score to judge".postln; "error" } {
		taste = taste.reject { |t| t[0] == name }; taste.add([name, v, marksOf.(l)]);
		while { taste.size > 300 } { taste.removeAt(0) };
		File.use(tastePath, "w", { |f| taste.do { |t| f.write(if(t[1] > 0) { "+ " } { "- " } ++ t[0] ++ " " ++ t[2].join(" ") ++ "\n") } });
		if(v > 0) { "you like " } { "you don't like " } ++ name ++ " (" ++ taste.count { |t| t[1] > 0 } ++ " liked, " ++ taste.count { |t| t[1] < 0 } ++ " not)"
	}
};
// how much the marks of a score were liked: 0 = no idea. A mark seen once counts little
judge = { |marks|
	var up = Dictionary.new, down = Dictionary.new, sum = 0;
	taste.do { |t| t[2].do { |m| if(t[1] > 0) { up[m] = (up[m] ? 0) + 1 } { down[m] = (down[m] ? 0) + 1 } } };
	marks.do { |m| sum = sum + log(((up[m] ? 0) + 1) / ((down[m] ? 0) + 1)) };
	sum / marks.size.max(1).sqrt
};
~genJudge = { |lines| judge.(marksOf.(lines)) };
~genMarks = { |lines| marksOf.(lines) };   // for tests
// style (nil: any) -> [style, number]: one of five by taste, every fifth time just any
pick = { |style|
	var one = { [style ?? { (styles ++ newStyles).choose }, 1000 + 9000.rand] };
	if(taste.isEmpty or: { 0.2.coin }) { one.value } {
		{ one.value }.dup(5).maxItem { |g| ~genJudge.(buildAny.(g[0], g[1], 0, tempoFor.(g[0], g[1]))) + 0.3.rand }
	}
};

// "[a ~ ~ b]*4" or "~@2 c2@3 ...": [[step, length in steps, word], ...], nil if it has
// more in it than that
grid = { |str|
	var i = 0, bad = false, seq, num;
	num = { var t = ""; while { i < str.size and: { str[i].isDecDigit } } { t = t ++ str[i]; i = i + 1 }; if(t.isEmpty) { bad = true; 1 } { t.asInteger.max(1) } };
	// a list of [weight, events]; events are [from, to, word] in 0..1
	seq = { |deep|
		var items = List.new, total, pos = 0, out = List.new, w, e, start;
		while { i < str.size and: { str[i] != $] } and: { bad.not } } {
			if(str[i] == $  ) { i = i + 1 } {
				if(str[i] == $[) { i = i + 1; e = seq.(true); i = i + 1 } {
					start = i;
					while { i < str.size and: { str[i].isAlphaNum or: { "~:#._-".includes(str[i]) } } } { i = i + 1 };
					if(i == start) { bad = true } { e = [[0, 1, str.copyRange(start, i - 1)]] };
				};
				w = 1;
				while { bad.not and: { i < str.size } and: { "*@".includes(str[i]) } } {
					i = i + 1;
					if(str[i - 1] == $*) {
						var n = num.value;
						if(n > 64) { bad = true } { e = n.collect { |k| e.collect { |x| [(x[0] + k) / n, (x[1] + k) / n, x[2]] } }.flatten(1) }
					} { w = num.value };
				};
				items.add([w, e]);
			};
		};
		if(deep != (str[i] == $])) { bad = true };
		total = items.collect(_[0]).sum;
		items.do { |x| x[1].do { |y| out.add([(pos + (y[0] * x[0])) / total, (pos + (y[1] * x[0])) / total, y[2]]) }; pos = pos + x[0] };
		out.asArray
	};
	e = seq.(false);
	if(bad) { nil } { e.reject { |x| x[2] == "~" }.collect { |x| [(x[0] * 16).round.asInteger, ((x[1] - x[0]) * 16).round.asInteger.max(1), x[2]] } }
};
// the steps of a lane by name, [] if there is no such lane, nil if they can't be read
stepsOf = { |lines, lanes, name|
	var x = lanes.detect { |y| y[\name] == name }, m, g;
	if(x.isNil) { [] } {
		m = lines.copyRange(x[\line], x[\last] ? x[\line]).join(" ").findRegexp("\"([^\"]*)\"");
		g = if(m.isEmpty) { nil } { grid.(m[1][1]) };
		// a note that lasts takes all its steps
		g !? { g.collect { |y| (0 .. y[1] - 1) + y[0] } }
	}
};
// Lane x of the score, written anew to fit the others. Its mark and what its sliders
// are set to stay. An array of lines, or a message
~genLane = { |lines, lanes, x|
	var m = (lines[0] ? "").findRegexp("^// ([a-z]+) ([0-9]+)([a-z]?) "), role = x[\name].asSymbol, have = (), unread, new, old, tries = 0, seed, knobs, roles = [\kick, \snare, \bass, \pulse, \bed, \dust, \air];
	old = lines.copyRange(x[\line], x[\last]);
	if(m.notEmpty and: { newStyles.includes(m[1][1].asSymbol) }) { roles = order[m[1][1].asSymbol] };
	[\kick, \snare, \clap, \bass, \dust].do { |n|
		var g = stepsOf.(lines, lanes, n.asString);
		if(g.isNil) { if(n != role) { unread = n } } {
			// of the others only the starts matter, of the bass all it covers
			have[n] = if(n == \bass) { g.flat } { g.collect(_.first) }.asSet.asArray.sort };
	};
	case
	{ m.isEmpty or: { (styles ++ newStyles).includes(m[1][1].asSymbol).not } } { "only in a score from gen (its first line says which)" }
	{ roles.includes(role).not } { "can't write a new \"" ++ role ++ "\"" }
	{ unread.notNil } { "can't read the pattern of " ++ unread }
	{ have[\kick] == [] } { "there is no kick to fit to" }
	{
		if(have[\kick].isNil) { have[\kick] = nil };
		while { tries < 30 and: { new.isNil or: { new == old } } } {
			seed = 100000.rand; tries = tries + 1;
			new = (if(newStyles.includes(m[1][1].asSymbol)) { make } { build }).(m[1][1].asSymbol, m[2][1].asInteger, if(m[3][1].isEmpty) { 0 } { m[3][1][0].ascii - 96 }, (~rsTempoOf.(lines) !? (_ / 240)) ? ~ptmClock.tempo,
				(role: role, rng: rng.(seed), kick: have[\kick], snare: have[\snare], clap: have[\clap], bass: if(role == \bass) { nil } { have[\bass] }, dust: have[\dust]));
			new = { var l = ~rsLanes.parseLanes(new), y = l.detect { |z| z[\name] == x[\name] }; y !? { new.copyRange(y[\line], y[\last]) } }.value;
			if(new.isNil) { tries = 99 } {
				new[0] = x[\label] ++ new[0].drop(x[\name].size);
				// slider(VALUE,min,max,step): the same knob keeps its value
				knobs = old.join("\n").findRegexp("slider\\(([-0-9.]+),([^)]*)\\)").clump(3);
				new = new.collect { |l|
					l.findRegexp("slider\\(([-0-9.]+),([^)]*)\\)").clump(3).do { |k|
						var same = knobs.detect { |q| q[2][1] == k[2][1] };
						if(same.notNil) { l = l.replace(k[0][1], same[0][1]); knobs.remove(same) };
					};
					l
				};
			};
		};
		if(tries >= 99) { "this style has no " ++ role } { new }
	}
};

// ReverbRick, synths only. What the player's tracks have in common (measured in ~/audio-study): one key
// for minutes, 118-124 BPM, kicks of four or in odd groups (5+5+6, 3+3+10), parts that go round on
// cycles of their own and meet only after bars (low end 24 steps, hats 16, figure 7), a sub between
// the kicks with a dip on them and none when the kick rests, a note just before the kick, a chord that
// moves slowly through the key, a steady level and no pumping. Sets: A groove, B the beat under the pad
// chords, C peak, D float without kick
rick = { |seed, like, cps|
	var core = rng.(seed), det = rng.((seed * 31) + 7 + (like * 7919)), out = List.new, add = { |...l| out.addAll(l) };
	var pc = core.from([9, 1, 3, 10, 5]), mode = core.from([\aeolian, \aeolian, \aeolian, \dorian]), sc = scales[mode];
	// the sounds: a draw of their own, so that a number keeps its notes. With the packs some lanes
	// play an instrument or a drum machine instead of a plain wave
	var tone = rng.((seed * 53) + 11 + (like * 7919)), pl, figSnd, padSnd, hatSnd, padStyle, padLines, stab, qbLine;
	var padLen, kn = pc + 24, kick, sub = List.new, pick, low, lowC, fig, figN, hats, hatN, phrase, pad, r, qa, qb, qc, qd, lanes, on, t;
	var steps = { |on, word, n = 16| (0 .. n - 1).collect { |i| if(on.includes(i)) { word } { "~" } }.join(" ") };
	if(kn < 27) { kn = kn + 12 };
	kick = [[0, 4, 8, 12], [0, 4, 8, 12], [0, 5, 10], [0, 3, 6], [0, 6, 10], [0, 3, 10]][core.below(6)];
	// the sub: in the middle of each gap between kicks, and once more in a long one
	kick.do { |a, i| var b = kick[i + 1] ? (kick[0] + 16), g = b - a;
		if(g >= 3) { sub.add(a + (g / 2).round.asInteger) }; if(g >= 8) { sub.add(a + (g * 0.8).round.asInteger) } };
	sub = sub.collect(_ % 16).asSet.asArray.sort;
	pick = if(core.chance(0.6)) { kick.collect { |k| (k - 1) % 16 }.reject { |k| sub.includes(k) or: { kick.includes(k) } } } { [] };
	if(pick.isEmpty) { pick = [15] };   // at least the one before the bar
	// the low end: a hit every 3 steps, round in 24 or 12 (three or six of them in a bar of 16)
	lowC = core.from([24, 24, 12]);
	low = (lowC / 3).asInteger.collect { |i| if(i == 0 or: { core.chance(0.7) }) { kn + 12 } { kn + 12 + core.from([7, 10, 12, sc[2]]) } };
	// it always turns somewhere: a line on the root alone was never kept
	if(low.asSet.size == 1) { low[(low.size / 2).asInteger] = kn + 12 + sc[2] };
	// the figure: 2 or 3 notes in a cycle of 5, 6 or 7 steps
	figN = core.from([7, 7, 5, 6]); fig = ([0] ++ (1 .. figN - 1).scramble.keep(core.from([1, 2]))).sort;
	r = det.from([[0, sc[2], 7], [0, 7, 12], [sc[2], 7, sc[4] + 12 - 12]]);
	hats = core.from([[[2, 6, 10, 14], 16], [[3, 6, 9, 12, 15], 16], [[2], 3], [[1, 4], 6]]);
	phrase = if(lowC == 24) { 3 } { core.from([2, 4]) };
	t = pc + 48; if(t > 57) { t = t - 12 };
	// slowly moving chords: four degrees of the mode, each a stack of thirds kept near the root
	padLen = det.from([4, 4, 8]);
	pad = "<" ++ det.from(if(mode == \dorian) { [[0, 3, 0, 6], [0, 6, 3, 0], [0, 2, 3, 6]] } { [[0, 5, 2, 6], [0, 3, 5, 4], [0, 6, 5, 6], [0, 5, 3, 6]] }).collect { |d|
		var st = { |i| sc[i % 7] + (12 * i.div(7)) }, b = st.(d);
		"[" ++ [0, 2, 4, 6].collect { |k| t + st.(d + k) - b + (b % 12) - if(b % 12 > 7) { 12 } { 0 } }.collect(nn).join(",") ++ "]" }.join(" ") ++ ">/" ++ padLen;
	figSnd = if(pack and: { tone.chance(0.5) }) { tone.from(voices[\arp] ++ voices[\pulse]) } { [tone.from(["triangle", "square", "sawtooth"]), 1] };
	padSnd = if(pack and: { tone.chance(0.5) }) { tone.from(voices[\bed]) } { [tone.from(["sawtooth", "sawtooth", "square"]), 1] };
	hatSnd = if(pack and: { tone.chance(0.5) }) { tone.from(kits)[\hh] } { ["white", 1] };
	padStyle = tone.from([\hold, \stabs, \arp, \swell]);
	stab = tone.from(["x ~ ~ x ~ ~ x ~ ~ x ~ ~ x ~ x ~", "~ ~ x ~ ~ x ~ ~ x ~ ~ x ~ ~ ~ ~", "x ~ ~ ~ ~ ~ x ~ ~ ~ ~ ~ x ~ ~ ~", "~ x ~ ~ ~ x ~ ~ ~ x ~ ~ ~ ~ x ~"]);
	padLines = { |snd| var src = { |w| if(w[1] == 1) { ".s(\"" ++ w[0] ++ "\")" } { ".s(\"" ++ w[0] ++ "\").postgain(" ++ num.(w[1]) ++ ")" } };
		switch(padStyle,
			\hold, { [nil, "  " ++ src.(snd) ++ ".lpf(sine.range(" ++ tone.from([700, 900, 1100]) ++ "," ++ tone.from([2600, 3200, 4000]) ++ ").slow(32)).hpf(250)", "  .attack(1.5).release(3)"] },
			\swell, { [nil, "  " ++ src.(snd) ++ ".lpf(sine.range(" ++ tone.from([600, 800]) ++ "," ++ tone.from([2400, 3000]) ++ ").slow(64)).hpf(250)", "  .attack(3).release(4)"] },
			\stabs, { ["  .struct(\"" ++ stab ++ "\")", "  " ++ src.(snd) ++ ".lpf(sine.range(1200," ++ tone.from([3000, 4000]) ++ ").slow(16)).hpf(250)", "  .attack(.005).decay(.3).sustain(.15).release(.4)"] },
			\arp, { ["  .arp(\"" ++ tone.from(["0 1 2 3 2 1", "0 2 1 3", "0 1 2 3 1 2 3 2", "3 2 1 0 1 2"]) ++ "\")", "  " ++ src.(snd) ++ ".lpf(sine.range(1500," ++ tone.from([3500, 4500]) ++ ").slow(32)).hpf(250)", "  .attack(.01).decay(.25).sustain(.2).release(.5)"] }) };
	pl = padLines.(padSnd);
	lanes = [\kick, \sub, \low, \hats, \figure, \pad, \pick, \air];
	// set B, the beat under the pad, in one of four ways: whole, without the low line (air instead),
	// without the kick, without the hats
	qbLine = tone.from([[[1, 2, 3, 4, 6, 7], "the beat under the pad"], [[1, 2, 4, 6, 8], "kick, sub, hats, pad and air"], [[2, 3, 4, 6, 7], "no kick: sub, low and hats under the pad"], [[1, 2, 3, 6, 7, 8], "no hats: the low end, the pad and air"]]);
	qa = [1, 2, 3, 4, 5, 7]; qb = qbLine[0]; qc = [1, 2, 3, 4, 5, 6, 7]; qd = [5, 6, 8];
	on = { |n| if(qa.includes(n)) { "" } { "_" } };
	add.("// rick " ++ seed ++ if(like > 0) { (like + 96).asAscii } { "" } ++ "  " ++ nn.(pc + 48).drop(-1) ++ " " ++ mode, tempoLine.(cps, tempos[\rick]),
		"// mix: synth_fx .6 perc_fx .22 glue .2 reverb .2 rev_size .6",
		"// mix: delay_time " ++ det.from(["d8th", "d8th", "8th", "d4th"]) ++ " delay_fb " ++ num.(det.between(0.62, 0.68)) ++ " delay_drive " ++ num.(det.between(0.3, 0.45))
			++ " delay_wow " ++ num.(det.between(0.45, 0.8)) ++ " delay_tone .4 delay_mix .65",
		"// mix: mod1_dest delay_tone mod1_shape drift mod1_rate .07 mod1_depth .2",
		"// mix B: synth_fx " ++ num.(tone.between(0.55, 0.85)) ++ " perc_fx .3 delay_fb " ++ num.(tone.between(0.6, 0.74)) ++ " delay_mix .7", "// mix D: synth_fx .85 delay_fb .74 delay_mix .75",
		"// scene A: " ++ qa.join(" "), "// scene B: " ++ qb.join(" ") ++ "   (" ++ qbLine[1] ++ ")", "// scene C: " ++ qc.join(" "), "// scene D: " ++ qd.join(" "), "// phrase: " ++ phrase,
		"samples(\"local:\")", "",
		"// 1 kick: " ++ ["four", "four", "5+5+6", "3+3+10", "6+4+6", "3+7+6"][[[0, 4, 8, 12], [0, 4, 8, 12], [0, 5, 10], [0, 3, 6], [0, 6, 10], [0, 3, 10]].indexOfEqual(kick)],
		on.(1) ++ "kick: note(\"" ++ beats.(steps.(kick, nn.(kn)).split($ )) ++ "\").s(\"sine\")",
		"  .penv(" ++ det.from([24, 26, 30]) ++ ").pdecay(" ++ num.(det.between(0.03, 0.04), 0.005) ++ ").attack(.001).decay(.17).sustain(0)",
		"  .distort(\"" ++ num.(det.between(0.6, 1), 0.1) ++ ":.7\").gain(slider(.6,0,1,.01)).orbit(1)",
		"// 2 sub: between the kicks, none without them",
		on.(2) ++ "sub: note(\"" ++ beats.(steps.(sub, nn.(kn)).split($ )) ++ "\").s(\"sine\")",
		"  .attack(.004).decay(" ++ num.(det.between(0.18, 0.25)) ++ ").sustain(0).distort(\".4:.8\").gain(slider(.7,0,1,.01)).orbit(2)",
		"// 3 low: a hit every 3 steps, round in " ++ lowC ++ ": it meets the kick every " ++ (lowC.lcm(16) / 16).asInteger ++ " bars",
		on.(3) ++ "low: note(\"" ++ low.collect { |m| nn.(m) ++ " ~ ~" }.join(" ") ++ "\").fast(" ++ (16 / lowC).asFraction.join("/") ++ ")",
		"  .s(\"triangle\").lpf(slider(" ++ det.from([260, 320, 380]) ++ ",80,900,5)).attack(.005).decay(.16).sustain(0)",
		"  .gain(slider(.45,0,1,.01)).orbit(2)",
		"// 4 hats: round in " ++ hats[1] ++ " steps",
		on.(4) ++ "hats: s(\"" ++ steps.(hats[0], hatSnd[0], hats[1]) ++ "\")" ++ if(hats[1] == 16) { "" } { ".fast(" ++ (16 / hats[1]).asFraction.join("/") ++ ")" },
		"  " ++ if(hatSnd[0] == "white") { ".hpf(" ++ tone.from([3500, 4500, 6000]) ++ ").decay(" ++ num.(det.between(0.03, 0.06), 0.005) ++ ").sustain(0)" } { ".postgain(" ++ num.(hatSnd[1]) ++ ").hpf(2500)" } ++ ".gain(slider(.28,0,.6,.005)).orbit(5)",
		"// 5 figure: round in " ++ figN ++ " steps",
		on.(5) ++ "figure: note(\"" ++ (0 .. figN - 1).collect { |i| var k = fig.indexOf(i); if(k.isNil) { "~" } { nn.(t + r[k % r.size] + 12) } }.join(" ") ++ "\").fast(16/" ++ figN ++ ")",
		"  .s(\"" ++ figSnd[0] ++ "\")" ++ if(figSnd[1] == 1) { "" } { ".postgain(" ++ num.(figSnd[1]) ++ ")" } ++ ".lpf(slider(" ++ tone.from([2800, 3600, 4800]) ++ ",300,8000,50)).hpf(300)",
		"  .attack(.003).decay(" ++ num.(det.between(0.1, 0.2)) ++ ").sustain(0)",
		"  .gain(slider(.28,0,.6,.01)).orbit(3)",
		"// 6 pad: four chords of the key, " ++ padLen ++ " bars each, " ++ (hold: "held, the filter breathing over 32", swell: "slow swells", stabs: "in stabs", arp: "as an arpeggio")[padStyle],
		on.(6) ++ "pad: note(\"" ++ pad ++ "\")");
	pl.reject(_.isNil).do { |x| add.(x) };
	add.(
		"  .gain(slider(.2,0,.5,.005)).orbit(4)",
		"// 7 pick: a note just before the kick, a half step under the key",
		on.(7) ++ "pick: note(\"" ++ beats.(steps.(pick, nn.(kn + 11)).split($ )) ++ "\").s(\"triangle\")",
		"  .attack(.002).decay(.09).sustain(0).lpf(1800).gain(slider(.3,0,1,.01)).orbit(2)",
		"// 8 air: noise that swells over 4 bars",
		on.(8) ++ "air: s(\"white/4\").attack(2.5).release(3).lpf(slider(5000,200,9000,50)).hpf(2000)",
		"  .gain(slider(.05,0,.3,.005)).orbit(6)");
	out.asArray
};

// "4821b" -> [4821, 2]
parse = { |str|
	var like = 0, last = str.last.toLower;
	if(last.isAlpha) { like = last.ascii - 96; str = str.drop(-1) };
	if(str.notEmpty and: { str.every(_.isDecDigit) } and: { str.size <= 4 }) { [str.asInteger, like] } { nil }
};
show = { |g|
	var name = g[0] ++ "-" ++ g[1] ++ if(g[2] > 0) { (g[2] + 96).asAscii } { "" };
	current = g;
	~rsShow.(name, buildAny.(g[0], g[1], g[2], tempoFor.(g[0], g[1]), g[3] == true))
};
~gen = { |words|
	var w = (words ? []).collect(_.asString), style, id, g, song = false;
	w = w.collect { |x| if(["2step", "2-step", "twostep", "ukg"].includesEqual(x)) { "garage" } { if(["trip-hop", "trip"].includesEqual(x)) { "triphop" } { x } } };
	case
	{ ~rsShow.isNil } { "ERROR: gen needs rustel.scd".postln; "error" }
	{ w[0] == "back" } {
		if(past.isEmpty) { "ERROR: nothing before this one".postln; "error" } { show.(past.pop) }
	}
	{ w[0] == "like" } {
		if(current.isNil) { "ERROR: nothing generated yet: gen".postln; "error" } {
			if(current[2] >= 26) { "ERROR: no more variations of this one: gen".postln; "error" } {
				past.add(current); show.([current[0], current[1], current[2] + 1, current[3]]) }
		}
	}
	{
		if(w[0] == "same") { w = w.drop(1); style = current !? { current[0] }; song = current !? { current[3] } };
		if(w.includesEqual("song")) { w = w.reject { |x| x == "song" }; song = true };
		w.do { |x| if((styles ++ newStyles ++ [\rick]).includes(x.asSymbol)) { style = x.asSymbol } { id = parse.(x) ?? { \bad } } };
		if(id == \bad) { ("ERROR: gen [song] [" ++ (styles ++ newStyles ++ [\rick]).join("|") ++ "] [SEED], gen same, gen like, gen back").postln; "error" } {
			g = if(id.isNil) { pick.(style) ++ [0] } { [style ?? { (styles ++ newStyles).choose }] ++ id } ++ [song];
			current !? { past.add(current) };
			while { past.size > 50 } { past.removeAt(0) };
			show.(g)
		}
	}
};
)
