class_name TestRoutes
extends RefCounted

## Finds dead ends the slow way, to check `BoardRoutes` against something unrelated.

## Closes each cell in turn and floods the rest. Returns the cells that cut it apart.
static func cells_that_cut(
	board: Vector2i, walls: Dictionary[Vector2i, bool], start: Vector2i
) -> Array[Vector2i]:
	var cuts: Array[Vector2i] = []
	var free_count := board.x * board.y - walls.size()
	for x in board.x:
		for y in board.y:
			var closed := Vector2i(x, y)
			# A cell with nothing beside it cannot be a chokepoint.
			if closed == start or walls.has(closed) or not _touches_a_wall_or_edge(board, closed, walls):
				continue
			var seen := walls.duplicate()
			seen[closed] = true
			seen[start] = true
			var pending: Array[Vector2i] = [start]
			var reached := 1
			while not pending.is_empty():
				var cell: Vector2i = pending.pop_back()
				for step in SnakeState.CARDINAL_DIRECTIONS:
					var next := cell + step
					if Rect2i(Vector2i.ZERO, board).has_point(next) and not seen.has(next):
						seen[next] = true
						reached += 1
						pending.append(next)
			if reached != free_count - 1:
				cuts.append(closed)
	return cuts

static func _touches_a_wall_or_edge(
	board: Vector2i, cell: Vector2i, walls: Dictionary[Vector2i, bool]
) -> bool:
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			var beside := Vector2i(x, y)
			if walls.has(beside) or not Rect2i(Vector2i.ZERO, board).has_point(beside):
				return true
	return false
