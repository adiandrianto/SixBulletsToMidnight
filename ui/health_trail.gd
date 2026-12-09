class_name HealthTrail
extends Control

## White "recent damage" segment for a ProgressBar health bar: the bar's fill
## drops at once, the white part holds briefly, then slides down to it.
## Add with HealthTrail.attach(bar); healing and new fights snap instantly.

@export var color := Color(1, 1, 1, 0.9)

var bar: TextureProgressBar
## Value the white segment currently reaches (in bar units).
var trail_value := 0.0
var tween: Tween
var last_max := 0.0
var poison := 0
var burn := 0

static func attach(target: TextureProgressBar) -> HealthTrail:
	var trail := HealthTrail.new()
	trail.bar = target
	target.add_child(trail)
	# Behind the bar's own labels.
	target.move_child(trail, 0)
	return trail

func show_status_damage(status: DuelStatuses) -> void:
	poison = status.poison if bar.value > 0 else 0
	burn = status.burn if bar.value > 0 else 0
	queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	trail_value = bar.value
	last_max = bar.max_value
	bar.value_changed.connect(_on_value_changed)

func snap() -> void:
	if tween:
		tween.kill()
		tween = null
	trail_value = bar.value
	last_max = bar.max_value
	queue_redraw()

func _on_value_changed(value: float) -> void:
	# A new maximum means a different combatant or fight: no trail.
	if value >= trail_value or bar.max_value != last_max:
		snap()
		return
	if tween:
		tween.kill()
	tween = create_tween().set_ignore_time_scale(true)
	var start := trail_value
	CombatMotion.append(tween, self, &"health_trail", func(p: Node2D) -> void:
		_set_trail(lerpf(value, start, p.scale.x)))
	tween.tween_callback(func() -> void: tween = null)
	queue_redraw()

func _set_trail(value: float) -> void:
	trail_value = value
	queue_redraw()

func fill_x(value: float) -> float:
	var span := bar.max_value - bar.min_value
	return size.x * (clampf((value - bar.min_value) / span, 0.0, 1.0) if span > 0.0 else 0.0)

func _draw() -> void:
	var inset := 0.0
	var back := bar.get_theme_stylebox("background") as StyleBoxFlat
	if back:
		inset = back.border_width_top
	var from := fill_x(bar.value)
	var height := size.y - inset * 2.0
	if trail_value > bar.value:
		draw_rect(Rect2(from, inset, fill_x(trail_value) - from, height), color)
	# Forecast damage from the current HP edge in tick order.
	var after_burn := fill_x(bar.value - burn)
	if after_burn < from:
		draw_rect(Rect2(after_burn, inset, from - after_burn, height), Color("ff9b42"))
	var after_poison := fill_x(bar.value - burn - poison)
	if after_poison < after_burn:
		draw_rect(Rect2(after_poison, inset, after_burn - after_poison, height), Color("6b9338ff"))
