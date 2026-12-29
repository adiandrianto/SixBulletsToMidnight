class_name RoundInstance
extends RefCounted

var definition: BulletDefinition
var temporary: bool
## Wild Chamber fires this as a Wild Round once, preserving the original definition.
var wild_card := false

func _init(source: BulletDefinition, is_temporary: bool = false) -> void:
	definition = source
	temporary = is_temporary
