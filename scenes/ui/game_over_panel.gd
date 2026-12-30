class_name GameOverPanel
extends ScrollContainer

signal restart_requested
signal new_layout_requested
signal menu_requested

const NEW_BEST_COLOR := Color("#71ffc3")

@onready var title_label: Label = %GameOverLabel
@onready var score_label: Label = %FinalScoreLabel
@onready var cause_label: Label = %CollisionCauseLabel
@onready var personal_best_label: Label = %PersonalBestLabel
@onready var round_details_label: Label = %RoundDetailsLabel
@onready var restart_button: Button = %RestartButton
@onready var new_layout_button: Button = %NewLayoutButton
@onready var menu_button: Button = %GameOverMenuButton

func _ready() -> void:
	restart_button.pressed.connect(restart_requested.emit)
	new_layout_button.pressed.connect(new_layout_requested.emit)
	menu_button.pressed.connect(menu_requested.emit)

func show_result(
	final_score: int, result: SnakeGame.StepResult, mode: GameMode.Value,
	new_best: bool, best_score: int, world_seed: int, difficulty: ObstacleDifficulty.Value
) -> void:
	title_label.text = "Board Complete" if result == SnakeGame.StepResult.FILLED_BOARD else "Game Over"
	score_label.text = "Final Score: %d" % final_score
	var cause := ""
	match result:
		SnakeGame.StepResult.HIT_WALL:
			cause = "Hit the wall"
		SnakeGame.StepResult.HIT_SELF:
			cause = "Hit your own body"
		SnakeGame.StepResult.HIT_OBSTACLE:
			cause = "Fell into a pit" if mode == GameMode.Value.PITFALL else "Hit an obstacle"
	cause_label.text = cause
	cause_label.visible = not cause.is_empty()
	personal_best_label.visible = best_score > 0
	personal_best_label.text = "New personal best" if new_best else "Best %d" % best_score
	if new_best:
		personal_best_label.add_theme_color_override("font_color", NEW_BEST_COLOR)
	else:
		personal_best_label.remove_theme_color_override("font_color")
	var seeded := mode == GameMode.Value.OBSTACLES
	round_details_label.text = GameMode.round_label(mode, world_seed, difficulty)
	new_layout_button.visible = seeded
	restart_button.text = "Retry Layout" if seeded else "Play Again"
	restart_button.focus_neighbor_bottom = restart_button.get_path_to(new_layout_button if seeded else menu_button)
	menu_button.focus_neighbor_top = menu_button.get_path_to(new_layout_button if seeded else restart_button)

func get_buttons() -> Array[Button]:
	return [restart_button, new_layout_button, menu_button]

func get_default_focus() -> Button:
	return restart_button
