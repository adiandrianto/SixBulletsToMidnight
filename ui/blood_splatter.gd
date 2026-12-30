class_name BloodSplatter
extends Control

## Screen-space blood when the hunter takes damage: splats land toward the
## screen edges, hold briefly, then slowly fade. Presentation only.

var fades: Array[Tween] = []
## Splats per hit: 1 plus one per this much damage, up to max_splats.
@export_range(1, 50) var damage_per_splat := 5
@export_range(1, 8) var max_splats := 4

var splats: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	$Splat.hide()
	rng.randomize()

func splat(amount: int) -> void:
	if amount <= 0:
		return
	var count := mini(1 + amount / damage_per_splat, max_splats)
	var area := size if size.x > 0 else get_viewport_rect().size
	var batch: Array[Dictionary] = []
	for i in count:
		# Near an edge or corner, never over the middle of the screen.
		var side := rng.randi_range(0, 3)
		var along := rng.randf_range(0.08, 0.92)
		var inset := rng.randf_range(0.0, 0.16)
		var centre: Vector2 = [
			Vector2(inset, along), Vector2(1.0 - inset, along),
			Vector2(along, inset), Vector2(along, 1.0 - inset)][side] * area
		var radius := rng.randf_range(8.0, 13.0) + amount * 0.35
		var art := $Splat.duplicate() as Node2D
		add_child(art)
		art.position = centre
		art.scale *= radius / 10.0
		art.get_node("Splash").rotation += rng.randf() * TAU
		art.show()
		batch.append({"art": art, "alpha": 1.0})
	splats.append_array(batch)
	var clock := create_tween().set_ignore_time_scale(true)
	fades.append(clock)
	CombatMotion.append(clock, self, &"blood_splatter", func(p: Node2D) -> void:
		for item in batch:
			item.alpha = p.modulate.a
			item.art.modulate.a = item.alpha
			item.art.get_node("Drips").scale.y = p.scale.y)
	clock.finished.connect(finish_batch.bind(batch, weakref(clock)), CONNECT_ONE_SHOT)

func finish_batch(batch: Array[Dictionary], clock: WeakRef) -> void:
	for item in batch:
		item.art.queue_free()
		splats.erase(item)
	fades.erase(clock.get_ref())

func clear() -> void:
	for fade in fades:
		fade.kill()
	fades.clear()
	for item in splats:
		item.art.queue_free()
	splats.clear()

func alpha_of(splat_data: Dictionary) -> float:
	return splat_data.alpha
