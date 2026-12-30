class_name Main
extends Control

@export var game_rules: GameRules

enum InputDevice { MOUSE, KEYBOARD, TOUCH, CONTROLLER }

const WINDOW_TITLE := "A Simple Snake Game"
## Shows how the round ended before the results cover the board. Keys and taps
## meant for the round land here instead of on a results button.
const RESULTS_DELAY := 0.5
const PAUSE_SCRIM_ALPHA := 0.86
const RESULT_SCRIM_ALPHA := 0.50

var _input_device := InputDevice.MOUSE
var using_mouse: bool:
	get:
		return _input_device == InputDevice.MOUSE
var _game_size_pixels := Vector2i.ZERO
var _quitting := false
var _results_delay: Tween
var _previous_low_processor_mode := false
var _previous_max_fps := 0

@onready var ui_state_manager: UIStateManager = $UIStateManager
@onready var audio_service: AudioService = %AudioService
@onready var high_score_store: HighScoreStore = %HighScoreStore
@onready var settings_service: SettingsService = %SettingsService
@onready var game_session: GameSession = %GameSession
@onready var ui_layer: ResponsiveUILayer = $UILayer
@onready var ui_background: ColorRect = %UIBackground
@onready var gameplay_hud: PanelContainer = %GameplayHUD
@onready var score_display_label: Label = %HUDScoreLabel
@onready var mode_display_label: Label = %HUDModeLabel
@onready var controls_tutorial: Control = %ControlsTutorial
@onready var first_move_hint: Label = controls_tutorial.get_node("HintArea/Panel/FirstMoveHint")
@onready var gameplay_pause_button: Button = %GameplayPauseButton

@onready var game_world: Node2D = %GameWorld
@onready var gameplay: Gameplay = %Gameplay
@onready var snake_input_adapter: SnakeInputAdapter = %SnakeInputAdapter
@onready var play_area_background: Panel = %PlayAreaBackground
@onready var gameplay_grid: GameplayGrid = %GameplayGrid
@onready var camera_node: SnakeCamera = %SnakeCamera

@onready var main_menu: MainMenu = %MainMenu
@onready var layout_menu: LayoutMenu = %LayoutMenu
@onready var options_menu: OptionsMenu = %OptionsMenu
@onready var credits_screen: CreditsScreen = %CreditsScreen
@onready var high_scores_menu: HighScoresMenu = %HighScoresMenu
@onready var pause_menu: PauseMenu = %PauseMenu
@onready var game_over_panel: GameOverPanel = %GameOverPanel
@onready var save_notice: SaveNotice = %SaveNotice
@onready var debug_overlay: DebugOverlay = %DebugOverlay

func _enter_tree() -> void:
	_previous_low_processor_mode = OS.low_processor_usage_mode
	_previous_max_fps = Engine.max_fps

func _exit_tree() -> void:
	OS.low_processor_usage_mode = _previous_low_processor_mode
	Engine.max_fps = _previous_max_fps

func _ready() -> void:
	set_process_mode(Node.PROCESS_MODE_ALWAYS)

	assert(game_rules != null, "Main requires a GameRules resource.")
	# The project name also names the save folder, so it stays as it is.
	get_window().title = WINDOW_TITLE

	game_session.configure(gameplay, high_score_store)
	# Alt-Tab/minimize must not advance a round the player cannot control.
	# Focus returning leaves the pause menu up for an explicit resume.
	get_window().focus_exited.connect(game_session.pause_round)
	get_window().close_requested.connect(_quit_game)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	gameplay.configure(game_rules, audio_service)
	gameplay.first_direction_accepted.connect(_on_first_direction_accepted)
	gameplay.board_prepared.connect(_frame_board)
	main_menu.set_pitfall_cadence(game_rules.foods_per_pit)
	game_session.high_scores_updated.connect(_on_high_scores_updated)
	layout_menu.configure(game_rules)
	snake_input_adapter.configure(gameplay)
	snake_input_adapter.set_enabled(game_session.state == GameSession.State.PLAYING)
	snake_input_adapter.direction_requested.connect(gameplay.request_direction)
	debug_overlay.configure(game_session, gameplay)
	settings_service.configure(audio_service, ui_state_manager, gameplay_grid)
	options_menu.set_settings_service(settings_service)
	save_notice.configure(high_score_store.tracked_save, settings_service.tracked_save)
	_frame_board(game_rules)
	ui_layer.gameplay_inset_changed.connect(camera_node.set_top_inset)
	camera_node.set_top_inset(ui_layer.gameplay_top_inset())
	settings_service.settings_changed.connect(_update_camera_motion)
	settings_service.settings_changed.connect(_update_render_policy)
	settings_service.settings_changed.connect(_update_round_choices)
	_update_camera_motion()
	_update_round_choices()

	ui_state_manager.state_changed.connect(_on_ui_state_changed)

	ui_state_manager.register_ui_element(ui_state_manager.UIState.MAIN_MENU, main_menu)
	ui_state_manager.register_ui_element(ui_state_manager.UIState.LAYOUTS, layout_menu)
	ui_state_manager.register_ui_element(ui_state_manager.UIState.OPTIONS_MENU, options_menu)
	ui_state_manager.register_ui_element(ui_state_manager.UIState.CREDITS_SCREEN, credits_screen)
	ui_state_manager.register_ui_element(ui_state_manager.UIState.HIGH_SCORES, high_scores_menu)
	ui_state_manager.register_ui_element(ui_state_manager.UIState.PAUSED, pause_menu)
	ui_state_manager.register_ui_element(ui_state_manager.UIState.GAME_OVER, game_over_panel)

	ui_state_manager.register_focus_target(ui_state_manager.UIState.MAIN_MENU, main_menu.get_default_focus())
	ui_state_manager.register_focus_target(ui_state_manager.UIState.LAYOUTS, layout_menu.get_default_focus())
	ui_state_manager.register_focus_target(ui_state_manager.UIState.OPTIONS_MENU, options_menu.get_default_focus())
	ui_state_manager.register_focus_target(ui_state_manager.UIState.CREDITS_SCREEN, credits_screen.get_default_focus())
	ui_state_manager.register_focus_target(ui_state_manager.UIState.HIGH_SCORES, high_scores_menu.get_default_focus())
	ui_state_manager.register_focus_target(ui_state_manager.UIState.PAUSED, pause_menu.get_default_focus())
	ui_state_manager.register_focus_target(ui_state_manager.UIState.GAME_OVER, game_over_panel.get_default_focus())

	main_menu.start_requested.connect(_on_mode_chosen)
	main_menu.layouts_requested.connect(_on_layouts_pressed)
	main_menu.world_size_selector.world_size_chosen.connect(settings_service.set_world_size)
	layout_menu.play_requested.connect(_on_layout_chosen)
	layout_menu.layouts_closed.connect(_close_submenu)
	layout_menu.difficulty_chosen.connect(settings_service.set_obstacle_difficulty)
	layout_menu.world_size_selector.world_size_chosen.connect(settings_service.set_world_size)
	main_menu.scores_requested.connect(_on_scores_pressed)
	main_menu.options_requested.connect(_on_options_pressed)
	main_menu.credits_requested.connect(_on_credits_pressed)
	main_menu.quit_requested.connect(_quit_game)
	options_menu.options_closed.connect(_close_submenu)
	options_menu.reset_scores_requested.connect(reset_high_scores)
	options_menu.volume_preview_requested.connect(audio_service.preview_volume)
	credits_screen.credits_screen_closed.connect(_close_submenu)
	high_scores_menu.high_scores_closed.connect(_close_submenu)
	pause_menu.resume_requested.connect(_on_resume_pressed)
	pause_menu.options_requested.connect(_on_options_pressed)
	pause_menu.menu_requested.connect(_on_quit_to_menu_pressed)
	gameplay_pause_button.pressed.connect(game_session.pause_round)
	game_over_panel.restart_requested.connect(_on_restart_pressed)
	game_over_panel.new_layout_requested.connect(_on_new_layout_pressed)
	game_over_panel.menu_requested.connect(_on_quit_to_menu_pressed)

	game_session.state_changed.connect(_on_session_state_changed)
	game_session.score_updated.connect(_on_score_updated)

	ui_background.visible = false
	main_menu.visible = true
	options_menu.visible = false
	gameplay_hud.visible = false
	game_world.visible = false
	if DisplayServer.is_touchscreen_available():
		_input_device = InputDevice.TOUCH
	_update_input_hints()
	_update_cursor_visibility()

	for button in _get_all_buttons():
		if not button.button_down.is_connected(audio_service.play_click):
			button.button_down.connect(audio_service.play_click)
		if not button.focus_entered.is_connected(audio_service.play_focus):
			button.focus_entered.connect(audio_service.play_focus)

	_update_menu_focus()
	get_tree().root.size_changed.connect(_on_window_resize)
	_on_window_resize()
	_update_render_policy()
	_publish_screen()

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and not _has_active_joypad_action(event):
		return
	var device := _input_device
	if (
		(event is InputEventMouseButton or event is InputEventMouseMotion)
		and event.device != InputEvent.DEVICE_ID_EMULATION
	):
		device = InputDevice.MOUSE
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		device = InputDevice.CONTROLLER
	elif event is InputEventKey:
		device = InputDevice.KEYBOARD
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		device = InputDevice.TOUCH
	if device != _input_device:
		_input_device = device
		_update_input_hints()
		_update_cursor_visibility()

	# Space is also a menu Select binding. During a round, handle Pause
	# before the focused button can react to the same key.
	var screen := ui_state_manager.current_state
	if (
		screen in [UIStateManager.UIState.GAMEPLAY, UIStateManager.UIState.PAUSED]
		and event.is_action(&"pause")
	):
		get_viewport().set_input_as_handled()
		if event.is_action_pressed(&"pause"):
			game_session.toggle_pause()
	elif screen == UIStateManager.UIState.GAME_OVER and event.is_echo():
		# A key held since the round must not move the selection.
		get_viewport().set_input_as_handled()

func _update_input_hints() -> void:
	var select_hint := "Enter  Select"
	var back_key := "Esc"
	match _input_device:
		InputDevice.KEYBOARD:
			first_move_hint.text = "Arrow keys or WASD to move"
		InputDevice.MOUSE:
			first_move_hint.text = "Click to steer, or use arrows / WASD"
		InputDevice.TOUCH:
			first_move_hint.text = "Swipe or tap to move"
		InputDevice.CONTROLLER:
			first_move_hint.text = "D-pad or left stick to move"
			select_hint = "A  Select"
			back_key = "B"
	for menu in ui_state_manager.ui_elements.values():
		if menu == main_menu:
			continue
		var hint := menu.get_node("Content/PanelContainer/MarginContainer/MenuLayout/Actions/ButtonHints/Label") as Label
		var back_action := "Resume" if menu == pause_menu else "Back"
		hint.text = "%s    %s  %s" % [select_hint, back_key, back_action]
		hint.visible = _input_device != InputDevice.TOUCH

func _has_active_joypad_action(event: InputEventJoypadMotion) -> bool:
	# Neutral axes and stick drift must not hide a mouse-controlled cursor.
	for action in [&"up", &"down", &"left", &"right", &"ui_up", &"ui_down", &"ui_left", &"ui_right"]:
		if event.is_action_pressed(action):
			return true
	return false

func _update_cursor_visibility() -> void:
	var active_gameplay: bool = ui_state_manager.current_state == UIStateManager.UIState.GAMEPLAY
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if (not active_gameplay or using_mouse) else Input.MOUSE_MODE_HIDDEN

func _frame_board(rules: GameRules) -> void:
	_game_size_pixels = rules.board_size_pixels()
	gameplay_grid.configure(rules)
	camera_node.configure(rules, gameplay)
	_update_game_area()

func _update_game_area() -> void:
	var window_size := get_viewport_rect().size
	var game_size := Vector2(_game_size_pixels)
	game_world.position = (window_size - game_size) / 2.0
	play_area_background.size = game_size

func _on_resume_pressed() -> void:
	game_session.resume_round()

func _on_mode_chosen(mode: GameMode.Value) -> void:
	# Return to this choice after the round, so one press plays it again.
	ui_state_manager.register_focus_target(UIStateManager.UIState.MAIN_MENU, main_menu.get_mode_button(mode))
	if mode == GameMode.Value.OBSTACLES:
		_on_layout_chosen(WorldSeed.roll(game_session.current_world_seed))
	else:
		game_session.start_new_round(mode, 0, ObstacleDifficulty.DEFAULT, settings_service.world_size)

func _on_layout_chosen(world_seed: int) -> void:
	_start_obstacles(world_seed, settings_service.obstacle_difficulty, settings_service.world_size)

func _start_obstacles(
	world_seed: int, difficulty: ObstacleDifficulty.Value, world_size: WorldSize.Value
) -> void:
	# The layout screen opens on the last layout played.
	layout_menu.show_seed(world_seed)
	ui_state_manager.register_focus_target(UIStateManager.UIState.MAIN_MENU, main_menu.obstacles_button)
	game_session.start_new_round(GameMode.Value.OBSTACLES, world_seed, difficulty, world_size)

func _on_first_direction_accepted() -> void:
	controls_tutorial.hide()
	_update_render_policy()

func _update_render_policy() -> void:
	var moving := (
		game_session.state == GameSession.State.PLAYING and not gameplay.is_waiting_for_input()
	)
	# Camera2D updates the canvas transform each frame even at a fixed position.
	camera_node.process_mode = Node.PROCESS_MODE_INHERIT if moving else Node.PROCESS_MODE_DISABLED
	OS.low_processor_usage_mode = not moving
	if SettingsService.supports_gameplay_fps_limit():
		var max_fps := _previous_max_fps
		if moving and settings_service.limit_gameplay_fps:
			max_fps = SettingsService.LIMITED_GAMEPLAY_FPS
			if _previous_max_fps > 0:
				max_fps = mini(_previous_max_fps, max_fps)
		Engine.max_fps = max_fps

func _on_joy_connection_changed(_device: int, connected: bool) -> void:
	if not connected and _input_device == InputDevice.CONTROLLER:
		game_session.pause_round()

func _on_session_state_changed(old_state: GameSession.State, new_state: GameSession.State) -> void:
	if _results_delay != null:
		_results_delay.kill()
		_results_delay = null
	_update_render_policy()
	snake_input_adapter.set_enabled(new_state == GameSession.State.PLAYING)
	match new_state:
		GameSession.State.MAIN_MENU:
			_retry_failed_saves()
			ui_state_manager.change_state(UIStateManager.UIState.MAIN_MENU)
		GameSession.State.PLAYING:
			if old_state == GameSession.State.PAUSED:
				gameplay.hold_after_pause()
			else:
				camera_node.reset_camera()
			ui_state_manager.change_state(UIStateManager.UIState.GAMEPLAY)
		GameSession.State.PAUSED:
			pause_menu.show_round(game_session.current_mode, game_session.get_round_label())
			ui_state_manager.change_state(UIStateManager.UIState.PAUSED)
		GameSession.State.GAME_OVER:
			game_over_panel.show_result(
				game_session.current_score,
				gameplay.get_round_result(),
				game_session.current_mode,
				game_session.new_personal_best,
				game_session.get_best_score(),
				game_session.get_round_label()
			)
			if ui_state_manager.current_state == UIStateManager.UIState.GAMEPLAY:
				_results_delay = create_tween()
				_results_delay.tween_interval(RESULTS_DELAY)
				_results_delay.tween_callback(_show_results)
			else:
				# A board with no room for food ends before it is ever shown.
				_show_results()

func _show_results() -> void:
	ui_state_manager.change_state(UIStateManager.UIState.GAME_OVER)

func _publish_screen() -> void:
	# A canvas has no elements to inspect. Browser checks read the screen here.
	if OS.has_feature("web"):
		var page = JavaScriptBridge.get_interface("document").documentElement
		page.dataset.snakeScreen = ui_state_manager.get_state_name()

func _on_ui_state_changed(_old_state: int, new_state: int) -> void:
	_publish_screen()
	ui_layer.set_gameplay_pause_visible(new_state == UIStateManager.UIState.GAMEPLAY)
	save_notice.set_in_menu(new_state != UIStateManager.UIState.GAMEPLAY)
	controls_tutorial.visible = new_state == UIStateManager.UIState.GAMEPLAY and gameplay.is_waiting_for_input()
	match new_state:
		ui_state_manager.UIState.GAMEPLAY:
			ui_background.visible = false
			gameplay_hud.visible = true
			game_world.visible = true
			_update_cursor_visibility()
		ui_state_manager.UIState.MAIN_MENU:
			ui_background.visible = false
			gameplay_hud.visible = false
			game_world.visible = false
			_update_cursor_visibility()
		ui_state_manager.UIState.PAUSED:
			ui_background.color.a = PAUSE_SCRIM_ALPHA
			ui_background.visible = true
			gameplay_hud.visible = true
			_update_cursor_visibility()
		ui_state_manager.UIState.GAME_OVER:
			gameplay_hud.visible = false
			game_world.visible = gameplay.model != null
			ui_background.color.a = RESULT_SCRIM_ALPHA
			ui_background.visible = true
			_update_cursor_visibility()
		_:
			# Options can open over a paused round, where it needs the HUD's space.
			gameplay_hud.visible = false

func is_round_active() -> bool:
	return game_session.is_round_active()

func start_new_round() -> void:
	game_session.start_new_round(
		game_session.current_mode,
		game_session.current_world_seed,
		game_session.current_difficulty,
		game_session.current_world_size
	)

func get_current_ui_state() -> UIStateManager.UIState:
	return ui_state_manager.current_state

func _get_all_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	buttons.append_array(main_menu.get_buttons())
	buttons.append_array(layout_menu.get_buttons())
	buttons.append_array(options_menu.get_buttons())
	buttons.append_array(credits_screen.get_buttons())
	buttons.append_array(high_scores_menu.get_buttons())
	buttons.append_array(pause_menu.get_buttons())
	buttons.append_array(game_over_panel.get_buttons())
	buttons.append(gameplay_pause_button)
	return buttons

func _update_camera_motion() -> void:
	camera_node.set_reduced_motion(settings_service.reduced_motion)

## Shows the saved world size and difficulty wherever the player can change them.
func _update_round_choices() -> void:
	main_menu.set_obstacle_difficulty(settings_service.obstacle_difficulty)
	main_menu.world_size_selector.show_world_size(settings_service.world_size)
	layout_menu.show_difficulty(settings_service.obstacle_difficulty)
	layout_menu.show_world_size(settings_service.world_size)
	_update_best_scores()

func _on_high_scores_updated(_mode: GameMode.Value, _high_scores: Array[int]) -> void:
	_update_best_scores()

func _update_best_scores() -> void:
	# The menu shows the score to beat with the choices the next round will use.
	for mode in GameMode.ALL:
		main_menu.set_best_score(mode, game_session.get_high_scores(
			mode, settings_service.obstacle_difficulty, settings_service.world_size
		))

func _update_menu_focus() -> void:
	var current_state = ui_state_manager.current_state
	if current_state in ui_state_manager.focus_targets:
		ui_state_manager.focus_targets[current_state].grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if (
		event.is_action_pressed("up")
		or event.is_action_pressed("down")
		or event.is_action_pressed("left")
		or event.is_action_pressed("right")
	):
		if get_viewport().gui_get_focus_owner() == null:
			_update_menu_focus()
		return

	if not event.is_action_pressed("ui_cancel"):
		return

	match ui_state_manager.current_state:
		UIStateManager.UIState.MAIN_MENU:
			return
		UIStateManager.UIState.GAMEPLAY:
			game_session.pause_round()
		UIStateManager.UIState.PAUSED:
			game_session.resume_round()
		UIStateManager.UIState.GAME_OVER:
			game_session.return_to_menu()
		_:
			_close_submenu()

	get_viewport().set_input_as_handled()

func _on_scores_pressed() -> void:
	high_scores_menu.update_scores(
		game_session.get_all_high_scores(),
		ScoreTable.list_key(game_session.current_mode, game_session.current_difficulty),
		settings_service.world_size
	)
	ui_state_manager.change_state(ui_state_manager.UIState.HIGH_SCORES)

func _on_layouts_pressed() -> void:
	ui_state_manager.change_state(ui_state_manager.UIState.LAYOUTS)

func _on_options_pressed() -> void:
	ui_state_manager.change_state(ui_state_manager.UIState.OPTIONS_MENU)

func _on_credits_pressed() -> void:
	ui_state_manager.change_state(ui_state_manager.UIState.CREDITS_SCREEN)

func _quit_game() -> void:
	if _quitting:
		return
	_quitting = true
	if game_session.is_round_active():
		# Closing the window ends the round like End Run, so its score counts.
		game_session.return_to_menu()
	else:
		_retry_failed_saves()
	await audio_service.drain_for_quit()
	get_tree().quit()

func _retry_failed_saves() -> void:
	high_score_store.tracked_save.retry()
	settings_service.tracked_save.retry()

func _on_quit_to_menu_pressed() -> void:
	game_session.return_to_menu()

func _on_restart_pressed() -> void:
	start_new_round()

func _on_new_layout_pressed() -> void:
	_start_obstacles(
		WorldSeed.roll(game_session.current_world_seed),
		game_session.current_difficulty,
		game_session.current_world_size
	)

func _close_submenu() -> void:
	if game_session.is_round_paused():
		ui_state_manager.change_state(UIStateManager.UIState.PAUSED, pause_menu.options_button)
		return
	var opener: Control
	match ui_state_manager.current_state:
		UIStateManager.UIState.LAYOUTS:
			opener = main_menu.layouts_button
		UIStateManager.UIState.OPTIONS_MENU:
			opener = main_menu.options_button
		UIStateManager.UIState.CREDITS_SCREEN:
			opener = main_menu.credits_button
		UIStateManager.UIState.HIGH_SCORES:
			opener = main_menu.scores_button
	ui_state_manager.change_state(UIStateManager.UIState.MAIN_MENU, opener)

func reset_high_scores() -> void:
	game_session.clear_high_scores()

func _on_score_updated(new_score: int) -> void:
	score_display_label.text = "Score: " + str(new_score)
	_update_mode_label()

func _update_mode_label() -> void:
	var label_text := GameMode.display_name(game_session.current_mode)
	if game_session.current_mode == GameMode.Value.PITFALL and gameplay.model != null:
		var remaining := gameplay.model.foods_until_next_pit()
		label_text += "  •  Next pit in %d %s" % [remaining, "meal" if remaining == 1 else "meals"]
	elif game_session.current_mode == GameMode.Value.OBSTACLES:
		label_text += "  •  %s" % ObstacleDifficulty.display_name(game_session.current_difficulty)
	mode_display_label.text = label_text

func _on_window_resize() -> void:
	_update_game_area()
	camera_node.fit_to_viewport()
