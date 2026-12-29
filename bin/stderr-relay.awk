# bin/run-program.sh passes the program's error output through this script.
# It writes the world calls and events to its own output, which goes to the calls pipe, and prints any other line
# to the error output as it was. It also sends an event for each runtime error, at the last line that started.
# The last line it reads is "[WORLDS EXIT] <code>", which run-program.sh adds with the program's exit code,
# and the script exits with that code.

BEGIN {
	# After this many lines, the relay sends @lines_stopped and drops the line and variable events.
	limit = 10000
}

function escape(text) {
	gsub(/\\/, "\\\\", text)
	gsub(/\t/, "\\t", text)
	gsub(/\r/, "\\r", text)
	gsub(/\n/, "\\n", text)
	return text
}

function send(event) {
	print event
}

# `line` stays empty until a line starts, as it does in a program without tracing.
function runtime_error(type, message) {
	send("@error_raised\truntime\t" line "\t" escape(type) "\t" escape(message))
}

/^\[WORLDS EXIT\] [0-9]+$/ {
	exit_code = $3 + 0
	# A program that dies from a signal prints nothing. In Roc that is almost always a stack overflow.
	if (exit_code == 139 || exit_code == 135) {
		runtime_error("StackOverflow", "The program ran out of stack space. A function probably called itself too many times.")
	}
	next
}

# A line call from Worlds.roc, which basic-cli prints as `[ROC DBG] "<text>"` with `"` and `\` escaped.
/^\[ROC DBG\] "@(line_started|variable_changed)\t.*"$/ {
	text = substr($0, length("[ROC DBG] \"") + 1)
	text = substr(text, 1, length(text) - 1)
	event = ""
	while ((i = index(text, "\\")) > 0) {
		event = event substr(text, 1, i - 1) substr(text, i + 1, 1)
		text = substr(text, i + 2)
	}
	event = event text
	if (stopped) next
	if (event ~ /^@line_started\t/) {
		if (++lines_started > limit) {
			send("@lines_stopped\t" line)
			stopped = 1
			line = ""
			next
		}
		line = substr(event, length("@line_started\t") + 1)
	}
	send(event)
	next
}

# A world call, such as "move\t7", and an event such as @stdout_written.
/^[a-z_][a-z0-9_]*\t[0-9]*(\t|$)/ || /^@[a-z_]+(\t|$)/ {
	send($0)
	next
}

# A `crash`, or a failed check such as an integer overflow: "[ROC CRASHED] Integer addition overflowed".
/^\[ROC CRASHED\] / {
	runtime_error("", substr($0, length("[ROC CRASHED] ") + 1))
}

# An error returned from main!: "Program exited with error: Oops("bad")". Its tag is the type.
/^Program exited with error: / {
	message = substr($0, length("Program exited with error: ") + 1)
	type = message
	sub(/[^A-Za-z0-9_].*$/, "", type)
	runtime_error(type, message)
}

{ print > "/dev/stderr" }

END { exit exit_code }
