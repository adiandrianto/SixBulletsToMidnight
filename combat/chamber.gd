class_name Chamber
extends RefCounted

enum Modifier { NORMAL, GOLDEN }

var index: int
var modifier: Modifier
## A jam belongs to this chamber, independent of its round. Only Grease or
## firing the jammed chamber clears it.
var jammed := false
var bullet: RoundInstance

func _init(slot: int, kind: Modifier) -> void:
	index = slot
	modifier = kind
