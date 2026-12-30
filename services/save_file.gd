extends RefCounted

## Publishes a complete save without truncating the current file in place.
const RECOVERY_SUFFIX := ".previous"
const UNREADABLE_SUFFIX := ".unreadable"

## Existing files to try, current save first. An empty list means a first launch.
static func read_candidates(path: String) -> Array[String]:
	var candidates: Array[String] = []
	for candidate in [path, path + RECOVERY_SUFFIX]:
		if FileAccess.file_exists(candidate):
			candidates.append(candidate)
	return candidates

## Pass the file a load rejected as `unreadable_path` to keep it beside the new save.
static func write(path: String, data: PackedByteArray, unreadable_path := "") -> Error:
	# Keep the temporary file on the same filesystem as the save.
	var staged_path := "%s.%d.%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(staged_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()

	var stored := file.store_buffer(data)
	file.close()
	var error := ERR_FILE_CANT_WRITE
	# The write can succeed in the OS buffer while closing fails to flush it.
	if stored and _matches_written_file(staged_path, data):
		error = _publish(path, staged_path, unreadable_path)
	if error != OK:
		DirAccess.remove_absolute(staged_path)
	return error

static func _matches_written_file(path: String, data: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	return file != null and file.get_length() == data.size() and file.get_buffer(data.size()) == data

static func _publish(path: String, staged_path: String, unreadable_path: String) -> Error:
	if not unreadable_path.is_empty() and FileAccess.file_exists(unreadable_path):
		var set_aside := DirAccess.rename_absolute(unreadable_path, path + UNREADABLE_SUFFIX)
		if set_aside != OK:
			return set_aside

	var recovery_path := path + RECOVERY_SUFFIX
	# On Windows, Godot removes an existing destination before renaming. Keep
	# the current save available at the recovery path until publication succeeds.
	if OS.has_feature("windows") and FileAccess.file_exists(path):
		var moved := DirAccess.rename_absolute(path, recovery_path)
		if moved != OK:
			return moved

	var error := DirAccess.rename_absolute(staged_path, path)
	if error == OK and FileAccess.file_exists(recovery_path):
		DirAccess.remove_absolute(recovery_path)
	return error
