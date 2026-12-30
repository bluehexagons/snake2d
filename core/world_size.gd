class_name WorldSize
extends RefCounted

## Stable world-size identities shared by rules, menus, settings, and scores.
## `GameRules` holds the dimensions.

enum Value {
	SMALL,
	NORMAL,
	LARGE,
}

const ALL: Array[Value] = [Value.SMALL, Value.NORMAL, Value.LARGE]
const DEFAULT := Value.NORMAL

static func key(world_size: Value) -> String:
	match world_size:
		Value.SMALL:
			return "small"
		Value.LARGE:
			return "large"
		_:
			return "normal"

static func display_name(world_size: Value) -> String:
	return key(world_size).capitalize()

static func from_key(value: String) -> Value:
	for world_size in ALL:
		if key(world_size) == value.to_lower():
			return world_size
	return DEFAULT
