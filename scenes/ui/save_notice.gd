class_name SaveNotice
extends PanelContainer

## One quiet line below the menus about scores or settings that may not last.
## It never takes input, and a round hides it.

signal layout_changed

@onready var _label: Label = $Label

var _saves: Dictionary[String, TrackedSave] = {}
var _in_menu := true
var _load_problem_seen := false

func configure(scores: TrackedSave, settings: TrackedSave) -> void:
	_saves = {"scores": scores, "settings": settings}
	for save: TrackedSave in _saves.values():
		save.problem_changed.connect(_refresh)
	_refresh()

func set_in_menu(in_menu: bool) -> void:
	_in_menu = in_menu
	# A failed save stays worth mentioning. A failed load is old news after a round.
	_load_problem_seen = _load_problem_seen or not in_menu
	_refresh()

func _refresh() -> void:
	var text := _message()
	var show_notice := _in_menu and not text.is_empty()
	if show_notice == visible and (text == _label.text or not show_notice):
		return
	if show_notice:
		_label.text = text
	visible = show_notice
	layout_changed.emit()

func _message() -> String:
	var unsaved := _affected(TrackedSave.Problem.NOT_SAVED)
	if not unsaved.is_empty():
		if not OS.is_userfs_persistent():
			return "This browser is blocking saved data. Your %s will be lost when you close the page." % unsaved
		return "Couldn't save your %s. Changes will be lost when you close the game." % unsaved
	var unreadable := _affected(TrackedSave.Problem.UNREADABLE)
	if not unreadable.is_empty() and not _load_problem_seen:
		return "Couldn't read your saved %s, so the game started without them. The old data will be kept." % unreadable
	return ""

func _affected(problem: TrackedSave.Problem) -> String:
	return " and ".join(_saves.keys().filter(
		func(subject: String) -> bool: return _saves[subject].problem == problem
	))
