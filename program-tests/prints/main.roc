app [main!] { pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst" }

import pf.Stdout as Out
import Maze

main! = |_args| {
	Out.write!("tab\there, ")?
	Maze.move!()
	Out.line!("back\\slash é")?
	say! = Out.line!
	say!("named")?
	Ok({})
}
