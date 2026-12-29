class_name CombatEnemySprites
extends Node

## Enemy figures on the combat screen: one sprite per enemy (index 0 is the
## scene's Enemy node, the rest are built beside it), their poses, flash
## materials, status particles, defeat fades, target outline and hit-testing.

const ENEMY_STATUS_PARTICLES := preload("uid://d33k16fkrpo1q")  # res://ui/combat_feedback/enemy_status_particles.tscn
const EnemyStatusParticles := preload("uid://rc0bghcyenpa")  # res://ui/combat_feedback/enemy_status_particles.gd
## Template for every enemy sprite: outline settings (colour, width, softness)
## come from this resource; flash_amount drives hit feedback on the same material.
const ENEMY_SPRITE_MATERIAL := preload("uid://jqng0iw7lh0y")  # res://ui/styles/outline_shader.tres
const ENEMY_HURT_TEXTURE := preload("uid://cc56amdre3go7")  # res://ui/enemy_hurt.png
const ENEMY_SHOOT_TEXTURE := preload("uid://ck1leq51b1gje")  # res://ui/enemy_shoot.png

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
	hit_material = new_material()
	main_art.material = hit_material
	# Clicks reach the screen, which hit-tests the drawn figures (see
	# CombatScreen._gui_input), so this sprite's transparent rect no longer
	# hides the enemies behind it.
	main_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rest_position = main_art.position
	main_art.pivot_offset = main_art.size * 0.5
	main_art.gui_input.connect(on_art_input.bind(0))
	arts = [main_art]
	rests = [rest_position]
	materials = [hit_material]
	attach_particles(main_art)
	duel.changed.connect(refresh)


## Gives every enemy after the first its own sprite, drawn behind the main one.
func build() -> void:
	for i in fades:
		fades[i].kill()
	fades.clear()
	main_art.modulate = Color.WHITE
	main_art.show()
	for i in range(arts.size() - 1, 0, -1):
		arts[i].free()
	arts.resize(1)
	rests.resize(1)
	materials.resize(1)
	status_particles.resize(1)
	var flanks := mini(duel.enemies.size() - 1, screen.flank_offsets.size())
	# With a single flank, put the midpoint of the pair on the sight line.
	var pair_shift := Vector2.ZERO
	if flanks == 1:
		pair_shift = Vector2(-screen.flank_offsets[0].x * 0.5, screen.flank_offsets[0].y)
	rests[0] = rest_position + pair_shift
	screen.get_node("Enemy2").position.x = rests[0].x
	for slot in flanks:
		var art := TextureRect.new()
		art.name = "Enemy%d" % (slot + 2)
		art.texture_filter = main_art.texture_filter
		art.stretch_mode = main_art.stretch_mode
		art.size = main_art.size
		art.pivot_offset = main_art.size * 0.5
		art.scale = Vector2.ONE * screen.flank_scale
		art.position = rest_position + screen.flank_offsets[slot] + Vector2(pair_shift.x, 0)
		var flash := new_material()
		art.material = flash
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(art)
		# Behind the main enemy, in front of the backdrop.
		screen.move_child(art, main_art.get_index())
		art.gui_input.connect(on_art_input.bind(slot + 1))
		arts.append(art)
		rests.append(art.position)
		materials.append(flash)
		attach_particles(art)
	for i in arts.size():
		var definition := duel.enemies[i].definition
		var has_art := definition.pose_idle != null or regular_poses.has(i)
		var boss_art := definition.tier == EnemyDefinition.Tier.BOSS and has_art
		if i == 0:
			# The reflected silhouette belongs to the original gunslinger.
			screen.get_node("Enemy2").visible = not has_art
		if has_art:
			# Leave the group intent icons and counter text clear of the hats.
			if arts.size() > 1:
				arts[i].scale = Vector2.ONE * (0.78 if boss_art else 0.70)
				rests[i].y = rest_position.y + (32.0 if boss_art or i > 0 else 25.0)
			else:
				arts[i].scale = Vector2.ONE * (0.84 if boss_art else 0.73)
			light_figure(i)
		reset(i)
		status_particles[i].align_to_sprite(arts[i].size, arts[i].texture.get_size())
	screen.apply_scene_tint()
	refresh()


func light_figure(index: int) -> void:
	var art := arts[index]
	var sky := screen.get_node("Background").material as ShaderMaterial
	var ambient := Color(0.275, 0.263, 0.247)
	if sky and sky.get_shader_parameter("sky_color") is Color:
		ambient = sky.get_shader_parameter("sky_color")
	materials[index].set_shader_parameter("sky_light", ambient)
	# The backlight is near the horizon, left of centre on the night sets.
	materials[index].set_shader_parameter("lit_side", 1.0 if rests[index].x < rest_position.x else -1.0)
	if not art.has_node("ContactShadow"):
		var shadow := Polygon2D.new()
		shadow.name = "ContactShadow"
		shadow.show_behind_parent = true
		shadow.position = (art.size * 0.5).floor() + Vector2(0, 74)
		shadow.color = Color(0.025, 0.02, 0.018, 0.78)
		shadow.polygon = PackedVector2Array([Vector2(-42, 0), Vector2(-28, -3),
			Vector2(26, -3), Vector2(42, 0), Vector2(29, 3), Vector2(-29, 3)])
		art.add_child(shadow)


func attach_particles(art: TextureRect) -> void:
	var particles := ENEMY_STATUS_PARTICLES.instantiate() as EnemyStatusParticles
	art.add_child(particles)
	status_particles.append(particles)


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


func new_material() -> ShaderMaterial:
	var material := ENEMY_SPRITE_MATERIAL.duplicate() as ShaderMaterial
	material.set_shader_parameter("flash_amount", 0.0)
	material.set_shader_parameter("outline_width", 0.0)
	return material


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
