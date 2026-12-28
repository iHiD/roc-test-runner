# bin/run-program.sh passes the program's error output through this script.
# It prints each line to the error output as it was, and writes an event for the engine to its own output, which goes to the calls pipe.
# The last line it reads is "[WORLDS EXIT] <code>", which run-program.sh adds with the program's exit code,
# and the script exits with that code.

function escape(text) {
	gsub(/\\/, "\\\\", text)
	gsub(/\t/, "\\t", text)
	gsub(/\r/, "\\r", text)
	gsub(/\n/, "\\n", text)
	return text
}

function send(event) {
	print event
	fflush()
}

# Runtime errors carry no line. `line` stays empty until something sets it.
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
