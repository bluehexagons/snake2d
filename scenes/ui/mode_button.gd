class_name ModeButton
extends Button

## Starts one mode. Shows what its board looks like and the score to beat.

const VERTICAL_PADDING := 16.0
const MIN_HEIGHT := 64.0

@export var mode := GameMode.Value.CLASSIC
@export_multiline var description := ""

@onready var _content: HBoxContainer = %Content
@onready var _name_label: Label = %NameLabel
@onready var _best_label: Label = %BestLabel
@onready var _description_label: Label = %DescriptionLabel

func _ready() -> void:
	_name_label.text = GameMode.display_name(mode)
	set_description(description)
	set_best_score(0)
	# Buttons ignore their children's size, so follow the wrapped description.
	_content.minimum_size_changed.connect(_fit_content)
	_fit_content()

func set_description(text: String) -> void:
	description = text
	_description_label.text = text
	_update_accessible_text()

func set_best_score(score: int) -> void:
	_best_label.text = "Best %d" % score
	_best_label.visible = score > 0
	_update_accessible_text()

func _update_accessible_text() -> void:
	accessibility_name = "Play %s" % _name_label.text
	accessibility_description = (
		"%s %s" % [description, _best_label.text] if _best_label.visible else description
	)

func _fit_content() -> void:
	custom_minimum_size.y = maxf(MIN_HEIGHT, _content.get_combined_minimum_size().y + VERTICAL_PADDING)
