class_name WorldSizeSelector
extends OptionButton

## The world-size picker shared by the main menu, layout screen and High Scores.

signal world_size_chosen(world_size: WorldSize.Value)

func _ready() -> void:
	for world_size in WorldSize.ALL:
		add_item(WorldSize.display_name(world_size), world_size)
	show_world_size(WorldSize.DEFAULT)
	item_selected.connect(func(_index: int) -> void: world_size_chosen.emit(get_world_size()))

func show_world_size(world_size: WorldSize.Value) -> void:
	select(get_item_index(world_size))

func get_world_size() -> WorldSize.Value:
	return get_selected_id() as WorldSize.Value
