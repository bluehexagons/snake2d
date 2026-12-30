extends SceneTree

const BOARD := Vector2i(23, 18)
const SPAWN := Vector2i(11, 9)
const SEEDS := 60

var check := TestAssertions.new()

func _initialize() -> void:
	_layouts_are_repeatable()
	_shared_seeds_keep_their_walls()
	_every_layout_leaves_two_ways_out()
	_difficulty_controls_the_amount_of_wall()
	_no_two_walls_look_alike()
	_easy_walls_are_straight_and_far_apart()
	_only_expert_builds_rooms()
	_small_boards_stay_playable()
	check.finish(self, "Obstacle pattern test")

func _layouts_are_repeatable() -> void:
	for difficulty in ObstacleDifficulty.ALL:
		var layouts := {}
		for world_seed in SEEDS:
			var walls := _walls(world_seed, difficulty)
			layouts[walls] = true
			if world_seed < 5:
				check.expect_equal(walls, _walls(world_seed, difficulty), "a seed repeats its walls")
		check.expect_true(
			layouts.size() > SEEDS * 9 / 10,
			"%s seeds build different layouts: %d of %d" % [_name(difficulty), layouts.size(), SEEDS]
		)
	check.expect_true(
		_walls(48213, ObstacleDifficulty.Value.NORMAL) != _walls(48213, ObstacleDifficulty.Value.HARD),
		"one seed builds different walls on each difficulty"
	)

## Players share seeds between devices and versions. A change here means the same
## seed now builds other walls, so mention it in the release notes.
func _shared_seeds_keep_their_walls() -> void:
	var expected := {
		ObstacleDifficulty.Value.EASY: "27baa1775fa06069",
		ObstacleDifficulty.Value.NORMAL: "27dfc737f0aa9822",
		ObstacleDifficulty.Value.HARD: "929017556acd7691",
		ObstacleDifficulty.Value.EXPERT: "5eff176973958ddc",
	}
	for difficulty: ObstacleDifficulty.Value in expected:
		var fingerprint := ""
		for world_seed in [1, 48213, 999_999_999]:
			fingerprint += str(_walls(world_seed, difficulty))
		check.expect_equal(
			fingerprint.sha256_text().left(16), expected[difficulty],
			"%s seeds keep the walls players shared" % _name(difficulty)
		)

func _every_layout_leaves_two_ways_out() -> void:
	for difficulty in ObstacleDifficulty.ALL:
		for world_seed in 6:
			var walls := _as_set(_walls(world_seed, difficulty))
			check.expect_equal(
				_cells_that_cut_the_board(walls), [] as Array[Vector2i],
				"closing any one cell keeps %s seed %d connected" % [_name(difficulty), world_seed]
			)

func _difficulty_controls_the_amount_of_wall() -> void:
	var medians: Array[int] = []
	for difficulty in ObstacleDifficulty.ALL:
		var counts: Array[int] = []
		for world_seed in SEEDS:
			var walls := _walls(world_seed, difficulty)
			counts.append(walls.size())
			for wall in walls:
				var distance := absi(wall.x - SPAWN.x) + absi(wall.y - SPAWN.y)
				if distance <= ObstaclePatternGenerator.SPAWN_CLEARANCE:
					check.expect_true(false, "%s seed %d keeps the start clear" % [_name(difficulty), world_seed])
		counts.sort()
		medians.append(counts[SEEDS / 2])
		check.expect_true(
			counts[-1] <= counts[0] * 1.75,
			"%s layouts hold similar amounts of wall: %d to %d" % [_name(difficulty), counts[0], counts[-1]]
		)
	for index in range(1, medians.size()):
		check.expect_true(medians[index] > medians[index - 1], "harder layouts hold more wall: %s" % [medians])

func _no_two_walls_look_alike() -> void:
	for difficulty in ObstacleDifficulty.ALL:
		for world_seed in SEEDS:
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

func _easy_walls_are_straight_and_far_apart() -> void:
	for world_seed in SEEDS:
		var walls := _as_set(_walls(world_seed, ObstacleDifficulty.Value.EASY))
		for wall: Vector2i in walls:
			var across := walls.has(wall + Vector2i.LEFT) or walls.has(wall + Vector2i.RIGHT)
			var along := walls.has(wall + Vector2i.UP) or walls.has(wall + Vector2i.DOWN)
			check.expect_false(across and along, "Easy seed %d has no corners" % world_seed)
			for x in range(-3, 4):
				for y in range(-3, 4):
					var other := wall + Vector2i(x, y)
					var same_bar := (x == 0 and along) or (y == 0 and across)
					if other != wall and not same_bar and walls.has(other):
						check.expect_true(false, "Easy seed %d leaves three free cells between walls" % world_seed)

func _only_expert_builds_rooms() -> void:
	for difficulty in ObstacleDifficulty.ALL:
		var closed_in := 0
		for world_seed in SEEDS:
			var layout := ObstaclePatternGenerator.generate(BOARD, SPAWN, world_seed, difficulty)
			if layout.name in ["Rooms", "Halls"]:
				closed_in += 1
		if difficulty == ObstacleDifficulty.Value.EXPERT:
			check.expect_true(closed_in > SEEDS / 2, "Expert builds rooms and halls")
		else:
			check.expect_equal(closed_in, 0, "%s builds no rooms" % _name(difficulty))

func _small_boards_stay_playable() -> void:
	for size: Vector2i in [
		Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 9), Vector2i(10, 2),
		Vector2i(4, 4), Vector2i(5, 9), Vector2i(8, 8), Vector2i(12, 10),
	]:
		for difficulty in ObstacleDifficulty.ALL:
			# Enough seeds to try every arrangement.
			for world_seed in 20:
				var layout := ObstaclePatternGenerator.generate(size, size / 2, world_seed, difficulty)
				var walls := _as_set(layout.cells)
				check.expect_false(walls.has(size / 2), "the start stays free on a %s board" % size)
				check.expect_true(
					layout.cells.all(Rect2i(Vector2i.ZERO, size).has_point),
					"walls stay on a %s board" % size
				)
				check.expect_true(walls.size() * 3 < size.x * size.y, "a %s board keeps room to play" % size)

func _walls(world_seed: int, difficulty: ObstacleDifficulty.Value) -> Array[Vector2i]:
	return ObstaclePatternGenerator.generate(BOARD, SPAWN, world_seed, difficulty).cells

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
	var free_count := BOARD.x * BOARD.y - walls.size()
	for x in BOARD.x:
		for y in BOARD.y:
			var closed := Vector2i(x, y)
			# A cell with nothing beside it cannot be a chokepoint.
			if walls.has(closed) or not _touches_a_wall_or_edge(closed, walls):
				continue
			var seen := walls.duplicate()
			seen[closed] = true
			seen[SPAWN] = true
			var pending: Array[Vector2i] = [SPAWN]
			var reached := 1
			while not pending.is_empty():
				var cell: Vector2i = pending.pop_back()
				for step in SnakeState.CARDINAL_DIRECTIONS:
					var next := cell + step
					if Rect2i(Vector2i.ZERO, BOARD).has_point(next) and not seen.has(next):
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
			if walls.has(beside) or not Rect2i(Vector2i.ZERO, BOARD).has_point(beside):
				return true
	return false
