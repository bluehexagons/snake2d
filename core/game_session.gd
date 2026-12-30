class_name GameSession
extends Node

## Owns one play session and coordinates gameplay with persisted high scores.

signal state_changed(previous_state: State, current_state: State)
signal round_ended(final_score: int)
signal score_updated(score: int)
signal high_scores_updated(mode: GameMode.Value, high_scores: Array[int])

enum State {
	MAIN_MENU,
	PLAYING,
	PAUSED,
	GAME_OVER,
}

var state: State = State.MAIN_MENU
var current_score := 0
var new_personal_best := false
var high_scores_by_mode: Dictionary = {}
var current_mode: GameMode.Value = GameMode.Value.CLASSIC
var current_world_seed := 0
var current_difficulty := ObstacleDifficulty.DEFAULT
var current_world_size := WorldSize.DEFAULT
## Browsers stop a hidden page before a save made at that moment reaches storage,
## and can then close it. Saving after each meal keeps the score either way.
var saves_every_meal := OS.has_feature("web") and OS.is_userfs_persistent()

var _gameplay: Gameplay
var _high_score_store: HighScoreStore

## Supplies the authored dependencies owned by Main.
func configure(gameplay: Gameplay, high_score_store: HighScoreStore) -> void:
	if is_instance_valid(_gameplay) and _gameplay != gameplay:
		if _gameplay.game_over.is_connected(end_round):
			_gameplay.game_over.disconnect(end_round)
		if _gameplay.score_updated.is_connected(_on_gameplay_score_updated):
			_gameplay.score_updated.disconnect(_on_gameplay_score_updated)
	_gameplay = gameplay
	_high_score_store = high_score_store
	high_scores_by_mode = _high_score_store.load_high_scores_by_mode()
	_apply_tree_pause()

	if not _gameplay.game_over.is_connected(end_round):
		_gameplay.game_over.connect(end_round)
	if not _gameplay.score_updated.is_connected(_on_gameplay_score_updated):
		_gameplay.score_updated.connect(_on_gameplay_score_updated)

func start_new_round(
	mode: GameMode.Value = GameMode.Value.CLASSIC,
	world_seed: int = 0,
	difficulty := ObstacleDifficulty.DEFAULT,
	world_size := WorldSize.DEFAULT
) -> void:
	if is_round_active():
		return

	current_score = 0
	new_personal_best = false
	current_mode = mode
	current_world_seed = world_seed
	current_difficulty = difficulty
	current_world_size = world_size
	# Gameplay can report an immediately completed round while it starts. Set
	# behavior first, but publish PLAYING only once its model and views exist.
	var previous_state := state
	state = State.PLAYING
	_apply_tree_pause()
	_gameplay.start_game(current_mode, current_world_seed, current_difficulty, current_world_size)
	if state == State.PLAYING:
		state_changed.emit(previous_state, state)

func pause_round() -> void:
	if state != State.PLAYING:
		return
	_save_score_so_far()
	_transition_to(State.PAUSED)

func resume_round() -> void:
	if state != State.PAUSED:
		return
	_transition_to(State.PLAYING)

func toggle_pause() -> void:
	if state == State.PLAYING:
		pause_round()
	elif state == State.PAUSED:
		resume_round()

func end_round(final_score: int) -> void:
	if state != State.PLAYING and state != State.PAUSED:
		return

	current_score = final_score
	_record_score()

	# Signals run synchronously. Commit state before notifying observers so a
	# listener cannot score this round twice or have its menu transition undone.
	var finished_mode := current_mode
	var finished_scores := get_high_scores(finished_mode)
	_transition_to(State.GAME_OVER)
	high_scores_updated.emit(finished_mode, finished_scores)
	round_ended.emit(final_score)

## Leaving a round early keeps the score it reached.
func return_to_menu() -> void:
	if state == State.MAIN_MENU:
		return
	var left_early := is_round_active()
	if left_early:
		_record_score()
	var played_mode := current_mode
	_gameplay.cleanup()
	current_score = 0
	new_personal_best = false
	_transition_to(State.MAIN_MENU)
	if left_early:
		high_scores_updated.emit(played_mode, get_high_scores(played_mode))

func clear_high_scores() -> void:
	high_scores_by_mode = _high_score_store.empty_score_tables()
	_high_score_store.save_high_scores_by_mode(high_scores_by_mode)
	for mode in GameMode.ALL:
		high_scores_updated.emit(mode, get_high_scores(mode))

func is_round_active() -> bool:
	return state == State.PLAYING or state == State.PAUSED

func is_round_paused() -> bool:
	return state == State.PAUSED

func get_current_score() -> int:
	return current_score

func get_high_scores(
	mode: GameMode.Value = current_mode,
	difficulty := current_difficulty,
	world_size := current_world_size
) -> Array[int]:
	var scores = high_scores_by_mode.get(ScoreTable.key(mode, difficulty, world_size), [])
	var copy: Array[int] = []
	copy.assign(scores)
	return copy

## Returns 0 before the mode has a score.
func get_best_score(mode: GameMode.Value = current_mode) -> int:
	var scores := get_high_scores(mode)
	return 0 if scores.is_empty() else scores[0]

func get_all_high_scores() -> Dictionary:
	var copy := {}
	for table in ScoreTable.keys():
		copy[table] = high_scores_by_mode.get(table, []).duplicate()
	return copy

## Names the round for the pause and results screens.
func get_round_label() -> String:
	return GameMode.round_label(
		current_mode, current_world_seed, current_difficulty, current_world_size
	)

func get_state_name() -> String:
	return State.keys()[state]

func _on_gameplay_score_updated(new_score: int) -> void:
	if not is_round_active():
		return
	current_score = new_score
	if saves_every_meal:
		_save_score_so_far()
	score_updated.emit(current_score)

func _record_score() -> void:
	if current_score <= 0:
		return
	new_personal_best = current_score > get_best_score()
	var high_scores := _high_scores_with_current()
	if high_scores != get_high_scores():
		high_scores_by_mode[_current_table()] = high_scores
		_high_score_store.save_high_scores_by_mode(high_scores_by_mode)

## Keeps the score if the game never gets to end the round, such as when a phone
## closes its browser tab. Only the file counts it, not the tables in memory. The
## final score is at least as high, so recording that replaces this one.
func _save_score_so_far() -> void:
	var high_scores := _high_scores_with_current()
	if high_scores != get_high_scores():
		var tables := high_scores_by_mode.duplicate()
		tables[_current_table()] = high_scores
		_high_score_store.save_high_scores_by_mode(tables)

func _current_table() -> String:
	return ScoreTable.key(current_mode, current_difficulty, current_world_size)

func _high_scores_with_current() -> Array[int]:
	var high_scores := get_high_scores()
	high_scores.append(current_score)
	return _high_score_store.sanitize_high_scores(high_scores)

func _transition_to(new_state: State) -> void:
	if new_state == state:
		return
	var previous_state := state
	state = new_state
	_apply_tree_pause()
	state_changed.emit(previous_state, state)

func _apply_tree_pause() -> void:
	if is_inside_tree():
		get_tree().paused = state != State.PLAYING

func _exit_tree() -> void:
	# The pause flag belongs to SceneTree, so it outlives this scene unless released.
	get_tree().paused = false
