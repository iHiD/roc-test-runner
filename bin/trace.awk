# Writes a copy of main.roc that reports each line as it runs, and each name as it gets its value.
#
#   awk -v skip="12 15" -f bin/trace.awk main.roc > traced.roc
#
# Roc needs no separator between two statements on one line, so a line call goes in front of each
# statement, and no line moves:
#
#   main! = |_args| {                   main! = |_args| {
#       total = double(2)                   dbg Worlds.line(6) total = double(2)
#       Maze.move!()                        dbg Worlds.changed(6, "total", total) dbg Worlds.line(7) Maze.move!()
#
# It reads the code as text, by its brackets and indentation:
#
# - Only the bodies of functions are traced. Top-level values run while Roc compiles the program.
# - A statement starts a line in a function's `{ }` block, at the block's indentation.
#   A line that goes on from the line above (deeper, or after an operator) is left alone.
# - After `x = ...`, `$x = ...`, `var $x = ...`, `(a, b) = ...` and `{ a, b } = ...`, the names are reported
#   in front of the next statement, or in front of the `}` if the statement was the block's last.
#   A function's parameters, a `for` loop's names and a `match` branch's names are reported in front of the
#   first statement of the body.
# - A `match` branch on one line, and a function whose body is one line, get a block: `Ok(x) => { dbg ... x }`.
# - The program's main! is renamed worlds_main!, and a main! added at the end calls it, then ends the program
#   through Worlds.finish!, because basic-cli gives a program that used `dbg` the exit code 1.
#
# `skip` lists lines to leave alone, which the build uses when the traced copy didn't compile.

BEGIN {
	split(skip, skipped, " ")
	for (k in skipped) skip_line[skipped[k]] = 1
	split("if else match for in while var return break crash expect dbg import exposing as and or app", words, " ")
	for (k in words) keyword[words[k]] = 1
}

{ lines[++count] = $0 }

END {
	if (count == 0) exit 1
	depth = 1
	kind[1] = "top"
	traced[1] = 0
	indent[1] = -1
	imported = 0
	has_main = 0
	for (n = 1; n <= count; n++) {
		out = trace(lines[n], n)
		if (!imported && lines[n] ~ /^import /) {
			# The import joins an existing line, so no line moves.
			if (match(out, /[ \t]*#/)) out = substr(out, 1, RSTART - 1) " import Worlds" substr(out, RSTART)
			else out = out " import Worlds"
			imported = 1
		}
		output[n] = out
	}
	# Without an import line, the header must be on one line, and the import goes after it.
	if (!imported && lines[1] ~ /^app .*\}[ \t]*$/) {
		output[1] = output[1] " import Worlds"
		imported = 1
	}
	if (!imported || !has_main) exit 1
	for (n = 1; n <= count; n++) print output[n]
	print ""
	print "main! = |worlds_args| {"
	print "\tmatch worlds_main!(worlds_args) {"
	print "\t\tOk(_) => Worlds.finish!()"
	print "\t\tErr(worlds_error) => Err(worlds_error)"
	print "\t}"
	print "}"
}

function changes(line, names,    list, k, n, out) {
	out = ""
	n = split(names, list, " ")
	for (k = 1; k <= n; k++) out = out "dbg Worlds.changed(" line ", \"" list[k] "\", " list[k] ") "
	return out
}

# The names a pattern binds, separated by spaces: `(a, { b, c: d })` gives "a b d".
function pattern_names(pattern,    out, rest, word, before, after) {
	out = ""
	sub(/[ \t]+if[ \t].*$/, "", pattern)
	gsub(/"([^"\\]|\\.)*"/, "\"\"", pattern)
	before = ""
	while (match(pattern, /\$?[A-Za-z_][A-Za-z0-9_]*/)) {
		word = substr(pattern, RSTART, RLENGTH)
		before = substr(pattern, RSTART - 1, 1)
		after = substr(pattern, RSTART + RLENGTH)
		pattern = after
		if (word !~ /^\$?[a-z]/ || word in keyword || before == "." || after ~ /^[ \t]*:/ || after ~ /^[(!]/) continue
		out = out (out == "" ? "" : " ") word
	}
	return out
}

# The names a statement sets, or "" if it sets none.
function bound_names(statement,    rest, name, end_at) {
	sub(/^var[ \t]+/, "", statement)
	if (match(statement, /^\$?[a-z_][A-Za-z0-9_]*[ \t]*=/)) {
		name = substr(statement, 1, RLENGTH)
		rest = substr(statement, RLENGTH + 1)
		sub(/[ \t]*=$/, "", name)
		if (rest ~ /^[=>]/ || rest ~ /^[ \t]*\|/ || name ~ /^\$?_/) return ""
		return name
	}
	if (statement ~ /^[({]/) {
		end_at = closing(statement)
		if (end_at > 0 && substr(statement, end_at + 1) ~ /^[ \t]*=[^=>]/) return pattern_names(substr(statement, 2, end_at - 2))
	}
	return ""
}

# The position of the bracket that closes the one the text starts with, or 0.
function closing(text,    i, c, level) {
	level = 0
	for (i = 1; i <= length(text); i++) {
		c = substr(text, i, 1)
		if (c == "(" || c == "[" || c == "{") level++
		else if (c == ")" || c == "]" || c == "}") { if (--level == 0) return i }
		else if (c == "\"") return 0
	}
	return 0
}

function strip_comment(text) {
	gsub(/"([^"\\]|\\.)*"/, "\"\"", text)
	sub(/[ \t]*#.*$/, "", text)
	sub(/[ \t]+$/, "", text)
	return text
}

# The next line with code after line n, or 0.
function next_code(n) {
	for (n++; n <= count; n++) if (lines[n] !~ /^[ \t]*(#.*)?$/) return n
	return 0
}

function indentation(text) {
	match(text, /^[ \t]*/)
	return RLENGTH
}

# Whether line n goes on from the line of code above it.
function continues(n,    m, above) {
	for (m = n - 1; m >= 1; m--) if (lines[m] !~ /^[ \t]*(#.*)?$/) break
	if (m < 1) return 0
	above = strip_comment(lines[m])
	return above ~ /([-=+*\/%<>&|,(\[]|->|=>|[^A-Za-z0-9_](and|or))$/
}

function push(k, t, p) {
	depth++
	kind[depth] = k
	traced[depth] = t
	indent[depth] = -1
	pending[depth] = p
}

# Rewrites line n, and keeps track of the brackets it opens and closes.
function trace(text, n,    ws, body, statement, prefix, out, i, c, rest, word, before, after, here, names, arrow, start_depth, m, wrap_at, target, at, comment, trailer) {
	n_current = n
	ws = substr(text, 1, indentation(text))
	body = substr(text, length(ws) + 1)
	if (body == "" || body ~ /^#/ || body ~ /^\\\\/) return text

	start_depth = depth
	here = depth
	prefix = ""
	arrow = 0
	wrap_at = 0
	statement = 0
	target = n

	if (traced[here] && kind[here] == "block" && !(n in skip_line)) {
		if (indent[here] < 0) indent[here] = length(ws)
		if (body ~ /^\}/) {
			prefix = pending[here]
			pending[here] = ""
		} else if (length(ws) == indent[here] && body !~ /^[.?|)\]]/ && !continues(n)) {
			statement = 1
			prefix = pending[here]
			pending[here] = ""
			# An annotation such as `n : U64` must stay next to its definition, so the definition's line goes in front of it.
			if (body ~ /^\$?[a-z_][A-Za-z0-9_]*!?[ \t]*:[^=:]/ && (m = next_code(n)) > 0) {
				target = m
				no_line[m] = 1
			}
			if (!(n in no_line)) prefix = prefix "dbg Worlds.line(" target ") "
			names = bound_names(strip_comment(body))
			if (names != "") pending[here] = changes(n, names)
		}
	} else if (traced[here] && kind[here] == "match" && !(n in skip_line)) {
		if (indent[here] < 0) indent[here] = length(ws)
		if (length(ws) == indent[here] && !continues(n)) statement = 2
	} else if (kind[here] == "top" && !(n in skip_line)) {
		if (indent[here] < 0) indent[here] = length(ws)
		# A function whose body is on its own line: `double = |n| n * 2`.
		if (length(ws) == indent[here] && match(body, /^[a-z_][A-Za-z0-9_]*!?[ \t]*=[ \t]*\|[^|]*\|[ \t]*/) && substr(body, RLENGTH + 1) !~ /^(\{|#|$)/) statement = 3
	}

	out = ""
	i = 1
	while (i <= length(body)) {
		c = substr(body, i, 1)
		rest = substr(body, i)
		if (c == "#") { out = out rest; break }
		if (c == "\"") {
			if (match(rest, /^"([^"\\]|\\.)*"/)) { out = out substr(rest, 1, RLENGTH); i += RLENGTH; continue }
			out = out rest
			break
		}
		if (c == "'" && match(rest, /^'([^'\\]|\\.)'/)) { out = out substr(rest, 1, RLENGTH); i += RLENGTH; continue }

		if (match(rest, /^[A-Za-z_][A-Za-z0-9_]*!?/)) {
			word = substr(rest, 1, RLENGTH)
			if (word == "main!" && substr(out, length(out)) != "." && body !~ /^app[ \t]/) {
				word = "worlds_main!"
				if (here == 1 && i == 1) has_main = 1
			}
			out = out word
			i += RLENGTH
			continue
		}

		if (statement == 2 && !arrow && depth == start_depth && substr(rest, 1, 2) == "=>") {
			out = out "=>"
			i += 2
			arrow = length(out)
			continue
		}
		if (statement == 3 && !wrap_at && depth == start_depth && c == "|" && match(out, /=[ \t]*\|[^|]*$/)) {
			out = out c
			i++
			while (substr(body, i, 1) ~ /[ \t]/) { out = out substr(body, i, 1); i++ }
			wrap_at = length(out)
			continue
		}

		if (c == "(" || c == "[") push("paren", traced[depth], "")
		else if (c == "{") open_brace(body, i, n)
		else if ((c == ")" || c == "]" || c == "}") && depth > 1) depth--
		out = out c
		i++
	}

	# One line that holds a whole match branch, or a function's whole body, gets a block of its own.
	if ((statement == 2 && arrow) || (statement == 3 && wrap_at)) {
		at = (statement == 2 ? arrow : wrap_at)
		if (depth == start_depth && !(statement == 2 && substr(out, at + 1) ~ /^[ \t]*(#.*)?$/)) {
			after = substr(out, at + 1)
			comment = ""
			if (match(after, /[ \t]*#[^"]*$/)) { comment = substr(after, RSTART); after = substr(after, 1, RSTART - 1) }
			trailer = ""
			if (statement == 2 && match(after, /,[ \t]*$/)) { trailer = substr(after, RSTART); after = substr(after, 1, RSTART - 1) }
			sub(/^[ \t]+/, "", after)
			m = next_code(n)
			if (after != "" && after !~ /([-=+*\/%<>&|,(\[]|->|=>)$/ && (m == 0 || indentation(lines[m]) <= length(ws))) {
				before = substr(out, 1, at)
				names = (statement == 2 ? pattern_names(substr(before, 1, length(before) - 2)) : "")
				if (statement == 3) {
					match(before, /\|[^|]*\|[ \t]*$/)
					names = pattern_names(substr(before, RSTART + 1, RLENGTH - 2))
					if (before ~ /^worlds_main!/) names = ""
				}
				sub(/[ \t]+$/, "", before)
				out = before " { " changes(n, names) "dbg Worlds.line(" n ") " after " }" trailer comment
			}
		}
	}

	return ws prefix out
}

# Opens a bracket context for a `{` at position i of the line's body.
function open_brace(body, i, n,    before, after, m, names, parent, lambda) {
	before = substr(body, 1, i - 1)
	after = strip_comment(substr(body, i + 1))
	parent = depth
	if (after != "") { push("inline", 0, ""); return }
	if (before ~ /\.$/) { push("top", 0, ""); return }
	if (before ~ /(^|[^A-Za-z0-9_$])match[ \t]/) {
		push("match", traced[parent] || in_function_body(parent), "")
		return
	}
	m = next_code(n)
	if (m > 0 && strip_comment(lines[m]) ~ /,$/) { push("record", 0, ""); return }

	names = ""
	lambda = match(before, /\|[^|]*\|[ \t]*$/)
	if (lambda) {
		names = pattern_names(substr(before, RSTART + 1, RLENGTH - 2))
		if (before ~ /^main![ \t]*=/) names = ""
		push("block", traced[parent] || (kind[parent] == "top" && before ~ /^[a-z_][A-Za-z0-9_]*!?[ \t]*=[ \t]*\|/), "")
	} else {
		push("block", traced[parent] || in_function_body(parent), "")
		if (before ~ /^for[ \t]/ && match(before, /^for[ \t]+.*[ \t]in[ \t]/)) {
			names = substr(before, 5, RLENGTH - 8)
			names = pattern_names(names)
		} else if (kind[parent] == "match" && match(before, /=>[ \t]*$/)) {
			names = pattern_names(substr(before, 1, RSTART - 1))
		}
	}
	if (traced[depth] && names != "") pending[depth] = changes(n, names)
}

# Whether a `{` at the top of the file belongs to the body of a function that has no braces of its own,
# as in `kind = |n|` with `match n {` on the next line.
function in_function_body(level,    m) {
	if (kind[level] != "top") return 0
	for (m = n_current - 1; m >= 1; m--) {
		if (lines[m] ~ /^[ \t]*(#.*)?$/) continue
		if (indentation(lines[m]) <= (indent[level] < 0 ? 0 : indent[level])) return lines[m] ~ /=[ \t]*\|[^|]*\|[ \t]*(#.*)?$/
	}
	return 0
}
