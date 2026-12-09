class_name RoundInstance
extends RefCounted

var definition: BulletDefinition
var temporary: bool
## Wild Card: counts as Wild for combos until fired (then cleared).
var wild_card := false

func _init(source: BulletDefinition, is_temporary: bool = false) -> void:
	definition = source
	temporary = is_temporary
