class_name GameMode
extends RefCounted

## Stable game-mode identities shared by the model, menus, and persistence.

enum Value {
	CLASSIC,
	PITFALL,
	OBSTACLES,
}

const ALL: Array[Value] = [Value.CLASSIC, Value.PITFALL, Value.OBSTACLES]

static func key(mode: Value) -> String:
	match mode:
		Value.PITFALL:
			return "pitfall"
		Value.OBSTACLES:
			return "obstacles"
		_:
			return "classic"

static func display_name(mode: Value) -> String:
	match mode:
		Value.PITFALL:
			return "Pitfall"
		Value.OBSTACLES:
			return "Obstacles"
		_:
			return "Classic"

## Names a round for the pause and results screens. Only Obstacles has a
## difficulty and a seed. A friend needs everything named here to build the same walls.
static func round_label(
	mode: Value,
	world_seed: int,
	difficulty := ObstacleDifficulty.DEFAULT,
	world_size := WorldSize.DEFAULT
) -> String:
	var parts := PackedStringArray([display_name(mode)])
	if mode == Value.OBSTACLES:
		parts.append(ObstacleDifficulty.display_name(difficulty))
	if world_size != WorldSize.Value.NORMAL:
		parts.append("%s world" % WorldSize.display_name(world_size))
	if mode == Value.OBSTACLES:
		# The no-break space keeps the number beside its name when the label wraps.
		parts.append("seed\u00a0%d" % world_seed)
	return ", ".join(parts)

static func from_key(value: String) -> Value:
	match value.to_lower():
		"pitfall":
			return Value.PITFALL
		"obstacles":
			return Value.OBSTACLES
		_:
			return Value.CLASSIC
