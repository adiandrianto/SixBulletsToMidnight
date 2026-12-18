extends Control

const GOLD := Color("#ffce78")
const IVORY := Color("#fff1cc")
var angle := 0.0
var outcome := ""


func play(chamber: int, restored: int, duration: float) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 200
	var tween := create_tween()
	tween.tween_method(rotate_wheel, 0.0, TAU * (3.0 - chamber / 6.0), duration).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	await tween.finished
	outcome = "Life bullet   +%d HP" % restored if restored else "Empty chamber"
	queue_redraw()
	await get_tree().create_timer(0.85).timeout


func rotate_wheel(value: float) -> void:
	angle = value
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.025, 0.025, 0.89))
	draw_circle(center, 48, GOLD)
	draw_circle(center, 46, Color("#573b32"))
	draw_circle(center, 8, GOLD)
	draw_circle(center, 5, Color("#271b1b"))
	for i in 6:
		var pos := center + Vector2.UP.rotated(angle + i * TAU / 6.0) * 31
		draw_circle(pos, 13, Color("#a27b55"))
		draw_circle(pos, 11, Color("#170f10"))
		if i == 0:
			draw_circle(pos, 9, GOLD)
			draw_circle(pos, 6, Color("#b54436"))
			draw_rect(Rect2(pos - Vector2(5, 1), Vector2(10, 2)), IVORY)
			draw_rect(Rect2(pos - Vector2(1, 5), Vector2(2, 10)), IVORY)
	draw_colored_polygon(PackedVector2Array([center + Vector2(-7, -60), center + Vector2(7, -60), center + Vector2(0, -46)]), GOLD)
	draw_string(ThemeDB.fallback_font, Vector2(0, center.y - 69), "SECOND CHANCE", HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, GOLD)
	draw_string(ThemeDB.fallback_font, Vector2(0, center.y + 72), outcome if outcome else "One life bullet in six", HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, IVORY)
