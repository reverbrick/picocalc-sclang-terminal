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
// Pieces (ideas from Strudel, rustel and Tidal): a piece is one text file,
// /mnt/SDCARD/picoterm/pieces/<name>.txt, of mini lines. Blank lines split it
// into paragraphs; a paragraph that starts with `scene NAME` is a scene.
//   open NAME | pieces         open a piece (on the calc's piece view) | list them
//   _d2 hh*8                   a line starting with _ is kept but muted (Strudel's _$:)
//   mute d2 | unmute d2 | solo d1 | unsolo     Tidal-style, at the next cycle
//   scene verse                play scene "verse": tracks not in it stop at the next cycle
//   keep verse                 add what plays now as scene "verse" to the piece
//   edit d1 | edit verse       put a track's line, or a scene, back on the input
//   song intro:4 verse:8 loop  play scenes for N cycles each (Strudel arrange,
//                              Tidal seqPLoop); `song` alone stops it
// A block starting with `scene NAME` plays as that scene, and a block starting
// with `piece` (the calc's "fire all") plays every line with the same rule:
// tracks not in it stop, and a line that doesn't parse changes nothing.
// Every change is logged to pieces/<name>.log. BrickCollider's browser opens
// pieces by sending /picoterm/open NAME to this sclang.
//
// One cycle = one bar = 4 beats at the tempo. Changes take effect at the next
// cycle. Anything that isn't a mini line is ordinary SuperCollider.
(
var drums = [\bd, \sd, \hh, \oh, \cp, \rim, \lt, \mt, \ht, \cb];
var insts = (bass: 3, lead: 5, pad: 4, pluck: 5, bell: 6);  // default octaves
var cmds = [\tempo, \hush, \stop, \play, \scale, \root, \tracks, \sounds, \set, \samples, \banks,
	\mute, \unmute, \solo, \unsolo, \keep, \scene, \scenes, \piece, \song, \edit, \open, \pieces, \recent, \throw, \fill, \part, \gen, \help];
var piecesDir = "/mnt/SDCARD/picoterm/pieces";
var checkMini, atCycle, splitLine, piecePath, readPiece, readScene, runScene, keepScene, logLine, playSong, stopTrack, startTrack, cleanName;
var optKeys = (amp: \amp, oct: \octave, cut: \cut, res: \res, rel: \rel, pan: \pan, legato: \legato,
	speed: \speed, begin: \begin, end: \end);
var samplesDir = "/mnt/SDCARD/picoterm/samples", maxBytes = 80e6, maxFiles = 400;
var bankBuf, scanSamples, loadBanks, wordsOf;
// bc_picoterm (a BrickCollider patch) mixes the tracks and shows their knobs on the
// Brick. While it's loaded, group g plays to audio bus 1000 + 2g and reads its knobs
// from control buses 16000 + 4g; otherwise tracks play straight to the output.
var groupOf = (bass: 1, lead: 2, pad: 3, pluck: 4, bell: 5), routeKeys, patchFile = "/tmp/brickcollider/patch", minisPath = "/tmp/picoterm/minis";
var isTrack, isMiniLine, help, hasFile, err, parseLine, playTrack, defs;

// ---------------------------------------------------------------- sounds
defs = [
	SynthDef(\pt_bd, { |out = 0, amp = 0.5, pan = 0, vari = 0, ext = 0, kb = 16000|
		// knobs from bc_picoterm (ext = 1): DRUM TUNE and DECAY, 0.5 = as written
		var k = (In.kr(kb, 2) * ext) + ((1 - ext) * 0.5);
		var tune = 2 ** ((k[0] - 0.5) * 2), dec = 2 ** ((k[1] - 0.5) * 3);
		var p = 52 * tune * (1 + (vari * 0.12));
		var env = EnvGen.ar(Env.perc(0.002, 0.3 + (vari * 0.08)), timeScale: dec, doneAction: 2);
		var sig = SinOsc.ar(EnvGen.ar(Env([p * 4, p], [0.035], \exp))) * env;
		sig = sig + (HPF.ar(WhiteNoise.ar, 3000) * EnvGen.ar(Env.perc(0.0005, 0.008)) * 0.4);
		Out.ar(out, Pan2.ar((sig * 1.6).tanh * amp, pan));
	}),
	SynthDef(\pt_sd, { |out = 0, amp = 0.5, pan = 0, vari = 0, ext = 0, kb = 16000|
		// knobs from bc_picoterm (ext = 1): DRUM TUNE and DECAY, 0.5 = as written
		var k = (In.kr(kb, 2) * ext) + ((1 - ext) * 0.5);
		var tune = 2 ** ((k[0] - 0.5) * 2), dec = 2 ** ((k[1] - 0.5) * 3);
		var env = EnvGen.ar(Env.perc(0.001, 0.16 + (vari * 0.05)), timeScale: dec, doneAction: 2);
		var tone = SinOsc.ar(185 * tune * (1 + (vari * 0.1))) * EnvGen.ar(Env.perc(0.001, 0.07));
		var noise = BPF.ar(WhiteNoise.ar, 3200 * tune, 0.9) * env * 1.5;
		Out.ar(out, Pan2.ar((tone * 0.7 + noise) * amp, pan));
	}),
	SynthDef(\pt_hh, { |out = 0, amp = 0.5, pan = 0, vari = 0, ext = 0, kb = 16000|
		// knobs from bc_picoterm (ext = 1): DRUM TUNE and DECAY, 0.5 = as written
		var k = (In.kr(kb, 2) * ext) + ((1 - ext) * 0.5);
		var tune = 2 ** ((k[0] - 0.5) * 2), dec = 2 ** ((k[1] - 0.5) * 3);
		var env = EnvGen.ar(Env.perc(0.001, 0.035 + (vari * 0.02)), timeScale: dec, doneAction: 2);
		Out.ar(out, Pan2.ar(HPF.ar(WhiteNoise.ar, (7500 * tune).min(18000)) * env * amp, pan));
	}),
	SynthDef(\pt_oh, { |out = 0, amp = 0.5, pan = 0, vari = 0, ext = 0, kb = 16000|
		// knobs from bc_picoterm (ext = 1): DRUM TUNE and DECAY, 0.5 = as written
		var k = (In.kr(kb, 2) * ext) + ((1 - ext) * 0.5);
		var tune = 2 ** ((k[0] - 0.5) * 2), dec = 2 ** ((k[1] - 0.5) * 3);
		var env = EnvGen.ar(Env.perc(0.002, 0.28 + (vari * 0.1)), timeScale: dec, doneAction: 2);
		Out.ar(out, Pan2.ar(HPF.ar(WhiteNoise.ar, (6500 * tune).min(18000)) * env * amp * 0.8, pan));
	}),
	SynthDef(\pt_cp, { |out = 0, amp = 0.5, pan = 0, vari = 0, ext = 0, kb = 16000|
		// knobs from bc_picoterm (ext = 1): DRUM TUNE and DECAY, 0.5 = as written
		var k = (In.kr(kb, 2) * ext) + ((1 - ext) * 0.5);
		var tune = 2 ** ((k[0] - 0.5) * 2), dec = 2 ** ((k[1] - 0.5) * 3);
		var env = EnvGen.ar(Env([0, 1, 0.25, 1, 0.25, 1, 0], [0.001, 0.009, 0.001, 0.009, 0.001, 0.16 + (vari * 0.05)], -4), timeScale: dec, doneAction: 2);
		Out.ar(out, Pan2.ar(BPF.ar(WhiteNoise.ar, 1250 * tune, 0.6) * env * amp * 2, pan));
	}),
	SynthDef(\pt_rim, { |out = 0, amp = 0.5, pan = 0, vari = 0, ext = 0, kb = 16000|
		// knobs from bc_picoterm (ext = 1): DRUM TUNE and DECAY, 0.5 = as written
		var k = (In.kr(kb, 2) * ext) + ((1 - ext) * 0.5);
		var tune = 2 ** ((k[0] - 0.5) * 2), dec = 2 ** ((k[1] - 0.5) * 3);
		var env = EnvGen.ar(Env.perc(0.0005, 0.03), timeScale: dec, doneAction: 2);
		var sig = BPF.ar(WhiteNoise.ar + SinOsc.ar(1700 * tune * (1 + (vari * 0.1))), 1700 * tune, 0.3) * env;
		Out.ar(out, Pan2.ar(sig * amp * 1.5, pan));
	}),
	SynthDef(\pt_lt, { |out = 0, amp = 0.5, pan = 0, vari = 0, ext = 0, kb = 16000|
		// knobs from bc_picoterm (ext = 1): DRUM TUNE and DECAY, 0.5 = as written
		var k = (In.kr(kb, 2) * ext) + ((1 - ext) * 0.5);
		var tune = 2 ** ((k[0] - 0.5) * 2), dec = 2 ** ((k[1] - 0.5) * 3);
		var p = 95 * tune * (1 + (vari * 0.1)), env = EnvGen.ar(Env.perc(0.002, 0.35), timeScale: dec, doneAction: 2);
		Out.ar(out, Pan2.ar(SinOsc.ar(EnvGen.ar(Env([p * 1.8, p], [0.06], \exp))) * env * amp, pan));
	}),
	SynthDef(\pt_mt, { |out = 0, amp = 0.5, pan = 0, vari = 0, ext = 0, kb = 16000|
		// knobs from bc_picoterm (ext = 1): DRUM TUNE and DECAY, 0.5 = as written
		var k = (In.kr(kb, 2) * ext) + ((1 - ext) * 0.5);
		var tune = 2 ** ((k[0] - 0.5) * 2), dec = 2 ** ((k[1] - 0.5) * 3);
		var p = 140 * tune * (1 + (vari * 0.1)), env = EnvGen.ar(Env.perc(0.002, 0.3), timeScale: dec, doneAction: 2);
		Out.ar(out, Pan2.ar(SinOsc.ar(EnvGen.ar(Env([p * 1.8, p], [0.05], \exp))) * env * amp, pan));
	}),
	SynthDef(\pt_ht, { |out = 0, amp = 0.5, pan = 0, vari = 0, ext = 0, kb = 16000|
		// knobs from bc_picoterm (ext = 1): DRUM TUNE and DECAY, 0.5 = as written
		var k = (In.kr(kb, 2) * ext) + ((1 - ext) * 0.5);
		var tune = 2 ** ((k[0] - 0.5) * 2), dec = 2 ** ((k[1] - 0.5) * 3);
		var p = 200 * tune * (1 + (vari * 0.1)), env = EnvGen.ar(Env.perc(0.002, 0.25), timeScale: dec, doneAction: 2);
		Out.ar(out, Pan2.ar(SinOsc.ar(EnvGen.ar(Env([p * 1.8, p], [0.04], \exp))) * env * amp, pan));
	}),
	SynthDef(\pt_cb, { |out = 0, amp = 0.5, pan = 0, vari = 0, ext = 0, kb = 16000|
		// knobs from bc_picoterm (ext = 1): DRUM TUNE and DECAY, 0.5 = as written
		var k = (In.kr(kb, 2) * ext) + ((1 - ext) * 0.5);
		var tune = 2 ** ((k[0] - 0.5) * 2), dec = 2 ** ((k[1] - 0.5) * 3);
		var env = EnvGen.ar(Env.perc(0.001, 0.25), timeScale: dec, doneAction: 2);
		var sig = BPF.ar(Pulse.ar([560, 845] * tune * (1 + (vari * 0.05))).sum, 900 * tune, 0.5) * env;
		Out.ar(out, Pan2.ar(sig * amp * 0.8, pan));
	}),
	SynthDef(\pt_bass, { |out = 0, freq = 55, amp = 0.5, pan = 0, sustain = 0.2, cut = 900, res = 0.3, rel = 0.05, ext = 0, kb = 16004|
		// knobs from bc_picoterm (ext = 1): CUT, RES, REL, 0.5 = as written
		var k = (In.kr(kb, 3) * ext) + ((1 - ext) * 0.5);
		var cutK = cut * (2 ** ((k[0] - 0.5) * 6)), resK = (res + k[1] - 0.5).clip(0, 0.95), relK = rel * (2 ** ((k[2] - 0.5) * 4));
		var env = EnvGen.ar(Env.linen(0.004, sustain, relK), doneAction: 2);
		var fenv = EnvGen.ar(Env.perc(0.004, sustain + relK));
		var sig = Saw.ar(freq) + Pulse.ar(freq * 0.5, 0.4, 0.5);
		sig = RLPF.ar(sig, (cutK * (1 + (3 * fenv))).clip(40, 16000), resK.linlin(0, 1, 1, 0.08));
		Out.ar(out, Pan2.ar((sig * env * 0.7).tanh * amp, pan));
	}),
	SynthDef(\pt_lead, { |out = 0, freq = 440, amp = 0.5, pan = 0, sustain = 0.2, cut = 2600, res = 0.2, rel = 0.08, ext = 0, kb = 16004|
		// knobs from bc_picoterm (ext = 1): CUT, RES, REL, 0.5 = as written
		var k = (In.kr(kb, 3) * ext) + ((1 - ext) * 0.5);
		var cutK = cut * (2 ** ((k[0] - 0.5) * 6)), resK = (res + k[1] - 0.5).clip(0, 0.95), relK = rel * (2 ** ((k[2] - 0.5) * 4));
		var env = EnvGen.ar(Env.linen(0.005, sustain, relK), doneAction: 2);
		var sig = Saw.ar(freq * [1, 1.006]).sum * 0.5;
		sig = RLPF.ar(sig, cutK.clip(40, 16000), resK.linlin(0, 1, 1, 0.08));
		Out.ar(out, Pan2.ar(sig * env * amp * 0.6, pan));
	}),
	SynthDef(\pt_pad, { |out = 0, freq = 220, amp = 0.5, pan = 0, sustain = 1, cut = 1600, res = 0.1, rel = 0.6, ext = 0, kb = 16004|
		// knobs from bc_picoterm (ext = 1): CUT, RES, REL, 0.5 = as written
		var k = (In.kr(kb, 3) * ext) + ((1 - ext) * 0.5);
		var cutK = cut * (2 ** ((k[0] - 0.5) * 6)), resK = (res + k[1] - 0.5).clip(0, 0.95), relK = rel * (2 ** ((k[2] - 0.5) * 4));
		var env = EnvGen.ar(Env.linen(0.25, sustain, relK), doneAction: 2);
		var sig = Saw.ar(freq * [1, 1.004, 0.996, 2.003]).sum * 0.2;
		sig = RLPF.ar(sig, cutK.clip(40, 16000), resK.linlin(0, 1, 1, 0.1));
		Out.ar(out, Pan2.ar(sig * env * amp * 0.6, pan));
	}),
	SynthDef(\pt_pluck, { |out = 0, freq = 440, amp = 0.5, pan = 0, cut = 3000, rel = 1.2, ext = 0, kb = 16004|
		// knobs from bc_picoterm (ext = 1): CUT, RES, REL, 0.5 = as written
		var k = (In.kr(kb, 3) * ext) + ((1 - ext) * 0.5);
		var cutK = cut * (2 ** ((k[0] - 0.5) * 6)), relK = rel * (2 ** ((k[2] - 0.5) * 4));
		var sig = Pluck.ar(WhiteNoise.ar(0.6), Impulse.ar(0), 0.05, freq.reciprocal, relK * 2, 0.35);
		EnvGen.kr(Env.linen(0, relK * 2, 0.01), doneAction: 2);
		Out.ar(out, Pan2.ar(LPF.ar(sig, cutK.clip(40, 16000)) * amp, pan));
	}),
	SynthDef(\pt_bell, { |out = 0, freq = 880, amp = 0.5, pan = 0, rel = 1.5, ext = 0, kb = 16004|
		// knobs from bc_picoterm (ext = 1): CUT, RES, REL, 0.5 = as written
		var k = (In.kr(kb, 3) * ext) + ((1 - ext) * 0.5);
		var relK = rel * (2 ** ((k[2] - 0.5) * 4));
		var env = EnvGen.ar(Env.perc(0.002, relK), doneAction: 2);
		var mod = SinOsc.ar(freq * 3.5) * freq * 1.5 * env;
		Out.ar(out, Pan2.ar(SinOsc.ar(freq + mod) * env * amp * 0.5, pan));
	})
];
// sample players: mono and stereo files, PlayBuf from begin to end (0..1)
defs = defs ++ [1, 2].collect { |nch|
	SynthDef(("pt_smp" ++ nch).asSymbol, { |out = 0, buf = 0, amp = 0.5, pan = 0, speed = 1, begin = 0, end = 1, cut = 20000, rel = 0.005, ext = 0, kb = 16000|
		// DRUM TUNE changes the speed, DRUM DECAY shortens or lengthens (up to the file's end)
		var k = (In.kr(kb, 2) * ext) + ((1 - ext) * 0.5), sp = speed * (2 ** ((k[0] - 0.5) * 2));
		var frames = BufFrames.kr(buf), rate = BufRateScale.kr(buf) * sp;
		var len = (end - begin).abs.max(0.001) * frames / BufSampleRate.kr(buf) / sp.abs.max(0.01) * (2 ** ((k[1] - 0.5) * 3)).min(1);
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

// ---------------------------------------------------------------- bc_picoterm routing
if(~ptmBusesReserved.isNil) {
	s.audioBusAllocator.reserve(1000, 20, false);   // 1012 to 1019: rustel.scd's groups
	s.controlBusAllocator.reserve(16000, 32, false);
	~ptmBusesReserved = true;
};
~ptmRouted = ~ptmRouted ? false;
routeKeys = { |g| [
	\out, Pfunc { if(~ptmRouted) { 1000 + (2 * g) } { 0 } },
	\ext, Pfunc { if(~ptmRouted) { 1 } { 0 } },
	\kb, 16000 + (4 * g)
] };
// once a second: is bc_picoterm the loaded patch, and tell it the bar length
SkipJack.stop(\ptmRoute);
SkipJack({
	~ptmRouted = File.exists(patchFile) and: { File.readAllString(patchFile).stripWhiteSpace == "bc_picoterm" };
	if(s.serverRunning) { s.sendMsg("/c_set", 16024, ~ptmClock.tempo.reciprocal) };
	// BrickCollider hides this mixer's pages while a score is open and no track plays
	if(~ptmTracks.keys.any { |n| Pdef(("pt_" ++ n).asSymbol).isPlaying }) {
		if(File.exists(minisPath).not) { File.use(minisPath, "w", { |f| f.write("1\n") }) };
	} {
		if(File.exists(minisPath)) { File.delete(minisPath) };
	};
}, 1, name: \ptmRoute);

// ---------------------------------------------------------------- state
~ptmClock = ~ptmClock ?? { TempoClock(124 / 240).permanent_(true) };
~ptmScale = ~ptmScale ? Scale.major;
~ptmRoot = ~ptmRoot ? 0;
~ptmTracks = ~ptmTracks ? IdentityDictionary.new;   // name -> line, for `tracks`
~ptmMuted = ~ptmMuted ? IdentitySet.new;             // tracks kept but silent
~ptmScaleName = ~ptmScaleName ? "major";
~ptmPiece = ~ptmPiece ? "scratch";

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
		(isTrack.(words[0].reject { |c| c == $_ }) or: { cmds.includes(words[0].asSymbol) })
		and: { words.size < 2 or: { words[1] != "=" } }   // `pad = 3` stays SuperCollider
	}
};

checkMini = { |mini| try { var st = Pmini(mini).asStream; 2.do { if(st.next.isNil) { Error("empty").throw } }; true } { false } };
// run f at the next cycle boundary, so stops line up with starts (Pdef quant 1)
atCycle = { |f| ~ptmClock.schedAbs(~ptmClock.beats.ceil, { f.value; nil }) };
stopTrack = { |n| Pdef(("pt_" ++ n).asSymbol).stop };
startTrack = { |n| var p = Pdef(("pt_" ++ n).asSymbol); if(p.isPlaying.not) { p.play(~ptmClock, quant: 1) } };

playTrack = { |name, mini, opts, muted = false|
	var key = ("pt_" ++ name).asSymbol, base = name.select(_.isAlpha).asSymbol;
	var isDrum = name[0] == $d and: { name.size == 2 };
	var check, pairs;
	// parse once now, so a typo is reported instead of stopping the track later
	check = checkMini.(mini);
	if(check.not) { err.("can't parse \"" ++ mini ++ "\"") } {
	pairs = [[\coin, \delta, \dur, \str, \num], Pmini(mini), \amp, 0.4] ++ routeKeys.(if(isDrum) { 0 } { groupOf[base] ? 5 });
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
		if(muted) { ~ptmMuted.add(name.asSymbol); atCycle.({ stopTrack.(name) }) } {
			~ptmMuted.remove(name.asSymbol); startTrack.(name) };
	~ptmTracks[name.asSymbol] = mini ++ if(opts.isEmpty) { "" } { " # " ++ opts.asKeyValuePairs.join(" ") };
		name ++ ": " ++ mini ++ if(muted) { " (muted)" } { "" }
	}
};

parseLine = { |line|
	var parts = line.split($#), words = parts[0].stripWhiteSpace.split($ ).reject(_.isEmpty);
	var w = words[0], rest = words.drop(1), opts = (), ow, muted = false;
	if(w.notNil and: { w[0] == $_ }) { muted = true; w = w.drop(1) };
	if(parts.size > 1) {
		ow = parts[1].stripWhiteSpace.split($ ).reject(_.isEmpty);
		ow.pairsDo { |k, v| if(optKeys[k.asSymbol].notNil and: { v.notNil }) { opts[k.asSymbol] = v.asFloat } { err.("unknown option " ++ k) } };
	};
	case
	{ isTrack.(w) } {
		if(rest.isEmpty) { err.("nothing to play: " ++ w ++ " <pattern>") } { playTrack.(w, rest.join(" "), opts, muted) }
	}
	{ w == "tempo" } {
		if(rest.isEmpty) { "tempo " ++ (~ptmClock.tempo * 240).round(0.1) } {
			var bpm = rest[0].asFloat.clip(20, 300).round(0.1);
			~ptmClock.tempo = bpm / 240;
			if(bpm.frac < 0.05) { bpm = bpm.round.asInteger };
			if(~rsOnCalc.notNil and: { ~pt.notNil }) { ~pt[\tempo].(bpm) };   // the score keeps it
			"tempo " ++ bpm
		}
	}
	{ w == "hush" } { ~ptmSong !? { ~ptmSong.stop; ~ptmSong = nil }; ~ptmTracks.keysDo(stopTrack); ~ptmMuted.clear; ~ptmSolo = nil; ~rsStop.value; "hush" }
	{ w == "stop" } { rest.do { |n| Pdef(("pt_" ++ n).asSymbol).stop }; "stopped " ++ rest.join(" ") }
	{ w == "play" } { rest.do { |n| if(~ptmTracks[n.asSymbol].notNil) { Pdef(("pt_" ++ n).asSymbol).play(~ptmClock, quant: 1) } }; "playing " ++ rest.join(" ") }
	{ w == "scale" } {
		var sc = if(rest.notEmpty) { Scale.at(rest[0].asSymbol) } { nil };
		if(sc.isNil) { err.("scales: major minor dorian phrygian lydian mixolydian majorPentatonic minorPentatonic chromatic ...") } { ~ptmScale = sc; ~ptmScaleName = rest[0]; "scale " ++ rest[0] }
	}
	{ w == "root" } { ~ptmRoot = (rest[0] ? 0).asFloat; "root " ++ ~ptmRoot }
	{ w == "tracks" } {
		~ptmTracks.keys.asArray.sort.do { |n| (n.asString ++ case
			{ ~ptmMuted.includes(n) } { " (muted) " } { Pdef(("pt_" ++ n).asSymbol).isPlaying } { " " } { " (stopped) " }
			++ ~ptmTracks[n]).postln };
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
	{ w == "mute" } { rest.do { |n| if(~ptmTracks[n.asSymbol].notNil) { ~ptmMuted.add(n.asSymbol); atCycle.({ stopTrack.(n) }) } }; "muted " ++ rest.join(" ") }
	{ w == "unmute" } { rest.do { |n| if(~ptmTracks[n.asSymbol].notNil) { ~ptmMuted.remove(n.asSymbol); startTrack.(n) } }; "unmuted " ++ rest.join(" ") }
	{ w == "solo" } {
		// remember who was on, so unsolo brings them back
		~ptmSolo = ~ptmSolo ?? { ~ptmTracks.keys.select { |n| ~ptmMuted.includes(n).not and: { Pdef(("pt_" ++ n).asSymbol).isPlaying } } };
		~ptmTracks.keysDo { |n| if(rest.includesEqual(n.asString)) { startTrack.(n) } { atCycle.({ stopTrack.(n) }) } };
		"solo " ++ rest.join(" ")
	}
	{ w == "unsolo" } { (~ptmSolo ? []).do { |n| startTrack.(n) }; ~ptmSolo = nil; "unsolo" }
	{ w == "keep" } { if(rest.isEmpty) { err.("keep SCENE") } { keepScene.(rest[0]) } }
	{ w == "scene" } {
		var lines = if(rest.notEmpty) { readScene.(rest[0]) };
		case { rest.isEmpty } { "scene " ++ (~ptmScene ? "-") ++ " in piece " ++ ~ptmPiece }
		{ lines.isNil } { err.("no scene " ++ rest[0] ++ " in " ++ ~ptmPiece) }
		{ runScene.(rest[0], lines) }
	}
	{ w == "scenes" } {
		var names = readPiece.().select { |l| l.beginsWith("scene ") }.collect { |l| l.split($ ).reject(_.isEmpty)[1] };
		names.join(" ").postln; "piece " ++ ~ptmPiece ++ ": " ++ names.size ++ " scenes"
	}
	{ w == "open" or: { w == "piece" and: { rest.notEmpty } } } {
		var n = rest[0];
		// a number from the last `pieces`, unless a file has that name
		if(n.notNil and: { n.every(_.isDecDigit) } and: { ~ptmListed.notNil } and: { hasFile.(n, ".txt").not } and: { hasFile.(n, ".strudel").not }) {
			n = ~ptmListed[n.asInteger - 1] ?? { err.("open " ++ rest[0] ++ ": the last list has " ++ ~ptmListed.size); nil } };
		case { rest.isEmpty } { err.("open NAME, or pieces for the list") } { n.isNil } { "error" } { ~ptmOpen.(n) }
	}
	{ w == "piece" } { "piece " ++ ~ptmPiece }
	{ w == "pieces" } {
		// newest first, numbered (open 3), only those with WORD in the name; lines as wide as the screen
		var all = ~ptmNames.(), names = if(rest.isEmpty) { all } { all.select { |n| n.toLower.contains(rest[0].toLower) } }, line = "";
		~ptmListed = names;
		names.keep(60).do { |n, i| var x = (i + 1).asString ++ " " ++ n;
			if(line.size + x.size + 2 > 50) { line.postln; line = "" }; line = if(line.isEmpty) { x } { line ++ "  " ++ x } };
		if(line.notEmpty) { line.postln };
		if(names.size > 60) { ("... " ++ (names.size - 60) ++ " more: pieces WORD shows those with WORD").postln };
		names.size.asString ++ " of " ++ all.size ++ ": open NUMBER or open NAME (Tab completes)"
	}
	{ w == "recent" } { if(~rsRecent.isNil) { err.("recent needs rustel on the Brick") } { ~rsRecent.(rest[0]) } }
	{ w == "throw" } { if(~rsThrow.isNil) { err.("throw needs rustel on the Brick") } { ~rsThrow.(rest[0]) } }
	{ w == "fill" } { if(~rsFill.isNil) { err.("fill needs rustel on the Brick") } { ~rsFill.(rest[0]) } }
	{ w == "part" } { if(~rsPart.isNil) { err.("part needs rustel on the Brick") } { ~rsPart.((rest[0] ? "0").asInteger) } }
	{ w == "gen" } { if(~gen.isNil) { err.("gen needs rustel on the Brick") } { ~gen.(rest) } }
	{ w == "help" } {
		var topic = (rest[0] ? "help").asSymbol;
		if(help[topic].isNil) { err.("help: " ++ help.keys.asArray.sort.reject(_ == \help).join(" ")) } {
			help[topic].do(_.postln); if(topic == \help) { "help TOPIC" } { "help " ++ topic }
		}
	}
	{ w == "song" } { playSong.(rest) }
	{ w == "edit" } {
		var n = (rest[0] ? "").asSymbol, lines;
		lines = case
		{ ~ptmTracks[n].notNil } { [if(~ptmMuted.includes(n)) { "_" } { "" } ++ n ++ " " ++ ~ptmTracks[n]] }
		{ readScene.(n).notNil } { ["scene " ++ n] ++ readScene.(n) };
		case { lines.isNil } { err.("edit TRACK or SCENE") }
		{ ~pt.notNil and: { ~pt[\edit].notNil } } { ~pt[\edit].(lines); "edit " ++ n }
		{ lines.do(_.postln); "edit " ++ n }
	}
	{ w == "set" } {
		if(rest.size < 2) { err.("set NAME VALUE") } {
			s.sendMsg("/n_set", 1, rest[0].asSymbol, rest[1].asFloat); "set " ++ rest[0] ++ " " ++ rest[1]
		}
	}
};

// ---------------------------------------------------------------- help
// For the calc's screen: lines of 40 characters at most, and at most 14 of them
help = (
	help: [
		"open tides      open a score, then F5",
		"pieces          all scores and pieces",
		"recent          played last, saved or not",
		"gen dub         write a new score",
		"gen song dub    write a whole track",
		"tempo 120       change the speed",
		"hush            stop everything (F4)",
		"Esc: from a score to this line and back",
		"close: leave it    Ctrl+S: save it",
		"More: help gen, help keys, help mix,",
		"      help mini"
	],
	gen: [
		"gen STYLE       a new loop",
		"gen song STYLE  a new track with parts",
		"gen STYLE 7802  that number again",
		"gen same        new one, same style",
		"gen like        a variation",
		"gen back        the one before",
		"Styles: silk broken half haze",
		"        dub acid wonk steps",
		"        garage (or 2step: it swings)",
		"        techno triphop",
		"Each has its tempo; tempo 130 changes it"
	],
	keys: [
		"In a score:",
		"F5        play, or update",
		"F4        stop       Esc  command line",
		"Ctrl+S    save       Ctrl+Z  undo",
		"Shift+F2  new one, same style",
		"Shift+F3  variation",
		"Shift+F4  the one before",
		"Alt+1     mute lane 1 on the bar",
		"Ctrl+1    the same, at once",
		"Ctrl+D    write the lane anew",
		"Ctrl+Q W E R  scene A B C D",
		"Ctrl+T    throw the lane into the delay",
		"Ctrl+F    a fill up to the next bar",
		"Ctrl+A    keep this lane, Ctrl+X: new",
		"          ones for all the others",
		"Ctrl+Y    I like it    Ctrl+V  I don't",
		"Ctrl+P N  version before, after",
		"Tab       next number, then arrows"
	],
	mix: [
		"On the Brick: L1/R1 page, 16 knobs.",
		"In a score, then F5:",
		"// mix: synth_fx .6 delay_fb .5",
		"// mix D: reverb .5        in scene D",
		"// move synth_filt: -.5 0 D",
		"kick bass synth perc       0 to 1",
		"and each with _filt        -1 to 1",
		"  _drive _fx               0 to 1",
		"delay_time d8th  delay_fb  delay_mix",
		"delay_drive  delay_wow     tape echo",
		"delay_fine   time between the notes (.5 exact)",
		"glue                       0 to 1",
		"reverb  rev_size  synth_duck",
		"mod1_dest synth_filt  mod1_rate .1",
		"mod1_shape drift  mod1_depth .3"
	],
	mini: [
		"d1 bd ~ sd ~    a drum track, d1 to d9",
		"bass 0 ~ 3 5    notes, by scale degree",
		"d2 hh*8 # amp 0.2     with options",
		"stop d2   play d2   mute d2   solo d2",
		"scale minor     root 2",
		"tracks          what plays",
		"sounds          what there is",
		"banks b         samples starting with b"
	]
);

// ---------------------------------------------------------------- pieces
hasFile = { |name, ext| name.asString.notEmpty and: { name.asString.includes($/).not } and: { File.exists(piecesDir +/+ name ++ ext) } };
cleanName = { |n| n.asString.select { |c| c.isAlphaNum or: { "_-".includes(c) } } };
piecePath = { |name| if(File.exists(piecesDir).not) { ("mkdir -p " ++ piecesDir.shellQuote).systemCmd }; piecesDir +/+ (name ? ~ptmPiece) ++ ".txt" };
readPiece = { |name| var p = piecePath.(name); if(File.exists(p)) { File.readAllString(p).split($\n).collect { |l| l.reject { |c| c == $\r } } } { [] } };
logLine = { |text|
	var f = File(piecesDir +/+ ~ptmPiece ++ ".log", "a");
	if(f.isOpen) { f.write(Date.localtime.stamp ++ " " ++ ~ptmClock.beats.floor.asInteger ++ " " ++ text.replace("\n", " | ") ++ "\n"); f.close };
};
// the lines of scene NAME: its paragraph, after the `scene NAME` line
readScene = { |name|
	var lines = readPiece.(), i = lines.detectIndex { |l| l.split($ ).reject(_.isEmpty) == ["scene", name.asString] }, out;
	if(i.notNil) {
		out = List.new;
		lines = lines.drop(i + 1); i = 0;
		while { i < lines.size and: { lines[i].stripWhiteSpace.notEmpty } and: { lines[i].beginsWith("scene ").not } } { out.add(lines[i].stripWhiteSpace); i = i + 1 };
		i = 0;
	};
	i !? { out.asArray.reject { |l| l.beginsWith("//") } }
};
// [name, pattern] of a track line, or nil if the line isn't a track
splitLine = { |l| var w = l.split($#)[0].split($ ).reject(_.isEmpty);
	if(w.notEmpty and: { isTrack.(w[0].reject { |c| c == $_ }) }) { [w[0].reject { |c| c == $_ }.asSymbol, w.drop(1).join(" ")] } };
// Strudel/rustel semantics: a scene is the whole truth. Check every line first
// (an error changes nothing, the last good state plays on), then apply; tracks
// not in the scene stop at the next cycle. `scene` lines and comments are skipped.
runScene = { |name, lines|
	var use = lines.collect(_.stripWhiteSpace).reject { |l| l.isEmpty or: { l.beginsWith("//") } or: { l.beginsWith("scene ") } };
	var bad = use.select { |l| var t = splitLine.(l); t.notNil and: { t[1].isEmpty or: { checkMini.(t[1]).not } } };
	var notMini = use.reject { |l| isMiniLine.(l) };
	var names = use.collect { |l| splitLine.(l) }.reject(_.isNil).collect(_[0]);
	case
	{ bad.notEmpty } { err.(name.asString ++ " not played, can't parse: " ++ bad[0]) }
	{ notMini.notEmpty } { err.(name.asString ++ " not played, not a mini line: " ++ notMini[0]) }
	{
		use.do { |l| parseLine.(l) };
		atCycle.({ ~ptmTracks.keysDo { |n| if(names.includes(n).not) { stopTrack.(n); ~ptmMuted.remove(n) } } });
		~ptmScene = name.asString; ~ptmSolo = nil;
		name.asString ++ ": " ++ names.asSet.size ++ " tracks"
	}
};
// keep NAME: what plays now as a new scene paragraph, at the end of the piece.
// If the piece is open on the calc, it goes into the calc's view (save with
// Ctrl+S there); otherwise into the file.
keepScene = { |name|
	var lines = ["", "scene " ++ name, "tempo " ++ (~ptmClock.tempo * 240).round(0.01), "scale " ++ ~ptmScaleName, "root " ++ ~ptmRoot];
	~ptmTracks.keys.asArray.sort.do { |n|
		case { ~ptmMuted.includes(n) } { lines = lines.add("_" ++ n ++ " " ++ ~ptmTracks[n]) }
		{ Pdef(("pt_" ++ n).asSymbol).isPlaying } { lines = lines.add(n.asString ++ " " ++ ~ptmTracks[n]) }
	};
	~ptmScene = name; logLine.("keep " ++ name);
	if(~ptmOnCalc == ~ptmPiece and: { ~pt.notNil } and: { ~pt[\isUp].value }) {
		~pt[\append].(lines); "kept " ++ name ++ " on the calc: Ctrl+S saves"
	} {
		var f = File(piecePath.(), "a"); lines.do { |l| f.write(l ++ "\n") }; f.close;
		"kept " ++ name ++ " in " ++ ~ptmPiece
	}
};
// open a piece: it becomes the current one, and the calc shows it (piece view)
~ptmOpen = { |name|
	var lines, p, score;
	// a score's name is enough, unless there is a piece called the same
	if(~rsIs.notNil and: { hasFile.(name, ".txt").not } and: { hasFile.(name, ".strudel") or: { ~rsHist !? { ~rsHist.has(name) } ? false } }) { name = name.asString ++ ".strudel" };
	score = ~rsIs !? { ~rsIs.(name) } ? false;
	name = if(score) { name } { cleanName.(name) };
	case { score } { ~rsOpen.(name) }   // NAME.strudel: rustel.scd
	{ name.isEmpty } { err.("open NAME") } {
		p = piecePath.(name);
		if(File.exists(p).not) { File.use(p, "w", { |f| f.write("// " ++ name ++ "\ntempo " ++ (~ptmClock.tempo * 240).round(0.01) ++ "\n\n") }) };
		lines = readPiece.(name);
		while { lines.notEmpty and: { lines.last.isEmpty } } { lines = lines.drop(-1) };
		~ptmPiece = name; ~ptmScene = nil;
		File.use("/tmp/picoterm/piece", "w", { |f| f.write(name) });
		if(~pt.notNil and: { ~pt[\isUp].value }) { ~pt[\piece].(name, lines); ~ptmOnCalc = name; ~rsOnCalc = nil };
		logLine.("open " ++ name);
		"open " ++ name ++ ": " ++ lines.size ++ " lines"
	}
};
// scores and pieces, newest first, each name once
~ptmNames = {
	var files = PathName(piecesDir).files.select { |p| ["strudel", "txt"].includesEqual(p.extension) }, out = List.new;
	files.sort { |a, b| File.mtime(a.fullPath) > File.mtime(b.fullPath) }.do { |p| var n = p.fileNameWithoutExtension; if(out.includesEqual(n).not) { out.add(n) } };
	out.asArray
};
// Tab on the calc after open or gen (a Q frame): one name that fits fills the line, several
// fill in what they share and are shown (at most 5 lines)
~ptmComplete = { |line|
	var words = line.split($ ).reject(_.isEmpty), cmd = words[0] ? "", pre, lead, pool, hits, common, out, shown = "", n = 0;
	if(words.size > 1 and: { line.endsWith(" ").not }) { pre = words.last; lead = words.drop(-1) } { pre = ""; lead = words };
	pool = case
	{ cmd == "open" and: { lead.size == 1 } } { ~ptmNames.() }
	{ cmd == "gen" and: { lead.size == 1 } } { ["song", "same"] ++ (~genStyles ? []).collect(_.asString) }
	{ cmd == "gen" and: { lead == ["gen", "song"] } } { (~genStyles ? []).collect(_.asString) }
	{ nil };
	if(pool.notNil) {
		hits = if(pre.isEmpty) { pool } { pool.select { |x| x.toLower.beginsWith(pre.toLower) } };   // beginsWith("") is false
		if(hits.isEmpty) { hits = pool.select { |x| x.toLower.contains(pre.toLower) } };
		case
		{ hits.isEmpty } { ("no name with " ++ pre).postln }
		{ hits.size == 1 } { out = (lead ++ [hits[0]]).join(" ") ++ if(cmd == "gen") { " " } { "" } }
		{
			common = hits[0];
			hits.do { |x| while { common.notEmpty and: { x.toLower.beginsWith(common.toLower).not } } { common = common.drop(-1) } };
			if(common.size > pre.size) { out = (lead ++ [common]).join(" ") };
			hits.do { |x| if(n < 5) { if(shown.size + x.size + 2 > 50) { shown.postln; shown = ""; n = n + 1 }; shown = if(shown.isEmpty) { x } { shown ++ "  " ++ x } } };
			if(n < 5 and: { shown.notEmpty }) { shown.postln };
			if(hits.size > 25) { ("" ++ hits.size ++ " fit: type more letters").postln };
		};
		if(out.notNil and: { ~pt.notNil }) { ~pt[\edit].([out]) };
	};
	nil
};
// a piece saved from the calc: "name\nline\nline..."
~ptmSave = { |body|
	var lines = body.split($\n), name = cleanName.(lines[0]);
	case { ~rsIs !? { ~rsIs.(lines[0]) } ? false } { ~rsSave.(body) }
	{ name.isEmpty } { "ERROR: save: no piece name".postln } {
		File.use(piecePath.(name), "w", { |f| lines.drop(1).do { |l| f.write(l ++ "\n") } });
		logLine.("save " ++ name);
		("-> saved " ++ name ++ ": " ++ (lines.size - 1) ++ " lines").postln;
	}
};
OSCdef(\ptmOpen, { |msg| { ("-> " ++ ~ptmOpen.(msg[1].asString)).postln }.defer }, '/picoterm/open').permanent_(true);
// song intro:4 verse:8 [loop]: each scene for N cycles. Scenes switch 0.1 cycle
// before the boundary, so they take effect on it (Pdef quant 1).
playSong = { |args|
	var loop = args.includesEqual("loop"), steps = args.reject(_ == "loop").collect { |a| var p = a.split($:); [p[0], (p[1] ? 4).asInteger.max(1)] };
	~ptmSong !? { ~ptmSong.stop; ~ptmSong = nil };
	case { steps.isEmpty } { "song stopped" }
	{ steps.any { |st| readScene.(st[0]).isNil } } { err.("no such scene: " ++ steps.detect { |st| readScene.(st[0]).isNil }[0]) }
	{
		~ptmSong = Routine {
			while {
				steps.do { |st| ("song: " ++ st[0] ++ " x" ++ st[1]).postln; runScene.(st[0], readScene.(st[0])); st[1].wait };
				loop
			};
			atCycle.({ ~ptmTracks.keysDo(stopTrack) }); "song done".postln;
		}.play(~ptmClock, quant: Quant(1, 0.9));
		"song " ++ args.join(" ")
	}
};

// Called for every block evaluated in this sclang. A block made only of mini
// lines (blank lines allowed) becomes a call to ~ptmRun; anything else passes
// through unchanged.
~ptmRun = { |code|
	var res, lines = code.split($\n).collect(_.stripWhiteSpace).reject { |l| l.isEmpty or: { l.beginsWith("//") } }, head = lines[0].split($ ).reject(_.isEmpty);
	logLine.(code);
	case
	// a block that starts with `scene NAME` is that scene; `piece` = the calc's fire all
	{ lines.size > 1 and: { head[0] == "scene" } and: { head.size == 2 } } { runScene.(head[1], lines.drop(1)) }
	{ head == ["piece"] and: { lines.size > 1 } } { runScene.(~ptmPiece, lines.drop(1)) }
	{
		lines.do { |line| res = parseLine.(line) }; res
	}
};
thisProcess.interpreter.preProcessor = { |code|
	// comment lines don't count, so a paragraph of a piece can carry notes
	var lines = code.split($\n).reject { |l| l.stripWhiteSpace.isEmpty or: { l.stripWhiteSpace.beginsWith("//") } };
	if(lines.notEmpty and: { lines.every(isMiniLine) }) { "~ptmRun.value(" ++ code.asCompileString ++ ")" } { code }
};
piecePath.();
"[picoterm] mini ready: d1 bd ~ sd ~ | bass 0 3 5 | sounds".postln;
)
