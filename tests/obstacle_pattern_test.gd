extends SceneTree

const SEEDS := 60
const TINY_BOARDS: Array[Vector2i] = [
	Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 9), Vector2i(10, 2),
	Vector2i(4, 4), Vector2i(5, 9), Vector2i(8, 8), Vector2i(12, 10), Vector2i(12, 30),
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
		_walls_make_no_unwanted_shapes()
		_only_expert_builds_rooms()
		_gentle_levels_have_no_narrow_passages()
		_expert_fills_the_board()
	# The free cells between Easy walls grow with the world.
	for spacing: Array in [[WorldSize.Value.SMALL, 2], [WorldSize.Value.NORMAL, 3], [WorldSize.Value.LARGE, 4]]:
		board = rules.for_world(spacing[0]).board_size_cells()
		_easy_walls_are_straight_and_far_apart(spacing[1])
	_walls_grow_with_the_side_of_the_world(rules)
	_small_boards_stay_playable()
	_narrow_boards_keep_their_walls()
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
		WorldSize.Value.SMALL: ["4d04032b6694a82c", "bb3b4aad305c9034", "588da1a6928bac1a", "7e57aefa3df3bfa1"],
		WorldSize.Value.NORMAL: ["a61e1c5ef5463132", "98dd114e191dc4fa", "fe24668e1541e167", "9656ac0b28c02a7c"],
		WorldSize.Value.LARGE: ["423e5a661223a260", "1b8597444be74a9c", "df448b722eab7bb5", "540bc1f3c844ccae"],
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
				TestRoutes.cells_that_cut(board, walls, board / 2), [] as Array[Vector2i],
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
				if _layout(world_seed, difficulty).name == "Halls" and _is_straight(wall):
					# Doorways cut the long walls between halls into straight pieces.
					continue
				var shape := _distances_between(wall)
				check.expect_false(
					seen.has(shape), "%s seed %d repeats no wall" % [_name(difficulty), world_seed]
				)
				seen[shape] = true

func _walls_make_no_unwanted_shapes() -> void:
	for difficulty in ObstacleDifficulty.ALL:
		for world_seed in seeds:
			var walls := _as_set(_walls(world_seed, difficulty))
			check.expect_false(
				WallShapes.has_unwanted(walls), "%s seed %d has only plain shapes" % [_name(difficulty), world_seed]
			)
			var bends := {}
			for wall: Array[Vector2i] in ObstaclePatternGenerator._separate_walls(walls):
				var bend := WallShapes.zigzag_bend(wall)
				check.expect_false(
					bend != 0 and bends.has(bend), "%s seed %d has no matching zigzags" % [_name(difficulty), world_seed]
				)
				bends[bend] = true

func _is_straight(wall: Array[Vector2i]) -> bool:
	return (
		wall.all(func(cell: Vector2i) -> bool: return cell.x == wall[0].x)
		or wall.all(func(cell: Vector2i) -> bool: return cell.y == wall[0].y)
	)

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

## A snake cannot turn around in a passage one cell wide.
func _gentle_levels_have_no_narrow_passages() -> void:
	for difficulty in [ObstacleDifficulty.Value.EASY, ObstacleDifficulty.Value.NORMAL]:
		for world_seed in seeds:
			var walls := _as_set(_walls(world_seed, difficulty))
			for x in board.x:
				for y in board.y:
					var cell := Vector2i(x, y)
					if walls.has(cell):
						continue
					for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
						if _is_shut(cell - step, walls) and _is_shut(cell + step, walls):
							check.expect_true(false, "%s seed %d has space to turn at %s" % [_name(difficulty), world_seed, cell])

func _is_shut(cell: Vector2i, walls: Dictionary[Vector2i, bool]) -> bool:
	return walls.has(cell) or not Rect2i(Vector2i.ZERO, board).has_point(cell)

## Some halls used to leave most of a Large world empty.
func _expert_fills_the_board() -> void:
	for world_seed in seeds:
		var walls := _as_set(_walls(world_seed, ObstacleDifficulty.Value.EXPERT))
		var square_ending_at: Dictionary[Vector2i, int] = {}
		var largest := 0
		for x in board.x:
			for y in board.y:
				var cell := Vector2i(x, y)
				if walls.has(cell):
					continue
				square_ending_at[cell] = 1 + mini(
					square_ending_at.get(cell + Vector2i(-1, -1), 0),
					mini(square_ending_at.get(cell + Vector2i.LEFT, 0), square_ending_at.get(cell + Vector2i.UP, 0))
				)
				largest = maxi(largest, square_ending_at[cell])
		check.expect_true(
			largest * 4 <= board.y * 3, "Expert seed %d leaves no empty square of %d cells" % [world_seed, largest]
		)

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
				if mini(size.x, size.y) >= 8:
					check.expect_false(walls.is_empty(), "seed %d builds walls on a %s board" % [world_seed, size])
				check.expect_false(WallShapes.has_unwanted(walls), "a %s board has only plain shapes" % size)

## Refusing whole layouts for one unwanted shape would leave a quarter less wall here.
func _narrow_boards_keep_their_walls() -> void:
	board = Vector2i(12, 30)
	var total := 0
	for world_seed in TINY_BOARD_SEEDS:
		total += _walls(world_seed, ObstacleDifficulty.Value.EXPERT).size()
	check.expect_true(total >= 53 * TINY_BOARD_SEEDS, "Expert has %d walls on a narrow board" % (total / TINY_BOARD_SEEDS))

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
