class_name TrackedSave
extends RefCounted

## One save file, plus whether the player's data will still be there next time.

signal problem_changed

const SaveFile = preload("res://services/save_file.gd")

enum Problem {
	NONE,
	## A save exists, but no copy of it could be read.
	UNREADABLE,
	## The latest data exists only in memory.
	NOT_SAVED,
}

var problem := Problem.NONE

var _path := ""
var _unreadable_path := ""
var _unsaved_data := PackedByteArray()

## Offers each existing copy to `parse`, which returns whether it accepted the file.
## A first launch returns false and leaves `problem` at NONE.
func read(path: String, parse: Callable) -> bool:
	_unreadable_path = ""
	for candidate in SaveFile.read_candidates(path):
		if parse.call(candidate):
			_set_problem(Problem.NONE)
			return true
		if _unreadable_path.is_empty():
			_unreadable_path = candidate
	_set_problem(Problem.NONE if _unreadable_path.is_empty() else Problem.UNREADABLE)
	return false

func write(path: String, data: PackedByteArray) -> void:
	_path = path
	var error := SaveFile.write(path, data, _unreadable_path)
	if error == OK:
		_unreadable_path = ""
		# A browser that blocks storage still accepts writes, but only in memory.
		if not OS.is_userfs_persistent():
			error = ERR_UNAVAILABLE
	_unsaved_data = PackedByteArray() if error == OK else data
	if error != OK:
		push_warning("Could not save %s (error %d)." % [path, error])
	_set_problem(Problem.NONE if error == OK else Problem.NOT_SAVED)

## Writes the data from the last failed save again, if there is any.
func retry() -> void:
	if problem == Problem.NOT_SAVED:
		write(_path, _unsaved_data)

func _set_problem(value: Problem) -> void:
	if value == problem:
		return
	problem = value
	problem_changed.emit()
