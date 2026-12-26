extends Node2D

@onready var burn: GPUParticles2D = $Burn
@onready var poison: GPUParticles2D = $Poison

func align_to_sprite(sprite_size: Vector2, idle_texture_size: Vector2) -> void:
	var art_origin := (sprite_size - idle_texture_size) * 0.5
	burn.position = art_origin + idle_texture_size * Vector2(0.46, 0.67)
	poison.position = art_origin + idle_texture_size * Vector2(0.46, 0.50)
	var burn_material := burn.process_material as ParticleProcessMaterial
	var poison_material := poison.process_material as ParticleProcessMaterial
	burn_material.emission_box_extents = Vector3(idle_texture_size.x * 0.21, idle_texture_size.y * 0.08, 0.0)
	poison_material.emission_box_extents = Vector3(idle_texture_size.x * 0.28, idle_texture_size.y * 0.12, 0.0)

func show_statuses(burning: int, poisoned: int) -> void:
	burn.amount_ratio = lerpf(0.35, 1.0, float(burning) / DuelStatuses.BURN_CAP)
	poison.amount_ratio = lerpf(0.45, 1.0, float(poisoned) / DuelStatuses.POISON_CAP)
	set_emitter_active(burn, burning > 0)
	set_emitter_active(poison, poisoned > 0)

func set_emitter_active(emitter: GPUParticles2D, active: bool) -> void:
	if emitter.emitting == active:
		return
	emitter.visible = active
	if active:
		emitter.restart()
	else:
		emitter.emitting = false
