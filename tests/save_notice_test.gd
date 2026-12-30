extends SceneTree

const MAIN := preload("res://scenes/main/main.tscn")
var check := TestAssertions.new()
var files := TestFiles.new()
var capture_dir := "" if DisplayServer.get_name() == "headless" else OS.get_environment("SNAKE_UI_CAPTURE_DIR")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await _expect_quiet_first_launch()
	await _expect_unreadable_saves_are_mentioned_once()
	await _expect_failed_saves_stay_visible_until_saved()
	files.cleanup()
	check.finish(self, "Save notice test")

func _create_main(name: String) -> Main:
	var main := MAIN.instantiate() as Main
	(main.get_node("Services/HighScoreStore") as HighScoreStore).save_path = files.path(name + "-scores.dat")
	var settings := main.get_node("Services/SettingsService") as SettingsService
	settings.settings_path = files.path(name + "-settings.cfg")
	settings.legacy_settings_path = files.path(name + "-legacy.dat")
	root.add_child(main)
	main.ui_state_manager.set_reduced_motion(true)
	return main

func _expect_quiet_first_launch() -> void:
	var main := _create_main("first")
	await process_frame
	check.expect_false(main.save_notice.visible, "a first launch shows no save message")
	main.start_new_round()
	main.game_session.end_round(10)
	check.expect_false(main.save_notice.visible, "a saved score shows no message")
	main.free()

func _expect_unreadable_saves_are_mentioned_once() -> void:
	for filename in ["damaged-scores.dat", "damaged-settings.cfg"]:
		FileAccess.open(files.path(filename), FileAccess.WRITE).close()
	var main := _create_main("damaged")
	await process_frame
	check.expect_true(main.save_notice.visible, "unreadable saves are mentioned on the main menu")
	check.expect_true(_notice_text(main).contains("read your saved scores and settings"), "one message covers both files")
	check.expect_true(main.main_menu.is_ancestor_of(root.gui_get_focus_owner()), "the message leaves menu focus alone")
	await _expect_notice_layout(main, "unreadable")
	main.start_new_round()
	check.expect_false(main.save_notice.visible, "the message leaves the board clear")
	main.game_session.end_round(0)
	main.game_session.return_to_menu()
	check.expect_false(main.save_notice.visible, "the message does not return after a round")
	main.free()

func _expect_failed_saves_stay_visible_until_saved() -> void:
	var main := _create_main("blocked")
	var score_path := main.high_score_store.save_path
	check.expect_equal(DirAccess.make_dir_absolute(score_path), OK, "block score saves")
	main.start_new_round()
	main.game_session.end_round(30)
	await create_timer(Main.RESULTS_DELAY + 0.1).timeout
	check.expect_true(main.game_over_panel.personal_best_label.visible, "the round sets a personal best")
	check.expect_true(main.save_notice.visible, "the results say the new best was not saved")
	check.expect_true(_notice_text(main).contains("save your scores"), "the message names the scores")
	await _expect_notice_layout(main, "unsaved")
	main.start_new_round()
	check.expect_false(main.save_notice.visible, "the next round stays clear")
	main.game_session.pause_round()
	check.expect_true(main.save_notice.visible, "the message returns with the pause menu")

	var settings_path := main.settings_service.settings_path
	check.expect_equal(DirAccess.make_dir_absolute(settings_path), OK, "block settings saves")
	main.settings_service.toggle_grid()
	check.expect_true(_notice_text(main).contains("scores and settings"), "a failed setting joins the same message")
	check.expect_equal(DirAccess.remove_absolute(score_path), OK, "unblock score saves")
	main.game_session.return_to_menu()
	check.expect_true(_notice_text(main).contains("save your settings"), "returning to the menu saves the scores")
	check.expect_equal(main.high_score_store.load_high_scores(), [30], "the personal best reaches the disk")
	check.expect_equal(DirAccess.remove_absolute(settings_path), OK, "unblock settings saves")
	main.settings_service.toggle_grid()
	check.expect_false(main.save_notice.visible, "the message leaves once everything is saved")
	main.free()

func _expect_notice_layout(main: Main, capture_name: String) -> void:
	var notice := main.save_notice
	var menu := main.ui_state_manager.ui_elements[main.get_current_ui_state()]
	for dimensions in [Vector2i(320, 568), Vector2i(844, 390), Vector2i(1280, 720), Vector2i(800, 600)]:
		root.size = dimensions
		for frame in 8:
			await process_frame
		var area := root.get_visible_rect().size / (main.ui_layer.scale)
		check.expect_true(Rect2(Vector2.ZERO, area).encloses(notice.get_rect()), "the message fits: %s in %s" % [notice.get_rect(), area])
		check.expect_true(notice.size.y >= notice.get_combined_minimum_size().y, "the message shows all its text at %s" % dimensions)
		check.expect_true(menu.position.y + menu.size.y <= notice.position.y, "the message never covers a menu at %s" % dimensions)
		if not capture_dir.is_empty():
			RenderingServer.force_draw.call_deferred()
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(capture_dir.path_join("notice-%s-%dx%d.png" % [capture_name, dimensions.x, dimensions.y]))

func _notice_text(main: Main) -> String:
	return (main.save_notice.get_node("Label") as Label).text
