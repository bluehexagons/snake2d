class_name ScoreTable
extends RefCounted

## Names the high-score lists. Obstacles keeps one for each difficulty, because
## the same score takes more skill on a harder board. Every list exists once for
## each world size, because a larger board holds a longer snake.

const LISTS: Dictionary[String, String] = {
	"classic": "Classic",
	"pitfall": "Pitfall",
	"obstacles_easy": "Obstacles, Easy",
	# Saves from before difficulties existed used this key for every layout.
	"obstacles": "Obstacles, Normal",
	"obstacles_hard": "Obstacles, Hard",
	"obstacles_expert": "Obstacles, Expert",
}

static func keys() -> Array[String]:
	var all: Array[String] = []
	for world_size in WorldSize.ALL:
		for list in LISTS:
			all.append(sized_key(list, world_size))
	return all

static func key(
	mode: GameMode.Value,
	difficulty := ObstacleDifficulty.DEFAULT,
	world_size := WorldSize.DEFAULT
) -> String:
	return sized_key(list_key(mode, difficulty), world_size)

static func list_key(mode: GameMode.Value, difficulty := ObstacleDifficulty.DEFAULT) -> String:
	if mode != GameMode.Value.OBSTACLES or difficulty == ObstacleDifficulty.Value.NORMAL:
		return GameMode.key(mode)
	return "%s_%s" % [GameMode.key(mode), ObstacleDifficulty.key(difficulty)]

## The Normal world keeps the keys from before world sizes existed.
static func sized_key(list: String, world_size: WorldSize.Value) -> String:
	return list if world_size == WorldSize.Value.NORMAL else "%s_%s" % [list, WorldSize.key(world_size)]
