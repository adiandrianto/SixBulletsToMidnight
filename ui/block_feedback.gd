extends Control

@onready var shield: Node2D = $Shield
var pulse: Tween
var labels: Array[Label] = []
var next_offset := 0

func _ready() -> void:
	$Caption.hide()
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
	var label := $Caption.duplicate() as Label
	label.text = "BLOCKED %d" % amount
	label.show()
	add_child(label)
	label.size = label.get_minimum_size()
	var offset := Vector2(-4, 0) if next_offset % 2 == 0 else Vector2(4, 9)
	next_offset += 1
	label.position = Vector2(-label.size.x * 0.5, $Caption.position.y) + offset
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
