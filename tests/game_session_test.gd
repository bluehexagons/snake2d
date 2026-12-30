extends SceneTree

const GameSessionScript := preload("res://core/game_session.gd")

var check := TestAssertions.new()

class FakeGameplay extends Gameplay:
	var start_count := 0
	var cleanup_count := 0
	var started_mode: GameMode.Value = GameMode.Value.CLASSIC
	var started_seed := 0
	var started_difficulty := ObstacleDifficulty.DEFAULT
	var started_world_size := WorldSize.DEFAULT

	func start_game(
		mode: GameMode.Value = GameMode.Value.CLASSIC,
		world_seed: int = 0,
		difficulty := ObstacleDifficulty.DEFAULT,
		world_size := WorldSize.DEFAULT
	) -> void:
		start_count += 1
		started_mode = mode
		started_seed = world_seed
		started_difficulty = difficulty
		started_world_size = world_size

	func cleanup() -> void:
		cleanup_count += 1

class FakeHighScoreStore extends HighScoreStore:
	var save_count := 0
	var stored_tables := {
		"classic": [30, 20, 10],
		"pitfall": [],
		"obstacles": [],
	}

	func _init() -> void:
		max_scores = 3

	func load_high_scores_by_mode() -> Dictionary:
		return stored_tables.duplicate(true)

	func save_high_scores_by_mode(score_tables: Dictionary) -> void:
		save_count += 1
		stored_tables = score_tables.duplicate(true)

func _initialize() -> void:
	var high_score_store := FakeHighScoreStore.new()
	var gameplay := FakeGameplay.new()
	var game_session: GameSession = GameSessionScript.new()
	game_session.configure(gameplay, high_score_store)

	check.expect_equal(game_session.state, GameSession.State.MAIN_MENU, "a session starts at the main menu")
	check.expect_equal(game_session.get_high_scores(), [30, 20, 10], "configuration loads saved scores")

	game_session.state_changed.connect(func(_old: GameSession.State, current: GameSession.State) -> void:
		if current == GameSession.State.PLAYING:
			check.expect_equal(gameplay.start_count, 1, "PLAYING observers see an initialized round")
	, CONNECT_ONE_SHOT)
	game_session.start_new_round()
	game_session.start_new_round()
	check.expect_equal(game_session.state, GameSession.State.PLAYING, "starting enters the playing state")
	check.expect_equal(gameplay.start_count, 1, "starting an active round is idempotent")
	check.expect_equal(gameplay.started_mode, GameMode.Value.CLASSIC, "the default round uses Classic mode")

	game_session.pause_round()
	game_session.pause_round()
	check.expect_equal(game_session.state, GameSession.State.PAUSED, "pausing enters the paused state")
	game_session.start_new_round()
	check.expect_equal(gameplay.start_count, 1, "starting a paused round does not replace it")
	game_session.resume_round()
	game_session.resume_round()
	check.expect_equal(game_session.state, GameSession.State.PLAYING, "resuming returns to playing")

	gameplay.score_updated.emit(25)
	check.expect_equal(game_session.get_current_score(), 25, "gameplay score updates the session")
	game_session.round_ended.connect(func(_score: int) -> void:
		check.expect_equal(game_session.state, GameSession.State.GAME_OVER, "round observers see committed state")
		game_session.end_round(99)
	, CONNECT_ONE_SHOT)
	gameplay.game_over.emit(25)
	check.expect_equal(high_score_store.save_count, 1, "a synchronous end-round listener cannot record twice")
	gameplay.game_over.emit(15)
	check.expect_equal(game_session.state, GameSession.State.GAME_OVER, "game over ends the active round")
	check.expect_equal(game_session.get_high_scores(), [30, 25, 20], "a final score is ranked and limited")
	check.expect_false(game_session.new_personal_best, "ranking below the best does not set a record")
	check.expect_equal(high_score_store.stored_tables.classic, [30, 25, 20], "the ranked Classic scores are persisted")

	for score in [0, 5, 20]:
		game_session.start_new_round()
		gameplay.game_over.emit(score)
		check.expect_equal(game_session.get_current_score(), score, "an unranked score still ends the round")
		check.expect_equal(high_score_store.save_count, 1, "an unchanged table does not rewrite the score file")

	game_session.return_to_menu()
	game_session.return_to_menu()
	check.expect_equal(game_session.state, GameSession.State.MAIN_MENU, "returning ends at the main menu")
	check.expect_equal(gameplay.cleanup_count, 1, "returning to the menu is idempotent")

	gameplay.score_updated.emit(999)
	check.expect_equal(game_session.current_score, 0, "late score events cannot update the menu")

	game_session.clear_high_scores()
	check.expect_equal(game_session.get_high_scores(), [], "clearing removes in-memory scores")
	check.expect_equal(high_score_store.stored_tables.classic, [], "clearing removes persisted Classic scores")
	check.expect_equal(high_score_store.stored_tables.pitfall, [], "clearing removes persisted Pitfall scores")

	game_session.start_new_round(GameMode.Value.OBSTACLES, 123456)
	check.expect_equal(gameplay.started_mode, GameMode.Value.OBSTACLES, "the selected mode reaches gameplay")
	check.expect_equal(gameplay.started_seed, 123456, "the selected world seed reaches gameplay")
	gameplay.game_over.emit(5)
	check.expect_true(game_session.new_personal_best, "the first positive score sets a record for its mode")
	check.expect_equal(game_session.get_high_scores(GameMode.Value.OBSTACLES), [5], "a score is stored in its selected mode")
	check.expect_equal(game_session.get_high_scores(GameMode.Value.CLASSIC), [], "other mode tables remain separate")
	game_session.start_new_round(GameMode.Value.OBSTACLES, 123456)
	check.expect_false(game_session.new_personal_best, "starting another round clears the record flag")
	gameplay.game_over.emit(5)
	check.expect_false(game_session.new_personal_best, "matching a record does not set a new one")

	game_session.start_new_round()
	game_session.round_ended.connect(func(_score: int) -> void:
		game_session.return_to_menu()
	, CONNECT_ONE_SHOT)
	game_session.end_round(1)
	check.expect_equal(game_session.state, GameSession.State.MAIN_MENU, "a listener's menu transition is not overwritten")

	_expect_a_score_list_for_each_difficulty(game_session, gameplay, high_score_store)
	_expect_a_score_list_for_each_world_size(game_session, gameplay, high_score_store)
	_expect_early_exit_keeps_the_score(game_session, gameplay, high_score_store)
	_expect_unfinished_rounds_keep_the_score(game_session, gameplay, high_score_store)

	var replacement := FakeGameplay.new()
	game_session.configure(replacement, high_score_store)
	game_session.start_new_round()
	gameplay.game_over.emit(777)
	check.expect_equal(game_session.state, GameSession.State.PLAYING, "replaced dependencies cannot end the current round")
	game_session.free()
	replacement.free()
	gameplay.free()
	high_score_store.free()
	check.finish(self, "Game session test")

func _expect_a_score_list_for_each_difficulty(
	game_session: GameSession, gameplay: FakeGameplay, high_score_store: FakeHighScoreStore
) -> void:
	game_session.clear_high_scores()
	var obstacles := GameMode.Value.OBSTACLES
	for difficulty in ObstacleDifficulty.ALL:
		game_session.start_new_round(obstacles, 48213, difficulty)
		check.expect_equal(gameplay.started_difficulty, difficulty, "the chosen difficulty reaches gameplay")
		gameplay.game_over.emit(40 - difficulty * 10)
		check.expect_true(game_session.new_personal_best, "a lower score still leads a harder list")
	for difficulty in ObstacleDifficulty.ALL:
		check.expect_equal(
			game_session.get_high_scores(obstacles, difficulty), [40 - difficulty * 10],
			"%s keeps its own scores" % ObstacleDifficulty.display_name(difficulty)
		)
	check.expect_equal(high_score_store.stored_tables.obstacles, [30], "Normal continues the list from earlier versions")
	check.expect_equal(game_session.get_all_high_scores().obstacles_expert, [10], "every list reaches the High Scores screen")
	game_session.return_to_menu()

func _expect_a_score_list_for_each_world_size(
	game_session: GameSession, gameplay: FakeGameplay, high_score_store: FakeHighScoreStore
) -> void:
	game_session.clear_high_scores()
	var hard := ObstacleDifficulty.Value.HARD
	for mode in GameMode.ALL:
		for world_size in WorldSize.ALL:
			game_session.start_new_round(mode, 48213, hard, world_size)
			check.expect_equal(gameplay.started_world_size, world_size, "the chosen world size reaches gameplay")
			gameplay.game_over.emit(40 - world_size * 10)
			check.expect_true(game_session.new_personal_best, "a lower score still leads another world size")
	for mode in GameMode.ALL:
		for world_size in WorldSize.ALL:
			check.expect_equal(
				game_session.get_high_scores(mode, hard, world_size), [40 - world_size * 10],
				"%s keeps its own %s scores" % [GameMode.display_name(mode), WorldSize.display_name(world_size)]
			)
	check.expect_equal(high_score_store.stored_tables.classic, [30], "a Normal world continues the list from earlier versions")
	check.expect_equal(game_session.get_all_high_scores().obstacles_hard_large, [20], "every size reaches the High Scores screen")
	check.expect_equal(
		game_session.get_round_label(), "Obstacles, Hard, Large world, seed\u00a048213",
		"the round's name holds everything a friend needs for the same walls"
	)
	game_session.start_new_round(GameMode.Value.CLASSIC, 0, ObstacleDifficulty.DEFAULT, WorldSize.Value.SMALL)
	check.expect_equal(game_session.get_round_label(), "Classic, Small world", "other modes name only the size")
	game_session.return_to_menu()
	game_session.start_new_round(GameMode.Value.CLASSIC)
	check.expect_equal(game_session.get_round_label(), "Classic", "a Normal world goes without saying")
	game_session.return_to_menu()

func _expect_early_exit_keeps_the_score(
	game_session: GameSession, gameplay: FakeGameplay, high_score_store: FakeHighScoreStore
) -> void:
	game_session.clear_high_scores()
	var updates: Array[Array] = []
	var on_update := func(mode: GameMode.Value, scores: Array[int]) -> void: updates.append([mode, scores])
	game_session.high_scores_updated.connect(on_update)
	game_session.start_new_round(GameMode.Value.PITFALL)
	gameplay.score_updated.emit(40)
	game_session.pause_round()
	game_session.return_to_menu()
	check.expect_equal(high_score_store.stored_tables.pitfall, [40], "ending a run early saves its score")
	check.expect_equal(updates, [[GameMode.Value.PITFALL, [40]]], "the menu hears about the new score")
	check.expect_equal(game_session.current_score, 0, "the menu starts from a clean score")

	var saves := high_score_store.save_count
	game_session.start_new_round(GameMode.Value.PITFALL)
	game_session.return_to_menu()
	check.expect_equal(high_score_store.save_count, saves, "leaving before the first meal records nothing")
	game_session.start_new_round(GameMode.Value.PITFALL)
	gameplay.game_over.emit(50)
	game_session.return_to_menu()
	check.expect_equal(high_score_store.stored_tables.pitfall, [50, 40], "leaving the results does not record the round again")
	game_session.high_scores_updated.disconnect(on_update)

func _expect_unfinished_rounds_keep_the_score(
	game_session: GameSession, gameplay: FakeGameplay, high_score_store: FakeHighScoreStore
) -> void:
	game_session.clear_high_scores()
	game_session.start_new_round()
	var saves := high_score_store.save_count
	game_session.pause_round()
	check.expect_equal(high_score_store.save_count, saves, "pausing without a score saves nothing")
	game_session.resume_round()
	gameplay.score_updated.emit(20)
	check.expect_equal(high_score_store.save_count, saves, "desktop rounds do not save every meal")
	game_session.pause_round()
	check.expect_equal(high_score_store.stored_tables.classic, [20], "a paused round is on disk in case it never resumes")
	check.expect_equal(game_session.get_high_scores(), [], "an unfinished round is not ranked yet")
	game_session.resume_round()
	gameplay.score_updated.emit(30)
	gameplay.game_over.emit(30)
	check.expect_equal(high_score_store.stored_tables.classic, [30], "the final score replaces the paused one")
	check.expect_true(game_session.new_personal_best, "a paused round can still set a record")

	game_session.saves_every_meal = true
	game_session.start_new_round()
	gameplay.score_updated.emit(10)
	gameplay.score_updated.emit(20)
	check.expect_equal(high_score_store.stored_tables.classic, [30, 20], "browser rounds save each meal as one score")
	game_session.pause_round()
	game_session.return_to_menu()
	check.expect_equal(high_score_store.stored_tables.classic, [30, 20], "ending the run does not count it twice")
	game_session.saves_every_meal = false
