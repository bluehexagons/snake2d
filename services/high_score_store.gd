class_name HighScoreStore
extends Node

const AppConstants = preload("res://core/app_constants.gd")
const SAVE_VERSION := 2

## File-backed, versioned persistence for the local high-score table.
@export var save_path := AppConstants.HIGHSCORE_FILE
@export_range(1, 1000, 1) var max_scores := AppConstants.MAX_HIGH_SCORES

var tracked_save := TrackedSave.new()

func load_high_scores_by_mode() -> Dictionary:
	var tables := empty_score_tables()
	tracked_save.read(save_path, _read_tables.bind(tables))
	return tables

## Fills `tables` and returns whether the file holds a score document.
func _read_tables(path: String, tables: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return false
	# store_var prefixes the Variant with its byte length. Interrupted writes
	# can leave either part incomplete; get_var would emit an engine error.
	var file_length := file.get_length()
	if file_length < 8:
		return false
	var payload_length := file.get_32()
	if payload_length < 4 or payload_length > file_length - 4:
		return false
	file.seek(0)
	var loaded = file.get_var()
	# Array-only and v1 documents predate modes, so their scores belong to Classic.
	if loaded is Array:
		tables[GameMode.key(GameMode.Value.CLASSIC)] = _sanitize_untyped_scores(loaded)
		return true
	if not loaded is Dictionary:
		return false
	match loaded.get("version"):
		1:
			var legacy_scores = loaded.get("scores")
			if not legacy_scores is Array:
				return false
			tables[GameMode.key(GameMode.Value.CLASSIC)] = _sanitize_untyped_scores(legacy_scores)
			return true
		2:
			var stored_tables = loaded.get("scores_by_mode")
			if not stored_tables is Dictionary:
				return false
			for mode in GameMode.ALL:
				var mode_key := GameMode.key(mode)
				var scores = stored_tables.get(mode_key, [])
				if scores is Array:
					tables[mode_key] = _sanitize_untyped_scores(scores)
			return true
	return false

func save_high_scores_by_mode(score_tables: Dictionary) -> void:
	var sanitized_tables := empty_score_tables()
	for mode in GameMode.ALL:
		var mode_key := GameMode.key(mode)
		var scores = score_tables.get(mode_key, [])
		if scores is Array:
			sanitized_tables[mode_key] = _sanitize_untyped_scores(scores)
	var save_data = {
		"version": SAVE_VERSION,
		"scores_by_mode": sanitized_tables,
	}
	# Preserve the four-byte length prefix used by FileAccess.store_var.
	var payload := var_to_bytes(save_data)
	var record := PackedByteArray()
	record.resize(4)
	record.encode_u32(0, payload.size())
	record.append_array(payload)
	tracked_save.write(save_path, record)

## Compatibility helpers keep older callers focused on the Classic table.
func load_high_scores() -> Array[int]:
	return load_high_scores_for_mode(GameMode.Value.CLASSIC)

func load_high_scores_for_mode(mode: GameMode.Value) -> Array[int]:
	var tables := load_high_scores_by_mode()
	return tables[GameMode.key(mode)].duplicate()

func save_high_scores(scores: Array[int]) -> void:
	var tables := load_high_scores_by_mode()
	tables[GameMode.key(GameMode.Value.CLASSIC)] = sanitize_high_scores(scores)
	save_high_scores_by_mode(tables)

func empty_score_tables() -> Dictionary:
	var tables := {}
	for mode in GameMode.ALL:
		tables[GameMode.key(mode)] = [] as Array[int]
	return tables

func sanitize_high_scores(scores: Array[int]) -> Array[int]:
	var cleaned_scores: Array[int] = []
	for score in scores:
		if score > 0:
			cleaned_scores.append(score)
	
	cleaned_scores.sort_custom(func(a: int, b: int): return a > b)
	if cleaned_scores.size() > max_scores:
		cleaned_scores.resize(max_scores)
	
	return cleaned_scores

func _sanitize_untyped_scores(scores: Array) -> Array[int]:
	var typed_scores: Array[int] = []
	for value in scores:
		if value is int and value > 0:
			typed_scores.append(value)
	return sanitize_high_scores(typed_scores)
