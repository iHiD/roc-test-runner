import pf.Cmd
import pf.Path
import pf.System

# bin/trace.awk puts `dbg Worlds.line(8)` in front of each statement of the program's functions,
# and `dbg Worlds.changed(8, "total", total)` in front of the statement after one that sets `total`.
# basic-cli prints each `dbg` to the error output, quoted, and bin/stderr-relay.awk turns it into an event.
# `dbg` works in pure functions too, so their lines are traced like the others.
Worlds :: [].{

	line : U64 -> Str
	line = |number| "@line_started\t${number.to_str()}"

	changed : U64, Str, a -> Str
	changed = |number, name, value| "@variable_changed\t${number.to_str()}\t${name}\t${escape(Str.inspect(value))}"

	# basic-cli ends a program that used `dbg` with exit code 1, even when it succeeded.
	# So the traced program ends itself after its own main! returns Ok, by replacing itself with /usr/bin/true.
	finish! = || {
		match System.target!().os() {
			Linux(linux) => replace!(linux.unix())
			MacOS(mac) => replace!(mac.unix())
			Windows(_) => crash "The tracer can't end a program on Windows."
		}
	}
}

escape : Str -> Str
escape = |text| text.replace_each("\\", "\\\\").replace_each("\t", "\\t").replace_each("\n", "\\n").replace_each("\r", "\\r")

replace! = |unix| {
	_ = Cmd.exec!(unix, Path.utf8("/usr/bin/true"), [])
	crash "The program didn't stop."
}
