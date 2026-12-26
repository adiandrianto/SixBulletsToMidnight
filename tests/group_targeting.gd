extends Node
## Group-fight targeting, target outline and hurt/death cues.
## Runs as a scene (tests/group_targeting.tscn) so autoloads exist.

const SCENE := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn
var checks := 0
var failures := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + why)

func _ready() -> void:
	run.call_deferred()

func screen_for(enemies: Array[EnemyDefinition], hp := 40) -> CombatScreen:
	var screen := SCENE.instantiate() as CombatScreen
	screen.turn_banner_seconds = 0.0
	screen.spin_seconds = 0.0
	screen.configure_group(enemies, hp, 40, DuelCatalog.starting_pouch(), 5)
	add_child(screen)
	await get_tree().process_frame
	screen.turn_sequence_id += 1
	if screen.duel.state == Duel.State.TURN_START:
		screen.duel.prepare_turn()
	await get_tree().process_frame
	return screen

func push(event: InputEventMouse, at: Vector2) -> void:
	event.position = at
	event.global_position = at
	get_viewport().push_input(event, true)

func click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		push(event, at)

func hovered(at: Vector2) -> Control:
	push(InputEventMouseMotion.new(), at)
	return get_viewport().gui_get_hovered_control()

# True when a click here reaches the combat screen itself: every control on
# the way up passes it on. A Stop control on the way is UI in front.
func reaches_screen(screen: CombatScreen, at: Vector2) -> bool:
	var node: Node = hovered(at)
	while node and node != screen:
		if node is Control and (node as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			return false
		node = node.get_parent()
	return node == screen

func outline(screen: CombatScreen, index: int) -> float:
	return screen.enemy_materials[index].get_shader_parameter("outline_width")

func run() -> void:
	get_window().size = Vector2i(480, 270)
	var trio: Array[EnemyDefinition] = [load("uid://hvtcumjavjmm"), load("uid://dxurqciptrnkk"), load("uid://crgsg051fjr5m")]  # res://data/enemies/chapter 2/hangman.tres, res://data/enemies/chapter 4/sheriff.tres, res://data/enemies/chapter 2/snakebite.tres
	var screen: CombatScreen = await screen_for(trio)
	var duel := screen.duel

	# 1. The shared intent row is hidden in groups; each panel has its own.
	check(not screen.intent.visible, "Shared intent row hidden in a group fight")
	for view in screen.enemy_views:
		check(view.intent.visible and view.intent.get_child_count() > 0, "%s panel shows its own intent" % view.title.text)

	# 2. Clicking any visible part of a figure, or its panel, selects that enemy.
	var width: float = CombatScreen.ENEMY_SPRITE_MATERIAL.get_shader_parameter("outline_width")
	for i in 3:
		var art := screen.enemy_arts[i]
		var mask := art.texture.get_image()
		var size := Vector2(mask.get_size())
		var origin := (art.size - art.texture.get_size()) * 0.5
		if art.texture is AtlasTexture:
			origin += (art.texture as AtlasTexture).margin.position
		var tried := 0
		var selected := 0
		for gx in range(1, 12):
			for gy in range(1, 12):
				var pixel := Vector2(gx, gy) / 12.0 * size
				if mask.get_pixelv(Vector2i(pixel)).a < 0.5:
					continue
				var at := art.get_global_transform() * (origin + pixel)
				if not Rect2(Vector2.ZERO, Vector2(480, 270)).has_point(at) or not reaches_screen(screen, at):
					continue  # Off screen, or real UI drawn in front of the figure.
				if i > 0 and screen.enemy_at(at) == 0:
					continue  # Covered by the main enemy standing in front.
				tried += 1
				duel.select_enemy((i + 1) % 3)
				click(at)
				selected += int(duel.target_index == i)
		check(tried >= 8 and selected == tried, "%s: %d/%d clicks on its visible figure select it" % [duel.enemies[i].definition.title, selected, tried])
		duel.select_enemy((i + 1) % 3)
		var view := screen.enemy_views[i]
		for spot: Vector2 in [Vector2(0.5, 0.5), Vector2(0.2, 0.15), Vector2(0.8, 0.4), Vector2(0.5, 0.9)]:
			duel.select_enemy((i + 1) % 3)
			click(view.get_global_rect().position + view.get_global_rect().size * spot)
			check(duel.target_index == i, "%s: panel click at %s selects it" % [duel.enemies[i].definition.title, spot])
		# 3. Exactly the selected enemy is outlined.
		check(outline(screen, i) == width and outline(screen, (i + 1) % 3) == 0.0 and outline(screen, (i + 2) % 3) == 0.0, "Only %s is outlined" % duel.enemies[i].definition.title)
	var empty := Vector2(240, 5) + Vector2(0, 250)
	if reaches_screen(screen, empty) and screen.enemy_at(empty) < 0:
		var before := duel.target_index
		click(empty)
		check(duel.target_index == before, "Clicking empty ground keeps the target")

	# Flash still works on the outlined material, and the outline survives it.
	screen.enemy_materials[0].set_shader_parameter("flash_amount", 1.0)
	check(screen.enemy_materials[0].get_shader_parameter("flash_amount") == 1.0, "Hit flash parameter on the sprite material")
	screen.enemy_materials[0].set_shader_parameter("flash_amount", 0.0)

	# A defeated enemy loses its outline and cannot be selected by clicking.
	duel.select_enemy(1)
	var cues := screen.cue_feedback
	duel.hurt(false, 999)
	duel.changed.emit()
	check(not duel.enemies[1].alive and outline(screen, 1) == 0.0, "Defeated enemy is not outlined")
	check(cues.events.count("enemy_death enemy1") == 1, "Death grunt on defeat: %s" % [cues.events])
	duel.hurt(false, 5)
	check(cues.events.count("enemy_death enemy1") == 1, "Death grunt plays once per enemy")

	# 4. Hunter hurt cues: once each, at 50% and 20%.
	cues.events.clear()
	duel.hurt(true, 15)  # 40 -> 25
	check(not cues.events.any(func(e: String) -> bool: return e.begins_with("hurt")), "No grunt above 50%")
	duel.hurt(true, 6)  # 25 -> 19
	check(cues.events == ["hurt 50%"], "Grunt at 50%%: %s" % [cues.events])
	duel.hurt(true, 5)  # 19 -> 14
	duel.hurt(true, 7)  # 14 -> 7
	check(cues.events == ["hurt 50%", "hurt 20%"], "Grunt at 20%%: %s" % [cues.events])
	duel.hp = 30
	duel.hurt(true, 12)
	duel.hurt(true, 15)
	check(cues.events == ["hurt 50%", "hurt 20%"], "Each threshold voices once per encounter")
	var hurt_cue := screen.cue_feedback.sfx.combat_cues[&"hurt"]
	check(hurt_cue.stream is AudioStreamRandomizer and (hurt_cue.stream as AudioStreamRandomizer).streams_count == 5, "Hurt cue picks among 5 grunts")
	var death_cue := screen.cue_feedback.sfx.combat_cues[&"enemy_death"]
	check(death_cue.stream is AudioStreamRandomizer and (death_cue.stream as AudioStreamRandomizer).streams_count == 6, "Death cue picks among 6 death grunts")
	screen.free()

	# One big hit through both thresholds voices only the 20% grunt.
	var solo: Array[EnemyDefinition] = [load("uid://dyj3bjf1q5m24")]  # res://data/enemies/chapter 1/drifter.tres
	screen = await screen_for(solo)
	check(screen.intent.visible, "Shared intent row visible in a single-enemy fight")
	var center_x := screen.size.x * 0.5
	check(is_equal_approx(screen.enemy_art.get_global_rect().get_center().x, center_x), "Solo enemy centered in the scene")
	check(is_equal_approx(screen.wheel.global_position.x, center_x) and is_equal_approx(screen.first_shot_marker.global_position.x, center_x), "Cylinder and marker share the enemy centerline")
	check(screen.enemy_at(Vector2(center_x, 88)) == 0, "The visible torso on the centerline is targetable")
	check(outline(screen, 0) == 0.0, "No outline by default in a single-enemy fight")
	screen.cue_feedback.events.clear()
	screen.duel.hurt(true, 35)
	check(screen.cue_feedback.events == ["hurt 20%"], "One hit across both thresholds: %s" % [screen.cue_feedback.events])
	screen.free()

	# Starting a fight already below 50% never voices 50%; reaching 20% does.
	screen = await screen_for(solo, 15)
	screen.cue_feedback.events.clear()
	screen.duel.hurt(true, 2)
	check(screen.cue_feedback.events.is_empty(), "Starting below 50% plays nothing on the next hit")
	screen.duel.hurt(true, 5)
	check(screen.cue_feedback.events == ["hurt 20%"], "Then 20%% still voices: %s" % [screen.cue_feedback.events])
	screen.duel.hurt(false, 999)
	check(screen.cue_feedback.events.has("enemy_death enemy0"), "Solo enemy death grunt")
	screen.free()

	screen = await screen_for([trio[0], trio[1]])
	var midpoint := (screen.enemy_arts[0].get_global_rect().get_center() + screen.enemy_arts[1].get_global_rect().get_center()) * 0.5
	check(is_equal_approx(midpoint.x, center_x), "Two enemies straddle the centerline equally")
	screen.free()

	print("Group targeting: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
