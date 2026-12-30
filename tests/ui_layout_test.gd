extends SceneTree

const MAIN := preload("res://scenes/main/main.tscn")
var check := TestAssertions.new()
var files := TestFiles.new()

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		# This suite waits for layout frames. Keep player-facing idle pacing in native runs.
		OS.low_processor_usage_mode_sleep_usec = 1000
	call_deferred("_run")

func _run() -> void:
	var capture_dir := "" if DisplayServer.get_name() == "headless" else OS.get_environment("SNAKE_UI_CAPTURE_DIR")
	var main := MAIN.instantiate() as Main
	(main.get_node("Services/HighScoreStore") as HighScoreStore).save_path = files.path("scores.dat")
	var settings := main.get_node("Services/SettingsService") as SettingsService
	settings.settings_path = files.path("settings.cfg")
	settings.legacy_settings_path = files.path("legacy.dat")
	root.size = Vector2i(844, 390)
	root.add_child(main)
	main.ui_state_manager.set_reduced_motion(true)
	main.game_session.start_new_round(GameMode.Value.PITFALL)
	for frame in 8:
		await process_frame
	check.expect_true(main.gameplay_hud.size.y <= 42.0, "the landscape HUD shrinks after the first label wrap settles")
	main.game_session.return_to_menu()
	var sizes: Array[Vector2i] = [Vector2i(390, 844), Vector2i(844, 390), Vector2i(320, 568), Vector2i(800, 600), Vector2i(1280, 720), Vector2i(800, 410), Vector2i(820, 390), Vector2i(1280, 480)]
	# KDE may constrain oversized native windows, changing the requested aspect.
	# Headless coverage can exercise the full ultrawide size at every density.
	if DisplayServer.get_name() == "headless":
		sizes.append(Vector2i(2560, 1080))
	var longest_label := GameMode.round_label(
		GameMode.Value.OBSTACLES, WorldSeed.MAX_VALUE, ObstacleDifficulty.Value.EXPERT, WorldSize.Value.LARGE
	)
	for density in [1.0, 1.35, 2.0]:
		for dimensions in sizes:
			root.size = Vector2i(Vector2(dimensions) * density)
			for frame in 5:
				await process_frame
			var layer := main.get_node("UILayer") as ResponsiveUILayer
			if density == 1.0:
				check.expect_true(main.main_menu.size.distance_to(root.get_visible_rect().size / layer.scale) <= 2.0, "automatic resize fits the viewport")
				check.expect_true(main.main_menu.position.length() <= 1.0, "automatic resize retains the menu origin")
			layer.fit_to_viewport(density)
			for frame in 5:
				await process_frame
			var pixel_scale: float = root.get_stretch_transform().get_scale().x * layer.scale.x / density
			print("UI dimensions: ", dimensions, " viewport: ", root.get_visible_rect().size, " density: ", density, " CSS UI scale: ", pixel_scale)
			check.expect_true(pixel_scale >= 0.99, "menu text never shrinks below authored pixels")
			for state in main.ui_state_manager.ui_elements:
				main.ui_state_manager.change_state(state)
				var menu := main.ui_state_manager.ui_elements[state] as ScrollContainer
				if menu is PauseMenu:
					menu.show_round(GameMode.Value.OBSTACLES, longest_label)
				if menu is GameOverPanel:
					menu.show_result(20, SnakeGame.StepResult.FILLED_BOARD, GameMode.Value.OBSTACLES, true, 20, longest_label)
				for frame in 5:
					await process_frame
				if menu is GameOverPanel and dimensions == Vector2i(1280, 720):
					check.expect_equal(menu.title_label.get_line_count(), 1, "the desktop completion heading fits on one line")
				if not capture_dir.is_empty():
					await _capture_ui(capture_dir.path_join("%dx%d-%s-dpi%s.png" % [dimensions.x, dimensions.y, menu.name, density]))
				var panel := menu.get_node("Content/PanelContainer") as Control
				var layout := panel.get_node("MarginContainer/MenuLayout") as ResponsiveMenuLayout
				var primary := layout.get_node("Primary") as Control
				var actions := layout.get_node("Actions") as Control
				var expect_wide: bool = dimensions.x >= 720 and (
					menu is MainMenu or menu is LayoutMenu or menu is OptionsMenu or dimensions.x >= dimensions.y * 2
				)
				check.expect_equal(not layout.vertical, expect_wide, "aspect ratio selects layout: %s at %s" % [menu.name, dimensions])
				if expect_wide:
					check.expect_true(primary.position.x + primary.size.x < actions.position.x, "wide menu groups sit side by side: %s" % menu.name)
					check.expect_true(panel.size.y <= menu.size.y + 1.0, "wide menu fits without scrolling: %s at %s" % [menu.name, dimensions])
				else:
					check.expect_true(primary.position.y + primary.size.y < actions.position.y, "regular menu groups stack: %s" % menu.name)
				check.expect_true(menu.position.length() <= 1.0, "menu origin survives minimum-size changes: %s at %s (%s)" % [menu.name, dimensions, menu.position])
				check.expect_true(panel.size.x <= menu.size.x + 1.0, "panel fits width: %s at %s (%s vs %s)" % [menu.name, dimensions, panel.size, menu.size])
				var focus_targets: Array[Control] = []
				focus_targets.assign(menu.get_buttons())
				if menu is OptionsMenu:
					focus_targets.append_array(menu.volume_sliders.values())
				if menu is LayoutMenu:
					focus_targets.append(menu.seed_input)
				for button in focus_targets:
					for path in [button.focus_neighbor_top, button.focus_neighbor_bottom]:
						if not path.is_empty():
							check.expect_true(button.get_node_or_null(path) is Control, "focus neighbor resolves: %s/%s" % [menu.name, button.name])
					check.expect_true(button.size.y * pixel_scale >= 43.9, "44px target: %s at %s" % [button.name, dimensions])
					button.grab_focus()
					for frame in 3:
						await process_frame
					var top: float = button.global_position.y
					# Scroll offsets are integers while stretch/centering can be fractional.
					check.expect_true(top >= -2.0 and top + button.size.y <= menu.size.y + 2.0, "focused button scrolls into view: %s/%s at %s" % [menu.name, button.name, dimensions])
				if menu is OptionsMenu:
					menu.reset_settings_button.grab_focus()
					for frame in 3:
						await process_frame
					_click(menu.reset_settings_button)
					for frame in 5:
						await process_frame
					var dialog := menu.get_child(menu.get_child_count() - 1) as ConfirmationDialog
					check.expect_true(dialog != null and dialog.visible, "pointer opens reset confirmation")
					if dialog != null:
						check.expect_equal(dialog.gui_get_focus_owner(), dialog.get_cancel_button(), "reset confirmation focuses Cancel")
						check.expect_true((Vector2(dialog.position) + Vector2(dialog.size) / 2.0).distance_to(root.get_visible_rect().size / 2.0) <= 2.0, "dialog stays centered after minimum size settles")
						var dialog_scale: float = root.get_stretch_transform().get_scale().x * dialog.content_scale_factor / density
						check.expect_true(dialog_scale >= 0.99, "dialog text retains CSS pixel size")
						check.expect_true(dialog.size.x * root.get_stretch_transform().get_scale().x / density <= dimensions.x, "dialog fits narrow viewport")
						check.expect_true(dialog.get_cancel_button().size.y * dialog_scale >= 43.9, "dialog cancel has 44px target")
						check.expect_true(dialog.get_ok_button().size.x * dialog_scale >= 43.9, "dialog OK has 44px width")
						var resized := Vector2i(320, 568) if dimensions.x > 600 else Vector2i(1280, 720)
						root.size = Vector2i(Vector2(resized) * density)
						for frame in 5:
							await process_frame
						layer.fit_to_viewport(density)
						for frame in 5:
							await process_frame
						check.expect_true(is_equal_approx(dialog.content_scale_factor, layer.scale.x), "open dialog follows menu scale after resize")
						check.expect_true(dialog.size.x <= root.get_visible_rect().size.x, "open dialog fits after resize")
						check.expect_true((Vector2(dialog.position) + Vector2(dialog.size) / 2.0).distance_to(root.get_visible_rect().size / 2.0) <= 2.0, "open dialog recenters after resize")
						dialog.get_ok_button().grab_focus()
						var cancel := InputEventJoypadButton.new()
						cancel.button_index = JOY_BUTTON_B
						cancel.pressed = true
						dialog.push_input(cancel, true)
						await process_frame
						check.expect_false(is_instance_valid(dialog), "gamepad Back dismisses the confirmation")
						check.expect_equal(root.gui_get_focus_owner(), menu.reset_settings_button, "cancel restores focus to the reset control")
						root.size = Vector2i(Vector2(dimensions) * density)
						for frame in 5:
							await process_frame
						layer.fit_to_viewport(density)
						for frame in 5:
							await process_frame

			# In short windows the choices cover their button, so the click that opens
			# them must not also pick the one under the pointer.
			for case in [
				[UIStateManager.UIState.MAIN_MENU, main.main_menu.world_size_selector, "WorldSizePopup"],
				[UIStateManager.UIState.HIGH_SCORES, main.high_scores_menu.mode_selector, "ModePopup"],
				[UIStateManager.UIState.HIGH_SCORES, main.high_scores_menu.world_size_selector, "ScoreSizePopup"],
				[UIStateManager.UIState.LAYOUTS, main.layout_menu.world_size_selector, "LayoutSizePopup"],
				[UIStateManager.UIState.LAYOUTS, main.layout_menu.difficulty_selector, "DifficultyPopup"],
			]:
				main.ui_state_manager.change_state(case[0])
				for frame in 5:
					await process_frame
				var selector: OptionButton = case[1]
				var selected := selector.selected
				selector.grab_focus()
				for frame in 3:
					await process_frame
				_click(selector)
				for frame in 3:
					await process_frame
				var popup := selector.get_popup()
				check.expect_true(popup.visible, "%s opens through pointer input at %s" % [case[2], dimensions])
				check.expect_equal(selector.selected, selected, "opening %s picks nothing" % case[2])
				check.expect_true(popup.get_theme_constant("v_separation") >= 24, "choices retain usable vertical spacing")
				check.expect_true(popup.position.y >= 0 and popup.position.y + popup.size.y <= root.get_visible_rect().size.y, "%s fits the window at %s" % [case[2], dimensions])
				if not capture_dir.is_empty():
					await _capture_ui(capture_dir.path_join("%dx%d-%s-dpi%s.png" % [dimensions.x, dimensions.y, case[2], density]))
				popup.hide()
			main.layout_menu.show_seed(WorldSeed.MAX_VALUE)
			check.expect_true(main.layout_menu.preview.size.y > 100.0, "the layout preview stays readable at %s" % dimensions)
			main.ui_state_manager.change_state(UIStateManager.UIState.MAIN_MENU)
			for frame in 5:
				await process_frame
			if dimensions == Vector2i(320, 568):
				for menu in [main.main_menu, main.layout_menu]:
					var menu_panel := menu.get_node("Content/PanelContainer") as PanelContainer
					check.expect_true(menu_panel.size.y <= main.main_menu.size.y + 1.0, "portrait start screens fit without scrolling: %s" % menu.name)
			var start_button := main.main_menu.classic_button
			start_button.grab_focus()
			for frame in 3:
				await process_frame
			_click(start_button)
			for frame in 3:
				await process_frame
			check.expect_equal(main.game_session.state, GameSession.State.PLAYING, "one click starts a round through the scaled menu")
			var tutorial := main.controls_tutorial
			check.expect_true(tutorial.visible, "the tutorial is visible before the first turn")
			check.expect_true(tutorial.size.is_equal_approx(root.get_visible_rect().size / layer.scale), "the tutorial fits the responsive UI")
			var hint := main.first_move_hint.get_parent() as PanelContainer
			var hint_rect := hint.get_global_rect()
			check.expect_true(Rect2(Vector2.ZERO, tutorial.size).grow(1.0).encloses(hint_rect), "the first-move prompt fits the viewport: %s in %s" % [hint_rect, tutorial.size])
			var hud_rect := main.gameplay_hud.get_rect()
			check.expect_false(hint_rect.intersects(hud_rect), "the first-move prompt clears the HUD")
			if dimensions == Vector2i(800, 410):
				check.expect_true(hint_rect.position.x >= hud_rect.end.x, "the first-move prompt stays inline at 800px in landscape")
			var pause_button := main.gameplay_pause_button
			check.expect_false(hint_rect.intersects(pause_button.get_rect()), "the first-move prompt clears Pause")
			check.expect_false(hud_rect.intersects(pause_button.get_rect()), "the HUD clears Pause")
			_expect_board_in_view(main, layer, dimensions)
			if not capture_dir.is_empty():
				await _capture_ui(capture_dir.path_join("%dx%d-Ready-dpi%s.png" % [dimensions.x, dimensions.y, density]))
			_key(KEY_P)
			check.expect_false(tutorial.visible, "pausing hides the tutorial")
			_key(KEY_P)
			check.expect_true(tutorial.visible, "resuming before the first turn restores the tutorial")
			_key(KEY_RIGHT)
			check.expect_false(tutorial.visible, "the first turn hides the tutorial")
			await physics_frame
			_key(KEY_P)
			check.expect_equal(main.game_session.state, GameSession.State.PAUSED, "P pauses through engine event routing")
			var paused_tick := main.gameplay.model.tick_count
			var paused_time := main.gameplay.time_since_tick
			for frame in 5:
				await physics_frame
			check.expect_equal(main.gameplay.model.tick_count, paused_tick, "paused frames retain the model tick")
			check.expect_equal(main.gameplay.time_since_tick, paused_time, "paused frames retain visual interpolation")
			_key(KEY_P)
			check.expect_equal(main.game_session.state, GameSession.State.PLAYING, "P resumes through engine event routing")
			check.expect_false(tutorial.visible, "resuming after a turn keeps the tutorial hidden")
			check.expect_true(pause_button.visible, "pointer pause is available during gameplay")
			check.expect_true(pause_button.size.y * pixel_scale >= 43.9, "pointer pause has a 44px target")
			_click(pause_button)
			check.expect_equal(main.game_session.state, GameSession.State.PAUSED, "pointer pauses through engine event routing")
			check.expect_false(pause_button.visible, "the in-game pause control leaves the pause menu unobstructed")
			for frame in 5:
				await process_frame
			_click(main.pause_menu.menu_button)
			await process_frame
			check.expect_equal(main.game_session.state, GameSession.State.MAIN_MENU, "pointer returns to the menu after pause")
			for world_size in [WorldSize.Value.SMALL, WorldSize.Value.LARGE]:
				main.game_session.start_new_round(GameMode.Value.CLASSIC, 0, ObstacleDifficulty.DEFAULT, world_size)
				for frame in 3:
					await process_frame
				_expect_board_in_view(main, layer, dimensions)
				main.game_session.return_to_menu()
	# Reflow the live seed editor in both directions without recreating controls.
	main.ui_state_manager.change_state(UIStateManager.UIState.LAYOUTS)
	main.layout_menu.show_seed(123456)
	var seed_input := main.layout_menu.seed_input
	seed_input.grab_focus()
	for dimensions in [Vector2i(844, 390), Vector2i(390, 844), Vector2i(1280, 480)]:
		root.size = dimensions
		for frame in 8:
			await process_frame
		check.expect_equal(root.gui_get_focus_owner(), seed_input, "resize retains seed input focus")
		check.expect_equal(main.layout_menu.world_seed, 123456, "resize retains seed")
	_key(KEY_DOWN)
	await process_frame
	check.expect_equal(root.gui_get_focus_owner(), main.layout_menu.play_button, "Down moves from the seed to Play")
	main.ui_state_manager.change_state(UIStateManager.UIState.MAIN_MENU, main.main_menu.layouts_button)
	_key(KEY_TAB)
	await process_frame
	check.expect_equal(root.gui_get_focus_owner(), main.main_menu.world_size_selector, "Tab advances from the modes to the other menu choices")
	await _expect_menu_arrow_navigation(main)
	await _expect_board_stays_visible_after_resize(main)
	# Let the final 50 ms focus cue finish before tearing down the native mixer.
	await create_timer(0.1).timeout
	main.free()
	await process_frame
	files.cleanup()
	check.finish(self, "UI layout test")

## Every main-menu button must be reachable with only the arrow keys.
func _expect_menu_arrow_navigation(main: Main) -> void:
	for dimensions in [Vector2i(800, 600), Vector2i(390, 844)]:
		root.size = dimensions
		for frame in 8:
			await process_frame
		var pending: Array[Control] = [main.main_menu.classic_button]
		var reached: Array[Control] = [main.main_menu.classic_button]
		while not pending.is_empty():
			var origin: Control = pending.pop_back()
			for key in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
				origin.grab_focus()
				_key(key)
				var target := root.gui_get_focus_owner()
				if target not in reached:
					reached.append(target)
					pending.append(target)
		for button in main.main_menu.get_buttons():
			check.expect_true(button in reached, "arrow keys reach %s at %s" % [button.name, dimensions])
	var menu := main.main_menu
	for step: Array in [
		[Vector2i(1000, 800), menu.world_size_selector, KEY_LEFT, menu.classic_button],
		[Vector2i(1000, 800), menu.world_size_selector, KEY_DOWN, menu.scores_button],
		[Vector2i(1000, 800), menu.options_button, KEY_LEFT, menu.pitfall_button],
		[Vector2i(390, 844), menu.layouts_button, KEY_DOWN, menu.world_size_selector],
		[Vector2i(390, 844), menu.world_size_selector, KEY_DOWN, menu.scores_button],
		[Vector2i(390, 844), menu.scores_button, KEY_RIGHT, menu.options_button],
		[Vector2i(390, 844), menu.options_button, KEY_LEFT, menu.scores_button],
	]:
		root.size = step[0]
		for frame in 8:
			await process_frame
		step[1].grab_focus()
		_key(step[2])
		check.expect_equal(
			root.gui_get_focus_owner(), step[3],
			"%s moves from %s to the control beside it at %s" % [OS.get_keycode_string(step[2]), step[1].name, step[0]]
		)

func _expect_board_in_view(main: Main, layer: ResponsiveUILayer, dimensions: Vector2i) -> void:
	var board := main.play_area_background
	var board_rect := board.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, board.size)
	var world := "%s world at %s" % [WorldSize.display_name(main.game_session.current_world_size), dimensions]
	check.expect_true(root.get_visible_rect().encloses(board_rect), "the window shows the whole %s" % world)
	check.expect_true(board_rect.position.y >= layer.gameplay_top_inset(), "the HUD stays above the %s" % world)
	var pause_button := main.gameplay_pause_button
	var pause_rect := pause_button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, pause_button.size)
	check.expect_false(board_rect.intersects(pause_rect), "Pause covers none of the %s" % world)

func _capture_ui(path: String) -> void:
	# A settled screen may never redraw without an explicit capture request.
	RenderingServer.force_draw.call_deferred()
	await RenderingServer.frame_post_draw
	check.expect_equal(root.get_texture().get_image().save_png(path), OK, "save layout capture")

func _expect_board_stays_visible_after_resize(main: Main) -> void:
	root.size = Vector2i(1280, 480)
	for frame in 5:
		await process_frame
	main.game_session.start_new_round(GameMode.Value.CLASSIC)
	var camera_rules := main.game_rules.duplicate() as GameRules
	camera_rules.camera_look_ahead_cells = 100.0
	camera_rules.camera_smoothing = 1.0
	main.camera_node.configure(camera_rules, main.gameplay)
	main.gameplay.request_direction(Vector2i.RIGHT)
	for frame in 5:
		await physics_frame
	var wide_camera_x := main.camera_node.position.x
	main.game_session.pause_round()
	root.size = Vector2i(320, 568)
	for frame in 5:
		await process_frame
	var board := main.play_area_background
	var border := board.get_theme_stylebox("panel") as StyleBoxFlat
	var outline := Rect2(Vector2.ZERO, board.size).grow(border.get_expand_margin(SIDE_LEFT))
	var visible_board := board.get_global_transform_with_canvas() * outline
	check.expect_true(main.camera_node.position.x < wide_camera_x, "a narrower window reduces camera travel even while paused")
	check.expect_true(root.get_visible_rect().grow(1.0).encloses(visible_board), "camera travel keeps the board outline inside the viewport")
	main.game_session.return_to_menu()

func _click(control: Control) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = control.get_global_transform_with_canvas() * (control.size / 2.0)
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate() as InputEventMouseButton
	event.pressed = false
	root.push_input(event, true)

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate() as InputEventKey
	event.pressed = false
	root.push_input(event, true)
