extends SceneTree

var failures := 0
var checks := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	screen.spin_seconds = 0.0
	root.add_child(screen)
	var duel := screen.duel
	var slots: Control = screen.volley_hud.slots
	var sound := screen.combo_sfx
	for count in [2, 3]:
		duel.shots_per_turn = count
		screen.launch(DuelCatalog.ENEMIES[0], 40, 123)
		var visible_slots := 0
		for slot: Control in slots.get_children():
			visible_slots += int(slot.visible)
		check(visible_slots == count, "One visible slot per available shot")
		for slot: PanelContainer in slots.get_children():
			check((slot.get_node("Icon") as TextureRect).texture == null, "Player turn starts with empty slots")
		for index in count:
			screen.debug.set_slot(duel.ammo, index, DuelCatalog.BULLETS[0])
		duel.selected = 0
		duel.phase(Duel.State.SPINNING)
		duel.begin_shot_sequence()
		duel.fire_next_shot()
		check((slots.get_child(0).get_node("Icon") as TextureRect).texture == Bullet.CATEGORY_ART[BulletDefinition.Category.ATTACK], "Shot slot uses existing category artwork")
		check(not sound.playing and screen.banner.text.is_empty(), "One shot has no combo feedback")
		duel.fire_next_shot()
		check(duel.resolved_combo.title == "Double Tap" and sound.playing and screen.hit_stop_active, "Pair immediately activates combo, SFX and animation")
		check(duel.combos.history.size() == 2 and (slots.get_child(0).get_node("Icon") as TextureRect).texture != null and (slots.get_child(1).get_node("Icon") as TextureRect).texture != null, "Combo activation preserves fired slot icons and history")
		sound.stop()
		if count == 3:
			duel.fire_next_shot()
			check(duel.resolved_combo.title == "Critical Shot" and sound.playing and screen.hit_stop_active, "Triple immediately upgrades the combo and plays SFX")
			check(duel.combos.history.size() == 3, "Triple retains all three records")
		await process_frame
		check(screen.volley_hud.get_global_rect().end.y <= screen.get_viewport_rect().end.y, "Volley HUD fits inside viewport")
		check(screen.volley_hud.combo_log.get_child_count() == (2 if count == 3 else 1) and (screen.volley_hud.combo_log.get_child(-1) as Label).text.begins_with(duel.resolved_combo.title), "Latest combo stays listed under the tracker")
		sound.stop()
		duel.finish_shot_sequence(true)
		duel.finish_shot_sequence(true)
		check(not sound.playing, "Volley end cannot replay combo SFX")
		duel.resolve_enemy_turn(true)
		check((screen.volley_hud.combo_log.get_child(-1) as Label).text.begins_with(duel.resolved_combo.title), "Latest result persists through enemy actions")
		duel.complete_turn(true)
		check(screen.banner.text.is_empty() and duel.combos.activated.is_empty(), "Next player turn clears banner and combo tracking")
	screen.launch(DuelCatalog.ENEMIES[0], 40, 123)
	for index in 3:
		screen.debug.set_slot(duel.ammo, index, null if index == 1 else DuelCatalog.BULLETS[0])
	duel.selected = 0
	duel.phase(Duel.State.SPINNING)
	duel.begin_shot_sequence()
	duel.fire_next_shot()
	duel.fire_next_shot()
	check((slots.get_child(1).get_node("Icon") as TextureRect).texture == null and (slots.get_child(1).get_node("Dash") as Label).visible, "Empty shot shows a dash")
	check(not sound.playing, "Empty shot has no combo SFX")
	duel.fire_next_shot()
	check(duel.combos.recent[2].combo.title == "Double Tap" and sound.playing, "Combo activates across an empty shot")
	screen.launch(DuelCatalog.ENEMIES[0], 40, 123)
	for index in 3: screen.debug.set_slot(duel.ammo, index, DuelCatalog.BULLETS[0])
	var rng_before := duel.rng.state
	var forecast := duel.preview_sequence(0)
	check(forecast.combo_chances.size() == 2 and is_equal_approx(forecast.any_combo_chance, 1.0), "Forecast includes both chain activations with any-combo probability capped at 100%")
	check(duel.rng.state == rng_before and duel.combos.activated.is_empty(), "Forecast cannot activate live combos or alter RNG")
	screen.free()
	await create_timer(0.8, true, false, true).timeout
	print("Volley UI: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
