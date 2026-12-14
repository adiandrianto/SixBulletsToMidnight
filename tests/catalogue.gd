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
		d.enemy_block = 0
		d.tp = 0
		d.player_status.poison = 1
		d.previous = DuelCatalog.BULLETS[0]
		var enemy_hp_before := d.enemy_hp
		var shot := ShotRecord.new()
		EffectResolver.apply(d, b, shot, 2.0)
		# Ammunition IDs and catalogue order are independent of the effect.
		match b.effect:
			BulletDefinition.Effect.DAMAGE: check(d.enemy_hp == enemy_hp_before - b.amount * 2, b.title)
			BulletDefinition.Effect.BLOCK: check(d.block == b.amount * 2, b.title)
			BulletDefinition.Effect.HEAL: check(d.hp == 17 + b.amount * 2, b.title)
			BulletDefinition.Effect.TP: check(d.tp == b.amount, b.title)
			BulletDefinition.Effect.LUCKY: check(enemy_hp_before - d.enemy_hp in range(2 * b.amount, 2 * b.secondary + 1), b.title)
			BulletDefinition.Effect.COUNTER: check(d.block == b.amount * 2 and d.player_status.counter == b.secondary * 2, b.title)
			BulletDefinition.Effect.BURN: check(d.enemy_hp == enemy_hp_before and d.foe_status.burn == mini(b.amount * 2, DuelStatuses.BURN_CAP), b.title)
			BulletDefinition.Effect.POISON: check(d.foe_status.poison == mini(b.amount * 2, DuelStatuses.POISON_CAP), b.title)
			BulletDefinition.Effect.CLEANSE: check(d.hp == 17 + b.amount * 2 and d.player_status.poison == 0, b.title)
			BulletDefinition.Effect.RANDOM_TP: check(d.tp in range(b.amount, b.secondary + 1), b.title)
			BulletDefinition.Effect.LOAD: check(d.player_status.loaded == b.amount, b.title)
			BulletDefinition.Effect.COPY:
				check(d.enemy_hp == enemy_hp_before - d.previous.amount, b.title)
				d.previous = b
				EffectResolver.apply(d, b, shot, 1.0)
				check(d.enemy_hp == enemy_hp_before - DuelCatalog.BULLETS[0].amount, "No recursive copy")
			_: check(false, "Unhandled catalogue effect for " + b.title)
	for enemy in DuelCatalog.ENEMIES:
		d.start(enemy, 40, 1)
		for i in enemy.actions.size():
			d.ammo.eject(i)
			d.debug_next_chamber = i
			d.spin()
			check(d.intent_amount == d.focus.base_amount(), enemy.title)
			d.resolve_spin()
	d.free()
	print("Catalogue and enemy failures: ", failures)
	quit(int(failures > 0))
