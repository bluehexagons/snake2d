class_name ObstacleDifficulty
extends RefCounted

## Stable difficulty identities shared by layouts, menus, settings, and scores.

enum Value {
	EASY,
	NORMAL,
	HARD,
	EXPERT,
}

const ALL: Array[Value] = [Value.EASY, Value.NORMAL, Value.HARD, Value.EXPERT]
const DEFAULT := Value.NORMAL

static func key(difficulty: Value) -> String:
	match difficulty:
		Value.EASY:
			return "easy"
		Value.HARD:
			return "hard"
		Value.EXPERT:
			return "expert"
		_:
			return "normal"

static func display_name(difficulty: Value) -> String:
	return key(difficulty).capitalize()

static func from_key(value: String) -> Value:
	for difficulty in ALL:
		if key(difficulty) == value.to_lower():
			return difficulty
	return DEFAULT
