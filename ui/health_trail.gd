class_name HealthTrail
extends Control

## White "recent damage" segment for a ProgressBar health bar: the bar's fill
## drops at once, the white part holds briefly, then slides down to it.
## Place beneath a health bar. Healing and new fights snap instantly.

@export var color := Color(1, 1, 1, 0.9)

var bar: Range
## Value the white segment currently reaches (in bar units).
var trail_value := 0.0
var tween: Tween
var last_max := 0.0
var poison := 0
var burn := 0

func show_status_damage(status: DuelStatuses) -> void:
	poison = status.poison if bar.value > 0 else 0
	burn = status.burn if bar.value > 0 else 0
	update_fill()

func _ready() -> void:
	bar = get_parent() as Range
	if bar is TextureProgressBar and bar.texture_progress:
		# Draw all segments with the same pointed cap, beneath the HP label.
		set("texture", bar.texture_progress)
		bar.tint_progress.a = 0.0
	trail_value = bar.value
	last_max = bar.max_value
	bar.value_changed.connect(_on_value_changed)
	resized.connect(update_fill)
	update_fill()

func snap() -> void:
	if tween:
		tween.kill()
		tween = null
	trail_value = bar.value
	last_max = bar.max_value
	update_fill()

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
	update_fill()

func _set_trail(value: float) -> void:
	trail_value = value
	update_fill()

func fill_x(value: float) -> float:
	var span := bar.max_value - bar.min_value
	return size.x * (clampf((value - bar.min_value) / span, 0.0, 1.0) if span > 0.0 else 0.0)

func update_fill() -> void:
	var after_burn := fill_x(bar.value - burn)
	var after_poison := fill_x(bar.value - burn - poison)
	var current := fill_x(bar.value)
	if bar is TextureProgressBar:
		var fill_material := material as ShaderMaterial
		fill_material.set_shader_parameter(&"bar_width", size.x)
		fill_material.set_shader_parameter(&"ends", Vector4(after_poison, after_burn, current, fill_x(trail_value)))
		fill_material.set_shader_parameter(&"trail_color", color)
		return
	_segment($Loss, current, fill_x(trail_value))
	_segment($Burn, after_burn, current)
	_segment($Poison, after_poison, after_burn)

func _segment(segment: ColorRect, start: float, end: float) -> void:
	segment.visible = end > start
	segment.offset_left = start
	segment.offset_right = end
