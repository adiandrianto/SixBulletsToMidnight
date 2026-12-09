class_name CombatCue
extends Resource

## Floating text, pulse colour and a cue name from res://sounds/sfx.tscn.

@export var color := Color.WHITE
## Label text; %d is replaced by the amount, %s (statuses) by the status name.
@export var text_format := "+%d"
@export var sound: StringName
