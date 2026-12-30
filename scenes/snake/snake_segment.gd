class_name SnakeSegment
extends ColorRect

## Reusable authored visual for both the snake head and pooled body segments.

## The board's color, so neighboring runs of the body read as separate.
const EDGE_COLOR := Color(0.12549, 0.12549, 0.12549, 1)
const EDGE_WIDTH := 2.0

var alive_color := Color.WHITE
var _links: Array[Vector2i] = []

func configure(segment_size: int, segment_color: Color) -> void:
	set_alive_color(segment_color)
	show_full_size(segment_size)

func set_alive_color(segment_color: Color) -> void:
	alive_color = segment_color
	color = alive_color

## Leaves the sides toward the next cells of the body open and edges the others.
## The head never calls this, so it stays slightly wider than the body.
func set_links(toward_head: Vector2i, toward_tail: Vector2i) -> void:
	var links: Array[Vector2i] = [toward_head, toward_tail]
	if links != _links:
		_links = links
		queue_redraw()

func _draw() -> void:
	if _links.is_empty():
		return
	for side in SnakeState.CARDINAL_DIRECTIONS:
		if side in _links:
			continue
		var edge := Rect2(Vector2.ZERO, size)
		if side.x != 0:
			edge.size.x = minf(EDGE_WIDTH, size.x)
			edge.position.x = size.x - edge.size.x if side.x > 0 else 0.0
		else:
			edge.size.y = minf(EDGE_WIDTH, size.y)
			edge.position.y = size.y - edge.size.y if side.y > 0 else 0.0
		draw_rect(edge, EDGE_COLOR)

func show_full_size(segment_size: int) -> void:
	size = Vector2.ONE * segment_size
	show()

## Clips the terminal tail cell toward the body as the head extends forward.
func apply_tail_retraction(
	cell_origin: Vector2,
	forward_direction: Vector2i,
	progress: float,
	segment_size: int
) -> void:
	var t := clampf(progress, 0.0, 1.0)
	var full_size := float(segment_size)
	var remaining := full_size * (1.0 - t)
	position = cell_origin
	size = Vector2.ONE * full_size

	if forward_direction.x != 0:
		size.x = remaining
		if forward_direction.x > 0:
			position.x += full_size - remaining
	else:
		size.y = remaining
		if forward_direction.y > 0:
			position.y += full_size - remaining

	visible = remaining > 0.01

func mark_dead() -> void:
	var dead_color := Color(0.78, 0.12, 0.12, color.a)
	color = color.lerp(dead_color, 0.6)
