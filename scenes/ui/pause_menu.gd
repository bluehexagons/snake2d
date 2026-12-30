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

## The seed and world size stay out of the HUD, so a player can look them up here.
func show_round(mode: GameMode.Value, round_label: String) -> void:
	round_details_label.text = round_label
	round_details_label.visible = round_label != GameMode.display_name(mode)

func get_buttons() -> Array[Button]:
	return [resume_button, options_button, menu_button]

func get_default_focus() -> Button:
	return resume_button
