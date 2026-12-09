class_name BloodSplatter
extends Control

## Screen-space blood when the hunter takes damage: splats land toward the
## screen edges, hold briefly, then slowly fade. Presentation only.

@export var color := Color(0.55, 0.02, 0.05, 0.82)
@export var dark := Color(0.28, 0.0, 0.03, 0.85)
var fades: Array[Tween] = []
## Splats per hit: 1 plus one per this much damage, up to max_splats.
@export_range(1, 50) var damage_per_splat := 5
@export_range(1, 8) var max_splats := 4

# Each splat: {centre, radius, lobes and drops: Array[Vector3] (x, y, r),
# drips: Array[Vector3] (x, length, width), alpha and drip scale}
var splats: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
		# Body: overlapping lobes for an irregular outline.
		var lobes: Array[Vector3] = []
		for d in rng.randi_range(5, 8):
			var angle := rng.randf() * TAU
			var reach := radius * rng.randf_range(0.15, 0.6)
			lobes.append(Vector3(cos(angle) * reach, sin(angle) * reach, radius * rng.randf_range(0.35, 0.7)))
		# Streaks: shrinking droplets flung outward.
		var drops: Array[Vector3] = []
		for streak in rng.randi_range(4, 7):
			var angle := rng.randf() * TAU
			var reach := radius * rng.randf_range(0.8, 1.3)
			var r := rng.randf_range(1.5, 3.0)
			for step in rng.randi_range(2, 5):
				drops.append(Vector3(cos(angle) * reach, sin(angle) * reach, r))
				reach += r * 2.2 + rng.randf_range(0.5, 3.0)
				r *= 0.72
		for d in rng.randi_range(4, 8):
			var angle := rng.randf() * TAU
			var reach := radius * rng.randf_range(1.2, 2.6)
			drops.append(Vector3(cos(angle) * reach, sin(angle) * reach, rng.randf_range(0.8, 1.8)))
		var drips: Array[Vector3] = []
		for d in rng.randi_range(1, 3):
			drips.append(Vector3(rng.randf_range(-radius * 0.5, radius * 0.5), rng.randf_range(radius * 0.6, radius * 1.6), rng.randf_range(1.5, 3.0)))
		batch.append({"centre": centre, "radius": radius, "lobes": lobes, "drops": drops, "drips": drips, "alpha": 1.0, "drip_scale": 0.35})
	splats.append_array(batch)
	var clock := create_tween().set_ignore_time_scale(true)
	fades.append(clock)
	CombatMotion.append(clock, self, &"blood_splatter", func(p: Node2D) -> void:
		for item in batch:
			item.alpha = p.modulate.a
			item.drip_scale = p.scale.y
		queue_redraw())
	clock.finished.connect(finish_batch.bind(batch, weakref(clock)), CONNECT_ONE_SHOT)
	queue_redraw()

func finish_batch(batch: Array[Dictionary], clock: WeakRef) -> void:
	for item in batch:
		splats.erase(item)
	fades.erase(clock.get_ref())
	queue_redraw()

func clear() -> void:
	for fade in fades:
		fade.kill()
	fades.clear()
	splats.clear()
	queue_redraw()

func alpha_of(splat_data: Dictionary) -> float:
	return splat_data.alpha

func _draw() -> void:
	for splat_data in splats:
		var alpha := alpha_of(splat_data)
		var tint := Color(color, color.a * alpha)
		var shade := Color(dark, dark.a * alpha)
		var centre: Vector2 = splat_data.centre
		var radius: float = splat_data.radius
		# Drips run down slowly while the splat is fresh.
		var drip_scale: float = splat_data.drip_scale
		for drip: Vector3 in splat_data.drips:
			draw_rect(Rect2(centre + Vector2(drip.x - drip.z * 0.5, 0.0), Vector2(drip.z, drip.y * drip_scale)), shade)
		for lobe: Vector3 in splat_data.lobes:
			draw_circle(centre + Vector2(lobe.x, lobe.y), lobe.z + 1.0, shade)
		for lobe: Vector3 in splat_data.lobes:
			draw_circle(centre + Vector2(lobe.x - 0.5, lobe.y - 0.5), lobe.z, tint)
		for drop: Vector3 in splat_data.drops:
			draw_circle(centre + Vector2(drop.x, drop.y), drop.z, tint)
