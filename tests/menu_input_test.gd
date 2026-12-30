extends SceneTree

const LAYOUT_MENU := preload("res://scenes/ui/layout_menu.tscn")
const SCORES_MENU := preload("res://scenes/ui/high_scores_menu.tscn")
const OPTIONS_MENU := preload("res://scenes/ui/options_menu.tscn")
var check := TestAssertions.new()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_expect_seed_parsing()
	await _expect_seed_entry()
	await _expect_score_mode_starts_at_top()
	await _expect_volume_preview()
	check.finish(self, "Menu input test")

func _expect_seed_parsing() -> void:
	for case: Array in [["", 0], ["walls", 0], ["48213", 48213], ["Seed 48213", 48213], ["0", 1], ["00042", 42], ["9".repeat(1000), WorldSeed.MAX_VALUE]]:
		check.expect_equal(WorldSeed.parse(case[0]), case[1], "seed text %s" % case[0].left(12))
	var previous := 0
	for index in 500:
		var rolled := WorldSeed.roll(previous)
		check.expect_true(rolled >= WorldSeed.ROLL_MIN and rolled <= WorldSeed.ROLL_MAX, "a new seed has five digits")
		check.expect_true(rolled != previous, "a new seed differs from the last one")
		for digit in 10:
			check.expect_false(str(rolled).contains(str(digit).repeat(2)), "a new seed doubles no digit")
		previous = rolled

func _expect_seed_entry() -> void:
	root.size = Vector2i(800, 600)
	var menu := LAYOUT_MENU.instantiate() as LayoutMenu
	menu.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(menu)
	menu.configure(GameRules.new())
	var seeds: Array[int] = []
	menu.play_requested.connect(func(world_seed: int) -> void: seeds.append(world_seed))
	var line := menu.seed_input
	check.expect_equal(line.virtual_keyboard_type, LineEdit.KEYBOARD_TYPE_NUMBER, "the seed editor requests a numeric keypad")
	menu.play_button.grab_focus()
	await process_frame
	_key(KEY_ENTER)
	check.expect_equal(seeds, [menu.world_seed], "Enter plays the previewed layout right away")

	var walls_before := menu.preview.wall_cells.duplicate()
	menu.play_button.grab_focus()
	await _type("12345")
	check.expect_equal(menu.world_seed, 12345, "typing digits anywhere replaces the seed")
	check.expect_true(menu.preview.wall_cells != walls_before, "the preview follows the typed seed")
	_key(KEY_ENTER)
	check.expect_equal(seeds.back(), 12345, "Enter in the field plays the typed seed")

	menu.play_button.grab_focus()
	await _type("9".repeat(20))
	check.expect_equal(line.text, "9".repeat(9), "oversized typed seeds stop at nine digits")
	_key(KEY_DOWN)
	check.expect_equal(root.gui_get_focus_owner(), menu.play_button, "Down leaves the field for Play")
	_key(KEY_ENTER)
	check.expect_equal(seeds.back(), WorldSeed.MAX_VALUE, "oversized seeds start at the supported maximum")

	line.grab_focus()
	line.edit()
	line.clear()
	line.insert_text_at_caret("Seed 48213\n")
	line.text_changed.emit(line.text)
	check.expect_equal(line.text, "48213", "pasted text keeps only its digits")
	check.expect_equal(menu.world_seed, 48213, "a pasted seed is ready to play")
	line.clear()
	line.text_changed.emit("")
	menu.play_button.grab_focus()
	check.expect_equal(line.text, "48213", "leaving an empty field restores the last seed")

	menu.shuffle_button.pressed.emit()
	check.expect_true(menu.world_seed != 48213, "Shuffle picks another layout")
	check.expect_equal(line.text, str(menu.world_seed), "Shuffle shows the seed to share")
	menu.show_seed(48213)
	var chosen: Array[ObstacleDifficulty.Value] = []
	menu.difficulty_chosen.connect(func(difficulty: ObstacleDifficulty.Value) -> void: chosen.append(difficulty))
	walls_before = menu.preview.wall_cells.duplicate()
	var hard_item := menu.difficulty_selector.get_item_index(ObstacleDifficulty.Value.HARD)
	menu.difficulty_selector.select(hard_item)
	menu.difficulty_selector.item_selected.emit(hard_item)
	check.expect_equal(chosen, [ObstacleDifficulty.Value.HARD] as Array[ObstacleDifficulty.Value], "picking a difficulty reports it once")
	check.expect_equal(menu.world_seed, 48213, "changing the difficulty keeps the seed")
	check.expect_true(menu.preview.wall_cells != walls_before, "the preview follows the difficulty")
	var sizes: Array[WorldSize.Value] = []
	menu.world_size_selector.world_size_chosen.connect(func(world_size: WorldSize.Value) -> void: sizes.append(world_size))
	for world_size in [WorldSize.Value.SMALL, WorldSize.Value.LARGE]:
		var item := menu.world_size_selector.get_item_index(world_size)
		menu.world_size_selector.select(item)
		menu.world_size_selector.item_selected.emit(item)
		var rules := GameRules.new().for_world(world_size)
		check.expect_equal(menu.preview.board_size, rules.board_size_cells(), "the preview shows the chosen world")
		check.expect_equal(menu.preview.wall_cells, ObstaclePatternGenerator.generate(
			rules.board_size_cells(), rules.spawn_cell(), 48213, ObstacleDifficulty.Value.HARD
		).cells, "the preview builds the walls of the round it starts")
	check.expect_equal(sizes, [WorldSize.Value.SMALL, WorldSize.Value.LARGE] as Array[WorldSize.Value], "picking a world size reports it once")
	check.expect_equal(menu.world_seed, 48213, "changing the world size keeps the seed")
	menu.show_world_size(WorldSize.Value.NORMAL)
	check.expect_equal(menu.preview.board_size, GameRules.new().board_size_cells(), "a size saved elsewhere reaches the preview")
	check.expect_equal(sizes.size(), 2, "showing the saved size does not choose it again")
	_expect_controller_seed_entry(menu)
	menu.free()
	await process_frame

func _expect_controller_seed_entry(menu: LayoutMenu) -> void:
	var line := menu.seed_input
	line.grab_focus()
	_joypad(JOY_BUTTON_A)
	check.expect_equal(menu.hint_label.text, LayoutMenu.DIGIT_HINT, "A on the field explains how to change digits")
	_joypad(JOY_BUTTON_DPAD_UP)
	check.expect_equal(menu.world_seed, 58213, "Up raises the first digit")
	_joypad(JOY_BUTTON_DPAD_RIGHT)
	_joypad(JOY_BUTTON_DPAD_DOWN)
	check.expect_equal(menu.world_seed, 57213, "Right moves to the next digit and Down lowers it")
	_joypad(JOY_BUTTON_DPAD_RIGHT)
	_joypad(JOY_BUTTON_DPAD_RIGHT)
	_stick(1.0, JOY_AXIS_LEFT_Y)
	_stick(0.9, JOY_AXIS_LEFT_Y)
	check.expect_equal(menu.world_seed, 57203, "holding the stick changes a digit once")
	_stick(0.0, JOY_AXIS_LEFT_Y)
	_stick(1.0, JOY_AXIS_LEFT_Y)
	check.expect_equal(menu.world_seed, 57293, "a digit wraps from zero to nine")
	_stick(0.0, JOY_AXIS_LEFT_Y)
	check.expect_equal(root.gui_get_focus_owner(), line, "changing digits keeps focus on the field")
	_joypad(JOY_BUTTON_B)
	check.expect_equal(menu.hint_label.text, LayoutMenu.SHARE_HINT, "B finishes changing digits")
	_joypad(JOY_BUTTON_DPAD_DOWN)
	check.expect_equal(root.gui_get_focus_owner(), menu.play_button, "the D-pad navigates again afterward")
	menu.show_seed(7)
	line.grab_focus()
	_joypad(JOY_BUTTON_A)
	_joypad(JOY_BUTTON_DPAD_UP)
	check.expect_equal(menu.world_seed, 10007, "short seeds gain digits to change")
	_joypad(JOY_BUTTON_A)

func _expect_score_mode_starts_at_top() -> void:
	root.size = Vector2i(800, 600)
	var scores := SCORES_MENU.instantiate() as HighScoresMenu
	scores.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(scores)
	var classic: Array[int] = []
	var pitfall: Array[int] = []
	for index in 100:
		classic.append(1000 - index)
		pitfall.append(2000 - index)
	var small: Array[int] = [500, 400]
	scores.update_scores(
		{"classic": classic, "pitfall": pitfall, "pitfall_small": small}, "classic", WorldSize.Value.NORMAL
	)
	for frame in 5:
		await process_frame
	scores.scroll_container.scroll_vertical = 500
	var position := scores.scroll_container.scroll_vertical
	check.expect_true(position > 0, "the first score table can scroll")
	scores.back_button.grab_focus()
	_key(KEY_UP)
	check.expect_equal(root.gui_get_focus_owner(), scores.scroll_container, "Up from Back focuses the score list")
	check.expect_equal(scores.scroll_container.scroll_vertical, position, "moving focus onto the list keeps its position")
	_key(KEY_DOWN)
	check.expect_true(scores.scroll_container.scroll_vertical > position, "Down scrolls the focused list")
	check.expect_equal(root.gui_get_focus_owner(), scores.scroll_container, "scrolling keeps focus on the list")
	var controller := InputEventJoypadButton.new()
	controller.button_index = JOY_BUTTON_DPAD_UP
	controller.pressed = true
	root.push_input(controller, true)
	check.expect_equal(scores.scroll_container.scroll_vertical, position, "the D-pad scrolls the focused list")
	_key(KEY_RIGHT)
	check.expect_equal(root.gui_get_focus_owner(), scores.back_button, "Right leaves the middle of the list for Back")
	_key(KEY_UP)
	_key(KEY_LEFT)
	check.expect_equal(root.gui_get_focus_owner(), scores.mode_selector, "Left leaves the middle of the list for the mode picker")
	scores.mode_selector.show_popup()
	Input.action_press(&"ui_down")
	await create_timer(0.08).timeout
	Input.action_release(&"ui_down")
	check.expect_equal(scores.scroll_container.scroll_vertical, position, "mode picker input leaves the background table alone")
	scores.mode_selector.get_popup().hide()
	var pitfall_item := ScoreTable.LISTS.keys().find("pitfall")
	scores.mode_selector.select(pitfall_item)
	scores.mode_selector.item_selected.emit(pitfall_item)
	check.expect_equal(scores.scores_list.get_child_count(), 100, "switching modes replaces rows immediately")
	check.expect_equal(scores.scores_list.get_child(0).get_node("Score").text, "2000", "the new mode's highest score appears first")
	check.expect_equal(scores.scroll_container.scroll_vertical, 0, "each score table opens at rank one")
	scores.scroll_container.grab_focus()
	var repeated_up := InputEventKey.new()
	repeated_up.keycode = KEY_UP
	repeated_up.pressed = true
	repeated_up.echo = true
	root.push_input(repeated_up, true)
	check.expect_equal(root.gui_get_focus_owner(), scores.scroll_container, "a held key stops at the list boundary")
	_key(KEY_UP)
	check.expect_equal(root.gui_get_focus_owner(), scores.world_size_selector, "a new press at the top moves focus to the world size")
	_key(KEY_UP)
	check.expect_equal(root.gui_get_focus_owner(), scores.mode_selector, "the mode picker sits above the world size")
	_key(KEY_DOWN)
	check.expect_equal(root.gui_get_focus_owner(), scores.world_size_selector, "Down returns to the world size")
	_key(KEY_DOWN)
	check.expect_equal(root.gui_get_focus_owner(), scores.scroll_container, "Down again reaches the score list")
	var small_item := scores.world_size_selector.get_item_index(WorldSize.Value.SMALL)
	scores.world_size_selector.select(small_item)
	scores.world_size_selector.item_selected.emit(small_item)
	check.expect_equal(scores.scores_list.get_child_count(), 2, "a world size shows its own scores")
	check.expect_equal(scores.scores_list.get_child(0).get_node("Score").text, "500", "the mode stays when the size changes")
	var large_item := scores.world_size_selector.get_item_index(WorldSize.Value.LARGE)
	scores.world_size_selector.select(large_item)
	scores.world_size_selector.item_selected.emit(large_item)
	check.expect_equal((scores.scores_list.get_child(0) as Label).text, "No scores here yet", "an unplayed size says so")
	scores.free()

func _expect_volume_preview() -> void:
	var files := TestFiles.new()
	var settings := SettingsService.new()
	settings.settings_path = files.path("settings.cfg")
	settings.legacy_settings_path = files.path("settings.dat")
	var options := OPTIONS_MENU.instantiate() as OptionsMenu
	options.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(settings)
	root.add_child(options)
	options.set_settings_service(settings)
	var previews: Array[AudioService.Cue] = []
	options.volume_preview_requested.connect(func(cue: AudioService.Cue) -> void: previews.append(cue))
	var timer := options.get_node("VolumePreviewTimer") as Timer
	var overall := options.volume_sliders[AudioService.Cue.ALL]
	var movement := options.volume_sliders[AudioService.Cue.MOVEMENT]

	settings.set_effects_volume_db(-10.0)
	check.expect_equal(overall.value, -10.0, "settings updates synchronize the effects slider")
	check.expect_true(timer.is_stopped(), "settings synchronization schedules no preview")
	options.sound_button.grab_focus()
	await process_frame
	_key(KEY_DOWN)
	check.expect_equal(root.gui_get_focus_owner(), overall, "Down from Sound reaches the effects slider")
	_key(KEY_LEFT)
	_key(KEY_LEFT)
	check.expect_equal(settings.effects_volume_db, -12.0, "keyboard adjustment applies immediately")
	check.expect_equal(previews, [], "rapid adjustments wait for the slider to settle")
	if not timer.is_stopped():
		await timer.timeout
		await process_frame
	check.expect_equal(previews, [AudioService.Cue.ALL], "one preview plays after the last effects adjustment")

	var controller := InputEventJoypadButton.new()
	controller.button_index = JOY_BUTTON_DPAD_DOWN
	controller.pressed = true
	root.push_input(controller, true)
	check.expect_equal(root.gui_get_focus_owner(), movement, "the controller can reach the movement slider")
	_key(KEY_LEFT)
	_key(KEY_LEFT)
	check.expect_equal(settings.get_cue_volume_percent(AudioService.Cue.MOVEMENT), 90.0, "keyboard adjusts movement independently")
	check.expect_equal(settings.effects_volume_db, -12.0, "movement does not change overall gain")
	if not timer.is_stopped():
		await timer.timeout
		await process_frame
	check.expect_equal(previews, [AudioService.Cue.ALL, AudioService.Cue.MOVEMENT], "category changes preview the matching cue once")

	movement.value = 0.0
	check.expect_true(timer.is_stopped(), "turning off a category schedules no preview")

	_key(KEY_RIGHT)
	check.expect_false(timer.is_stopped(), "an adjustment queues a preview")
	options.process_mode = Node.PROCESS_MODE_DISABLED
	check.expect_true(timer.is_stopped(), "leaving Options cancels a pending preview")
	options.process_mode = Node.PROCESS_MODE_ALWAYS
	overall.grab_focus()
	settings.toggle_mute()
	_key(KEY_LEFT)
	check.expect_equal(settings.effects_volume_db, -13.0, "muted adjustments still update the setting")
	check.expect_true(timer.is_stopped(), "muted adjustments schedule no preview")
	options.free()
	settings.free()
	files.cleanup()

func _type(text: String) -> void:
	for character in text:
		_key(character.unicode_at(0), character.unicode_at(0))
		await process_frame

func _joypad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate() as InputEventJoypadButton
	event.pressed = false
	root.push_input(event, true)

func _stick(value: float, axis: JoyAxis) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	root.push_input(event, true)

func _key(code: int, unicode_value := 0) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.unicode = unicode_value
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate() as InputEventKey
	event.pressed = false
	root.push_input(event, true)
