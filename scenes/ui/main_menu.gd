class_name MainMenu
extends ScrollContainer

signal start_requested(mode: GameMode.Value)
signal layouts_requested
signal scores_requested
signal options_requested
signal credits_requested
signal quit_requested

@onready var classic_button: ModeButton = %ClassicButton
@onready var pitfall_button: ModeButton = %PitfallButton
@onready var obstacles_button: ModeButton = %ObstaclesButton
@onready var layouts_button: Button = %LayoutsButton
@onready var world_size_selector: WorldSizeSelector = %WorldSizeSelector
@onready var scores_button: Button = %ScoresButton
@onready var options_button: Button = %OptionsButton
@onready var credits_button: Button = %CreditsButton
@onready var quit_button: Button = %QuitButton
@onready var _menu_layout: ResponsiveMenuLayout = $Content/PanelContainer/MarginContainer/MenuLayout
@onready var _secondary_actions: VBoxContainer = %SecondaryActions

func _ready() -> void:
	for button: ModeButton in [classic_button, pitfall_button, obstacles_button]:
		button.pressed.connect(func() -> void: start_requested.emit(button.mode))
	layouts_button.pressed.connect(layouts_requested.emit)
	scores_button.pressed.connect(scores_requested.emit)
	options_button.pressed.connect(options_requested.emit)
	credits_button.pressed.connect(credits_requested.emit)
	quit_button.pressed.connect(quit_requested.emit)
	quit_button.visible = not OS.has_feature("web")
	_menu_layout.layout_changed.connect(_arrange_secondary_actions)
	_arrange_secondary_actions()

func set_pitfall_cadence(foods_per_pit: int) -> void:
	pitfall_button.set_description(
		"A new pit appears after every meal." if foods_per_pit == 1
		else "A new pit appears every %d meals." % foods_per_pit
	)

func set_obstacle_difficulty(difficulty: ObstacleDifficulty.Value) -> void:
	obstacles_button.set_description(
		"%s walls, new every time." % ObstacleDifficulty.display_name(difficulty)
	)

func set_best_score(mode: GameMode.Value, high_scores: Array[int]) -> void:
	get_mode_button(mode).set_best_score(0 if high_scores.is_empty() else high_scores[0])

func get_mode_button(mode: GameMode.Value) -> ModeButton:
	match mode:
		GameMode.Value.PITFALL:
			return pitfall_button
		GameMode.Value.OBSTACLES:
			return obstacles_button
		_:
			return classic_button

func _arrange_secondary_actions() -> void:
	# Browsers have no Quit button, so Credits fills its row there.
	var stacked := _menu_layout.vertical
	for row: BoxContainer in _secondary_actions.get_children():
		row.vertical = not stacked
	# The size picker is narrower than its row, so the nearest control to it, or to
	# the buttons below, is not always the one beside it.
	var beside_picker: Control = world_size_selector if stacked else classic_button
	world_size_selector.focus_neighbor_left = world_size_selector.get_path_to(beside_picker)
	world_size_selector.focus_neighbor_bottom = world_size_selector.get_path_to(scores_button)
	scores_button.focus_neighbor_right = scores_button.get_path_to(options_button if stacked else scores_button)
	options_button.focus_neighbor_left = options_button.get_path_to(scores_button if stacked else pitfall_button)

func get_buttons() -> Array[Button]:
	return [
		classic_button, pitfall_button, obstacles_button, layouts_button,
		world_size_selector, scores_button, options_button, credits_button, quit_button,
	]

func get_default_focus() -> Button:
	return classic_button
