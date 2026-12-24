extends Control

const ICON := preload("res://assets/trick_icons/wild_card.png")
const INK := Color("#101925")
const MINT := Color("#98fff0")

const STAMP := [
	"#...#.#.#...##.",
	"#...#.#.#...#.#",
	"#.#.#.#.#...#.#",
	"#.#.#.#.#...#.#",
	".#.#..#.###.##.",
]

var golden := false
var progress := 1.0
var flourish: Tween

func _init() -> void:
	name = "WildMarker"
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 1
	texture_filter = TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func display(active: bool, is_golden: bool, animate: bool) -> void:
	visible = active
	golden = is_golden
	if not active or animate:
		if flourish:
			flourish.kill()
		progress = 1.0
	if active and animate:
		progress = 0.0
		flourish = create_tween()
		flourish.tween_method(_advance, 0.0, 1.0, 0.4)
	queue_redraw()

func _advance(value: float) -> void:
	progress = value
	queue_redraw()

func _draw() -> void:
	var center := (size * 0.5).round()
	var radius := minf(12.0, minf(center.x, center.y) - 1.0)
	if radius <= 0:
		return
	draw_arc(center, radius, 0, TAU, 48, Color(MINT, 0.28), 3.0, true)
	draw_arc(center, radius, 0, TAU, 48, MINT, 1.2, true)
	# Leave the upper right for the golden multiplier and lower right for damage.
	var badge := center + Vector2(-1 if golden else 1, -1) * roundf(radius * 0.8)
	var extent := 6.0 + 2.0 * sin(PI * minf(1.0, progress * 2.0))
	var diamond := PackedVector2Array([Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT])
	var uv := PackedVector2Array()
	for i in diamond.size():
		uv.append(Vector2(0.5, 0.5) + diamond[i] * 0.5)
		diamond[i] = badge + diamond[i] * extent
	draw_colored_polygon(diamond, Color.WHITE, uv, ICON)
	draw_polyline(diamond + PackedVector2Array([diamond[0]]), MINT, 1.0)
	var font := get_theme_font("font", "Label")
	# A 17px stamp fits between adjacent chambers and the amount at lower right.
	var corner := center + Vector2(-12, 9)
	draw_rect(Rect2(corner, Vector2(17, 7)), INK)
	for y in STAMP.size():
		for x in STAMP[y].length():
			if STAMP[y][x] == "#":
				draw_rect(Rect2(corner + Vector2(x + 1, y + 1), Vector2.ONE), MINT)
	if progress < 1.0:
		var fade := Color(MINT, 1.0 - progress)
		draw_arc(center, radius * (0.5 + progress), 0, TAU, 40, fade, 2.0, true)
		var origin := center + Vector2(-20, -12 - 14 * progress)
		draw_string_outline(font, origin, "WILD!", HORIZONTAL_ALIGNMENT_CENTER, 40, 10, 3, Color(INK, fade.a))
		draw_string(font, origin, "WILD!", HORIZONTAL_ALIGNMENT_CENTER, 40, 10, fade)
