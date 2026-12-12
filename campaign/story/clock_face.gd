@tool
class_name ClockFace
extends Control
## The small clock in a chapter intro's header: the chapter's hour, both hands
## in the chapter's accent colour.

@export_range(1, 12) var hour := 6:
	set(value):
		hour = value
		display_hour = value
var display_hour := 6.0:
	set(value):
		display_hour = value
		queue_redraw()
@export var hand_color := Color(0.937, 0.882, 0.78):
	set(value):
		hand_color = value
		queue_redraw()
@export var rim_color := Color(0.54, 0.46, 0.34)


func _draw() -> void:
	var center := size / 2.0
	var radius := minf(size.x, size.y) / 2.0 - 1.0
	draw_arc(center, radius, 0.0, TAU, 32, rim_color, 1.0)
	# Minute hand at twelve; hour hand at `hour`.
	draw_line(center, center + Vector2(0, -radius + 2.0), hand_color, 1.0)
	for i in 12:
		var tick := Vector2.from_angle(i * TAU / 12)
		draw_line(center + tick * (radius - 2), center + tick * radius, rim_color)
	var angle := TAU * display_hour / 12.0 - PI / 2.0
	draw_line(center, center + Vector2.from_angle(angle) * (radius * 0.6), hand_color, 2.0)
	draw_rect(Rect2(center - Vector2.ONE, Vector2(2, 2)), hand_color)
