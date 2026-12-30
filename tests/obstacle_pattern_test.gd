extends SceneTree

const SEEDS := 60
const TINY_BOARDS: Array[Vector2i] = [
	Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 9), Vector2i(10, 2),
	Vector2i(4, 4), Vector2i(5, 9), Vector2i(8, 8), Vector2i(12, 10),
]
## Enough seeds to try every arrangement.
const TINY_BOARD_SEEDS := 20

## The board under test, one world size at a time.
var board: Vector2i
var seeds := SEEDS
## Several checks look at the same layouts.
var layouts_built := {}
var check := TestAssertions.new()

func _initialize() -> void:
	var rules := GameRules.new()
	_build_layouts(rules)
	_shared_seeds_keep_their_walls(rules)
	for world_size in WorldSize.ALL:
		board = rules.for_world(world_size).board_size_cells()
		seeds = _seed_count(world_size)
		_layouts_are_repeatable()
		_every_layout_leaves_two_ways_out(2 if world_size == WorldSize.Value.LARGE else 6)
		_difficulty_controls_the_amount_of_wall()
		_no_two_walls_look_alike()
		_only_expert_builds_rooms()
	# The free cells between Easy walls grow with the world.
	for spacing: Array in [[WorldSize.Value.SMALL, 2], [WorldSize.Value.NORMAL, 3], [WorldSize.Value.LARGE, 4]]:
		board = rules.for_world(spacing[0]).board_size_cells()
		_easy_walls_are_straight_and_far_apart(spacing[1])
	_walls_grow_with_the_side_of_the_world(rules)
	_small_boards_stay_playable()
	check.finish(self, "Obstacle pattern test")

func _layouts_are_repeatable() -> void:
	for difficulty in ObstacleDifficulty.ALL:
		var layouts := {}
		for world_seed in seeds:
			var walls := _walls(world_seed, difficulty)
			layouts[walls] = true
			if world_seed < 5:
				check.expect_equal(walls, _build(board, world_seed, difficulty).cells, "a seed repeats its walls")
		check.expect_true(
			layouts.size() > seeds * 9 / 10,
			"%s seeds build different layouts: %d of %d" % [_name(difficulty), layouts.size(), seeds]
		)
	check.expect_true(
		_walls(48213, ObstacleDifficulty.Value.NORMAL) != _walls(48213, ObstacleDifficulty.Value.HARD),
		"one seed builds different walls on each difficulty"
	)

## Players share seeds between devices and versions. A change here means the same
## seed now builds other walls, so mention it in the release notes.
func _shared_seeds_keep_their_walls(rules: GameRules) -> void:
	var expected := {
		WorldSize.Value.SMALL: ["36d1ca59a32d971d", "ae2d1ef23a8be5c8", "2587fb4def923b99", "097a9cc28697787c"],
		WorldSize.Value.NORMAL: ["27baa1775fa06069", "27dfc737f0aa9822", "929017556acd7691", "5eff176973958ddc"],
		WorldSize.Value.LARGE: ["4a6465174d6af02b", "03c2c25af8836321", "79645d6910f8c53a", "84d23da64869abfd"],
	}
	for world_size: WorldSize.Value in expected:
		board = rules.for_world(world_size).board_size_cells()
		for difficulty in ObstacleDifficulty.ALL:
			var fingerprint := ""
			for world_seed in [1, 48213, 999_999_999]:
				fingerprint += str(_walls(world_seed, difficulty))
			check.expect_equal(
				fingerprint.sha256_text().left(16), expected[world_size][difficulty],
				"%s seeds keep the walls players shared" % _name(difficulty)
			)

func _every_layout_leaves_two_ways_out(seed_count: int) -> void:
	for difficulty in ObstacleDifficulty.ALL:
		for world_seed in seed_count:
			var walls := _as_set(_walls(world_seed, difficulty))
			check.expect_equal(
				_cells_that_cut_the_board(walls), [] as Array[Vector2i],
				"closing any one cell keeps %s seed %d connected" % [_name(difficulty), world_seed]
			)

func _difficulty_controls_the_amount_of_wall() -> void:
	var medians: Array[int] = []
	for difficulty in ObstacleDifficulty.ALL:
		var counts: Array[int] = []
		for world_seed in seeds:
			var walls := _walls(world_seed, difficulty)
			counts.append(walls.size())
			for wall in walls:
				var away := (wall - board / 2).abs()
				var straight_ahead := away.x == 0 or away.y == 0
				if away.x + away.y <= (3 if straight_ahead or board.y >= 18 else 2):
					check.expect_true(false, "%s seed %d keeps the start clear" % [_name(difficulty), world_seed])
		counts.sort()
		medians.append(counts[seeds / 2])
		check.expect_true(
			counts[-1] <= counts[0] * 1.75,
			"%s layouts hold similar amounts of wall: %d to %d" % [_name(difficulty), counts[0], counts[-1]]
		)
	for index in range(1, medians.size()):
		check.expect_true(medians[index] > medians[index - 1], "harder layouts hold more wall: %s" % [medians])

func _no_two_walls_look_alike() -> void:
	for difficulty in ObstacleDifficulty.ALL:
		for world_seed in seeds:
			var left := _as_set(_walls(world_seed, difficulty))
			var seen := {}
			while not left.is_empty():
				var wall: Array[Vector2i] = [left.keys()[0]]
				left.erase(wall[0])
				for cell in wall:
					for step in SnakeState.CARDINAL_DIRECTIONS:
						if left.erase(cell + step):
							wall.append(cell + step)
				var shape := _distances_between(wall)
				check.expect_false(
					seen.has(shape), "%s seed %d repeats no wall" % [_name(difficulty), world_seed]
				)
				seen[shape] = true

## Turning or mirroring a wall keeps the distances between its cells.
func _distances_between(wall: Array[Vector2i]) -> Array[int]:
	var distances: Array[int] = []
	for first in wall:
		for second in wall:
			distances.append(first.distance_squared_to(second))
	distances.sort()
	return distances

func _easy_walls_are_straight_and_far_apart(free_cells: int) -> void:
	for world_seed in seeds:
		var walls := _as_set(_walls(world_seed, ObstacleDifficulty.Value.EASY))
		for wall: Vector2i in walls:
			var across := walls.has(wall + Vector2i.LEFT) or walls.has(wall + Vector2i.RIGHT)
			var along := walls.has(wall + Vector2i.UP) or walls.has(wall + Vector2i.DOWN)
			check.expect_false(across and along, "Easy seed %d has no corners" % world_seed)
			for x in range(-free_cells, free_cells + 1):
				for y in range(-free_cells, free_cells + 1):
					var other := wall + Vector2i(x, y)
					var same_bar := (x == 0 and along) or (y == 0 and across)
					if other != wall and not same_bar and walls.has(other):
						check.expect_true(false, "Easy seed %d leaves %d free cells between walls" % [world_seed, free_cells])

func _only_expert_builds_rooms() -> void:
	for difficulty in ObstacleDifficulty.ALL:
		var closed_in := 0
		for world_seed in seeds:
			var layout := _layout(world_seed, difficulty)
			if layout.name in ["Rooms", "Halls"]:
				closed_in += 1
			if layout.name == "Rooms":
				check.expect_true(
					_holds_a_room(_as_set(layout.cells)), "seed %d holds a room on a %s board" % [world_seed, board]
				)
		if difficulty == ObstacleDifficulty.Value.EXPERT:
			check.expect_true(closed_in > seeds / 2, "Expert builds rooms and halls")
		else:
			check.expect_equal(closed_in, 0, "%s builds no rooms" % _name(difficulty))

## Looks for four corners whose sides are mostly wall. The rest is doorways.
func _holds_a_room(walls: Dictionary[Vector2i, bool]) -> bool:
	for corner: Vector2i in walls:
		for width in range(5, 14):
			if not walls.has(corner + Vector2i(width - 1, 0)):
				continue
			for height in range(5, 14):
				var last := Vector2i(width - 1, height - 1)
				if not walls.has(corner + Vector2i(0, last.y)) or not walls.has(corner + last):
					continue
				var sides := 0
				for x in width:
					sides += int(walls.has(corner + Vector2i(x, 0))) + int(walls.has(corner + Vector2i(x, last.y)))
				for y in range(1, last.y):
					sides += int(walls.has(corner + Vector2i(0, y))) + int(walls.has(corner + Vector2i(last.x, y)))
				if sides * 10 >= (width + height - 2) * 2 * 7:
					return true
	return false

## Walls are lines, so a world with twice the side needs twice the wall to play
## alike. Following the area instead would bury a Large world.
func _walls_grow_with_the_side_of_the_world(rules: GameRules) -> void:
	for difficulty in ObstacleDifficulty.ALL:
		var walls_per_side: Array[float] = []
		for world_size in WorldSize.ALL:
			board = rules.for_world(world_size).board_size_cells()
			var total := 0
			for world_seed in SEEDS / 2:
				total += _walls(world_seed, difficulty).size()
			walls_per_side.append(float(total) / (SEEDS / 2) / board.y)
		check.expect_true(
			walls_per_side.max() <= walls_per_side.min() * 1.5,
			"%s holds a similar amount of wall for each side length: %s" % [_name(difficulty), walls_per_side]
		)

func _small_boards_stay_playable() -> void:
	for size in TINY_BOARDS:
		board = size
		for difficulty in ObstacleDifficulty.ALL:
			for world_seed in TINY_BOARD_SEEDS:
				var layout := _layout(world_seed, difficulty)
				var walls := _as_set(layout.cells)
				check.expect_false(walls.has(size / 2), "the start stays free on a %s board" % size)
				check.expect_true(
					layout.cells.all(Rect2i(Vector2i.ZERO, size).has_point),
					"walls stay on a %s board" % size
				)
				check.expect_true(walls.size() * 3 < size.x * size.y, "a %s board keeps room to play" % size)

func _walls(world_seed: int, difficulty: ObstacleDifficulty.Value) -> Array[Vector2i]:
	return _layout(world_seed, difficulty).cells

func _layout(world_seed: int, difficulty: ObstacleDifficulty.Value) -> Dictionary:
	var key := [board, world_seed, difficulty]
	if not layouts_built.has(key):
		layouts_built[key] = _build(board, world_seed, difficulty)
	return layouts_built[key]

func _build(size: Vector2i, world_seed: int, difficulty: ObstacleDifficulty.Value) -> Dictionary:
	return ObstaclePatternGenerator.generate(size, size / 2, world_seed, difficulty)

## Building takes most of this suite's time, so it uses every core.
## Without high priority the pool would keep it on about a third of them.
func _build_layouts(rules: GameRules) -> void:
	var keys: Array[Array] = []
	for difficulty in ObstacleDifficulty.ALL:
		for world_size in WorldSize.ALL:
			for world_seed in _seed_count(world_size):
				keys.append([rules.for_world(world_size).board_size_cells(), world_seed, difficulty])
		for size in TINY_BOARDS:
			for world_seed in TINY_BOARD_SEEDS:
				keys.append([size, world_seed, difficulty])
	var built: Array[Dictionary] = []
	built.resize(keys.size())
	var task := WorkerThreadPool.add_group_task(
		func(index: int) -> void: built[index] = _build.callv(keys[index]),
		keys.size(), -1, true
	)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for index in keys.size():
		layouts_built[keys[index]] = built[index]

func _seed_count(world_size: WorldSize.Value) -> int:
	return SEEDS if world_size == WorldSize.Value.NORMAL else SEEDS / 2

func _name(difficulty: ObstacleDifficulty.Value) -> String:
	return ObstacleDifficulty.display_name(difficulty)

func _as_set(cells: Array[Vector2i]) -> Dictionary[Vector2i, bool]:
	var walls: Dictionary[Vector2i, bool] = {}
	for cell in cells:
		walls[cell] = true
	return walls

## Closes each cell in turn and floods the rest, unlike the generator's own search.
func _cells_that_cut_the_board(walls: Dictionary[Vector2i, bool]) -> Array[Vector2i]:
	var cuts: Array[Vector2i] = []
	var free_count := board.x * board.y - walls.size()
	for x in board.x:
		for y in board.y:
			var closed := Vector2i(x, y)
			# A cell with nothing beside it cannot be a chokepoint.
			if walls.has(closed) or not _touches_a_wall_or_edge(closed, walls):
				continue
			var seen := walls.duplicate()
			seen[closed] = true
			seen[board / 2] = true
			var pending: Array[Vector2i] = [board / 2]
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

func _touches_a_wall_or_edge(cell: Vector2i, walls: Dictionary[Vector2i, bool]) -> bool:
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			var beside := Vector2i(x, y)
			if walls.has(beside) or not Rect2i(Vector2i.ZERO, board).has_point(beside):
				return true
	return false
