class_name LayoutMenu
extends ScrollContainer

## Sets the world size and difficulty, and previews the walls a seed builds before
## an Obstacles round.

signal play_requested(world_seed: int)
signal difficulty_chosen(difficulty: ObstacleDifficulty.Value)
signal layouts_closed

const SHARE_HINT := "These three choices always build the same walls."
const DIGIT_HINT := "Up and down change the digit. Left and right move."

@onready var preview: BoardPreview = %Preview
@onready var world_size_selector: WorldSizeSelector = %WorldSizeSelector
@onready var difficulty_selector: OptionButton = %DifficultySelector
@onready var seed_input: LineEdit = %SeedInput
@onready var shuffle_button: Button = %ShuffleButton
@onready var hint_label: Label = %SeedHint
@onready var play_button: Button = %PlayButton
@onready var back_button: Button = %BackButton

var world_seed := WorldSeed.roll()
var difficulty := ObstacleDifficulty.DEFAULT

var _rules: GameRules
## The digit a controller is changing, or -1.
var _digit := -1
var _stick_held := false

func _ready() -> void:
	for value in ObstacleDifficulty.ALL:
		difficulty_selector.add_item(ObstacleDifficulty.display_name(value), value)
	difficulty_selector.item_selected.connect(_on_difficulty_selected)
	show_difficulty(difficulty)
	world_size_selector.world_size_chosen.connect(func(_size: WorldSize.Value) -> void: _update_preview())
	seed_input.text_changed.connect(_on_seed_text_changed)
	seed_input.text_submitted.connect(func(_text: String) -> void: _play())
	seed_input.focus_exited.connect(_on_seed_input_left)
	shuffle_button.pressed.connect(func() -> void: show_seed(WorldSeed.roll(world_seed)))
	play_button.pressed.connect(_play)
	back_button.pressed.connect(layouts_closed.emit)
	show_seed(world_seed)

func configure(rules: GameRules) -> void:
	_rules = rules
	_update_preview()

func show_difficulty(value: ObstacleDifficulty.Value) -> void:
	difficulty_selector.select(difficulty_selector.get_item_index(value))
	if value != difficulty:
		difficulty = value
		_update_preview()

func show_world_size(world_size: WorldSize.Value) -> void:
	if world_size != world_size_selector.get_world_size():
		world_size_selector.show_world_size(world_size)
		_update_preview()

func _on_difficulty_selected(_index: int) -> void:
	show_difficulty(difficulty_selector.get_selected_id() as ObstacleDifficulty.Value)
	difficulty_chosen.emit(difficulty)

func show_seed(value: int) -> void:
	world_seed = value
	seed_input.text = str(value)
	_update_preview()

func _play() -> void:
	play_requested.emit(world_seed)

func _on_seed_text_changed(text: String) -> void:
	var digits := WorldSeed.digits_in(text)
	if digits != text:
		seed_input.text = digits
		seed_input.caret_column = digits.length()
	# An empty field keeps the last layout, so Play always has one to start.
	if not digits.is_empty():
		world_seed = WorldSeed.parse(digits)
		_update_preview()

func _on_seed_input_left() -> void:
	_stop_changing_digits()
	seed_input.text = str(world_seed)

func _update_preview() -> void:
	if _rules == null:
		return
	var rules := _rules.for_world(world_size_selector.get_world_size())
	var walls: Array[Vector2i] = []
	walls.assign(ObstaclePatternGenerator.generate(
		rules.board_size_cells(), rules.spawn_cell(), world_seed, difficulty
	).cells)
	preview.show_walls(rules.board_size_cells(), rules.spawn_cell(), walls)

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		_handle_key(event)
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_handle_joypad(event)

func _handle_key(event: InputEventKey) -> void:
	if not event.pressed:
		return
	if seed_input.is_editing():
		# A one-line editor keeps these keys, but here they should leave the field.
		if event.is_action_pressed(&"ui_up") or event.is_action_pressed(&"ui_down"):
			seed_input.unedit()
	elif event.unicode >= KEY_0 and event.unicode <= KEY_9:
		# Typing a number anywhere on this screen starts a new seed.
		seed_input.grab_focus()
		seed_input.edit()
		seed_input.select_all()

func _handle_joypad(event: InputEvent) -> void:
	if not seed_input.has_focus():
		return
	if event is InputEventJoypadMotion:
		var was_held := _stick_held
		_stick_held = _joypad_direction(event) != Vector2i.ZERO
		if was_held and _digit >= 0:
			get_viewport().set_input_as_handled()
			return
	if _digit < 0:
		if event.is_action_pressed(&"ui_accept"):
			_change_digits_from(0)
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"ui_cancel"):
		_stop_changing_digits()
		return
	var direction := _joypad_direction(event)
	if direction.x != 0:
		_change_digits_from(clampi(_digit + direction.x, 0, seed_input.text.length() - 1))
	elif direction.y != 0:
		var text := seed_input.text
		text[_digit] = str(posmod(text[_digit].to_int() - direction.y, 10))
		seed_input.text = text
		_on_seed_text_changed(text)
		_change_digits_from(_digit)

func _joypad_direction(event: InputEvent) -> Vector2i:
	return Vector2i(
		int(event.is_action_pressed(&"ui_right")) - int(event.is_action_pressed(&"ui_left")),
		int(event.is_action_pressed(&"ui_down")) - int(event.is_action_pressed(&"ui_up"))
	)

func _change_digits_from(digit: int) -> void:
	if _digit < 0:
		if seed_input.is_editing():
			seed_input.unedit()
		seed_input.text = seed_input.text.lpad(str(WorldSeed.ROLL_MAX).length(), "0")
		hint_label.text = DIGIT_HINT
	_digit = digit
	seed_input.select(digit, digit + 1)

func _stop_changing_digits() -> void:
	if _digit < 0:
		return
	_digit = -1
	seed_input.deselect()
	seed_input.text = str(world_seed)
	hint_label.text = SHARE_HINT

func get_buttons() -> Array[Button]:
	return [world_size_selector, difficulty_selector, shuffle_button, play_button, back_button]

func get_default_focus() -> Button:
	return play_button
