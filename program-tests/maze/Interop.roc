import pf.Cmd
import pf.Env
import pf.File
import pf.OsStr
import pf.Path
import pf.System

Interop :: [].{

	## Sends one call with the line of the program that made it, and returns the reply's value.
	## It stops the program if the engine replies with an error, or says the scenario is complete.
	exec! : Str, U64, List(Str) => Str
	exec! = |name, line, args| {
		call = Str.join_with([name, line.to_str()].concat(args), "\t")
		match send!(call) {
			Ok(reply) =>
				if reply == "ok" {
					""
				} else if reply.starts_with("ok\t") {
					reply.drop_prefix("ok\t")
				} else if reply == "done" or reply.starts_with("done\t") {
					stop!("/usr/bin/true")
				} else {
					stop!("/usr/bin/false")
				}
			Err(_) => stop!("/usr/bin/false")
		}
	}
}

# A Roc program has nowhere to keep an open file between two calls, so each call opens both pipes.
# The engine keeps its own ends open, so nothing is lost between two calls.
send! = |call| {
	calls = Env.var_str!(OsStr.from_str("INTEROP_CALLS"))?
	replies = Env.var_str!(OsStr.from_str("INTEROP_REPLIES"))?
	writer = File.open_writer!(Path.utf8(calls), Append, {})?
	writer.write_utf8!("${call}\n")?
	writer.flush!()?
	File.open_reader!(Path.utf8(replies))?.read_line!()
}

# basic-cli has no exit, and an error returned from here could be matched by the student's code.
# So the program is replaced by one that exits with the right code and prints nothing.
stop! = |program|
	match System.target!().os() {
		Linux(linux) => replace!(linux.unix(), program)
		MacOS(mac) => replace!(mac.unix(), program)
		Windows(_) => crash "The interop layer can't stop a program on Windows."
	}

replace! = |unix, program| {
	_ = Cmd.exec!(unix, Path.utf8(program), [])
	crash "The program didn't stop."
}
