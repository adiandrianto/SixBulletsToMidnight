extends SceneTree

## Every enemy in a group has its own combat sprite with its own hurt and
## attack poses, flash, shake and damage numbers.

const SCENE := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func bullet(title: String) -> BulletDefinition:
	for item in DuelCatalog.BULLETS:
		if item.title == title:
			return item
	return null

func sprite_rect(screen: CombatScreen, index: int) -> Rect2:
	var art := screen.enemy_arts[index]
	var drawn := art.texture.get_size() * art.scale
	return Rect2(screen.enemy_point(index, Vector2.ONE * 0.5) - drawn * 0.5, drawn)

func poses(screen: CombatScreen, pose: StringName) -> Array[int]:
	var found: Array[int] = []
	for i in screen.enemy_arts.size():
		if screen.enemy_arts[i].texture == screen.enemy_pose(i, pose):
			found.append(i)
	return found

func click(art: TextureRect, at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = at
	art.gui_input.emit(event)

func run() -> void:
	var hangman := preload("uid://hvtcumjavjmm") as EnemyDefinition  # res://data/enemies/chapter 2/hangman.tres
	var quickdraw := preload("uid://b0mv2ca68f7m2") as EnemyDefinition  # res://data/enemies/chapter 1/quickdraw.tres
	var snakebite := preload("uid://crgsg051fjr5m") as EnemyDefinition  # res://data/enemies/chapter 2/snakebite.tres
	var screen := SCENE.instantiate() as CombatScreen
	screen.turn_banner_seconds = 0.0
	screen.configure_group([hangman, quickdraw, snakebite] as Array[EnemyDefinition], 40, 40, DuelCatalog.starting_pouch(), 3)
	root.add_child(screen)
	await process_frame
	var d := screen.duel
	var view := Rect2(Vector2.ZERO, Vector2(480, 270))

	# One sprite each, idle, distinct, on screen; panels follow sprite order.
	check(screen.enemy_arts.size() == 3 and screen.enemy_arts[0] == screen.enemy_art, "Three enemies, three sprites")
	var xs: Array[float] = []
	for i in 3:
		check(screen.enemy_arts[i].visible and screen.enemy_arts[i].texture == screen.enemy_idle_texture, "Sprite %d idle" % i)
		check(view.encloses(sprite_rect(screen, i)), "Sprite %d inside the viewport: %s" % [i, sprite_rect(screen, i)])
		xs.append(screen.enemy_point(i, Vector2.ONE * 0.5).x)
	check(xs[1] < xs[0] and xs[0] < xs[2], "Leader centre, others either side: %s" % str(xs))
	check(screen.enemy_arts[1].get_index() < screen.enemy_art.get_index() and screen.enemy_arts[2].get_index() < screen.enemy_art.get_index(), "Flank sprites draw behind the leader")
	var panel_order: Array[int] = []
	for child in screen.enemy_roster.get_children():
		panel_order.append((child as EnemyView).index)
	check(panel_order == [1, 0, 2], "Status panels match sprite order: %s" % str(panel_order))

	# Clicking a figure targets it; the empty rect around it does not.
	click(screen.enemy_arts[2], screen.enemy_arts[2].size * 0.5)
	check(d.target_index == 2, "Clicking a sprite targets that enemy")
	click(screen.enemy_arts[1], Vector2(2, 2))
	check(d.target_index == 2, "Clicking beside the figure does nothing")

	# A real volley at the right-hand enemy: only it reacts, numbers on it.
	d.select_enemy(1)
	for i in 3:
		screen.debug.set_slot(d.ammo, i, bullet("Standard Round"))
	d.debug_next_chamber = 0
	var hp := [d.enemies[0].hp, d.enemies[1].hp, d.enemies[2].hp]
	var hurt_seen := {}
	var attack_seen := {}
	var flashed := {}
	var numbers_on := {}
	var shaken := {}
	d.spin()
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 6000 and d.state != Duel.State.PLAYER_PREPARATION:
		await process_frame
		for i in poses(screen, &"hurt"):
			hurt_seen[i] = true
		for i in poses(screen, &"attack"):
			attack_seen[i] = true
		for i in 3:
			if screen.enemy_materials[i].get_shader_parameter("flash_amount") > 0.0:
				flashed[i] = true
			if screen.enemy_arts[i].position != screen.enemy_rests[i]:
				shaken[i] = true
		for number in screen.damage_numbers:
			var centre := number.position + number.size * 0.5
			for i in 3:
				if sprite_rect(screen, i).grow(8).has_point(centre):
					numbers_on[i] = true
	check(d.enemies[1].hp < hp[1] and d.enemies[0].hp == hp[0] and d.enemies[2].hp == hp[2], "Volley damaged only the target")
	check(hurt_seen.keys() == [1] and flashed.keys() == [1], "Only the hit enemy shows hurt pose and flash: %s %s" % [hurt_seen.keys(), flashed.keys()])
	check(shaken.has(1) and not shaken.has(0) and not shaken.has(2), "Only the hit enemy shakes: %s" % str(shaken.keys()))
	check(numbers_on.has(1) and not numbers_on.has(0) and not numbers_on.has(2), "Damage numbers appear on the hit enemy: %s" % str(numbers_on.keys()))
	# Turn 1 intents: Hangman attacks, Quickdraw attacks, Snakebite poisons.
	check(attack_seen.has(0) and attack_seen.has(1) and not attack_seen.has(2), "Attacking enemies show their own attack pose: %s" % str(attack_seen.keys()))
	check(d.state == Duel.State.PLAYER_PREPARATION and poses(screen, &"idle").size() == 3, "Every sprite returns to idle")
	for i in 3:
		check(screen.enemy_arts[i].position == screen.enemy_rests[i], "Sprite %d returns to rest" % i)

	# Enemy block shows on that enemy.
	d.select_enemy(2)
	d.enemies[2].block = 4
	d.hurt(false, 2)
	check(sprite_rect(screen, 2).grow(16).has_point(screen.enemy_block_feedback.position), "Blocked hit shows on the blocking enemy")
	await create_timer(1.2, true, false, true).timeout

	# Defeated enemies dim; per-enemy pose art is used when configured.
	d.enemies[1].hp = 0
	d.changed.emit()
	await create_timer(screen.defeated_fade_seconds + 0.1, true, false, true).timeout
	check(not screen.enemy_arts[1].visible and screen.enemy_arts[0].visible and screen.enemy_arts[0].modulate == Color.WHITE, "Defeated sprite disappears")
	var panel := screen.enemy_views[1]
	check(panel.defeated_mark.visible and panel.get_node("%Rows").modulate == EnemyView.DEFEATED_CONTENT and screen.enemy_views[0].defeated_mark.visible == false, "Defeated panel turns dark with a red X")
	var custom := snakebite.duplicate() as EnemyDefinition
	custom.pose_hurt = preload("res://assets/icons/bounty_portrait_01.png")
	screen.launch_group([hangman, custom] as Array[EnemyDefinition], 40, 5)
	check(screen.enemy_arts.size() == 2 and screen.enemy_arts[1].visible and screen.enemy_art.visible and screen.enemy_art.modulate == Color.WHITE, "Relaunch rebuilds sprites")
	screen.enemy_take_hit(3, 0, 1)
	check(screen.enemy_arts[1].texture == custom.pose_hurt and screen.enemy_arts[0].texture == screen.enemy_idle_texture, "Configured hurt pose is used")
	await create_timer(0.6, true, false, true).timeout

	# A single enemy keeps the original single sprite.
	var rest := screen.enemy_rest_position
	screen.launch(hangman, 40, 1)
	check(screen.enemy_arts.size() == 1 and screen.enemy_art.position == rest and screen.enemy_art.modulate == Color.WHITE, "Single fight keeps one sprite")
	screen.queue_free()
	await process_frame
	print("Enemy sprite failures: ", failures)
	quit(int(failures > 0))
