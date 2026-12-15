// The lanes of a Strudel score ("bass: ...", "$: ..."), for rustel.scd and gen.scd.
//
// Mutes on the bar: rustel plays a changed score as soon as it has read it, which is
// 0.4 s after the key. So a lane that has to change on bar 12 is sent right away with
// a condition: .filterWhen(t=>t<12) stops it there, t>=12 starts it there. rustel gets
// that text; the calc keeps the plain one with Strudel's marks (_ and S).
//
// Versions: a copy of each score that was played, in history/NAME/, for Ctrl+P and
// Ctrl+N on the calc.
(
var histDir = "/mnt/SDCARD/picoterm/history", keep = 50, maxNames = 100;
var label, lastLine, parse, audible, compile;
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

// What rustel gets. plan: for each lane [plays now, [bar, bar, ...]], the bars where
// that changes. Returns (lines:, lineOf: the calc's line for each line or nil,
// fix: how much further to the right the calc has the text of that line)
compile = { |lines, lanes, plan|
	var out = List.new, lineOf = List.new, fix = List.new, starts = Dictionary.new, ends = Dictionary.new;
	if(plan.every { |p| p[1].isEmpty }) {
		(lines: lines, lineOf: (0 .. lines.size - 1), fix: 0 ! lines.size)
	} {
		lanes.do { |x, i| starts[x[\line]] = i; ends[x[\last]] = i };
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
			if(i.notNil and: { plan[i][1].notEmpty }) {
				var on = plan[i][0], from, parts = List.new;
				plan[i][1].do { |bar|
					if(on) { parts.add(if(from.isNil) { "t<" ++ bar } { "(t>=" ++ from ++ "&&t<" ++ bar ++ ")" }) } { from = bar };
					on = on.not;
				};
				if(on) { parts.add("t>=" ++ from) };
				out.add("  .filterWhen(t=>" ++ parts.join("||") ++ ")"); lineOf.add(nil); fix.add(0);
			};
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
	compileFor: { |self, lines, lanes, plan| compile.(lines, lanes, plan) });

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
		{ i.notNil } { h[\pos] = i; if(live.not) { h[\live] = false } }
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
	// are there versions after this one?
	hasNewer: { |self, name, lines|
		var h = load.(name), i = h[\texts].detectIndex { |t| same.(t, lines) };
		i.notNil and: { i < (h[\files].size - 1) }
	}
);
)
