# Turns the reports of `roc check main.roc` into @error_raised events, one per line of output.
#
#   roc check main.roc 2>&1 | awk -v kind=compile -f bin/compile-errors.awk
#
# A report starts with a header such as
#
#   ── ✗ name not in scope ───────────────────────── main.roc:7:6
#
# and goes on with a paragraph that explains it, the line of code, and carets under the part it is about.
# `✗` marks an error and `●` a warning. Warnings are left out.
# With kind=syntax, only the first error is sent, because the parser's later errors follow from it.

function escape(text) {
	gsub(/\\/, "\\\\", text)
	gsub(/\t/, "\\t", text)
	gsub(/\r/, "\\r", text)
	gsub(/\n/, "\\n", text)
	return text
}

function finish(    raw, i, message, carets) {
	if (title == "") return
	raw = header
	for (i = 1; i <= body_count; i++) raw = raw "\n" body[i]
	sub(/\n+$/, "", raw)

	# The message is the first paragraph after the header.
	i = 1
	while (i <= body_count && body[i] == "") i++
	message = ""
	while (i <= body_count && body[i] != "") message = message (message == "" ? "" : "\n") body[i++]

	# The first line of carets marks the columns, from the header's column on.
	end_column = ""
	for (i = 1; i <= body_count && end_column == ""; i++) {
		if (body[i] ~ /^ *\^+ *$/) {
			carets = body[i]
			gsub(/[^^]/, "", carets)
			end_column = column + length(carets)
		}
	}

	if (file == "main.roc" && !(kind == "syntax" && sent > 0)) {
		printf "@error_raised\t%s\t%d\t%s\t%s\tfile\t%s\tstart_column\t%d", kind, line, escape(title), escape(message), file, column
		if (end_column != "") printf "\tend_line\t%d\tend_column\t%d", line, end_column
		printf "\traw\t%s\n", escape(raw)
		sent++
	}
	title = ""
}

/^── (✗|●) / {
	finish()
	body_count = 0
	if (substr($0, 1, length("── ✗ ")) != "── ✗ ") next
	header = $0
	title = substr($0, length("── ✗ ") + 1)
	sub(/ (─)+ [^ ]+$/, "", title)
	place = $NF
	if (!match(place, /:[0-9]+:[0-9]+$/)) { title = ""; next }
	file = substr(place, 1, RSTART - 1)
	split(substr(place, RSTART + 1), numbers, ":")
	line = numbers[1]
	column = numbers[2]
	next
}

# The summary at the end: "── 3 errors and 1 warning ──── main.roc" from `roc check`,
# and "2 errors and 0 warnings found in 259ms ..." from `roc build`.
/^── [0-9]/ || /^[0-9]+ errors? and [0-9]+ warnings? found/ { finish(); next }

title != "" { body[++body_count] = $0 }

END { finish() }
