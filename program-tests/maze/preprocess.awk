# Roc gives a function no way to learn the line it was called from.
# So the test runner's build runs this script over its copy of the code before it compiles it:
#
#   awk -f preprocess.awk *.roc
#
# Each of the library's functions has a twin that takes the line, such as move_at!(line),
# and the script rewrites Maze.move!() on line 7 of main.roc into Maze.move_at!(7).
# It changes main.roc where it is, and no line of it moves.

FILENAME != "main.roc" {
	# A twin's type, such as "\tmove_at! : U64, I64 => {}", gives its name and how many arguments follow the line.
	if (match($0, /^\t[a-z_][a-z0-9_]*_at! : [^=]*=>/)) {
		module = FILENAME
		sub(/\.roc$/, "", module)
		name = substr($0, 2, index($0, "_at! :") - 2)
		types = substr($0, RSTART, RLENGTH)
		arity[module "." name] = gsub(/,/, ",", types)
		modules[module] = module
	}
	next
}

{
	lines[++count] = $0
}

END {
	if (count == 0) exit

	# "import Maze as M" gives the module a second name.
	for (n = 1; n <= count; n++) {
		if (match(lines[n], /^import [A-Z][A-Za-z0-9_]* as [A-Z][A-Za-z0-9_]*/)) {
			split(substr(lines[n], RSTART, RLENGTH), words, " ")
			if (words[2] in modules) modules[words[4]] = words[2]
		}
	}

	for (n = 1; n <= count; n++) print rewrite(lines[n], n) > "main.roc"
}

function rewrite(text, line,    out, i, c, rest, word, name, key, after, inner, args, a) {
	out = ""
	i = 1
	while (i <= length(text)) {
		c = substr(text, i, 1)
		rest = substr(text, i)

		# A comment, or a line of a multiline string, runs to the end of the line.
		if (c == "#" || rest ~ /^\\\\/) return out rest

		if (c == "\"" && match(rest, /^"([^"\\]|\\.)*"?/)) {
			out = out substr(rest, 1, RLENGTH)
			i += RLENGTH
			continue
		}
		if (c == "'" && match(rest, /^'([^'\\]|\\.)'/)) {
			out = out substr(rest, 1, RLENGTH)
			i += RLENGTH
			continue
		}

		if (match(rest, /^[A-Za-z_][A-Za-z0-9_]*/)) {
			word = substr(rest, 1, RLENGTH)
			after = substr(rest, RLENGTH + 1)
			if (word in modules && substr(out, length(out)) != "." && match(after, /^\.[a-z_][a-z0-9_]*!/)) {
				name = substr(after, 2, RLENGTH - 2)
				key = modules[word] "." name
				if (key in arity) {
					after = substr(after, RLENGTH + 1)
					i += length(word) + RLENGTH
					if (match(after, /^\([ \t]*\)/)) {
						out = out word "." name "_at!(" line ")"
						i += RLENGTH
					} else if (substr(after, 1, 1) == "(") {
						out = out word "." name "_at!(" line ", "
						i += 1
					} else {
						# The function is named and not called, so a function that calls the twin takes its place.
						args = ""
						for (a = 1; a <= arity[key]; a++) args = args (a > 1 ? ", " : "") "interop_arg" a
						inner = line (args == "" ? "" : ", " args)
						out = out "(|" args "| " word "." name "_at!(" inner "))"
					}
					continue
				}
			}
			out = out word
			i += length(word)
			continue
		}

		out = out c
		i++
	}
	return out
}
