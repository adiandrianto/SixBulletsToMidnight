extends Node2D

@onready var burn: CPUParticles2D = $Burn
@onready var poison: CPUParticles2D = $Poison

func align_to_sprite(sprite_size: Vector2, idle_texture_size: Vector2) -> void:
	var art_origin := (sprite_size - idle_texture_size) * 0.5
	burn.position = art_origin + idle_texture_size * Vector2(0.46, 0.67)
	poison.position = art_origin + idle_texture_size * Vector2(0.46, 0.50)
	burn.emission_rect_extents = idle_texture_size * Vector2(0.21, 0.08)
	poison.emission_rect_extents = idle_texture_size * Vector2(0.28, 0.12)

func show_statuses(burning: bool, poisoned: bool) -> void:
	set_emitter_active(burn, burning)
	set_emitter_active(poison, poisoned)

func set_emitter_active(emitter: CPUParticles2D, active: bool) -> void:
	if emitter.emitting == active:
		return
	emitter.visible = active
	if active:
		emitter.restart()
	else:
		emitter.emitting = false
