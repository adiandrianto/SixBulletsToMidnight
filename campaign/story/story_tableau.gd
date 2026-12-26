class_name StoryTableau
extends Node2D
## Draw in logical 480-wide coordinates. The host clips to the picture frame.
@export var reveal_beat: int
@onready var ambient: AnimationPlayer = $Ambient
@onready var reveal_player: AnimationPlayer = $Reveal

var time := 0.0:
	set(value):
		time = value
		queue_redraw()
var reveal := 0.0:
	set(value):
		reveal = value
		queue_redraw()

const INK := Color("101010")
const NIGHT := Color("252422")
const GOLD := Color("ffca69")
const CREAM := Color("efe1c7")
const RED := Color("ef3931")
var halo := GradientTexture2D.new()


func _ready() -> void:
	halo.gradient = Gradient.new()
	halo.gradient.offsets = PackedFloat32Array([0, 0.44, 1])
	halo.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5, 0.5)
	halo.fill_to = Vector2(1, 0.5)
	ambient.play(&"drift")


func show_beat(index: int, instant: bool) -> void:
	if index != reveal_beat or instant:
		reveal_player.stop()
		reveal = float(index >= reveal_beat)
	else:
		reveal_player.play(&"unveil")


func glow(x: float, y: float, rx: float, ry: float, color: Color) -> void:
	draw_texture_rect(halo, Rect2(x - rx, y - ry, rx * 2, ry * 2), false, color)


func box(x: float, y: float, w: float, h: float, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), color)


func stroke(x: float, y: float, end_x: float, end_y: float, color: Color, width := 1.0) -> void:
	draw_line(Vector2(x, y), Vector2(end_x, end_y), color, width, true)


func shape(points: Array, color: Color) -> void:
	var vertices := PackedVector2Array()
	for i in range(0, points.size(), 2):
		vertices.append(Vector2(points[i], points[i + 1]))
	draw_colored_polygon(vertices, color)


func dust(count: int, span: float, rise: float, color: Color) -> void:
	for i in count:
		var phase := fposmod(i * 0.618 + time * rise / 12.0, 1.0)
		var x := 240 + span * sin(i * 71.3) + 6 * sin(i + time * PI / 3)
		box(x, 152 * (1 - phase), 1.2, 1.8, Color(color, sin(phase * PI) * 0.8))
