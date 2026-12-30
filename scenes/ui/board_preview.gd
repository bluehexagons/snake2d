class_name BoardPreview
extends Control

## Draws a small, still board in the colors the round itself uses.

const BOARD_COLOR := Color(0.12549, 0.12549, 0.12549, 1)
const BORDER_COLOR := Color(0.31, 0.61, 0.46, 1)
const BORDER_WIDTH := 2.0
const MAX_FITTED_HEIGHT := 280.0

@export var board_size := Vector2i(8, 6)
## Takes the height that lets the board span the available width.
@export var fit_height_to_width := false
## Head first, like the model's body.
@export var snake_cells: Array[Vector2i] = []
@export var food_cells: Array[Vector2i] = []
@export var wall_cells: Array[Vector2i] = []
@export var pit_cells: Array[Vector2i] = []

func _ready() -> void:
	resized.connect(_fit_height)
	_fit_height()

func _fit_height() -> void:
	if fit_height_to_width:
		var frame := BORDER_WIDTH * 2.0
		var height := (size.x - frame) * board_size.y / board_size.x + frame
		custom_minimum_size.y = clampf(roundf(height), 0.0, MAX_FITTED_HEIGHT)

func show_walls(size_in_cells: Vector2i, spawn_cell: Vector2i, walls: Array[Vector2i]) -> void:
	board_size = size_in_cells
	snake_cells = [spawn_cell]
	wall_cells = walls
	_fit_height()
	queue_redraw()

func _draw() -> void:
	var inner := size - Vector2.ONE * BORDER_WIDTH * 2.0
	var cell := minf(inner.x / board_size.x, inner.y / board_size.y)
	if cell <= 0.0:
		return
	var board := Rect2(Vector2.ZERO, Vector2(board_size) * cell)
	board.position = (size - board.size) / 2.0
	draw_rect(board.grow(BORDER_WIDTH), BORDER_COLOR)
	draw_rect(board, BOARD_COLOR)
	for wall in wall_cells:
		draw_rect(_cell_rect(board, cell, wall, 0.08), ObstacleView.BLOCK_COLOR)
	for pit in pit_cells:
		var center := _cell_rect(board, cell, pit).get_center()
		draw_circle(center, cell * 0.43, ObstacleView.PIT_RIM_COLOR, true, -1.0, true)
		draw_circle(center, cell * 0.28, ObstacleView.PIT_CENTER_COLOR, true, -1.0, true)
	for food in food_cells:
		FoodView.draw_berry(self, _cell_rect(board, cell, food).get_center(), cell, FoodView.BASE_COLOR)
	for index in snake_cells.size():
		var color := SnakeView.HEAD_COLOR if index == 0 else Gameplay.BODY_MID_COLOR
		draw_rect(_cell_rect(board, cell, snake_cells[index]), color)

func _cell_rect(board: Rect2, cell: float, at: Vector2i, inset := 0.0) -> Rect2:
	return Rect2(board.position + Vector2(at) * cell, Vector2.ONE * cell).grow(-cell * inset)
