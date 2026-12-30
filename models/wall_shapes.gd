class_name WallShapes
extends RefCounted

## Refuses walls and pits that could pass for a sign or a drawing with no place in this
## game. The rules describe plain geometry, so they cover every size, turn and mirror
## image. They also refuse many harmless walls. That costs little, because the caller
## tries again.

## How far the bend in a wall can be from the middle of a whirl.
const REACH := 8
## The same when only the end of the wall is there.
const END_REACH := 2
## The widest hole between the middle of a whirl and a wall around it.
const WIDEST_HOLE := 2
## How far a foot reaches to each side of its line. Anything longer reads as a wall.
const FOOT_REACH := 3
const SHORTEST_LINE := 3
## A whole wall in one direction of a whirl counts 2, and only its far end counts 1.
## Three whole walls make a whirl, and so do two with one more end.
const WHIRL := 5

static func has_unwanted(blocked: Dictionary[Vector2i, bool]) -> bool:
	return _has_whirl(blocked) or _has_line_on_matching_foot(blocked)

## Tells which way a wall bends when it turns twice, once to each side. Returns 0 for
## every other wall. The result stays the same when the wall is turned but not when it
## is mirrored. Two walls that zigzag the same way do not belong in one layout.
static func zigzag_bend(wall: Array[Vector2i]) -> int:
	var corners: Array[Vector2i] = []
	for cell in wall:
		var across := int(cell + Vector2i.LEFT in wall) + int(cell + Vector2i.RIGHT in wall)
		var upright := int(cell + Vector2i.UP in wall) + int(cell + Vector2i.DOWN in wall)
		if across + upright > 2:
			return 0
		if across == 1 and upright == 1:
			corners.append(cell)
	if corners.size() != 2:
		return 0
	var middle := (corners[1] - corners[0]).sign()
	var side := Vector2i(-middle.y, middle.x)
	for bend: int in [-1, 1]:
		if corners[1] + side * bend in wall and corners[0] - side * bend in wall:
			return bend
	return 0

## Finds walls that run out from about one spot in most directions and then all bend
## the same way. The eye fills in a missing part, so the piece after the bend counts
## too when it stands exactly in line and close by.
static func _has_whirl(blocked: Dictionary[Vector2i, bool]) -> bool:
	# What each spot and bend has in the four directions.
	var around: Dictionary[Vector3i, PackedByteArray] = {}
	for corner in blocked:
		for index in SnakeState.CARDINAL_DIRECTIONS.size():
			var outward := SnakeState.CARDINAL_DIRECTIONS[index]
			if blocked.has(corner + outward):
				continue
			var side := Vector2i(-outward.y, outward.x)
			var bend := int(blocked.has(corner + side)) - int(blocked.has(corner - side))
			if bend == 0:
				continue
			var is_whole := blocked.has(corner - outward)
			var hole := 0 if is_whole else 1
			for distance in range(1 if is_whole else 2, (REACH if is_whole else END_REACH) + 1):
				var spot := corner - outward * distance
				# The middle can be a hole itself, or part of another wall.
				var is_free := not blocked.has(spot)
				if hole > WIDEST_HOLE:
					break
				# Whole walls need not line up exactly.
				for shift: int in [-1, 0, 1] if is_whole else [0]:
					var middle := spot + side * shift
					var key := Vector3i(middle.x, middle.y, bend)
					var counts: PackedByteArray = around.get(key, PackedByteArray([0, 0, 0, 0]))
					counts[index] = maxi(counts[index], 2 if is_whole else 1)
					around[key] = counts
					if counts[0] + counts[1] + counts[2] + counts[3] >= WHIRL:
						return true
				if is_free:
					hole += 1
				elif hole > 0:
					break
	return false

## Finds a line that rises from between two matching bits of wall, or from the middle
## of a short one.
static func _has_line_on_matching_foot(blocked: Dictionary[Vector2i, bool]) -> bool:
	for end in blocked:
		for along in SnakeState.CARDINAL_DIRECTIONS:
			if blocked.has(end - along):
				continue
			var length := 1
			while blocked.has(end + along * length):
				length += 1
			if (
				length >= SHORTEST_LINE
				# The foot can reach up to a third of the line. The rest stands free.
				and _stands_free(blocked, end, along, length)
				and _has_matching_foot(blocked, end, along, length)
			):
				return true
	return false

static func _stands_free(
	blocked: Dictionary[Vector2i, bool], end: Vector2i, along: Vector2i, length: int
) -> bool:
	var side := Vector2i(-along.y, along.x)
	for distance in range(length / 3 + 1, length + 1):
		var beside := end + along * distance
		for away in range(1, FOOT_REACH + 1):
			if blocked.has(beside + side * away) or blocked.has(beside - side * away):
				return false
	return true

static func _has_matching_foot(
	blocked: Dictionary[Vector2i, bool], end: Vector2i, along: Vector2i, length: int
) -> bool:
	var side := Vector2i(-along.y, along.x)
	var width := 1
	var matching := 0
	var different := 0
	for distance in range(-2, length / 3 + 1):
		var beside := end + along * distance
		for away in range(1, FOOT_REACH + 2):
			var on_sides := int(blocked.has(beside + side * away)) + int(blocked.has(beside - side * away))
			if on_sides == 0:
				continue
			if away > FOOT_REACH:
				return false
			width = maxi(width, away * 2 + 1)
			if on_sides == 2:
				matching += 1
			else:
				different += 1
	return matching > 0 and different <= 2 and different < matching * 2 and length * 2 > width
