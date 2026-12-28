app [main!] { pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst" }

import pf.Env
import pf.OsStr
import pf.Stdout
import Maze

deep = |n| if n == 0 { 0 } else { 1 + deep(n - 1) }

main! = |_args| {
	Maze.move!()
	kind = match Env.var_str!(OsStr.from_str("CRASH_KIND")) {
		Ok(value) => value
		Err(_) => ""
	}
	if kind == "crash" {
		crash "The maze is too\tdark"
	} else if kind == "error" {
		return Err(TooDark("very dark"))
	} else if kind == "overflow" {
		Stdout.line!(deep(100000000).to_str())?
	}
	Ok({})
}
