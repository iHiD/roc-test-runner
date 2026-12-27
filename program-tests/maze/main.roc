app [main!] { pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst" }

import pf.Stdout
import Maze

main! = |_args| {
	Maze.move!()
	if Maze.can_move!() {
		Maze.turn_left!()
	}
	Stdout.line!("Finished")?
	Ok({})
}
