extends SceneTree

## Kills a second process while it saves, then reads what it left behind.
const SaveFile = preload("res://services/save_file.gd")
# Large enough to catch a staged file before the writer publishes it.
const SAVE_BYTES := 4_000_000
const REQUIRED_INTERRUPTIONS := 3
const MAX_ATTEMPTS := 20
const WRITER_LIFETIME_MSEC := 10_000

var check := TestAssertions.new()

func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() == 1:
		_write_until_killed(arguments[0])
		quit()
	else:
		_interrupt_writers()

## Every byte of a save holds the same value, so a partial or mixed file is obvious.
func _save_of(value: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(SAVE_BYTES)
	data.fill(value)
	return data

func _is_complete(path: String) -> bool:
	var data := FileAccess.get_file_as_bytes(path)
	return data.size() == SAVE_BYTES and data.count(data[0]) == SAVE_BYTES

func _write_until_killed(path: String) -> void:
	var value := _first_byte(path)
	var deadline := Time.get_ticks_msec() + WRITER_LIFETIME_MSEC
	while Time.get_ticks_msec() < deadline:
		value = value % 255 + 1
		SaveFile.write(path, _save_of(value))

func _interrupt_writers() -> void:
	var files := TestFiles.new()
	var path := ProjectSettings.globalize_path(files.path("interrupted.dat"))
	var save := TrackedSave.new()
	save.write(path, _save_of(1))
	var interruptions := 0
	var attempts := 0
	while interruptions < REQUIRED_INTERRUPTIONS and attempts < MAX_ATTEMPTS and check.failure_count == 0:
		attempts += 1
		var staged_before := _staged_file_count(files.directory)
		var value_before := _first_byte(path)
		var writer := OS.create_process(OS.get_executable_path(), [
			"--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tests/save_interruption_test.gd", "--", path,
		])
		check.expect_true(writer > 0, "start a process that saves")
		var deadline := Time.get_ticks_msec() + WRITER_LIFETIME_MSEC
		while _first_byte(path) == value_before and Time.get_ticks_msec() < deadline:
			OS.delay_msec(5)
		check.expect_true(Time.get_ticks_msec() < deadline, "the writer publishes a save before it is stopped")
		while _staged_file_count(files.directory) == staged_before and Time.get_ticks_msec() < deadline:
			pass
		check.expect_equal(OS.kill(writer), OK, "stop the process while it saves")
		# Windows can release the stopped process's files a moment later.
		OS.delay_msec(50)
		# A staged file that was never published shows the save stopped partway.
		interruptions += int(_staged_file_count(files.directory) > staged_before)
		check.expect_true(save.read(path, _is_complete), "an interrupted save leaves a complete one to load")
		save.write(path, _save_of(attempts))
		check.expect_equal(save.problem, TrackedSave.Problem.NONE, "saving works again after an interruption")
	print("Interrupted %d of %d saves partway." % [interruptions, attempts])
	check.expect_equal(interruptions, REQUIRED_INTERRUPTIONS, "enough saves stopped partway to test recovery")
	files.cleanup()
	check.finish(self, "Save interruption test")

func _first_byte(path: String) -> int:
	# Windows moves the file away briefly while replacing it.
	var file := FileAccess.open(SaveFile.read_candidates(path)[0], FileAccess.READ)
	return file.get_8() if file != null else 0

func _staged_file_count(directory: String) -> int:
	var count := 0
	for filename in DirAccess.get_files_at(directory):
		count += int(filename.ends_with(".tmp"))
	return count
