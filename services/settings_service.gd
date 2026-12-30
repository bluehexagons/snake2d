class_name SettingsService
extends Node

## Versioned user settings plus the code that applies them to runtime services.

signal settings_changed

const CURRENT_VERSION := 1
const DEFAULT_SETTINGS_PATH := "user://settings.cfg"
const LEGACY_SETTINGS_PATH := "user://settings.dat"
const LIMITED_GAMEPLAY_FPS := 30
const CUE_VOLUME_KEYS: Dictionary[AudioService.Cue, String] = {
	AudioService.Cue.MOVEMENT: "movement_percent",
	AudioService.Cue.FOOD: "food_percent",
	AudioService.Cue.COLLISION: "collision_percent",
	AudioService.Cue.MENU: "menu_percent",
}

@export var settings_path := DEFAULT_SETTINGS_PATH
@export var legacy_settings_path := LEGACY_SETTINGS_PATH

var is_muted := false
var effects_volume_db := 0.0
var is_fullscreen := false
var reduced_motion := false
var grid_enabled := true
var limit_gameplay_fps := false
var obstacle_difficulty := ObstacleDifficulty.DEFAULT
var world_size := WorldSize.DEFAULT
var tracked_save := TrackedSave.new()

var _cue_volume_percent: Dictionary[AudioService.Cue, float] = {}
var _audio_service: AudioService
var _ui_state_manager: UIStateManager
var _gameplay_grid: GameplayGrid

func configure(
	audio_service: AudioService,
	ui_state_manager: UIStateManager,
	gameplay_grid: GameplayGrid = null
) -> void:
	_audio_service = audio_service
	_ui_state_manager = ui_state_manager
	_gameplay_grid = gameplay_grid
	load_settings()
	# Browsers require a fresh input gesture to enter fullscreen after a reload.
	if OS.has_feature("web"):
		_sync_window_mode(get_window().mode)
	else:
		_apply_window_mode()
	_apply_settings()
	set_process(DisplayServer.get_name() != "headless")

func _process(_delta: float) -> void:
	# Escape/browser chrome, the compositor and the engine's fullscreen shortcut
	# can change mode outside our UI. Reading it here also refreshes the state
	# that shortcut toggles from.
	_sync_window_mode(get_window().mode)

func _sync_window_mode(mode: Window.Mode) -> void:
	# Minimized is a temporary state shared by fullscreen and windowed windows.
	# Keep the last visible mode until restoration reveals the real preference.
	if mode == Window.MODE_MINIMIZED:
		return
	var actual := mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	if actual == is_fullscreen:
		return
	is_fullscreen = actual
	save_settings()
	settings_changed.emit()

func load_settings() -> void:
	_reset_values()
	if tracked_save.read(settings_path, _read_config):
		return
	# Damaged settings keep the defaults. Only a first launch looks for older ones.
	if tracked_save.problem == TrackedSave.Problem.NONE and FileAccess.file_exists(legacy_settings_path):
		if _load_legacy_settings():
			save_settings()

func _read_config(path: String) -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return false
	var version = config.get_value("meta", "version", 0)
	if not version is int or version != CURRENT_VERSION:
		return false
	is_muted = _read_bool(config, "audio", "muted", false)
	effects_volume_db = _read_volume(config, "effects_volume_db", 0.0, -30.0, 0.0)
	for cue in CUE_VOLUME_KEYS:
		_cue_volume_percent[cue] = _read_volume(config, CUE_VOLUME_KEYS[cue], 100.0, 0.0, 100.0)
	is_fullscreen = _read_bool(config, "display", "fullscreen", false)
	grid_enabled = _read_bool(config, "display", "grid_enabled", true)
	limit_gameplay_fps = _read_bool(config, "display", "limit_gameplay_fps", false)
	reduced_motion = _read_bool(config, "accessibility", "reduced_motion", false)
	obstacle_difficulty = ObstacleDifficulty.from_key(
		str(config.get_value("gameplay", "obstacle_difficulty", ""))
	)
	world_size = WorldSize.from_key(str(config.get_value("gameplay", "world_size", "")))
	return true

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("meta", "version", CURRENT_VERSION)
	config.set_value("audio", "muted", is_muted)
	config.set_value("audio", "effects_volume_db", effects_volume_db)
	for cue in CUE_VOLUME_KEYS:
		config.set_value("audio", CUE_VOLUME_KEYS[cue], get_cue_volume_percent(cue))
	config.set_value("display", "fullscreen", is_fullscreen)
	config.set_value("display", "grid_enabled", grid_enabled)
	config.set_value("display", "limit_gameplay_fps", limit_gameplay_fps)
	config.set_value("accessibility", "reduced_motion", reduced_motion)
	config.set_value("gameplay", "obstacle_difficulty", ObstacleDifficulty.key(obstacle_difficulty))
	config.set_value("gameplay", "world_size", WorldSize.key(world_size))
	tracked_save.write(settings_path, config.encode_to_text().to_utf8_buffer())

func toggle_mute() -> bool:
	is_muted = not is_muted
	_commit_change()
	return is_muted

func set_effects_volume_db(volume_db: float) -> void:
	if not is_finite(volume_db):
		return
	var clamped := clampf(volume_db, -30.0, 0.0)
	if is_equal_approx(clamped, effects_volume_db):
		return
	effects_volume_db = clamped
	_commit_change()

func get_cue_volume_percent(cue: AudioService.Cue) -> float:
	return _cue_volume_percent.get(cue, 100.0)

func set_cue_volume_percent(cue: AudioService.Cue, percent: float) -> void:
	if not CUE_VOLUME_KEYS.has(cue) or not is_finite(percent):
		return
	var clamped := clampf(percent, 0.0, 100.0)
	if is_equal_approx(clamped, get_cue_volume_percent(cue)):
		return
	_cue_volume_percent[cue] = clamped
	_commit_change()

func toggle_fullscreen() -> bool:
	is_fullscreen = not is_fullscreen
	_apply_window_mode()
	_commit_change()
	return is_fullscreen

func toggle_reduced_motion() -> bool:
	reduced_motion = not reduced_motion
	_commit_change()
	return reduced_motion

func toggle_grid() -> bool:
	grid_enabled = not grid_enabled
	_commit_change()
	return grid_enabled

static func supports_gameplay_fps_limit() -> bool:
	return not OS.has_feature("web")

func toggle_gameplay_fps_limit() -> void:
	limit_gameplay_fps = not limit_gameplay_fps
	_commit_change()

func set_obstacle_difficulty(difficulty: ObstacleDifficulty.Value) -> void:
	if difficulty == obstacle_difficulty:
		return
	obstacle_difficulty = difficulty
	_commit_change()

func set_world_size(value: WorldSize.Value) -> void:
	if value == world_size:
		return
	world_size = value
	_commit_change()

func reset_settings() -> void:
	_reset_values()
	_apply_window_mode()
	_commit_change()

func _reset_values() -> void:
	is_muted = false
	effects_volume_db = 0.0
	_cue_volume_percent.clear()
	is_fullscreen = false
	reduced_motion = false
	grid_enabled = true
	limit_gameplay_fps = false
	obstacle_difficulty = ObstacleDifficulty.DEFAULT
	world_size = WorldSize.DEFAULT

func _commit_change() -> void:
	_apply_settings()
	save_settings()
	settings_changed.emit()

func _apply_settings() -> void:
	if _audio_service:
		_audio_service.set_muted(is_muted)
		_audio_service.set_effects_volume_db(effects_volume_db)
		for cue in CUE_VOLUME_KEYS:
			_audio_service.set_cue_volume_percent(cue, get_cue_volume_percent(cue))
	if _ui_state_manager:
		_ui_state_manager.set_reduced_motion(reduced_motion)
	if _gameplay_grid:
		_gameplay_grid.set_grid_enabled(grid_enabled)

func _apply_window_mode() -> void:
	if DisplayServer.get_name() != "headless" and is_inside_tree():
		get_window().mode = Window.MODE_FULLSCREEN if is_fullscreen else Window.MODE_WINDOWED

func _load_legacy_settings() -> bool:
	var file := FileAccess.open(legacy_settings_path, FileAccess.READ)
	if file == null or file.get_length() != 2:
		return false
	var muted := file.get_8()
	var fullscreen := file.get_8()
	if muted not in [0, 1] or fullscreen not in [0, 1]:
		return false
	is_muted = muted == 1
	is_fullscreen = fullscreen == 1
	return true

func _read_bool(config: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	var value = config.get_value(section, key, fallback)
	return value if value is bool else fallback

func _read_volume(config: ConfigFile, key: String, fallback: float, minimum: float, maximum: float) -> float:
	var value = config.get_value("audio", key, fallback)
	if (value is float or value is int) and is_finite(float(value)):
		return clampf(float(value), minimum, maximum)
	return fallback
