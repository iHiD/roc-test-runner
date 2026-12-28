import pf.Env
import pf.File
import pf.IOErr
import pf.OsStr
import pf.Path
import pf.Stdout

# The build swaps the program's `import pf.Stdout` for `import WorldsStdout as Stdout`,
# and the world's preprocess.awk rewrites `Stdout.line!("hi")` on line 9 into `Stdout.line_at!(9, "hi")`.
# So each print sends `@stdout_written` with its line to the calls pipe, and then prints as before.
# The engine removes the printed text from plain stdout, because the event already holds it.
WorldsStdout :: [].{

	line! : Str => Try({}, [Interrupted, StdoutErr(IOErr)])
	line! = |message| WorldsStdout.line_at!(0, message)

	line_at! : U64, Str => Try({}, [Interrupted, StdoutErr(IOErr)])
	line_at! = |line, message| {
		written!(line, "${message}\n")
		Stdout.line!(message)
	}

	write! : Str => Try({}, [Interrupted, StdoutErr(IOErr)])
	write! = |message| WorldsStdout.write_at!(0, message)

	write_at! : U64, Str => Try({}, [Interrupted, StdoutErr(IOErr)])
	write_at! = |line, message| {
		written!(line, message)
		Stdout.write!(message)
	}

	write_bytes! : List(U8) => Try({}, [Interrupted, StdoutErr(IOErr)])
	write_bytes! = |bytes| WorldsStdout.write_bytes_at!(0, bytes)

	write_bytes_at! : U64, List(U8) => Try({}, [Interrupted, StdoutErr(IOErr)])
	write_bytes_at! = |line, bytes| {
		match Str.from_utf8(bytes) {
			Ok(text) => written!(line, text)
			Err(_) => {}
		}
		Stdout.write_bytes!(bytes)
	}
}

# Line 0 means the build didn't find the line, and the event then leaves the line empty.
written! : U64, Str => {}
written! = |line, text| {
	place = if line == 0 { "" } else { line.to_str() }
	_ = send!("@stdout_written\t${place}\t${escape(text)}")
	{}
}

escape : Str -> Str
escape = |text| text.replace_each("\\", "\\\\").replace_each("\t", "\\t").replace_each("\n", "\\n").replace_each("\r", "\\r")

# A program that runs outside the engine has no calls pipe, and then only prints.
send! = |event| {
	calls = Env.var_str!(OsStr.from_str("INTEROP_CALLS"))?
	writer = File.open_writer!(Path.utf8(calls), Append, {})?
	writer.write_utf8!("${event}\n")?
	writer.flush!()
}
