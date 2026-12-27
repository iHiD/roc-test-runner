import Interop

# Each function has a twin that ends in `_at!` and takes the line of the call.
# The build writes the twin in place of each call in main.roc, so every call carries its line.
Maze :: [].{

	## Moves the character one cell forward.
	move! : () => {}
	move! = || move_at!(0)

	move_at! : U64 => {}
	move_at! = |line| {
		_ = Interop.exec!("move", line, [])
		{}
	}

	## Turns the character 90 degrees to its left.
	turn_left! : () => {}
	turn_left! = || turn_left_at!(0)

	turn_left_at! : U64 => {}
	turn_left_at! = |line| {
		_ = Interop.exec!("turn_left", line, [])
		{}
	}

	## Turns the character 90 degrees to its right.
	turn_right! : () => {}
	turn_right! = || turn_right_at!(0)

	turn_right_at! : U64 => {}
	turn_right_at! = |line| {
		_ = Interop.exec!("turn_right", line, [])
		{}
	}

	## Says whether the cell ahead of the character is free.
	can_move! : () => Bool
	can_move! = || can_move_at!(0)

	can_move_at! : U64 => Bool
	can_move_at! = |line| Interop.exec!("can_move", line, []) == "true"

	## Says whether the cell to the character's left is free.
	can_turn_left! : () => Bool
	can_turn_left! = || can_turn_left_at!(0)

	can_turn_left_at! : U64 => Bool
	can_turn_left_at! = |line| Interop.exec!("can_turn_left", line, []) == "true"

	## Says whether the cell to the character's right is free.
	can_turn_right! : () => Bool
	can_turn_right! = || can_turn_right_at!(0)

	can_turn_right_at! : U64 => Bool
	can_turn_right_at! = |line| Interop.exec!("can_turn_right", line, []) == "true"
}
