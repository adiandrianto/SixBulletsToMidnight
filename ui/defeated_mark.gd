class_name DefeatedMark
extends Control

## A big red X across a defeated enemy's panel.

@export var color := Color(0.86, 0.1, 0.1)
@export var outline := Color(0.14, 0.02, 0.03)
@export_range(1.0, 8.0, 0.5) var width := 4.0
@export_range(0.0, 20.0, 1.0) var margin := 4.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var a := Vector2(margin, margin)
	var b := size - Vector2(margin, margin)
	for pass_color: Color in [outline, color]:
		var w := width + (2.0 if pass_color == outline else 0.0)
		draw_line(a, b, pass_color, w)
		draw_line(Vector2(b.x, a.y), Vector2(a.x, b.y), pass_color, w)
