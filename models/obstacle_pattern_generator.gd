class_name ObstaclePatternGenerator
extends RefCounted

## Builds the walls for one seed and difficulty.
##
## The seed picks an arrangement and the shapes in it. The difficulty decides how
## much of the board is wall, how close walls stand, and which shapes and
## arrangements are allowed. No two walls in a layout share an outline, so nothing
## looks stamped or mirrored. Every finished layout has two ways out of every free
## cell, so a snake that fits through an opening never has only that way back.
##
## The levels describe the 23 by 18 board. On other boards the amount and length of
## walls, the space between them, and the rooms and openings follow the size. An
## opening keeps its width, because the snake does too.
##
## Use whole numbers only. Rounding can differ between devices, and a seed has to
## build the same walls on all of them.

enum Shape { BAR, ELBOW, TEE, STEP, CUP }
enum Arrangement { SCATTER, RING, BAND, CLEARING, GATES, WINDING, ROOMS, HALLS }

const ARRANGEMENT_NAMES: Dictionary[Arrangement, String] = {
	Arrangement.SCATTER: "Scatter",
	Arrangement.RING: "Ring",
	Arrangement.BAND: "Band",
	Arrangement.CLEARING: "Clearing",
	Arrangement.GATES: "Gates",
	Arrangement.WINDING: "Winding",
	Arrangement.ROOMS: "Rooms",
	Arrangement.HALLS: "Halls",
}
## These start with walls that run across the board.
const LONG_WALLS: Array[Arrangement] = [Arrangement.GATES, Arrangement.WINDING, Arrangement.HALLS]
## These keep part of the board free of walls.
const SHAPED_AREAS: Array[Arrangement] = [Arrangement.RING, Arrangement.BAND, Arrangement.CLEARING]

## `wall_percent` is the share of the board that is wall. Walls that run right across
## or crowd into one area block more routes, so those layouts use `blocking_percent`.
## `gap` is the narrowest passage between two walls, or a wall and the edge.
## `area_percent` is the share of the board that a ring, band or clearing may use for
## walls. The rest stays open and gives the layout its overall shape.
## `lengths` lists size ranges for loose walls. A layout uses one, so some have many
## small walls and others a few large ones.
## `openings` is the width range for gates and doorways.
const LEVELS := {
	ObstacleDifficulty.Value.EASY: {
		"wall_percent": 5,
		"blocking_percent": 5,
		"gap": 3,
		"area_percent": 70,
		"lengths": [Vector2i(2, 7)],
		"openings": Vector2i(4, 5),
		"shapes": [Shape.BAR],
		"arrangements": [
			Arrangement.SCATTER, Arrangement.RING, Arrangement.BAND, Arrangement.CLEARING,
		],
	},
	ObstacleDifficulty.Value.NORMAL: {
		"wall_percent": 8,
		"blocking_percent": 8,
		"gap": 2,
		"area_percent": 70,
		"lengths": [Vector2i(2, 4), Vector2i(2, 7), Vector2i(4, 8)],
		"openings": Vector2i(3, 4),
		"shapes": [Shape.BAR, Shape.ELBOW],
		"arrangements": [
			Arrangement.SCATTER, Arrangement.RING, Arrangement.BAND, Arrangement.CLEARING,
			Arrangement.GATES,
		],
	},
	ObstacleDifficulty.Value.HARD: {
		"wall_percent": 11,
		"blocking_percent": 10,
		"gap": 2,
		"area_percent": 75,
		"lengths": [Vector2i(2, 4), Vector2i(2, 8), Vector2i(5, 8)],
		"openings": Vector2i(2, 4),
		"shapes": [Shape.BAR, Shape.ELBOW, Shape.TEE, Shape.STEP, Shape.CUP],
		"arrangements": [
			Arrangement.SCATTER, Arrangement.RING, Arrangement.BAND, Arrangement.CLEARING,
			Arrangement.GATES, Arrangement.WINDING,
		],
	},
	ObstacleDifficulty.Value.EXPERT: {
		"wall_percent": 16,
		"blocking_percent": 11,
		"gap": 1,
		"lengths": [Vector2i(2, 4), Vector2i(2, 7)],
		"openings": Vector2i(2, 2),
		"shapes": [Shape.BAR, Shape.ELBOW, Shape.TEE, Shape.STEP, Shape.CUP],
		"arrangements": [Arrangement.ROOMS, Arrangement.HALLS],
	},
}

const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(2, 1), Vector2i(1, 1), Vector2i(1, 2),
	Vector2i(0, 1), Vector2i(-1, 2), Vector2i(-1, 1), Vector2i(-2, 1),
	Vector2i(-1, 0), Vector2i(-2, -1), Vector2i(-1, -1), Vector2i(-1, -2),
	Vector2i(0, -1), Vector2i(1, -2), Vector2i(1, -1), Vector2i(2, -1),
]
const MAX_WALL_PERCENT := 18
## The free cells around the start.
const SPAWN_CLEARANCE := 3
const MIN_ROOM_INSIDE := 3
const MAX_ATTEMPTS := 36
const PLACEMENT_TRIES := 60
const SPOT_TRIES := 16
const NOWHERE := Vector2i(-1, -1)
## A board this large holds about as many walls as there are different shapes, so
## larger ones may use each outline again.
const CELLS_PER_COPY := 1200
## The board the levels were tuned on.
const TUNED_SIDE := 18
const TUNED_AREA := 23 * 18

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
## How many walls have each outline.
var _outlines: Dictionary[String, int] = {}
var _arrangement: Arrangement
var _lengths: Vector2i
## Where a band runs, or the open corner or side of a clearing.
var _direction: Vector2i
## Cells that loose walls leave open to give the layout its shape.
var _open_area: Dictionary[Vector2i, bool] = {}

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
	_gap = clampi((mini(board_size.x, board_size.y) - 4) / 4, 1, _by_side(_level.gap))

func _generate() -> Dictionary:
	_arrangement = _pick(_level.arrangements)
	_set_wall_budget(
		_level.blocking_percent if _arrangement in LONG_WALLS + SHAPED_AREAS else _level.wall_percent
	)
	# Picked once, or retries would favor the direction that is easier to fit.
	_runs_upright = _random.randi_range(0, 1) == 1
	_direction = _pick(DIRECTIONS)
	var lengths: Vector2i = _pick(_level.lengths)
	_lengths = Vector2i(maxi(2, _by_side(lengths.x)), maxi(4, _by_side(lengths.y)))
	_open_area = _find_open_area()
	var best: Dictionary[Vector2i, bool] = {}
	var best_arrangement := _arrangement
	for attempt in MAX_ATTEMPTS:
		if attempt == MAX_ATTEMPTS * 2 / 3:
			# Some seeds and small boards have no space for the arrangement. The first
			# one in each level fits almost anywhere.
			_arrangement = _level.arrangements[0]
			_open_area = _find_open_area()
			_set_wall_budget(_level.wall_percent)
		_walls = {}
		_reserved = _open_area.duplicate()
		_outlines = {}
		if not _build():
			continue
		if _walls.size() > _most_walls or _walls.size() <= best.size():
			continue
		if not _has_two_ways_everywhere():
			continue
		best = _walls
		best_arrangement = _arrangement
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
	# Walls are lines, so they grow with the side of the board and not its area. The
	# same share of a larger board would put more walls in the way of each meal.
	var area := _size.x * _size.y
	var target := mini(
		area * percent * TUNED_SIDE / (100 * mini(_size.x, _size.y)),
		area * MAX_WALL_PERCENT / 100
	)
	var tolerance := maxi(1, target / 12)
	_fewest_walls = target - tolerance
	_most_walls = target + tolerance

# Arrangements

func _build() -> bool:
	match _arrangement:
		Arrangement.GATES:
			_build_gates()
		Arrangement.WINDING:
			_build_winding()
		Arrangement.ROOMS:
			_build_rooms()
		Arrangement.HALLS:
			_build_halls()
	if _arrangement in LONG_WALLS:
		_clear_crumbs()
		if not _claim_outlines(_walls):
			return false
	_fill()
	return true

## Adds loose walls until the board holds enough.
func _fill() -> void:
	var bar_upright := _random.randi_range(0, 1) == 1
	for attempt in PLACEMENT_TRIES * _by_area(1):
		if _walls.size() >= _fewest_walls:
			break
		var length := mini(_in_range(_lengths), _longest_piece())
		var shape: Shape = _pick(_level.shapes) if length > 2 else Shape.BAR
		var piece := _turned(_shape_cells(shape, length))
		if shape != Shape.BAR:
			_place(piece)
			continue
		# Alternate straight walls, because stacks of parallel ones look repeated.
		if (_extent(piece).y > 1) != bar_upright:
			piece = _transformed(piece, 4)
		if _place(piece):
			bar_upright = not bar_upright

## Runs long walls across the board and cuts openings into them.
func _build_gates() -> void:
	var length := _size.y if _runs_upright else _size.x
	var depth := _size.x if _runs_upright else _size.y
	# Upright walls are shorter on a wide board, so it takes more of them.
	for place in _line_places(depth, _random.randi_range(depth / 11, depth / 8)):
		var first := _gap + _random.randi_range(0, length / 8)
		var last := length - 1 - _gap - _random.randi_range(0, length / 8)
		for cell in _line_with_openings(first, last, _random.randi_range(1, _by_side(2))):
			_add(Vector2i(place, cell) if _runs_upright else Vector2i(cell, place))

## Bends one long wall back and forth across the board and cuts openings into it.
func _build_winding() -> void:
	var length := _size.y if _runs_upright else _size.x
	var depth := _size.x if _runs_upright else _size.y
	var path: Array[Vector2i] = []
	var at := Vector2i(_gap, _random.randi_range(_gap, depth - 1 - _gap))
	while at.x < length - _gap:
		var run := mini(_random.randi_range(_gap + 2, _gap + _by_side(5)), length - _gap - at.x)
		path.append_array(_line(at, Vector2i.RIGHT, run))
		at.x += run - 1
		if at.x >= length - 1 - _gap:
			break
		var turn := _random.randi_range(_gap, depth - 1 - _gap)
		if absi(turn - at.y) <= _gap:
			turn = at.y + (_gap + 1 if at.y < depth / 2 else -_gap - 1)
		var step := Vector2i(0, signi(turn - at.y))
		path.append_array(_line(at + step, step, absi(turn - at.y)))
		at = Vector2i(at.x + 1, turn)
	for index in _line_with_openings(0, path.size() - 1, _by_side(2)):
		_add(Vector2i(path[index].y, path[index].x) if _runs_upright else path[index])

## Stands closed rooms of different sizes on the board.
func _build_rooms() -> void:
	var rooms := 0
	var inside := SPAWN_CLEARANCE * 2 + 1
	if _random.randi_range(0, 2) == 0 and mini(_size.x, _size.y) >= inside * 2:
		# Start inside a larger room.
		var room_size := Vector2i(inside + 2 + _random.randi_range(0, 2), inside + 2)
		var room := _room_cells(room_size)
		var origin := _spawn - room_size / 2
		if _fits(room, origin) and _claim_outlines(room):
			_place_at(room, origin)
			rooms += 1
	var wanted := _random.randi_range(_by_area(1), maxi(2, _by_area(2)))
	for attempt in PLACEMENT_TRIES:
		if rooms >= wanted:
			break
		var room := _room_cells(Vector2i(
			_random.randi_range(5, _by_side(9)), _random.randi_range(5, _by_side(7))
		))
		if _place(_turned(room)):
			rooms += 1

## Divides the whole board into rooms joined by doorways.
func _build_halls() -> void:
	var size := _size if _runs_upright else Vector2i(_size.y, _size.x)
	var spawn := _spawn if _runs_upright else Vector2i(_spawn.y, _spawn.x)
	var cells: Array[Vector2i] = []
	var walls := _line_places(size.x, _random.randi_range(1, 2), spawn.x)
	walls.sort()
	var left := -1
	for wall: int in walls + ([size.x] as Array[int]):
		if wall < size.x:
			for y in _line_with_openings(0, size.y - 1, _by_side(3)):
				cells.append(Vector2i(wall, y))
		var holds_spawn := spawn.x + SPAWN_CLEARANCE > left and spawn.x - SPAWN_CLEARANCE < wall
		var avoid := spawn.y if holds_spawn else -size.y
		for y in _line_places(size.y, _random.randi_range(1, 2), avoid):
			for x in _line_with_openings(left + 1, wall - 1, 2 if wall - left > 8 else 1):
				cells.append(Vector2i(x, y))
		left = wall
	for cell in cells:
		_add(cell if _runs_upright else Vector2i(cell.y, cell.x))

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
	var arm := _random.randi_range(2, maxi(2, length))
	var cells := _line(Vector2i.ZERO, Vector2i.RIGHT, length)
	match shape:
		Shape.ELBOW:
			cells.append_array(_line(Vector2i.DOWN, Vector2i.DOWN, arm - 1))
		Shape.TEE:
			var stem := _random.randi_range(1, maxi(1, length - 2))
			cells.append_array(_line(Vector2i(stem, 1), Vector2i.DOWN, arm - 1))
		Shape.STEP:
			var drop := _random.randi_range(2, _by_side(4))
			cells.append_array(_line(Vector2i(length - 1, 1), Vector2i.DOWN, drop))
			cells.append_array(_line(Vector2i(length, drop), Vector2i.RIGHT, arm - 1))
		Shape.CUP:
			var width := maxi(length, _gap + 2)
			cells = _line(Vector2i.ZERO, Vector2i.RIGHT, width)
			cells.append_array(_line(Vector2i.DOWN, Vector2i.DOWN, mini(arm, _by_side(4)) - 1))
			cells.append_array(_line(Vector2i(width - 1, 1), Vector2i.DOWN, _random.randi_range(1, _by_side(4))))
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

func _turned(cells: Array[Vector2i]) -> Array[Vector2i]:
	return _transformed(cells, _random.randi_range(0, 7))

## Applies one of the eight ways to turn and mirror cells, keeping them at the origin.
static func _transformed(cells: Array[Vector2i], way: int) -> Array[Vector2i]:
	var last := _extent(cells) - Vector2i.ONE
	var transformed: Array[Vector2i] = []
	for cell in cells:
		var at := Vector2i(last.x - cell.x if way & 1 else cell.x, last.y - cell.y if way & 2 else cell.y)
		transformed.append(Vector2i(at.y, at.x) if way & 4 else at)
	return transformed

static func _extent(cells: Array[Vector2i]) -> Vector2i:
	var extent := Vector2i.ZERO
	for cell in cells:
		extent = extent.max(cell + Vector2i.ONE)
	return extent

# Placement

## Adds the piece somewhere at random. Returns false when it does not fit or the
## layout already has a wall like it.
func _place(piece: Array[Vector2i]) -> bool:
	var room := _size - _extent(piece)
	if room.x < 0 or room.y < 0 or _walls.size() + piece.size() > _most_walls:
		return false
	for attempt in SPOT_TRIES:
		var origin := Vector2i(_random.randi_range(0, room.x), _random.randi_range(0, room.y))
		if _fits(piece, origin):
			if not _claim_outlines(piece):
				return false
			_place_at(piece, origin)
			return true
	return false

## Finds the cells farthest from the ring or band, or nearest the open side.
func _find_open_area() -> Dictionary[Vector2i, bool]:
	var open: Dictionary[Vector2i, bool] = {}
	if _arrangement not in SHAPED_AREAS:
		return open
	var distances: Dictionary[Vector2i, int] = {}
	for x in range(_gap, _size.x - _gap):
		for y in range(_gap, _size.y - _gap):
			distances[Vector2i(x, y)] = _distance_from_arrangement(Vector2i(x, y))
	# A tiny board can be all edge, with nowhere to put a wall.
	if distances.is_empty():
		return open
	var sorted := distances.values()
	sorted.sort()
	var reach: int = sorted[(sorted.size() - 1) * _level.area_percent / 100]
	for cell in distances:
		if distances[cell] > reach:
			open[cell] = true
	return open

func _distance_from_arrangement(cell: Vector2i) -> int:
	# Measured from the middle of the board in half cells.
	var at := cell * 2 + Vector2i.ONE - _size
	match _arrangement:
		Arrangement.RING:
			# An ellipse with its line about two thirds of the way to the edges.
			var out := at.x * at.x * _size.y * _size.y + at.y * at.y * _size.x * _size.x
			return absi(out - _size.x * _size.x * _size.y * _size.y * 4 / 9)
		Arrangement.BAND:
			return absi(at.x * _direction.y - at.y * _direction.x)
		Arrangement.CLEARING:
			return at.x * _direction.x + at.y * _direction.y
		_:
			return 0

func _fits(piece: Array[Vector2i], origin: Vector2i) -> bool:
	for cell in piece:
		if not _can_hold_wall(origin + cell):
			return false
	return true

func _place_at(piece: Array[Vector2i], origin: Vector2i) -> void:
	for cell in piece:
		_walls[origin + cell] = true
		_reserve_around(origin + cell, _reserved)

## Records the outline of every separate wall in the cells. Returns false and records
## nothing when the layout already has as many walls like one of them as it may.
func _claim_outlines(cells: Variant) -> bool:
	var claimed := _outlines.duplicate()
	var allowed := 1 + _size.x * _size.y / CELLS_PER_COPY
	for wall in _separate_walls(cells):
		var outline := _outline(wall)
		claimed[outline] = claimed.get(outline, 0) + 1
		if claimed[outline] > allowed:
			return false
	_outlines = claimed
	return true

static func _separate_walls(cells: Variant) -> Array[Array]:
	var left: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		left[cell] = true
	var walls: Array[Array] = []
	for cell: Vector2i in cells:
		if not left.erase(cell):
			continue
		var wall: Array[Vector2i] = [cell]
		var next := 0
		while next < wall.size():
			for step in SnakeState.CARDINAL_DIRECTIONS:
				if left.erase(wall[next] + step):
					wall.append(wall[next] + step)
			next += 1
		walls.append(wall)
	return walls

## Names a shape so that turning, mirroring or moving it gives the same name.
static func _outline(wall: Array[Vector2i]) -> String:
	var origin := wall[0]
	for cell in wall:
		origin = origin.min(cell)
	var at_origin: Array[Vector2i] = []
	for cell in wall:
		at_origin.append(cell - origin)
	var outline := ""
	for way in 8:
		var cells := _transformed(at_origin, way)
		cells.sort()
		var candidate := str(cells)
		if outline.is_empty() or candidate < outline:
			outline = candidate
	return outline

func _can_hold_wall(cell: Vector2i) -> bool:
	return (
		cell.x >= _gap and cell.y >= _gap
		and cell.x < _size.x - _gap and cell.y < _size.y - _gap
		and not _reserved.has(cell)
		and not _is_near_spawn(cell)
	)

func _is_near_spawn(cell: Vector2i) -> bool:
	var away := (cell - _spawn).abs()
	# On a smaller board walls may come one cell closer, but not straight ahead.
	# Otherwise no room would fit beside the start.
	var straight_ahead := away.x == 0 or away.y == 0
	var is_smaller := mini(_size.x, _size.y) < TUNED_SIDE
	return away.x + away.y <= SPAWN_CLEARANCE - int(is_smaller and not straight_ahead)

func _add(cell: Vector2i) -> void:
	if Rect2i(Vector2i.ZERO, _size).has_point(cell) and not _is_near_spawn(cell):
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

func _pick(options: Array) -> Variant:
	return options[_random.randi_range(0, options.size() - 1)]

func _in_range(limits: Vector2i) -> int:
	return _random.randi_range(limits.x, limits.y)

## Scales a length, or a number of things along one wall, to this board.
func _by_side(tuned: int) -> int:
	return maxi(1, (tuned * mini(_size.x, _size.y) + TUNED_SIDE / 2) / TUNED_SIDE)

## Scales a number of things spread over the whole board.
func _by_area(tuned: int) -> int:
	return maxi(1, (tuned * _size.x * _size.y + TUNED_AREA / 2) / TUNED_AREA)

func _longest_piece() -> int:
	return maxi(2, mini(_size.x, _size.y) / 2 - 1)
