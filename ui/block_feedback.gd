extends Control

const FONT := preload("uid://b8apseqdivb1i")  # res://assets/fonts/PressStart2P-Regular.ttf
const BLUE := Color("62bfff")

var shield := Node2D.new()
var pulse: Tween
var labels: Array[Label] = []
var next_offset := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	add_child(shield)
	var outline := Line2D.new()
	outline.points = PackedVector2Array([
		Vector2(-9, -9), Vector2(0, -12), Vector2(9, -9),
		Vector2(8, 2), Vector2(0, 10), Vector2(-8, 2), Vector2(-9, -9),
	])
	outline.width = 2.0
	outline.default_color = BLUE
	shield.add_child(outline)
	shield.modulate.a = 0.0

func show_block(amount: int) -> void:
	if pulse:
		pulse.kill()
	shield.scale = Vector2.ONE * 0.8
	shield.modulate.a = 1.0
	pulse = create_tween().set_ignore_time_scale(true)
	CombatMotion.append(pulse, shield, &"block_shield", func(p: Node2D) -> void:
		shield.scale = p.scale
		shield.modulate.a = p.modulate.a)
	var label := Label.new()
	label.text = "BLOCKED %d" % amount
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_color", BLUE)
	label.add_theme_color_override("font_outline_color", Color("241b26"))
	label.add_theme_constant_override("outline_size", 2)
	add_child(label)
	label.size = label.get_minimum_size()
	var offset := Vector2(-4, 0) if next_offset % 2 == 0 else Vector2(4, 9)
	next_offset += 1
	label.position = Vector2(-label.size.x * 0.5, 16) + offset
	labels.append(label)
	var float_tween := label.create_tween().set_ignore_time_scale(true)
	CombatMotion.float_control(float_tween, label, &"block_text")
	float_tween.chain().tween_callback(func() -> void:
		labels.erase(label)
		label.queue_free())

func reset() -> void:
	if pulse:
		pulse.kill()
		pulse = null
	shield.scale = Vector2.ONE
	shield.modulate.a = 0.0
	for label in labels:
		label.free()
	labels.clear()
	next_offset = 0
