class_name TutorialFocus
extends Control

## Draws a pulsing frame and arrow in screen space without intercepting input.
var target: Control
var elapsed := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)

func point_to(control: Control) -> void:
	target = control
	visible = target != null
	queue_redraw()

func _process(delta: float) -> void:
	elapsed += delta
	if target:
		queue_redraw()

func target_rect() -> Rect2:
	var bounds := Rect2(Vector2.ZERO, target.size)
	if target is RevolverWheel:
		var wheel := target as RevolverWheel
		var radius := wheel.cylinder_radius + wheel.rim_width * 0.5
		bounds = Rect2(-Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		for chamber in wheel.get_chambers():
			bounds = bounds.merge(chamber.get_rect())
	var transform_to_local := get_global_transform_with_canvas().affine_inverse() * target.get_global_transform_with_canvas()
	return transform_to_local * bounds

func _draw() -> void:
	if not is_instance_valid(target) or not target.is_visible_in_tree():
		return
	var rect := target_rect()
	var pulse := 0.5 + 0.5 * sin(elapsed * TAU * 1.8)
	var color := Color(1.0, 0.8, 0.32, 0.75 + 0.25 * pulse)
	draw_rect(rect.grow(3.0 + 1.5 * pulse), color, false, 2.0, true)
	draw_rect(rect.grow(6.0 + 1.5 * pulse), Color(1.0, 0.8, 0.32, 0.2 + 0.2 * pulse), false, 1.0, true)
	var arrow_y := rect.get_center().y
	var arrow_offset := 2.0 * pulse
	var tip_x := rect.position.x - 5.0 - arrow_offset if rect.get_center().x > size.x * 0.5 else rect.end.x + 5.0 + arrow_offset
	var direction := 1.0 if rect.get_center().x > size.x * 0.5 else -1.0
	var base_x := tip_x - direction * 10.0
	draw_colored_polygon(PackedVector2Array([
		Vector2(base_x, arrow_y - 5.0), Vector2(tip_x, arrow_y), Vector2(base_x, arrow_y + 5.0),
	]), color)
