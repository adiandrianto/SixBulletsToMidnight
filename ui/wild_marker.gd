extends Control

var golden := false
var flourish: Tween
@onready var badge_x: float = $Center/Badge.position.x
@onready var start_y: float = $Center/Flourish.position.y

func display(active: bool, is_golden: bool, animate: bool) -> void:
	visible = active
	golden = is_golden
	$Center/Badge.position.x = -badge_x if golden else badge_x
	if not active or animate:
		if flourish:
			flourish.kill()
		_advance(1.0)
	if active and animate:
		flourish = create_tween()
		flourish.tween_method(_advance, 0.0, 1.0, 0.4)

func _ready() -> void:
	_advance(1.0)

func _advance(progress: float) -> void:
	$Center/Badge.scale = Vector2.ONE * (1.0 + sin(PI * minf(1.0, progress * 2.0)) / 3.0)
	$Center/Pulse.scale = Vector2.ONE * (0.5 + progress)
	$Center/Pulse.modulate.a = 1.0 - progress
	$Center/Flourish.modulate.a = 1.0 - progress
	$Center/Flourish.position.y = start_y - progress * 14.0
