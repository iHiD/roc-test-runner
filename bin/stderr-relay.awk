# bin/run-program.sh passes the program's error output through this script.
# It writes the world calls and events to its own output, which goes to the calls pipe, and prints any other line
# to the error output as it was.
# The last line it reads is "[WORLDS EXIT] <code>", which run-program.sh adds with the program's exit code,
# and the script exits with that code.

BEGIN {
	# After this many lines, the relay sends @lines_stopped and drops the line and variable events.
	limit = 10000
}

function send(event) {
	print event
}

/^\[WORLDS EXIT\] [0-9]+$/ {
	exit_code = $3 + 0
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

{ print > "/dev/stderr" }

END { exit exit_code }
