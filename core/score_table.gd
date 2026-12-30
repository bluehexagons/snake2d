class_name ScoreTable
extends RefCounted

## Names the high-score lists. Obstacles keeps one for each difficulty, because
## the same score takes more skill on a harder board.

const NAMES: Dictionary[String, String] = {
	"classic": "Classic",
	"pitfall": "Pitfall",
	"obstacles_easy": "Obstacles, Easy",
	# Saves from before difficulties existed used this key for every layout.
	"obstacles": "Obstacles, Normal",
	"obstacles_hard": "Obstacles, Hard",
	"obstacles_expert": "Obstacles, Expert",
}

static func keys() -> Array[String]:
	return NAMES.keys()

static func key(
	mode: GameMode.Value, difficulty := ObstacleDifficulty.DEFAULT
) -> String:
	if mode != GameMode.Value.OBSTACLES or difficulty == ObstacleDifficulty.Value.NORMAL:
		return GameMode.key(mode)
	return "%s_%s" % [GameMode.key(mode), ObstacleDifficulty.key(difficulty)]
