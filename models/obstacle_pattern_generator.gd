class_name ObstaclePatternGenerator
extends RefCounted

## Builds the walls for one seed and difficulty.
##
## The seed picks an arrangement and the shapes in it. The difficulty decides how
## much of the board is wall, how close walls stand, and which shapes and
## arrangements are allowed. Every finished layout has two ways out of every free
## cell, so a snake that fits through an opening never has only that way back.

enum Shape { BAR, ELBOW, TEE, STEP, CUP }
enum Arrangement { SCATTER, ROWS, GATES, ROOMS, HALLS }
enum Symmetry { NONE, LEFT_RIGHT, TOP_BOTTOM, HALF_TURN, BOTH }
enum Lean { LYING, UPRIGHT, EITHER }

const ARRANGEMENT_NAMES: Dictionary[Arrangement, String] = {
	Arrangement.SCATTER: "Scatter",
	Arrangement.ROWS: "Rows",
	Arrangement.GATES: "Gates",
	Arrangement.ROOMS: "Rooms",
	Arrangement.HALLS: "Halls",
}

## `wall_percent` is the share of the board that is wall. Walls that run right across
## block more routes than loose ones, so gates and halls use `long_wall_percent`.
## `gap` is the narrowest passage between two walls, or a wall and the edge.
## `openings` is the width range for gates and doorways.
const LEVELS := {
	ObstacleDifficulty.Value.EASY: {
		"wall_percent": 5,
		"long_wall_percent": 5,
		"gap": 3,
		"lengths": Vector2i(2, 4),
		"openings": Vector2i(4, 5),
		"shapes": [Shape.BAR],
		"arrangements": [Arrangement.SCATTER, Arrangement.SCATTER, Arrangement.ROWS],
	},
	ObstacleDifficulty.Value.NORMAL: {
		"wall_percent": 8,
		"long_wall_percent": 8,
		"gap": 2,
		"lengths": Vector2i(3, 5),
		"openings": Vector2i(3, 4),
		"shapes": [Shape.BAR, Shape.ELBOW],
		"arrangements": [Arrangement.SCATTER, Arrangement.SCATTER, Arrangement.ROWS, Arrangement.GATES],
	},
	ObstacleDifficulty.Value.HARD: {
		"wall_percent": 12,
		"long_wall_percent": 10,
		"gap": 2,
		"lengths": Vector2i(4, 7),
		"openings": Vector2i(2, 4),
		"shapes": [Shape.BAR, Shape.ELBOW, Shape.TEE, Shape.STEP, Shape.CUP],
		"arrangements": [Arrangement.SCATTER, Arrangement.SCATTER, Arrangement.ROWS, Arrangement.GATES],
	},
	ObstacleDifficulty.Value.EXPERT: {
		"wall_percent": 16,
		"long_wall_percent": 11,
		"gap": 1,
		"lengths": Vector2i(4, 7),
		"openings": Vector2i(2, 2),
		"shapes": [Shape.ELBOW, Shape.TEE, Shape.STEP, Shape.CUP],
		"arrangements": [Arrangement.ROOMS, Arrangement.HALLS],
	},
}

const SPAWN_CLEARANCE := 3
const MIN_ROOM_INSIDE := 3
const MAX_ATTEMPTS := 36
const PLACEMENT_TRIES := 120

var _size: Vector2i
var _spawn: Vector2i
var _random := RandomNumberGenerator.new()
var _level: Dictionary
var _gap: int
## The direction of the walls that run across the board.
var _runs_upright := false
var _fewest_walls: int
var _most_walls: int

var _walls: Dictionary[Vector2i, bool] = {}
## Wall cells plus the cells around them that must stay free.
var _reserved: Dictionary[Vector2i, bool] = {}

static func generate(
	board_size: Vector2i,
	spawn_cell: Vector2i,
	world_seed: int,
	difficulty := ObstacleDifficulty.DEFAULT
) -> Dictionary:
	return ObstaclePatternGenerator.new(board_size, spawn_cell, world_seed, difficulty)._generate()

func _init(
	board_size: Vector2i,
	spawn_cell: Vector2i,
	world_seed: int,
	difficulty: ObstacleDifficulty.Value
) -> void:
	_size = board_size
	_spawn = spawn_cell
	_random.seed = world_seed * ObstacleDifficulty.ALL.size() + difficulty
	_level = LEVELS[difficulty]
	# Boards too small for the usual spacing get narrower passages.
	_gap = clampi((mini(board_size.x, board_size.y) - 4) / 4, 1, _level.gap)

func _generate() -> Dictionary:
	var arrangement: Arrangement = _pick(_level.arrangements)
	var runs_across := arrangement in [Arrangement.GATES, Arrangement.HALLS]
	_set_wall_budget(_level.long_wall_percent if runs_across else _level.wall_percent)
	# Picked once, or retries would favor the direction that is easier to fit.
	_runs_upright = _random.randi_range(0, 1) == 1
	var best: Dictionary[Vector2i, bool] = {}
	var best_arrangement := arrangement
	for attempt in MAX_ATTEMPTS:
		if attempt == MAX_ATTEMPTS * 2 / 3:
			# Small boards may have no space for the arrangement, and a row pattern
			# may not come close enough to the budget.
			arrangement = Arrangement.SCATTER
			_set_wall_budget(_level.wall_percent)
		_walls = {}
		_reserved = {}
		if not _build(arrangement):
			continue
		if _walls.size() > _most_walls or _walls.size() <= best.size():
			continue
		if not _has_two_ways_everywhere():
			continue
		best = _walls
		best_arrangement = arrangement
		if best.size() >= _fewest_walls:
			break

	var cells: Array[Vector2i] = best.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	return {
		"name": ARRANGEMENT_NAMES[best_arrangement],
		"cells": cells,
	}

func _set_wall_budget(percent: int) -> void:
	var target := _size.x * _size.y * percent / 100
	var tolerance := maxi(1, target / 12)
	_fewest_walls = target - tolerance
	_most_walls = target + tolerance

# Arrangements

func _build(arrangement: Arrangement) -> bool:
	match arrangement:
		Arrangement.ROWS:
			return _build_rows()
		Arrangement.GATES:
			return _build_gates()
		Arrangement.ROOMS:
			return _build_rooms()
		Arrangement.HALLS:
			return _build_halls()
		_:
			return _scatter(_random_symmetry())

## Fills the board with one or two kinds of shape, often mirrored.
func _scatter(symmetry: Symmetry) -> bool:
	var shapes: Array[Shape] = [_pick(_level.shapes), _pick(_level.shapes)]
	if _longest_piece() < MIN_ROOM_INSIDE + 1:
		shapes = [Shape.BAR]
	var length := _in_range(_level.lengths)
	# Layouts where every piece leans the same way read differently from mixed ones.
	var lean := _random.randi_range(0, Lean.size() - 1) as Lean
	for attempt in PLACEMENT_TRIES:
		if _walls.size() >= _fewest_walls:
			break
		var piece := _shape_cells(_pick(shapes), clampi(length + _random.randi_range(-1, 1), 2, _longest_piece()))
		_place(_turned(piece, lean), symmetry)
	return true

## Repeats one shape in even rows, sometimes shifting each row like bricks or stairs.
## The whole pattern has to meet the wall budget, so it never stops partway.
func _build_rows() -> bool:
	var length := mini(_random.randi_range(1, _level.lengths.y), _longest_piece())
	var piece := _turned(_shape_cells(_pick(_level.shapes), length), Lean.EITHER)
	var piece_size := _extent(piece)
	var pitch := piece_size + Vector2i(_gap + _random.randi_range(0, 4), _gap + _random.randi_range(0, 4))
	var usable := _size - Vector2i.ONE * _gap * 2
	var count := (usable + pitch - piece_size) / pitch
	if count.x < 1 or count.y < 1:
		return false
	var first := (_size - count * pitch + pitch - piece_size) / 2
	var shift := _random.randi_range(0, pitch.x - 1)
	for row in count.y:
		# One extra piece on each side fills the space a shifted row leaves.
		for column in range(-1, count.x + 1):
			var x := first.x + column * pitch.x + row * shift % pitch.x
			_place_at(piece, Vector2i(x, first.y + row * pitch.y), Symmetry.NONE)
	return true

## Runs long parallel walls across the board and cuts openings into them.
func _build_gates() -> bool:
	var length := _size.y if _runs_upright else _size.x
	var depth := _size.x if _runs_upright else _size.y
	# Upright walls are shorter on a wide board, so it takes more of them.
	var places := _line_places(depth, _random.randi_range(depth / 6, depth / 4))
	for place in places:
		for cell in _line_with_openings(_gap, length - 1 - _gap, _random.randi_range(1, 2)):
			_add(Vector2i(place, cell) if _runs_upright else Vector2i(cell, place))
	_clear_crumbs()
	return true

## Stands closed rooms on the board, then fills what is left with other walls.
func _build_rooms() -> bool:
	var symmetry := _random_symmetry()
	var placed := false
	if _random.randi_range(0, 2) == 0:
		# Start inside a larger room.
		var inside := SPAWN_CLEARANCE * 2 + 1
		var room_size := Vector2i(inside + 2 + _random.randi_range(0, 2), inside + 2)
		placed = _place_at(_room_cells(room_size), _spawn - room_size / 2, Symmetry.NONE)
	else:
		var room := _room_cells(Vector2i(_random.randi_range(5, 8), _random.randi_range(5, 6)))
		for attempt in PLACEMENT_TRIES:
			if _place(_turned(room, Lean.EITHER), symmetry):
				placed = true
				break
	return placed and _scatter(symmetry)

## Divides the whole board into rooms joined by doorways.
func _build_halls() -> bool:
	var size := _size if _runs_upright else Vector2i(_size.y, _size.x)
	var spawn := _spawn if _runs_upright else Vector2i(_spawn.y, _spawn.x)
	var cells: Array[Vector2i] = []
	var walls := _line_places(size.x, _random.randi_range(1, 2), spawn.x)
	walls.sort()
	var left := -1
	for wall: int in walls + ([size.x] as Array[int]):
		if wall < size.x:
			for y in _line_with_openings(0, size.y - 1, 3):
				cells.append(Vector2i(wall, y))
		var holds_spawn := spawn.x + SPAWN_CLEARANCE > left and spawn.x - SPAWN_CLEARANCE < wall
		var avoid := spawn.y if holds_spawn else -size.y
		for y in _line_places(size.y, _random.randi_range(1, 2), avoid):
			for x in _line_with_openings(left + 1, wall - 1, 2 if wall - left > 8 else 1):
				cells.append(Vector2i(x, y))
		left = wall
	for cell in cells:
		_add(cell if _runs_upright else Vector2i(cell.y, cell.x))
	_clear_crumbs()
	return _scatter(Symmetry.NONE)

## Picks places for parallel walls that leave room between them, and around `avoid`.
func _line_places(depth: int, count: int, avoid := -100) -> Array[int]:
	var places: Array[int] = []
	for attempt in count * 10:
		if places.size() == count:
			break
		var place := _random.randi_range(MIN_ROOM_INSIDE, depth - 1 - MIN_ROOM_INSIDE)
		var clear := absi(place - avoid) > SPAWN_CLEARANCE
		for other in places:
			clear = clear and absi(place - other) > MIN_ROOM_INSIDE
		if clear:
			places.append(place)
	return places

func _line_with_openings(first: int, last: int, openings: int) -> Array[int]:
	var open := {}
	for opening in openings:
		var width := _in_range(_level.openings)
		var start := _random.randi_range(first, maxi(first, last - width + 1))
		for offset in width:
			open[start + offset] = true
	var line: Array[int] = []
	for cell in range(first, last + 1):
		if not open.has(cell):
			line.append(cell)
	return line

# Shapes

func _shape_cells(shape: Shape, length: int) -> Array[Vector2i]:
	var arm := maxi(2, length - _random.randi_range(0, 2))
	var cells := _line(Vector2i.ZERO, Vector2i.RIGHT, length)
	match shape:
		Shape.ELBOW:
			cells.append_array(_line(Vector2i.ZERO, Vector2i.DOWN, arm))
		Shape.TEE:
			cells.append_array(_line(Vector2i(length / 2, 0), Vector2i.DOWN, arm))
		Shape.STEP:
			cells.append_array(_line(Vector2i(length - 1, 0), Vector2i.DOWN, 3))
			cells.append_array(_line(Vector2i(length - 1, 2), Vector2i.RIGHT, arm))
		Shape.CUP:
			var width := maxi(length, _gap + 2)
			cells = _line(Vector2i.ZERO, Vector2i.RIGHT, width)
			cells.append_array(_line(Vector2i.ZERO, Vector2i.DOWN, mini(arm, 4)))
			cells.append_array(_line(Vector2i(width - 1, 0), Vector2i.DOWN, mini(arm, 4)))
	return cells

## A closed ring with doorways in two sides, or three when it is large.
func _room_cells(room_size: Vector2i) -> Array[Vector2i]:
	var last := room_size - Vector2i.ONE
	var ring: Dictionary[Vector2i, bool] = {}
	for x in room_size.x:
		ring[Vector2i(x, 0)] = true
		ring[Vector2i(x, last.y)] = true
	for y in room_size.y:
		ring[Vector2i(0, y)] = true
		ring[Vector2i(last.x, y)] = true
	var side := _random.randi_range(0, 3)
	for doorway in _random.randi_range(2, 3 if room_size.x > 6 else 2):
		var along := last.x if side % 2 == 0 else last.y
		# Leave at least two blocks on each side, so corners keep their shape.
		var width := mini(_in_range(_level.openings), along - 3)
		var start := _random.randi_range(2, along - 1 - width)
		for offset in width:
			match side:
				0: ring.erase(Vector2i(start + offset, 0))
				1: ring.erase(Vector2i(last.x, start + offset))
				2: ring.erase(Vector2i(start + offset, last.y))
				3: ring.erase(Vector2i(0, start + offset))
		side = (side + _random.randi_range(1, 2)) % 4
	var cells: Array[Vector2i] = ring.keys()
	return cells

static func _line(from: Vector2i, step: Vector2i, length: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for index in length:
		cells.append(from + step * index)
	return cells

func _turned(cells: Array[Vector2i], lean: Lean) -> Array[Vector2i]:
	var upright := lean == Lean.UPRIGHT or (lean == Lean.EITHER and _random.randi_range(0, 1) == 1)
	var flip := Vector2i(_random.randi_range(0, 1), _random.randi_range(0, 1))
	var last := _extent(cells) - Vector2i.ONE
	var turned: Array[Vector2i] = []
	for cell in cells:
		var at := Vector2i(last.x - cell.x if flip.x else cell.x, last.y - cell.y if flip.y else cell.y)
		turned.append(Vector2i(at.y, at.x) if upright else at)
	return turned

static func _extent(cells: Array[Vector2i]) -> Vector2i:
	var extent := Vector2i.ZERO
	for cell in cells:
		extent = extent.max(cell + Vector2i.ONE)
	return extent

# Placement

func _place(piece: Array[Vector2i], symmetry: Symmetry) -> bool:
	var room := _size - _extent(piece)
	if room.x < 0 or room.y < 0:
		return false
	if _walls.size() + piece.size() * _flips(symmetry).size() > _most_walls:
		return false
	return _place_at(piece, Vector2i(_random.randi_range(0, room.x), _random.randi_range(0, room.y)), symmetry)

## Adds the piece and its mirror images, or nothing if one of them does not fit.
func _place_at(piece: Array[Vector2i], origin: Vector2i, symmetry: Symmetry) -> bool:
	var added: Dictionary[Vector2i, bool] = {}
	var beside_added: Dictionary[Vector2i, bool] = {}
	for image in _images(piece, origin, symmetry):
		# A piece on the middle line can be its own mirror image.
		if image.all(func(cell: Vector2i) -> bool: return added.has(cell)):
			continue
		for cell: Vector2i in image:
			if not _can_hold_wall(cell) or beside_added.has(cell):
				return false
		for cell: Vector2i in image:
			added[cell] = true
			_reserve_around(cell, beside_added)
	_walls.merge(added)
	_reserved.merge(beside_added)
	return true

## The axes to mirror for each copy of a piece, starting with the piece itself.
static func _flips(symmetry: Symmetry) -> Array[Vector2i]:
	match symmetry:
		Symmetry.LEFT_RIGHT:
			return [Vector2i(0, 0), Vector2i(1, 0)]
		Symmetry.TOP_BOTTOM:
			return [Vector2i(0, 0), Vector2i(0, 1)]
		Symmetry.HALF_TURN:
			return [Vector2i(0, 0), Vector2i(1, 1)]
		Symmetry.BOTH:
			return [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
		_:
			return [Vector2i(0, 0)]

func _images(piece: Array[Vector2i], origin: Vector2i, symmetry: Symmetry) -> Array[Array]:
	var images: Array[Array] = []
	for flip in _flips(symmetry):
		var image: Array[Vector2i] = []
		for cell in piece:
			var at := origin + cell
			image.append(Vector2i(_size.x - 1 - at.x if flip.x else at.x, _size.y - 1 - at.y if flip.y else at.y))
		images.append(image)
	return images

func _can_hold_wall(cell: Vector2i) -> bool:
	return (
		cell.x >= _gap and cell.y >= _gap
		and cell.x < _size.x - _gap and cell.y < _size.y - _gap
		and not _reserved.has(cell)
		and not _is_near_spawn(cell)
	)

func _is_near_spawn(cell: Vector2i) -> bool:
	return absi(cell.x - _spawn.x) + absi(cell.y - _spawn.y) <= SPAWN_CLEARANCE

func _add(cell: Vector2i) -> void:
	if not _is_near_spawn(cell):
		_walls[cell] = true
		_reserve_around(cell, _reserved)

## Two openings close together can leave a single block between them.
func _clear_crumbs() -> void:
	for cell: Vector2i in _walls.keys():
		if not SnakeState.CARDINAL_DIRECTIONS.any(func(step: Vector2i) -> bool: return _walls.has(cell + step)):
			_walls.erase(cell)

func _reserve_around(cell: Vector2i, reserved: Dictionary[Vector2i, bool]) -> void:
	for x in range(cell.x - _gap, cell.x + _gap + 1):
		for y in range(cell.y - _gap, cell.y + _gap + 1):
			reserved[Vector2i(x, y)] = true

# Checks

## Returns whether the free cells stay connected after closing any one of them.
## This is a depth-first search for cut cells (Tarjan's algorithm) without recursion.
func _has_two_ways_everywhere() -> bool:
	# A blocked border lets the search look at every neighbor without bounds checks.
	var stride := _size.y + 2
	var order := PackedInt32Array()
	order.resize((_size.x + 2) * stride)
	order.fill(-1)
	var free := 0
	for x in _size.x:
		for y in _size.y:
			if not _walls.has(Vector2i(x, y)):
				order[(x + 1) * stride + y + 1] = 0
				free += 1
	var earliest := order.duplicate()
	var next_neighbor := order.duplicate()
	var neighbors: Array[int] = [-stride, -1, 1, stride]
	var root := (_spawn.x + 1) * stride + _spawn.y + 1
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
			if order[next] == 0:
				seen += 1
				order[next] = seen
				earliest[next] = seen
				path.append(next)
				if cell == root:
					root_branches += 1
			elif order[next] > 0:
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

# Random choices

func _random_symmetry() -> Symmetry:
	return _random.randi_range(0, Symmetry.size() - 1) as Symmetry

func _pick(options: Array) -> Variant:
	return options[_random.randi_range(0, options.size() - 1)]

func _in_range(limits: Vector2i) -> int:
	return _random.randi_range(limits.x, limits.y)

func _longest_piece() -> int:
	return maxi(2, mini(_size.x, _size.y) / 2 - 1)
