class_name SnakeGame
extends RefCounted

## Deterministic Snake rules. Presentation advances this model one grid tick at a time.

enum StepResult {
	WAITING_FOR_INPUT,
	MOVED,
	ATE_FOOD,
	HIT_WALL,
	HIT_SELF,
	HIT_OBSTACLE,
	FILLED_BOARD,
	NOT_RUNNING,
}

enum CellVisit { UNVISITED, BLOCKED, REACHABLE, DEAD_END }

var rules: GameRules
var board: GridBoard
var snake := SnakeState.new()
var food_cell := Vector2i(-1, -1)
var score := 0
var game_over := false
var tick_count := 0
var mode: GameMode.Value
var world_seed: int
var difficulty: ObstacleDifficulty.Value
var obstacle_cells: Array[Vector2i] = []
var obstacle_pattern_name := ""
var foods_eaten := 0

var _random: RandomNumberGenerator
var _terminal_result := StepResult.NOT_RUNNING

func _init(
	game_rules: GameRules,
	random: RandomNumberGenerator,
	game_mode: GameMode.Value = GameMode.Value.CLASSIC,
	selected_world_seed: int = 0,
	selected_difficulty := ObstacleDifficulty.DEFAULT
) -> void:
	rules = game_rules
	_random = random
	mode = game_mode
	world_seed = selected_world_seed
	difficulty = selected_difficulty
	board = GridBoard.new(rules.board_size_cells())

func reset() -> void:
	score = 0
	game_over = false
	_terminal_result = StepResult.NOT_RUNNING
	tick_count = 0
	foods_eaten = 0
	snake.reset(rules.spawn_cell())
	obstacle_cells.clear()
	obstacle_pattern_name = ""
	if mode == GameMode.Value.OBSTACLES:
		var pattern := ObstaclePatternGenerator.generate(board.size, snake.body[0], world_seed, difficulty)
		obstacle_pattern_name = pattern.name
		obstacle_cells.assign(pattern.cells)
	food_cell = _choose_food_cell()
	if food_cell == Vector2i(-1, -1):
		_complete_round(StepResult.FILLED_BOARD)

func request_direction(direction: Vector2i) -> bool:
	return not game_over and snake.request_direction(direction)

func step() -> StepResult:
	if game_over:
		return _terminal_result
	if snake.waiting_for_input:
		return StepResult.WAITING_FOR_INPUT
	tick_count += 1

	var next_head := snake.next_head_cell()
	if not board.contains(next_head):
		return _complete_round(StepResult.HIT_WALL)
	if next_head in obstacle_cells:
		return _complete_round(StepResult.HIT_OBSTACLE)

	var ate_food := next_head == food_cell
	if snake.would_hit_self(next_head, ate_food):
		return _complete_round(StepResult.HIT_SELF)

	snake.advance(next_head, ate_food)
	if not ate_food:
		return StepResult.MOVED

	score += rules.points_per_food
	foods_eaten += 1
	if mode == GameMode.Value.PITFALL and foods_eaten % rules.foods_per_pit == 0:
		_place_pit()
	food_cell = _choose_food_cell()
	if food_cell == Vector2i(-1, -1):
		return _complete_round(StepResult.FILLED_BOARD)
	return StepResult.ATE_FOOD

func _complete_round(result: StepResult) -> StepResult:
	game_over = true
	if result != StepResult.FILLED_BOARD:
		snake.mark_dead()
	_terminal_result = result
	return result

func current_tick_seconds() -> float:
	return rules.tick_seconds_for_length(snake.body.size())

func is_board_complete() -> bool:
	return _terminal_result == StepResult.FILLED_BOARD

func get_round_result() -> StepResult:
	return _terminal_result

func foods_until_next_pit() -> int:
	return rules.foods_per_pit - foods_eaten % rules.foods_per_pit

func is_cell_occupied(cell: Vector2i) -> bool:
	return cell in snake.body

func is_cell_blocked(cell: Vector2i) -> bool:
	return cell in obstacle_cells

func _choose_food_cell() -> Vector2i:
	# Without walls, the entire board is connected.
	if obstacle_cells.is_empty():
		return board.choose_available_cell(snake.body, _random)

	var occupied := snake.body.duplicate()
	occupied.append_array(obstacle_cells)
	var candidates := board.available_cells(occupied)
	if candidates.is_empty():
		return Vector2i(-1, -1)

	var reachable_candidates := _reachable_food_candidates(candidates)
	if reachable_candidates.is_empty():
		return Vector2i(-1, -1)
	return reachable_candidates[_random.randi_range(0, reachable_candidates.size() - 1)]

## Adds a pit where the player has time to see it and a way around it. When no cell
## offers both, the board has no room and the pit is left out.
func _place_pit() -> void:
	var occupied := snake.body.duplicate()
	occupied.append_array(obstacle_cells)
	if food_cell != Vector2i(-1, -1):
		occupied.append(food_cell)
	var ahead := _cells_ahead_of_snake()
	var nearby := _cells_near_snake()
	var clear: Array[Vector2i] = []
	var close: Array[Vector2i] = []
	for cell in board.available_cells(occupied):
		if ahead.has(cell):
			continue
		if nearby.has(cell):
			close.append(cell)
		else:
			clear.append(cell)
	# A long snake is near every free cell, so late pits may appear beside it.
	for pool: Array[Vector2i] in [clear, close]:
		while not pool.is_empty():
			var index := _random.randi_range(0, pool.size() - 1)
			if _leaves_two_ways(pool[index]) and not _makes_unwanted_shape(pool[index]):
				obstacle_cells.append(pool[index])
				return
			pool[index] = pool[-1]
			pool.pop_back()

## The row or column in front of the head, up to the first obstacle.
func _cells_ahead_of_snake() -> Dictionary[Vector2i, bool]:
	var ahead: Dictionary[Vector2i, bool] = {}
	var cell := snake.next_head_cell()
	while board.contains(cell) and cell not in obstacle_cells:
		ahead[cell] = true
		cell += snake.queued_direction
	return ahead

func _leaves_two_ways(pit: Vector2i) -> bool:
	# A pit can only narrow a route together with another pit or an edge. Two free
	# cells between them leave space to pass, so most pits need no search.
	var stands_alone := Rect2i(Vector2i.ZERO, board.size).grow(-2).has_point(pit)
	for obstacle in obstacle_cells:
		var away := (obstacle - pit).abs()
		stands_alone = stands_alone and maxi(away.x, away.y) > 2
	if stands_alone:
		return true
	var blocked := obstacle_cells.duplicate()
	blocked.append(pit)
	return BoardRoutes.has_two_ways_everywhere(board.size, blocked, snake.body[0])

func _makes_unwanted_shape(pit: Vector2i) -> bool:
	var pits: Dictionary[Vector2i, bool] = {pit: true}
	for obstacle in obstacle_cells:
		pits[obstacle] = true
	return WallShapes.has_unwanted(pits)

func _cells_near_snake() -> Dictionary[Vector2i, bool]:
	# Expand one Manhattan-distance ring at a time from the whole snake.
	# Pits do not block distance, so every board cell is visited at most once.
	var nearby: Dictionary[Vector2i, bool] = {}
	var frontier: Array[Vector2i] = snake.body.duplicate()
	for segment in frontier:
		nearby[segment] = true
	var first := 0
	for _distance in range(1, rules.pit_safe_distance_cells):
		var end := frontier.size()
		if first == end:
			break
		for index in range(first, end):
			for direction in SnakeState.CARDINAL_DIRECTIONS:
				var next := frontier[index] + direction
				if not nearby.has(next) and board.contains(next):
					nearby[next] = true
					frontier.append(next)
		first = end
	return nearby

func _reachable_food_candidates(candidates: Array[Vector2i]) -> Array[Vector2i]:
	# The blocked border lets the flood fill check each neighbor with one lookup.
	var stride := board.size.y + 2
	var last_column := (board.size.x + 1) * stride
	var visits := PackedByteArray()
	visits.resize(last_column + stride)
	for y in stride:
		visits[y] = CellVisit.BLOCKED
		visits[last_column + y] = CellVisit.BLOCKED
	for column in range(stride, last_column, stride):
		visits[column] = CellVisit.BLOCKED
		visits[column + stride - 1] = CellVisit.BLOCKED
	for cell in obstacle_cells:
		if board.contains(cell):
			visits[_padded_cell_index(cell, stride)] = CellVisit.BLOCKED

	var start := _padded_cell_index(snake.body[0], stride)
	visits[start] = CellVisit.REACHABLE
	var frontier: Array[int] = [start]
	var neighbor_offsets: Array[int] = [-stride, -1, 1, stride]
	var index := 0
	while index < frontier.size():
		var current := frontier[index]
		index += 1
		for offset in neighbor_offsets:
			var next := current + offset
			if visits[next] == CellVisit.UNVISITED:
				visits[next] = CellVisit.REACHABLE
				frontier.append(next)

	_mark_dead_ends(visits, frontier, neighbor_offsets)

	# Keep the board's original column order for deterministic random selection.
	var open_cells: Array[Vector2i] = []
	var dead_ends: Array[Vector2i] = []
	for cell in candidates:
		match visits[_padded_cell_index(cell, stride)]:
			CellVisit.REACHABLE:
				open_cells.append(cell)
			CellVisit.DEAD_END:
				dead_ends.append(cell)
	# Once only dead ends are left, eating there is still worth the last points.
	return dead_ends if open_cells.is_empty() else open_cells

## A snake cannot turn around, so food in a cell with one way in would end the round.
func _mark_dead_ends(visits: PackedByteArray, reached: Array[int], neighbor_offsets: Array[int]) -> void:
	var pending := reached.duplicate()
	while not pending.is_empty():
		var cell: int = pending.pop_back()
		if visits[cell] != CellVisit.REACHABLE:
			continue
		var ways_in: Array[int] = []
		for offset in neighbor_offsets:
			if visits[cell + offset] == CellVisit.REACHABLE:
				ways_in.append(cell + offset)
		if ways_in.size() < 2:
			visits[cell] = CellVisit.DEAD_END
			# Closing this cell can leave its neighbor with only one way in.
			pending.append_array(ways_in)

func _padded_cell_index(cell: Vector2i, stride: int) -> int:
	return (cell.x + 1) * stride + cell.y + 1
