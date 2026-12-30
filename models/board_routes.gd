class_name BoardRoutes
extends RefCounted

## Checks how the free cells of a board connect. Walls and pits share these rules.

const BLOCKED := -1
const UNSEEN := 0

## Returns whether the free cells stay connected after closing any one of them. A
## snake cannot turn around, so a place with a single way in can end its round.
## This is a depth-first search for cut cells (Tarjan's algorithm) without recursion.
static func has_two_ways_everywhere(
	board_size: Vector2i, blocked: Array[Vector2i], start: Vector2i
) -> bool:
	# A blocked border lets the search look at every neighbor without bounds checks.
	var stride := board_size.y + 2
	var order := PackedInt32Array()
	order.resize((board_size.x + 2) * stride)
	order.fill(BLOCKED)
	for x in range(1, board_size.x + 1):
		for y in range(1, board_size.y + 1):
			order[x * stride + y] = UNSEEN
	for cell in blocked:
		order[(cell.x + 1) * stride + cell.y + 1] = BLOCKED
	var free := order.count(UNSEEN)

	var earliest := order.duplicate()
	var next_neighbor := PackedByteArray()
	next_neighbor.resize(order.size())
	var neighbors: Array[int] = [-stride, -1, 1, stride]
	var root := (start.x + 1) * stride + start.y + 1
	var root_branches := 0
	var seen := 1
	order[root] = seen
	earliest[root] = seen
	var path: Array[int] = [root]
	while not path.is_empty():
		var cell := path[-1]
		if next_neighbor[cell] < neighbors.size():
			var next := cell + neighbors[next_neighbor[cell]]
			next_neighbor[cell] += 1
			if order[next] == UNSEEN:
				seen += 1
				order[next] = seen
				earliest[next] = seen
				path.append(next)
				if cell == root:
					root_branches += 1
			elif order[next] != BLOCKED:
				earliest[cell] = mini(earliest[cell], order[next])
			continue
		path.pop_back()
		if path.is_empty():
			break
		var parent := path[-1]
		if parent != root and earliest[cell] >= order[parent]:
			return false
		earliest[parent] = mini(earliest[parent], earliest[cell])
	return seen == free and root_branches <= 1
