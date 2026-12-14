// picoterm mini: Tidal-style one-line tracks, so live coding on the PicoCalc
// doesn't need full SuperCollider syntax. Needs the Pmini quark (Tidal
// mini-notation parser, GPL, github.com/j0py/Pmini) on sclang's include path.
//
//   d1 bd ~ sd ~               drum track: sound names in mini-notation
//   d2 808 808:3 ~ 808:5       sample banks from /mnt/SDCARD/picoterm/samples/<bank>/
//   d2 hh*8 # amp 0.2          options after #
//   bass 0 3 <5 7> ~           melodic track: scale degrees, named after its sound
//   lead2 0 2 4 [7 9] # oct 6  a second lead track
//   tempo 124 | scale minor | root 2 | hush | stop d2 | play d2 | tracks | sounds
//   banks [prefix]             list sample banks on the card, e.g. `banks 8`
//   samples                    rescan the samples folder, unload all
//   set cutoff 0.4             set a control on BrickCollider's patch (group 1)
//
// One cycle = one bar = 4 beats at the tempo. Changes take effect at the next
// cycle. Anything that isn't a mini line is ordinary SuperCollider.
(
var drums = [\bd, \sd, \hh, \oh, \cp, \rim, \lt, \mt, \ht, \cb];
var insts = (bass: 3, lead: 5, pad: 4, pluck: 5, bell: 6);  // default octaves
var cmds = [\tempo, \hush, \stop, \play, \scale, \root, \tracks, \sounds, \set, \samples, \banks];
var optKeys = (amp: \amp, oct: \octave, cut: \cut, res: \res, rel: \rel, pan: \pan, legato: \legato,
	speed: \speed, begin: \begin, end: \end);
var samplesDir = "/mnt/SDCARD/picoterm/samples", maxBytes = 80e6, maxFiles = 400;
var bankBuf, scanSamples, loadBanks, wordsOf;
var isTrack, isMiniLine, err, parseLine, playTrack, defs;

// ---------------------------------------------------------------- sounds
defs = [
	SynthDef(\pt_bd, { |out = 0, amp = 0.5, pan = 0, vari = 0|
		var p = 52 * (1 + (vari * 0.12));
		var env = EnvGen.ar(Env.perc(0.002, 0.3 + (vari * 0.08)), doneAction: 2);
		var sig = SinOsc.ar(EnvGen.ar(Env([p * 4, p], [0.035], \exp))) * env;
		sig = sig + (HPF.ar(WhiteNoise.ar, 3000) * EnvGen.ar(Env.perc(0.0005, 0.008)) * 0.4);
		Out.ar(out, Pan2.ar((sig * 1.6).tanh * amp, pan));
	}),
	SynthDef(\pt_sd, { |out = 0, amp = 0.5, pan = 0, vari = 0|
		var env = EnvGen.ar(Env.perc(0.001, 0.16 + (vari * 0.05)), doneAction: 2);
		var tone = SinOsc.ar(185 * (1 + (vari * 0.1))) * EnvGen.ar(Env.perc(0.001, 0.07));
		var noise = BPF.ar(WhiteNoise.ar, 3200, 0.9) * env * 1.5;
		Out.ar(out, Pan2.ar((tone * 0.7 + noise) * amp, pan));
	}),
	SynthDef(\pt_hh, { |out = 0, amp = 0.5, pan = 0, vari = 0|
		var env = EnvGen.ar(Env.perc(0.001, 0.035 + (vari * 0.02)), doneAction: 2);
		Out.ar(out, Pan2.ar(HPF.ar(WhiteNoise.ar, 7500) * env * amp, pan));
	}),
	SynthDef(\pt_oh, { |out = 0, amp = 0.5, pan = 0, vari = 0|
		var env = EnvGen.ar(Env.perc(0.002, 0.28 + (vari * 0.1)), doneAction: 2);
		Out.ar(out, Pan2.ar(HPF.ar(WhiteNoise.ar, 6500) * env * amp * 0.8, pan));
	}),
	SynthDef(\pt_cp, { |out = 0, amp = 0.5, pan = 0, vari = 0|
		var env = EnvGen.ar(Env([0, 1, 0.25, 1, 0.25, 1, 0], [0.001, 0.009, 0.001, 0.009, 0.001, 0.16 + (vari * 0.05)], -4), doneAction: 2);
		Out.ar(out, Pan2.ar(BPF.ar(WhiteNoise.ar, 1250, 0.6) * env * amp * 2, pan));
	}),
	SynthDef(\pt_rim, { |out = 0, amp = 0.5, pan = 0, vari = 0|
		var env = EnvGen.ar(Env.perc(0.0005, 0.03), doneAction: 2);
		var sig = BPF.ar(WhiteNoise.ar + SinOsc.ar(1700 * (1 + (vari * 0.1))), 1700, 0.3) * env;
		Out.ar(out, Pan2.ar(sig * amp * 1.5, pan));
	}),
	SynthDef(\pt_lt, { |out = 0, amp = 0.5, pan = 0, vari = 0|
		var p = 95 * (1 + (vari * 0.1)), env = EnvGen.ar(Env.perc(0.002, 0.35), doneAction: 2);
		Out.ar(out, Pan2.ar(SinOsc.ar(EnvGen.ar(Env([p * 1.8, p], [0.06], \exp))) * env * amp, pan));
	}),
	SynthDef(\pt_mt, { |out = 0, amp = 0.5, pan = 0, vari = 0|
		var p = 140 * (1 + (vari * 0.1)), env = EnvGen.ar(Env.perc(0.002, 0.3), doneAction: 2);
		Out.ar(out, Pan2.ar(SinOsc.ar(EnvGen.ar(Env([p * 1.8, p], [0.05], \exp))) * env * amp, pan));
	}),
	SynthDef(\pt_ht, { |out = 0, amp = 0.5, pan = 0, vari = 0|
		var p = 200 * (1 + (vari * 0.1)), env = EnvGen.ar(Env.perc(0.002, 0.25), doneAction: 2);
		Out.ar(out, Pan2.ar(SinOsc.ar(EnvGen.ar(Env([p * 1.8, p], [0.04], \exp))) * env * amp, pan));
	}),
	SynthDef(\pt_cb, { |out = 0, amp = 0.5, pan = 0, vari = 0|
		var env = EnvGen.ar(Env.perc(0.001, 0.25), doneAction: 2);
		var sig = BPF.ar(Pulse.ar([560, 845] * (1 + (vari * 0.05))).sum, 900, 0.5) * env;
		Out.ar(out, Pan2.ar(sig * amp * 0.8, pan));
	}),
	SynthDef(\pt_bass, { |out = 0, freq = 55, amp = 0.5, pan = 0, sustain = 0.2, cut = 900, res = 0.3, rel = 0.05|
		var env = EnvGen.ar(Env.linen(0.004, sustain, rel), doneAction: 2);
		var fenv = EnvGen.ar(Env.perc(0.004, sustain + rel));
		var sig = Saw.ar(freq) + Pulse.ar(freq * 0.5, 0.4, 0.5);
		sig = RLPF.ar(sig, (cut * (1 + (3 * fenv))).clip(40, 16000), res.linlin(0, 1, 1, 0.08));
		Out.ar(out, Pan2.ar((sig * env * 0.7).tanh * amp, pan));
	}),
	SynthDef(\pt_lead, { |out = 0, freq = 440, amp = 0.5, pan = 0, sustain = 0.2, cut = 2600, res = 0.2, rel = 0.08|
		var env = EnvGen.ar(Env.linen(0.005, sustain, rel), doneAction: 2);
		var sig = Saw.ar(freq * [1, 1.006]).sum * 0.5;
		sig = RLPF.ar(sig, cut.clip(40, 16000), res.linlin(0, 1, 1, 0.08));
		Out.ar(out, Pan2.ar(sig * env * amp * 0.6, pan));
	}),
	SynthDef(\pt_pad, { |out = 0, freq = 220, amp = 0.5, pan = 0, sustain = 1, cut = 1600, res = 0.1, rel = 0.6|
		var env = EnvGen.ar(Env.linen(0.25, sustain, rel), doneAction: 2);
		var sig = Saw.ar(freq * [1, 1.004, 0.996, 2.003]).sum * 0.2;
		sig = RLPF.ar(sig, cut.clip(40, 16000), res.linlin(0, 1, 1, 0.1));
		Out.ar(out, Pan2.ar(sig * env * amp * 0.6, pan));
	}),
	SynthDef(\pt_pluck, { |out = 0, freq = 440, amp = 0.5, pan = 0, cut = 3000, rel = 1.2|
		var sig = Pluck.ar(WhiteNoise.ar(0.6), Impulse.ar(0), 0.05, freq.reciprocal, rel * 2, 0.35);
		EnvGen.kr(Env.linen(0, rel * 2, 0.01), doneAction: 2);
		Out.ar(out, Pan2.ar(LPF.ar(sig, cut.clip(40, 16000)) * amp, pan));
	}),
	SynthDef(\pt_bell, { |out = 0, freq = 880, amp = 0.5, pan = 0, rel = 1.5|
		var env = EnvGen.ar(Env.perc(0.002, rel), doneAction: 2);
		var mod = SinOsc.ar(freq * 3.5) * freq * 1.5 * env;
		Out.ar(out, Pan2.ar(SinOsc.ar(freq + mod) * env * amp * 0.5, pan));
	})
];
// sample players: mono and stereo files, PlayBuf from begin to end (0..1)
defs = defs ++ [1, 2].collect { |nch|
	SynthDef(("pt_smp" ++ nch).asSymbol, { |out = 0, buf = 0, amp = 0.5, pan = 0, speed = 1, begin = 0, end = 1, cut = 20000, rel = 0.005|
		var frames = BufFrames.kr(buf), rate = BufRateScale.kr(buf) * speed;
		var len = (end - begin).abs.max(0.001) * frames / BufSampleRate.kr(buf) / speed.abs.max(0.01);
		var env = EnvGen.ar(Env([1, 1, 0], [len, rel]), doneAction: 2);
		var sig = PlayBuf.ar(nch, buf, rate, 1, if(speed < 0, end, begin) * frames, 0);
		sig = LPF.ar(sig, cut.clip(40, 20000)) * env * amp;
		Out.ar(out, if(nch == 1) { Pan2.ar(sig, pan) } { Balance2.ar(sig[0], sig[1], pan) });
	})
};
defs.do(_.add);

// ---------------------------------------------------------------- samples
// Banks are folders of /mnt/SDCARD/picoterm/samples (e.g. Tidal's Dirt-Samples);
// files sorted by name, `bank:n` picks file n (wrapping). Only the folder list
// is read at start: a bank loads into the Brick's scsynth the first time a
// track uses it, so the card can hold far more than memory. Buffers come from
// picoterm's client range (512-1023), keeping 900 free for BrickCollider's
// recorder. Over maxBytes of files or maxFiles buffers, banks that no playing
// track uses are unloaded first.
scanSamples = {
	var dirs = if(File.exists(samplesDir)) { PathName(samplesDir).folders } { [] };
	(~ptmBanks ? ()).do { |bufs| bufs.do(_.free) };
	~ptmBanks = IdentityDictionary.new;      // loaded: name -> [Buffer]
	~ptmBankFiles = IdentityDictionary.new;  // on the card: name -> [path]
	if(~ptmReserved.isNil) { s.bufferAllocator.reserve(900, 1, false); ~ptmReserved = true };
	dirs.do { |f|
		var files = f.files.select { |p| ["wav", "aif", "aiff", "flac"].includesEqual(p.extension.toLower) }
			.sort { |a, b| a.fileName < b.fileName }.collect(_.fullPath);
		if(files.notEmpty) { ~ptmBankFiles[f.folderName.asSymbol] = files };
	};
	"[picoterm] samples: " ++ ~ptmBankFiles.size ++ " banks on the card";
};
wordsOf = { |str| str.collect { |c| if(c.isAlphaNum or: { c == $_ }) { c } { $  } }.split($ ).reject(_.isEmpty).collect(_.asSymbol) };
loadBanks = { |names|
	var inUse = Set.new, bytes, count, size;
	~ptmTracks.keysValuesDo { |n, str| if(Pdef(("pt_" ++ n).asSymbol).isPlaying) { inUse.addAll(wordsOf.(str)) } };
	inUse.addAll(names);
	names.do { |name|
		var files = ~ptmBankFiles[name];
		if(files.notNil and: { ~ptmBanks[name].isNil }) {
			size = files.collect { |p| File.fileSize(p) }.sum;
			bytes = { ~ptmBanks.values.collect { |b| b.collect { |x| x.path !? { File.fileSize(x.path) } ? 0 }.sum }.sum };
			count = { ~ptmBanks.values.collect(_.size).sum };
			// make room: unload banks no playing track uses
			~ptmBanks.keys.asArray.do { |k|
				if((bytes.() + size > maxBytes or: { count.() + files.size > maxFiles }) and: { inUse.includes(k).not }) {
					~ptmBanks[k].do(_.free); ~ptmBanks.removeAt(k)
				}
			};
			if(bytes.() + size > maxBytes or: { count.() + files.size > maxFiles }) {
				err.("no room for " ++ name ++ ": stop some tracks or `samples`")
			} {
				~ptmBanks[name] = files.collect { |p| Buffer.read(s, p) };
			}
		}
	}
};
// the buffer for a step's sound, or nil if it isn't a loaded sample bank
bankBuf = { |e| var b = ~ptmBanks[e.str.asString.asSymbol]; b !? { b.wrapAt((e.num ? 0).asInteger) } };
scanSamples.().postln;

// ---------------------------------------------------------------- state
~ptmClock = ~ptmClock ?? { TempoClock(124 / 240).permanent_(true) };
~ptmScale = ~ptmScale ? Scale.major;
~ptmRoot = ~ptmRoot ? 0;
~ptmTracks = ~ptmTracks ? IdentityDictionary.new;   // name -> line, for `tracks`

err = { |msg| ("ERROR: " ++ msg).postln; "error" };

// d1..d9 (drums); bass, lead, pad, pluck, bell, optionally followed by a digit
isTrack = { |w|
	var base = w.select(_.isAlpha);
	(w.size == 2 and: { w[0] == $d } and: { w[1].isDecDigit })
	or: { insts[base.asSymbol].notNil and: { w.size == base.size or: { w.drop(base.size).every(_.isDecDigit) } } }
};

isMiniLine = { |line|
	var words = line.stripWhiteSpace.split($ ).reject(_.isEmpty);
	words.notEmpty and: {
		(isTrack.(words[0]) or: { cmds.includes(words[0].asSymbol) })
		and: { words.size < 2 or: { words[1] != "=" } }   // `pad = 3` stays SuperCollider
	}
};

playTrack = { |name, mini, opts|
	var key = ("pt_" ++ name).asSymbol, base = name.select(_.isAlpha).asSymbol;
	var isDrum = name[0] == $d and: { name.size == 2 };
	var check, pairs;
	// parse once now, so a typo is reported instead of stopping the track later
	check = try { var st = Pmini(mini).asStream; 2.do { if(st.next.isNil) { Error("empty").throw } }; true } { false };
	if(check.not) { err.("can't parse \"" ++ mini ++ "\"") } {
	pairs = [[\coin, \delta, \dur, \str, \num], Pmini(mini), \amp, 0.4];
	if(isDrum) {
		loadBanks.(wordsOf.(mini));   // banks load now; the track starts at the next cycle
		// a sample bank wins over a synth sound of the same name
		pairs = pairs ++ [
			\instrument, Pfunc { |e| var b = bankBuf.(e);
				if(b.notNil) { if(b.numChannels == 2) { \pt_smp2 } { \pt_smp1 } } { ("pt_" ++ e.str).asSymbol } },
			\buf, Pfunc { |e| var b = bankBuf.(e); if(b.notNil) { b.bufnum } { 0 } },
			\vari, Pfunc { |e| (e.num ? 0).asFloat },
			\type, Pfunc { |e| if(e.coin.coin and: { bankBuf.(e).notNil or: { drums.includes(e.str.asString.asSymbol) } }) { \note } { \rest } }
		];
	} {
		pairs = pairs ++ [
			\instrument, ("pt_" ++ base).asSymbol,
			\octave, insts[base],
			\degree, Pfunc { |e| e.str.asFloat },
			\scale, Pfunc { ~ptmScale }, \root, Pfunc { ~ptmRoot },
			\legato, 0.9,
			\type, Pfunc { |e| if(e.coin.coin and: { e.str.notNil } and: { "-0123456789.".includes(e.str[0]) }) { \note } { \rest } }
		];
	};
	opts.keysValuesDo { |k, v| pairs = pairs ++ [optKeys[k], v] };
	Pdef(key, Pbind(*pairs)).quant_(1);
	if(Pdef(key).isPlaying.not) { Pdef(key).play(~ptmClock, quant: 1) };
	~ptmTracks[name.asSymbol] = mini ++ if(opts.isEmpty) { "" } { " # " ++ opts.asKeyValuePairs.join(" ") };
	name ++ ": " ++ mini
	}
};

parseLine = { |line|
	var parts = line.split($#), words = parts[0].stripWhiteSpace.split($ ).reject(_.isEmpty);
	var w = words[0], rest = words.drop(1), opts = (), ow;
	if(parts.size > 1) {
		ow = parts[1].stripWhiteSpace.split($ ).reject(_.isEmpty);
		ow.pairsDo { |k, v| if(optKeys[k.asSymbol].notNil and: { v.notNil }) { opts[k.asSymbol] = v.asFloat } { err.("unknown option " ++ k) } };
	};
	case
	{ isTrack.(w) } {
		if(rest.isEmpty) { err.("nothing to play: " ++ w ++ " <pattern>") } { playTrack.(w, rest.join(" "), opts) }
	}
	{ w == "tempo" } {
		if(rest.isEmpty) { "tempo " ++ (~ptmClock.tempo * 240).round(0.1) } {
			~ptmClock.tempo = rest[0].asFloat.clip(20, 300) / 240; "tempo " ++ rest[0]
		}
	}
	{ w == "hush" } { ~ptmTracks.keysDo { |n| Pdef(("pt_" ++ n).asSymbol).stop }; "hush" }
	{ w == "stop" } { rest.do { |n| Pdef(("pt_" ++ n).asSymbol).stop }; "stopped " ++ rest.join(" ") }
	{ w == "play" } { rest.do { |n| if(~ptmTracks[n.asSymbol].notNil) { Pdef(("pt_" ++ n).asSymbol).play(~ptmClock, quant: 1) } }; "playing " ++ rest.join(" ") }
	{ w == "scale" } {
		var sc = if(rest.notEmpty) { Scale.at(rest[0].asSymbol) } { nil };
		if(sc.isNil) { err.("scales: major minor dorian phrygian lydian mixolydian majorPentatonic minorPentatonic chromatic ...") } { ~ptmScale = sc; "scale " ++ rest[0] }
	}
	{ w == "root" } { ~ptmRoot = (rest[0] ? 0).asFloat; "root " ++ ~ptmRoot }
	{ w == "tracks" } {
		~ptmTracks.keys.asArray.sort.do { |n| (n.asString ++ (if(Pdef(("pt_" ++ n).asSymbol).isPlaying) { " " } { " (stopped) " }) ++ ~ptmTracks[n]).postln };
		~ptmTracks.size.asString ++ " tracks"
	}
	{ w == "sounds" } {
		("drums: " ++ drums.join(" ")).postln;
		("notes: " ++ insts.keys.asArray.sort.join(" ")).postln;
		("loaded: " ++ ~ptmBanks.keys.asArray.sort.collect { |k| k.asString ++ "(" ++ ~ptmBanks[k].size ++ ")" }.join(" ")).postln;
		~ptmBankFiles.size.asString ++ " banks on the card: banks [prefix]"
	}
	{ w == "banks" } {
		var names = ~ptmBankFiles.keys.asArray.sort.select { |k| k.asString.beginsWith(rest[0] ? "") };
		names.collect { |k| k.asString ++ "(" ++ ~ptmBankFiles[k].size ++ ")" }.join(" ").postln;
		names.size.asString ++ " banks"
	}
	{ w == "samples" } { var r = scanSamples.(); ~ptmTracks.keysValuesDo { |n, str| if(Pdef(("pt_" ++ n).asSymbol).isPlaying) { loadBanks.(wordsOf.(str)) } }; r }
	{ w == "set" } {
		if(rest.size < 2) { err.("set NAME VALUE") } {
			s.sendMsg("/n_set", 1, rest[0].asSymbol, rest[1].asFloat); "set " ++ rest[0] ++ " " ++ rest[1]
		}
	}
};

// Called for every block evaluated in this sclang. A block made only of mini
// lines (blank lines allowed) becomes a call to ~ptmRun; anything else passes
// through unchanged.
~ptmRun = { |code|
	var res;
	code.split($\n).do { |line| if(line.stripWhiteSpace.notEmpty) { res = parseLine.(line.stripWhiteSpace) } };
	res
};
thisProcess.interpreter.preProcessor = { |code|
	var lines = code.split($\n).reject { |l| l.stripWhiteSpace.isEmpty };
	if(lines.notEmpty and: { lines.every(isMiniLine) }) { "~ptmRun.value(" ++ code.asCompileString ++ ")" } { code }
};
"[picoterm] mini ready: d1 bd ~ sd ~ | bass 0 3 5 | sounds".postln;
)
