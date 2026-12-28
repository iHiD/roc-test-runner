app [main!] { pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst" }

import Maze

double = |n| {
	twice = n * 2
	twice
}

main! = |_args| {
	steps = double(1)
	for i in [1, 2] {
		if i <= steps { Maze.move!() } else {}
	}
	Maze.turn_left!() Maze.turn_left!()
	Ok({})
}
