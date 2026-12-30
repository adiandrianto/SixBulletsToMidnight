class_name DefeatedMark
extends Control

## Stretch the scene's crossed lines with the enemy panel.
@export var design_size := Vector2(100, 58)

func _ready() -> void:
	resized.connect(_fit)
	_fit()

func _fit() -> void:
	for line: Line2D in get_children():
		line.scale = size / design_size
