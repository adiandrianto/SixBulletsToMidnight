extends SceneTree

var failures := 0
func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	check(DuelCatalog.DATA.validate().is_empty(), "Catalog resource validates: %s" % "; ".join(DuelCatalog.DATA.validate()))
	check(DuelCatalog.all_tricks().size() == DuelCatalog.all_tricks().map(func(t: TrickDefinition) -> StringName: return t.get_id()).reduce(func(seen: Array, id: StringName) -> Array: return seen if id in seen else seen + [id], []).size(), "Each Trick is listed once")
	for file in DirAccess.get_files_at("res://data/enemies"):
		if file.ends_with(".tres"):
			var definition := load("res://data/enemies/" + file) as EnemyDefinition
			check(definition.validate().is_empty(), "%s validates: %s" % [file, "; ".join(definition.validate())])
	var d := Duel.new()
	d.pouch = DuelCatalog.starting_pouch()
	for b in DuelCatalog.BULLETS:
		d.start(DuelCatalog.ENEMIES[0], 17, 19)
		d.tp = 0
		d.player_status.poison = 1
		d.previous = DuelCatalog.BULLETS[0]
		var enemy_hp_before := d.enemy_hp
		var shot := ShotRecord.new()
		EffectResolver.apply(d, b, shot, 2.0)
		match b.id:
			1,2,8,17: check(d.enemy_hp == 30 - b.amount * 2, b.title)
			3,12: check(d.block == b.amount * 2, b.title)
			4: check(d.hp == 23, b.title)
			5: check(d.tp == 1, b.title)
			6: check(d.enemy_hp in range(10,25), b.title)
			7: check(d.block == 10 and d.player_status.counter == 8, b.title)
			9: check(d.enemy_hp == enemy_hp_before - 4 and d.foe_status.burn == 14, b.title)
			10: check(d.foe_status.poison == 10, b.title)
			11: check(d.enemy_hp == 14 and shot.values["damage"] == 16, b.title)
			13: check(d.hp == 23 and d.player_status.poison == 0, b.title)
			14: check(d.tp in range(1,4), b.title)
			15: check(not d.player_status.insurance and "requires redesign" in d.logs.back(), b.title)
			16: check(d.player_status.loaded == 50, b.title)
			18:
				check(d.enemy_hp == 27, b.title)
				d.previous = b
				EffectResolver.apply(d, b, shot, 1.0)
				check(d.enemy_hp == 27, "No recursive copy")
			19: check(d.enemy_hp == 20 and shot.values["conditional_tp"] == 2, b.title)
			20:
				var slot := d.ammo.chambers[int(shot.values["transformed_chamber"]) - 1]
				check(slot.bullet.temporary and d.ammo.discard.size() == 1, b.title)
				d.ammo.eject(slot.index)
				check(d.ammo.discard.size() == 1, "Temporary discard")
	d.shots_per_turn = 1
	for enemy in DuelCatalog.ENEMIES:
		d.start(enemy, 40, 1)
		for i in enemy.actions.size():
			d.ammo.eject(i)
			d.debug_next_chamber = i
			d.spin()
			check(d.intent == i and d.intent_amount == enemy.amounts[i], enemy.title)
			d.resolve_spin()
	d.free()
	print("Catalogue and enemy failures: ", failures)
	quit(int(failures > 0))
