class_name PauseMenu
extends ScrollContainer

signal resume_requested
signal options_requested
signal menu_requested

@onready var round_details_label: Label = %RoundDetailsLabel
@onready var resume_button: Button = %ResumeButton
@onready var options_button: Button = %OptionsButton
@onready var menu_button: Button = %QuitButton

func _ready() -> void:
	resume_button.pressed.connect(resume_requested.emit)
	options_button.pressed.connect(options_requested.emit)
	menu_button.pressed.connect(menu_requested.emit)

## The seed stays out of the HUD, so a player can look it up here.
func show_round(
	mode: GameMode.Value, world_seed: int, difficulty: ObstacleDifficulty.Value
) -> void:
	round_details_label.text = GameMode.round_label(mode, world_seed, difficulty)
	round_details_label.visible = mode == GameMode.Value.OBSTACLES

func get_buttons() -> Array[Button]:
	return [resume_button, options_button, menu_button]

func get_default_focus() -> Button:
	return resume_button
