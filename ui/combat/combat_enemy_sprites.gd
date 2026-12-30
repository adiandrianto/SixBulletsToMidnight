class_name CombatEnemySprites
extends Node

## Enemy figures on the combat screen: one sprite per enemy (index 0 is the
## scene's Enemy node, the rest are the flank nodes), their poses, flash
## materials, status particles, defeat fades, target outline and hit-testing.

const EnemyStatusParticles := preload("uid://rc0bghcyenpa")  # res://ui/combat_feedback/enemy_status_particles.gd
## Template for every enemy sprite: outline settings (colour, width, softness)
## come from this resource; flash_amount drives hit feedback on the same material.
const ENEMY_SPRITE_MATERIAL := preload("uid://jqng0iw7lh0y")  # res://ui/styles/outline_shader.tres
const ENEMY_HURT_TEXTURE := preload("uid://cc56amdre3go7")  # res://ui/enemy_hurt.png
const ENEMY_SHOOT_TEXTURE := preload("uid://ck1leq51b1gje")  # res://ui/enemy_shoot.png

var flank_nodes: Array[TextureRect]
var flank_offsets: Array[Vector2]
var base_scales: Array[Vector2]
var screen: CombatScreen
## One sprite per enemy in roster order, with its rest position and material.
var arts: Array[TextureRect] = []
var rests: Array[Vector2] = []
var materials: Array[ShaderMaterial] = []
var status_particles: Array[EnemyStatusParticles] = []
var fades: Dictionary[int, Tween] = {}
## Alpha masks of enemy pose textures, for clicks on the drawn figure only.
var masks: Dictionary[Texture2D, Image] = {}
var rest_position: Vector2
var idle_texture: Texture2D
var hit_material: ShaderMaterial
## Roster index -> pose textures, scoped to this encounter only.
var regular_poses := {}

var duel: Duel:
	get: return screen.duel
var main_art: TextureRect:
	get: return screen.enemy_art


func _init(owner_screen: CombatScreen) -> void:
	screen = owner_screen
	name = "EnemySprites"


## Prepares the scene's main enemy sprite. Called from the screen's _ready.
func setup() -> void:
	idle_texture = main_art.texture
	rest_position = main_art.position
	flank_nodes = [screen.get_node("LeftEnemy"), screen.get_node("RightEnemy")]
	for art: TextureRect in [main_art] + flank_nodes:
		base_scales.append(art.scale)
		art.material = art.material.duplicate()
		art.material.set_shader_parameter("flash_amount", 0.0)
		art.material.set_shader_parameter("outline_width", 0.0)
		art.gui_input.connect(on_art_input.bind(base_scales.size() - 1))
	for art in flank_nodes:
		flank_offsets.append(art.position - rest_position)
	hit_material = main_art.material
	arts = [main_art]
	rests = [rest_position]
	materials = [hit_material]
	status_particles = [main_art.get_node("Statuses")]
	duel.changed.connect(refresh)


## Gives every enemy after the first its own sprite, drawn behind the main one.
func build() -> void:
	for i in fades:
		fades[i].kill()
	fades.clear()
	main_art.modulate = Color.WHITE
	main_art.show()
	for i in range(arts.size() - 1, 0, -1):
		arts[i].hide()
		status_particles[i].show_statuses(0, 0)
	arts.resize(1)
	rests.resize(1)
	materials.resize(1)
	status_particles.resize(1)
	var flanks := mini(duel.enemies.size() - 1, flank_offsets.size())
	# With a single flank, put the midpoint of the pair on the sight line.
	var pair_shift := Vector2.ZERO
	if flanks == 1:
		pair_shift = Vector2(-flank_offsets[0].x * 0.5, flank_offsets[0].y)
	rests[0] = rest_position + pair_shift
	screen.get_node("Enemy2").position.x = rests[0].x
	for slot in flanks:
		var art := flank_nodes[slot]
		arts.append(art)
		rests.append(rest_position + flank_offsets[slot] + Vector2(pair_shift.x, 0))
		materials.append(art.material)
		status_particles.append(art.get_node("Statuses"))
	for i in arts.size():
		var definition := duel.enemies[i].definition
		var has_art := definition.pose_idle != null or regular_poses.has(i)
		var boss_art := definition.tier == EnemyDefinition.Tier.BOSS and has_art
		if i == 0:
			# The reflected silhouette belongs to the original gunslinger.
			screen.get_node("Enemy2").visible = not has_art
		arts[i].scale = base_scales[i]
		arts[i].get_node("ContactShadow").visible = has_art
		if has_art:
			# Leave the group intent icons and counter text clear of the hats.
			if arts.size() > 1:
				arts[i].scale = Vector2.ONE * (screen.group_boss_scale if boss_art else screen.group_figure_scale)
				rests[i].y = rest_position.y + (screen.group_figure_drop if boss_art or i > 0 else screen.group_leader_drop)
			else:
				arts[i].scale = Vector2.ONE * (screen.solo_boss_scale if boss_art else screen.solo_figure_scale)
			light_figure(i)
		reset(i)
		status_particles[i].align_to_sprite(arts[i].size, arts[i].texture.get_size())
	screen.apply_scene_tint()
	refresh()


func light_figure(index: int) -> void:
	var sky := screen.get_node("Background").material as ShaderMaterial
	var ambient := Color(0.275, 0.263, 0.247)
	if sky and sky.get_shader_parameter("sky_color") is Color:
		ambient = sky.get_shader_parameter("sky_color")
	materials[index].set_shader_parameter("sky_light", ambient)
	# The backlight is near the horizon, left of centre on the night sets.
	materials[index].set_shader_parameter("lit_side", 1.0 if rests[index].x < rest_position.x else -1.0)


func pose(index: int, pose_name: StringName) -> Texture2D:
	var definition: EnemyDefinition = duel.enemies[index].definition if duel.has_enemy(index) else null
	var poses: Dictionary = regular_poses.get(index, {}) if definition and definition.tier == EnemyDefinition.Tier.NORMAL else {}
	match pose_name:
		&"hurt":
			return definition.pose_hurt if definition and definition.pose_hurt else poses.get(&"hurt", ENEMY_HURT_TEXTURE)
		&"attack":
			return definition.pose_attack if definition and definition.pose_attack else poses.get(&"attack", ENEMY_SHOOT_TEXTURE)
	return definition.pose_idle if definition and definition.pose_idle else poses.get(&"idle", idle_texture)


## Refreshes the status effects, defeat fade and target outline for each sprite.
func refresh() -> void:
	var group := duel.enemies.size() > 1
	for i in arts.size():
		var art := arts[i]
		var foe := duel.enemies[i] if i < duel.enemies.size() else null
		art.tooltip_text = foe.definition.title if foe and group else ""
		var alive := foe != null and foe.alive
		status_particles[i].show_statuses(foe.status.burn if alive else 0, foe.status.poison if alive else 0)
		var defeated := group and foe != null and not alive
		if not defeated:
			if fades.has(i):
				fades[i].kill()
				fades.erase(i)
			art.modulate = Color.WHITE
			art.show()
		elif art.visible and not fades.has(i):
			# Defeated enemies leave the field.
			var fade := art.create_tween().set_ignore_time_scale(true)
			CombatMotion.append(fade, art, &"enemy_defeat", func(p: Node2D) -> void: art.modulate.a = p.modulate.a, screen.defeated_fade_seconds / CombatMotion.length(&"enemy_defeat"))
			fade.tween_callback(art.hide)
			fades[i] = fade
	refresh_target_outline()


## Outlines the selected enemy's sprite; every other sprite has none.
func refresh_target_outline() -> void:
	var group := duel.enemies.size() > 1
	var width: float = ENEMY_SPRITE_MATERIAL.get_shader_parameter("outline_width")
	for i in materials.size():
		var selected := i == duel.target_index and i < duel.enemies.size() and duel.enemies[i].alive \
			and (group or screen.outline_target_in_solo) and not duel.is_finished()
		materials[i].set_shader_parameter("outline_width", width if selected else 0.0)


## Index of the living enemy whose drawn figure is under a global point, else -1.
## The main sprite stands in front of the flanking ones, so it is tested first.
func enemy_at(global_point: Vector2) -> int:
	for i in arts.size():
		if i >= duel.enemies.size() or not duel.enemies[i].alive:
			continue
		var art := arts[i]
		if art.visible and art.texture and covers_figure(art, art.get_global_transform().affine_inverse() * global_point):
			return i
	return -1


## True when a point local to the sprite lands on (or within 2 px of) an opaque pixel.
func covers_figure(art: TextureRect, local: Vector2) -> bool:
	var texture_size := art.texture.get_size()
	var pixel := local - (art.size - texture_size) * 0.5
	if not Rect2(Vector2.ZERO, texture_size).has_point(pixel):
		return false
	# The idle gunslinger's atlas adds space opposite the trailing scarf.
	# get_image() returns the source region without that transparent margin.
	if art.texture is AtlasTexture:
		pixel -= (art.texture as AtlasTexture).margin.position
	var mask: Image = masks.get(art.texture)
	if mask == null:
		mask = art.texture.get_image()
		if mask == null:
			return true
		if mask.is_compressed():
			mask.decompress()
		masks[art.texture] = mask
	for offset: Vector2i in [Vector2i.ZERO, Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
		var p := Vector2i(pixel) + offset
		if p.x >= 0 and p.y >= 0 and p.x < mask.get_width() and p.y < mask.get_height() and mask.get_pixelv(p).a >= 0.5:
			return true
	return false


func reset(index: int) -> void:
	if index < 0 or index >= arts.size():
		return
	arts[index].texture = pose(index, &"idle")
	arts[index].position = rests[index]
	materials[index].set_shader_parameter("flash_amount", 0.0)


func reset_all() -> void:
	for i in arts.size():
		reset(i)


## Screen-space point on an enemy's sprite; spot is relative to its visible area.
func point(index: int, spot: Vector2) -> Vector2:
	index = clampi(index, 0, arts.size() - 1)
	var art := arts[index]
	var centre := rests[index] + art.size * 0.5
	return centre + (art.size * spot - art.size * 0.5) * art.scale


func on_art_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	if not click or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT or duel.enemies.size() < 2:
		return
	# Only the drawn figure counts, not the transparent rect around it.
	var art := arts[index]
	var hit := enemy_at(art.get_global_transform() * click.position)
	if hit >= 0 and screen.request_target(hit):
		art.accept_event()
