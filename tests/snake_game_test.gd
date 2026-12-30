extends SceneTree

var check := TestAssertions.new()

func _initialize() -> void:
	_a_snake_waits_for_its_first_direction()
	_two_quick_turns_play_on_consecutive_ticks()
	_a_snake_dies_at_the_board_boundary()
	_a_snake_dies_when_it_hits_its_body()
	_the_departing_tail_cell_is_legal()
	_food_is_deterministic_and_never_occupies_the_snake()
	_food_stays_in_the_reachable_part_of_the_board()
	_food_avoids_dead_ends_while_other_cells_are_open()
	_pitfall_adds_safely_placed_pits_on_schedule()
	_pitfall_never_leaves_a_dead_end()
	_pitfall_leaves_a_pit_out_when_there_is_no_room()
	_obstacle_worlds_are_seeded_and_protect_the_spawn()
	_colliding_with_an_obstacle_ends_the_round()
	_eating_updates_score_length_and_speed()
	_speed_progress_tracks_the_configured_tick_range()
	_filling_the_board_completes_the_round()
	_terminal_results_are_stable()
	_a_single_cell_board_is_already_complete()
	_redundant_direction_does_not_consume_a_turn()
	_reset_restores_initial_state()
	check.finish(self, "Snake game model test")

func _a_snake_waits_for_its_first_direction() -> void:
	var game := _new_game(Vector2i(5, 5), 1)
	check.expect_equal(
		game.step(),
		SnakeGame.StepResult.WAITING_FOR_INPUT,
		"a snake waits for its first direction"
	)

func _two_quick_turns_play_on_consecutive_ticks() -> void:
	var game := _new_game(Vector2i(5, 5), 2)
	var spawn := game.snake.body[0]
	game.food_cell = Vector2i.ZERO
	check.expect_true(game.request_direction(Vector2i.UP), "the first turn before a tick is accepted")
	check.expect_false(game.request_direction(Vector2i.UP), "a duplicate does not occupy the follow-up slot")
	check.expect_false(game.request_direction(Vector2i.DOWN), "reversing the queued heading is rejected")
	check.expect_true(game.request_direction(Vector2i.LEFT), "a second legal turn is buffered")
	check.expect_false(game.request_direction(Vector2i.DOWN), "a third turn cannot overfill the buffer")
	game.step()
	check.expect_equal(game.snake.body[0], spawn + Vector2i.UP, "the first tick moves up one cell")
	check.expect_equal(game.snake.queued_direction, Vector2i.LEFT, "the follow-up becomes the next heading")
	check.expect_false(game.request_direction(Vector2i.RIGHT), "a new turn cannot reverse the promoted turn")
	check.expect_true(game.request_direction(Vector2i.DOWN), "consuming a turn makes space for another")
	game.step()
	check.expect_equal(game.snake.body[0], spawn + Vector2i.UP + Vector2i.LEFT, "the next tick moves left one cell")
	game.step()
	check.expect_equal(game.snake.body[0], spawn + Vector2i.LEFT, "the newly buffered turn follows on the third tick")

func _a_snake_dies_at_the_board_boundary() -> void:
	var game := _new_game(Vector2i(3, 3), 3)
	game.request_direction(Vector2i.RIGHT)
	check.expect_equal(game.step(), SnakeGame.StepResult.MOVED, "the snake reaches the final in-bounds cell")
	check.expect_equal(game.step(), SnakeGame.StepResult.HIT_WALL, "the next cell beyond the board hits a wall")

func _a_snake_dies_when_it_hits_its_body() -> void:
	var game := _new_game(Vector2i(4, 4), 4)
	game.snake.body.assign([
		Vector2i(1, 1),
		Vector2i(1, 2),
		Vector2i(0, 2),
		Vector2i(0, 1),
	])
	game.snake.waiting_for_input = false
	game.snake.queued_direction = Vector2i.DOWN
	game.food_cell = Vector2i(3, 3)
	check.expect_equal(game.step(), SnakeGame.StepResult.HIT_SELF, "moving into a body cell causes self-collision")

func _the_departing_tail_cell_is_legal() -> void:
	var game := _new_game(Vector2i(4, 4), 5)
	game.snake.body.assign([
		Vector2i(1, 1),
		Vector2i(1, 2),
		Vector2i(0, 2),
		Vector2i(0, 1),
	])
	game.snake.waiting_for_input = false
	game.snake.queued_direction = Vector2i.LEFT
	game.food_cell = Vector2i(3, 3)
	check.expect_equal(game.step(), SnakeGame.StepResult.MOVED, "moving into the departing tail cell is legal")

func _food_is_deterministic_and_never_occupies_the_snake() -> void:
	var first := _new_game(Vector2i(6, 6), 12345)
	var second := _new_game(Vector2i(6, 6), 12345)
	check.expect_equal(first.food_cell, second.food_cell, "equal seeds choose equal food cells")
	check.expect_false(first.is_cell_occupied(first.food_cell), "food never starts on the snake")

func _food_stays_in_the_reachable_part_of_the_board() -> void:
	var game := _new_game(Vector2i(5, 5), 42)
	var spawn := game.snake.body[0]
	var meal := spawn + Vector2i.RIGHT
	var last_reachable := meal + Vector2i.RIGHT
	for cell in game.board.available_cells([spawn, meal, last_reachable]):
		if cell.x > 0:
			game.obstacle_cells.append(cell)
	game.food_cell = meal
	game.request_direction(Vector2i.RIGHT)
	check.expect_equal(game.step(), SnakeGame.StepResult.ATE_FOOD, "the reachable strip still has room for food")
	check.expect_equal(game.food_cell, last_reachable, "food avoids the disconnected column")
	check.expect_equal(game.step(), SnakeGame.StepResult.FILLED_BOARD, "eating the last reachable meal completes the round")

func _food_avoids_dead_ends_while_other_cells_are_open() -> void:
	# The top row is a one-cell-wide passage that ends at the left edge.
	#   . . . . .
	#   # # # # .
	#   . . . . .
	#   . . . . .
	var game := _new_game(Vector2i(5, 4), 3)
	for x in 4:
		game.obstacle_cells.append(Vector2i(x, 1))
	var dead_ends: Array[Vector2i] = [Vector2i(4, 1)]
	for x in 5:
		dead_ends.append(Vector2i(x, 0))
	var chosen := {}
	for attempt in 200:
		chosen[game._choose_food_cell()] = true
	for cell in dead_ends:
		check.expect_false(chosen.has(cell), "food never lands in a passage with no way out: %s" % cell)
	check.expect_equal(chosen.size(), 9, "every other free cell can still hold food")

	game.snake.body.clear()
	for y in [2, 3]:
		for x in 5:
			game.snake.body.append(Vector2i(x, y))
	check.expect_true(game._choose_food_cell() in dead_ends, "a dead end holds the last food instead of ending the round")

func _pitfall_adds_safely_placed_pits_on_schedule() -> void:
	var rules := GameRules.new()
	rules.columns = 11
	rules.rows = 11
	rules.foods_per_pit = 1
	rules.pit_safe_distance_cells = 3
	var rows := {}
	for random_seed in 200:
		var random := RandomNumberGenerator.new()
		random.seed = random_seed
		var game := SnakeGame.new(rules, random, GameMode.Value.PITFALL)
		game.reset()
		game.food_cell = game.snake.body[0] + Vector2i.RIGHT
		game.request_direction(Vector2i.RIGHT)
		check.expect_equal(game.step(), SnakeGame.StepResult.ATE_FOOD, "Pitfall still awards eaten food")
		check.expect_equal(game.obstacle_cells.size(), 1, "Pitfall adds one pit at the configured cadence")
		var pit := game.obstacle_cells[0]
		var head := game.snake.body[0]
		check.expect_false(pit.y == head.y and pit.x > head.x, "no pit appears in front of the snake")
		for segment in game.snake.body:
			var distance := absi(pit.x - segment.x) + absi(pit.y - segment.y)
			check.expect_true(distance >= rules.pit_safe_distance_cells, "a pit keeps its safe distance")
		rows[pit.y] = true
	check.expect_equal(rows.size(), rules.rows, "pits can appear in every row")

## A pit beside others could close off a corner or leave a single way into it.
func _pitfall_never_leaves_a_dead_end() -> void:
	var rules := GameRules.new().for_world(WorldSize.Value.SMALL)
	for random_seed in 6:
		var random := RandomNumberGenerator.new()
		random.seed = random_seed
		var game := SnakeGame.new(rules, random, GameMode.Value.PITFALL)
		game.reset()
		game.food_cell = Vector2i(-1, -1)
		for pit in 40:
			game._place_pit()
		check.expect_true(game.obstacle_cells.size() > 20, "crowded boards still get pits")
		var pits: Dictionary[Vector2i, bool] = {}
		for pit in game.obstacle_cells:
			pits[pit] = true
		check.expect_equal(
			TestRoutes.cells_that_cut(game.board.size, pits, game.snake.body[0]), [] as Array[Vector2i],
			"every place keeps two ways out between pits"
		)
		check.expect_false(WallShapes.has_unwanted(pits), "pits make only plain shapes")

func _pitfall_leaves_a_pit_out_when_there_is_no_room() -> void:
	var rules := GameRules.new()
	rules.columns = 5
	rules.rows = 5
	rules.foods_per_pit = 1
	var random := RandomNumberGenerator.new()
	random.seed = 23
	var game := SnakeGame.new(rules, random, GameMode.Value.PITFALL)
	game.reset()
	var spawn := game.snake.body[0]
	var meal := spawn + Vector2i.RIGHT
	var next_cell := meal + Vector2i.UP
	var beside := meal + Vector2i.RIGHT
	for cell in game.board.available_cells([spawn, meal, next_cell, beside]):
		game.obstacle_cells.append(cell)
	var pits := game.obstacle_cells.duplicate()
	game.food_cell = meal
	game.request_direction(Vector2i.RIGHT)
	game.request_direction(Vector2i.UP)
	check.expect_equal(game.step(), SnakeGame.StepResult.ATE_FOOD, "the meal is due a pit with two cells left")
	check.expect_equal(game.obstacle_cells, pits, "no pit takes the last ways out")
	check.expect_equal(game._cells_ahead_of_snake().keys(), [next_cell], "the snake's way follows its queued turn")

func _obstacle_worlds_are_seeded_and_protect_the_spawn() -> void:
	var first := _new_game(Vector2i(23, 18), 11, GameMode.Value.OBSTACLES, 777)
	var second := _new_game(Vector2i(23, 18), 99, GameMode.Value.OBSTACLES, 777)
	check.expect_equal(first.obstacle_pattern_name, second.obstacle_pattern_name, "equal world seeds choose equal patterns")
	check.expect_equal(first.obstacle_cells, second.obstacle_cells, "equal world seeds create equal wall cells")
	check.expect_true(not first.obstacle_cells.is_empty(), "an obstacle world starts with walls")
	var spawn := first.snake.body[0]
	for cell in first.obstacle_cells:
		var distance := absi(cell.x - spawn.x) + absi(cell.y - spawn.y)
		check.expect_true(distance > 2, "seeded walls protect the snake's spawn area")
	check.expect_false(first.food_cell in first.obstacle_cells, "food never spawns inside a wall")

func _colliding_with_an_obstacle_ends_the_round() -> void:
	var game := _new_game(Vector2i(7, 7), 12)
	var collision_cell := game.snake.body[0] + Vector2i.RIGHT
	game.obstacle_cells.assign([collision_cell])
	game.food_cell = Vector2i.ZERO
	game.request_direction(Vector2i.RIGHT)
	check.expect_equal(game.step(), SnakeGame.StepResult.HIT_OBSTACLE, "entering a blocked cell hits an obstacle")
	check.expect_true(game.game_over, "an obstacle collision ends the round")

func _eating_updates_score_length_and_speed() -> void:
	var game := _new_game(Vector2i(5, 5), 6)
	game.food_cell = game.snake.body[0] + Vector2i.RIGHT
	game.request_direction(Vector2i.RIGHT)
	check.expect_equal(game.step(), SnakeGame.StepResult.ATE_FOOD, "entering the food cell eats the food")
	check.expect_equal(game.score, game.rules.points_per_food, "eating awards the configured score")
	check.expect_equal(game.snake.body.size(), 2, "eating grows the snake by one cell")
	check.expect_true(
		game.current_tick_seconds() < game.rules.initial_tick_seconds,
		"eating decreases the tick duration"
	)
	check.expect_false(game.is_cell_occupied(game.food_cell), "respawned food avoids the grown snake")

func _speed_progress_tracks_the_configured_tick_range() -> void:
	var rules := GameRules.new()
	check.expect_true(
		is_zero_approx(rules.speed_progress_for_length(1)),
		"speed progress starts at zero"
	)
	check.expect_true(
		is_equal_approx(rules.speed_progress_for_length(16), 0.5),
		"speed progress reaches one half after half the configured acceleration"
	)
	check.expect_true(
		is_equal_approx(rules.speed_progress_for_length(31), 1.0),
		"speed progress reaches one at the minimum tick duration"
	)
	check.expect_true(
		is_equal_approx(rules.speed_progress_for_length(1000), 1.0),
		"speed progress remains clamped after reaching maximum speed"
	)

func _filling_the_board_completes_the_round() -> void:
	var game := _new_game(Vector2i(2, 1), 7)
	game.food_cell = Vector2i(0, 0)
	game.request_direction(Vector2i.LEFT)
	check.expect_equal(game.step(), SnakeGame.StepResult.FILLED_BOARD, "eating the final free cell fills the board")
	check.expect_true(game.game_over, "a full board completes the round")

func _reset_restores_initial_state() -> void:
	var game := _new_game(Vector2i(5, 5), 8)
	game.food_cell = game.snake.body[0] + Vector2i.RIGHT
	game.request_direction(Vector2i.RIGHT)
	game.step()
	game.request_direction(Vector2i.UP)
	game.request_direction(Vector2i.LEFT)
	game.reset()
	check.expect_equal(game.score, 0, "reset clears score")
	check.expect_equal(game.snake.body.size(), 1, "reset restores one body cell")
	check.expect_true(game.snake.waiting_for_input, "reset waits for fresh input")
	check.expect_false(game.game_over, "reset clears game-over state")
	check.expect_true(game.request_direction(Vector2i.LEFT), "reset accepts a fresh first heading")
	check.expect_true(game.request_direction(Vector2i.DOWN), "reset clears both queued turns")

func _terminal_results_are_stable() -> void:
	var wall := _new_game(Vector2i(3, 3), 3)
	wall.request_direction(Vector2i.RIGHT)
	wall.step()
	wall.step()
	var ticks := wall.tick_count
	check.expect_equal(wall.step(), SnakeGame.StepResult.HIT_WALL, "repeated steps retain the wall outcome")
	check.expect_equal(wall.tick_count, ticks, "terminal steps do not advance time")
	var full := _new_game(Vector2i(2, 1), 7)
	full.request_direction(Vector2i.LEFT)
	full.step()
	check.expect_false(full.request_direction(Vector2i.UP), "a completed board rejects input")
	check.expect_equal(full.step(), SnakeGame.StepResult.FILLED_BOARD, "completion never becomes self-collision")

func _a_single_cell_board_is_already_complete() -> void:
	var game := _new_game(Vector2i.ONE, 7)
	check.expect_true(game.game_over, "a board with no free cells completes on reset")
	check.expect_equal(game.step(), SnakeGame.StepResult.FILLED_BOARD, "completion precedes waiting for input")

func _redundant_direction_does_not_consume_a_turn() -> void:
	var game := _new_game(Vector2i(7, 7), 2)
	game.request_direction(Vector2i.RIGHT)
	game.step()
	check.expect_false(game.request_direction(Vector2i.RIGHT), "continuing straight needs no queued turn")
	check.expect_true(game.request_direction(Vector2i.UP), "a redundant device event does not block a turn")

func _new_game(
	board_size: Vector2i,
	seed_value: int,
	mode: GameMode.Value = GameMode.Value.CLASSIC,
	world_seed: int = 0
) -> SnakeGame:
	var rules := GameRules.new()
	rules.columns = board_size.x
	rules.rows = board_size.y
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var game := SnakeGame.new(rules, random, mode, world_seed)
	game.reset()
	return game
