extends SceneTree

## Builds the shapes that `WallShapes` refuses from random parts, so that a test can
## cover every size, turn and mirror image without a picture of any of them.

const CASES := 400

var random := RandomNumberGenerator.new()
var check := TestAssertions.new()

func _initialize() -> void:
	random.seed = 20261230
	_walls_that_whirl_around_a_spot_are_refused()
	_a_line_on_a_matching_foot_is_refused()
	_zigzags_keep_their_bend_when_turned()
	_other_walls_have_no_bend()
	_plain_walls_are_accepted()
	check.finish(self, "Wall shapes test")

func _walls_that_whirl_around_a_spot_are_refused() -> void:
	for case in CASES:
		var middle := Vector2i(20, 20)
		var is_mirrored := random.randi_range(0, 1) == 1
		var left_out := random.randi_range(0, 4)
		var walls: Dictionary[Vector2i, bool] = {}
		for direction in 4:
			# Three of the four are enough.
			if direction == left_out:
				continue
			var hole := random.randi_range(0, WallShapes.WIDEST_HOLE)
			var reach := random.randi_range(hole + 2, WallShapes.REACH)
			var arm: Array[Vector2i] = []
			for distance in range(hole + 1, reach + 1):
				arm.append(Vector2i(distance, 0))
			for distance in range(1, random.randi_range(1, reach - 1) + 1):
				arm.append(Vector2i(reach, distance))
			for cell in _turned(arm, direction, is_mirrored):
				walls[middle + cell] = true
		check.expect_true(WallShapes.has_unwanted(walls), "case %d refuses walls that whirl around a spot" % case)

func _a_line_on_a_matching_foot_is_refused() -> void:
	for case in CASES:
		var length := random.randi_range(4, 9)
		var shape: Array[Vector2i] = []
		for distance in length:
			shape.append(Vector2i(0, distance))
		var widest := mini(WallShapes.FOOT_REACH, length - 1)
		for cell in random.randi_range(1, 5):
			var away := random.randi_range(1, widest)
			var along := random.randi_range(-2, 1)
			shape.append(Vector2i(away, along))
			shape.append(Vector2i(-away, along))
		var walls: Dictionary[Vector2i, bool] = {}
		for cell in _turned(shape, random.randi_range(0, 3), false):
			walls[Vector2i(20, 20) + cell] = true
		check.expect_true(WallShapes.has_unwanted(walls), "case %d refuses a line on a matching foot" % case)

func _zigzags_keep_their_bend_when_turned() -> void:
	for case in CASES:
		var zigzag := _bent_twice(-1)
		var bend := WallShapes.zigzag_bend(zigzag)
		check.expect_true(bend != 0, "case %d notices a zigzag" % case)
		for direction in 4:
			check.expect_equal(
				WallShapes.zigzag_bend(_turned(zigzag, direction, false)), bend, "the bend of a turned zigzag"
			)
			check.expect_equal(
				WallShapes.zigzag_bend(_turned(zigzag, direction, true)), -bend, "the bend of a mirrored zigzag"
			)

func _other_walls_have_no_bend() -> void:
	for case in CASES:
		check.expect_equal(WallShapes.zigzag_bend(_bent_twice(1)), 0, "a wall that turns back has no zigzag bend")
	check.expect_equal(WallShapes.zigzag_bend(_line(Vector2i.ZERO, Vector2i.RIGHT, 6)), 0, "a straight wall has no bend")

## The rules would be useless if they refused everything.
func _plain_walls_are_accepted() -> void:
	for case in CASES:
		var walls: Dictionary[Vector2i, bool] = {}
		var size := Vector2i(random.randi_range(5, 12), random.randi_range(5, 12))
		match case % 3:
			0:
				# A room.
				for x in size.x:
					for y in size.y:
						if x in [0, size.x - 1] or y in [0, size.y - 1]:
							walls[Vector2i(x, y)] = true
			1:
				# Walls side by side.
				for row in random.randi_range(1, 4):
					for cell in _line(Vector2i(row, row * random.randi_range(2, 4)), Vector2i.RIGHT, size.x):
						walls[cell] = true
			2:
				# A single wall with one corner.
				for cell in _line(Vector2i.ZERO, Vector2i.RIGHT, size.x) + _line(Vector2i.ZERO, Vector2i.DOWN, size.y):
					walls[cell] = true
		check.expect_false(WallShapes.has_unwanted(walls), "case %d accepts plain walls" % case)

## A wall with two corners. The last part runs along the first one or back beside it.
func _bent_twice(way_back: int) -> Array[Vector2i]:
	var middle := random.randi_range(1, 5)
	var wall := _line(Vector2i.ZERO, Vector2i.DOWN, middle + 1)
	wall.append_array(_line(Vector2i(1, 0), Vector2i.RIGHT, random.randi_range(1, 5)))
	wall.append_array(_line(Vector2i(way_back, middle), Vector2i.RIGHT * way_back, random.randi_range(1, 5)))
	return wall

func _line(from: Vector2i, step: Vector2i, length: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for index in length:
		cells.append(from + step * index)
	return cells

func _turned(cells: Array[Vector2i], quarter_turns: int, is_mirrored: bool) -> Array[Vector2i]:
	var turned: Array[Vector2i] = []
	for cell in cells:
		var at := Vector2i(cell.x, -cell.y) if is_mirrored else cell
		for turn in quarter_turns:
			at = Vector2i(-at.y, at.x)
		turned.append(at)
	return turned
