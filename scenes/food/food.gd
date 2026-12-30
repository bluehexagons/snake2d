class_name FoodView
extends Node2D

const BASE_COLOR := Color(0.854902, 0.14902, 0.14902, 1)
const SHINE_COLOR := Color("#ffe6d5")
const SPAWN_DURATION := 0.28
const EAT_DURATION := 0.22

# Visual state, all driven by tweens.
var _size := 32.0
var _scale: float = 0.0
var _color: Color = BASE_COLOR
var _eaten: bool = false
var _animation: Tween

func _ready() -> void:
	z_index = 0
	queue_redraw()
	_play_spawn()

func configure(cell_size: int) -> void:
	_size = float(cell_size)
	queue_redraw()

func _draw() -> void:
	draw_berry(self, Vector2.ONE * _size * 0.5, _size * _scale, _color)

## A round shape with a bright spot sets food apart from the square snake for
## players who see red and green alike.
static func draw_berry(canvas: CanvasItem, center: Vector2, diameter: float, color: Color) -> void:
	var radius := diameter * 0.47
	if radius <= 0.0:
		return
	canvas.draw_circle(center, radius, color, true, -1.0, true)
	var shine := Color(SHINE_COLOR, color.a)
	canvas.draw_circle(center - Vector2(0.32, 0.34) * radius, radius * 0.26, shine, true, -1.0, true)

func _play_spawn() -> void:
	_scale = 0.0
	_color = BASE_COLOR
	queue_redraw()
	_animation = create_tween()
	var tween := _animation
	tween.set_parallel(true)
	tween.tween_method(_set_scale, 0.0, 1.08, SPAWN_DURATION * 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.chain().tween_method(_set_scale, 1.08, 1.0, SPAWN_DURATION * 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

# Public: gameplay calls this when the snake eats the food. The node frees itself
# at the end of the animation. Returns the tween so callers can await it if needed.
func eat() -> Tween:
	if _eaten:
		return _animation
	_eaten = true
	# Spawn and consumption animate the same properties; only one may own them.
	if _animation and _animation.is_valid():
		_animation.kill()
	# Make sure we draw beneath the snake head so it slides over us.
	z_index = -1
	_animation = create_tween()
	var tween := _animation
	tween.set_parallel(true)
	tween.tween_method(_set_scale, _scale, 0.0, EAT_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	# Soften & fade so it doesn't pop out abruptly.
	tween.tween_method(_set_color, _color, Color(_color.r, _color.g, _color.b, 0.0), EAT_DURATION).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(queue_free)
	return tween

func _set_scale(v: float) -> void:
	_scale = v
	queue_redraw()

func _set_color(c: Color) -> void:
	_color = c
	queue_redraw()
