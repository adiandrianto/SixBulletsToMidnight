extends SceneTree

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	root.add_child(screen)
	await process_frame
	var d := screen.duel
	screen.turn_banner_seconds = 0
	var guard := DuelCatalog.ENEMIES[1].duplicate() as EnemyDefinition
	guard.actions = [EnemyActionSlot.new([preload("res://data/enemy_actions/block_10.tres")])]
	screen.launch(guard, 40, 1)
	screen.refresh()
	screen.refresh()
	check(d.enemy_block == 10 and screen.enemy_block.text == "10" and screen.intent.items[&"primary"].data.amount == 10, "Prepared guard is visible and refresh is read-only")
	var opponent := DuelCatalog.ENEMIES[1].duplicate() as EnemyDefinition
	opponent.damage_bonus_percent = 0
	var counter := EnemyAction.new()
	counter.action_type = EnemyDefinition.Action.COUNTER
	counter.amount = 10
	opponent.actions = [EnemyActionSlot.new([counter])]
	screen.launch(opponent, 40, 1)
	screen.refresh()
	check(d.foe_status.counter == 10 and screen.intent.items[&"primary"].data.amount == 10, "Counter stays armed and visible in the intent")
	check(screen.enemy_effects.text.is_empty() and not screen.enemy_effects.visible, "Counter alone leaves the enemy status frame empty")
	screen.launch_group([guard, opponent], 40, 1)
	d.enemies[1].status.poison = 2
	d.player_status.counter = 4
	d.changed.emit()
	var view := screen.enemy_views[1]
	check(view.intent.items[&"primary"].data.amount == 10 and view.effects.text == "2", "Group Counter stays in the intent alongside a separate poison status")
	check(screen.player_effects.text.contains("Counter 4"), "Player Counter remains visible")
	screen.launch(DuelCatalog.ENEMIES[0], 40, 1)
	var events: Array[Vector3i] = []
	var legacy: Array[int] = []
	d.damage_resolved.connect(func(player: bool, absorbed: int, loss: int) -> void:
		events.append(Vector3i(int(player), absorbed, loss)))
	d.damage_taken.connect(func(_player: bool, loss: int) -> void: legacy.append(loss))
	var enemy_effect: Control = screen.enemy_block_feedback
	var player_effect: Control = screen.player_block_feedback
	var hp := d.enemy_hp
	d.enemy_block = 8
	d.hurt(false, 6)
	check(events.back() == Vector3i(0, 6, 0) and legacy.back() == 0, "Resolved and legacy signals report a full block")
	check(d.enemy_hp == hp and d.enemy_block == 2, "Full block consumes shield without losing HP")
	check(enemy_effect.labels.size() == 1 and enemy_effect.labels.back().text == "BLOCKED 6", "Enemy full block displays the absorbed amount")
	check(screen.damage_numbers.is_empty() and not screen.hit_feedback_tween and Engine.time_scale == 1.0, "Full block adds no damage reaction or hitstop")
	check(screen.enemy_art.texture == screen.enemy_idle_texture, "Full block keeps enemy out of hurt pose")
	d.hurt(false, 5)
	check(events.back() == Vector3i(0, 2, 3) and d.enemy_hp == hp - 3, "Partial block reports absorbed and HP damage separately")
	check(enemy_effect.labels.size() == 2 and enemy_effect.labels.back().text == "BLOCKED 2", "Repeated block keeps both labels")
	check(enemy_effect.labels[0].position != enemy_effect.labels[1].position, "Repeated labels use different positions")
	check(screen.damage_numbers.size() == 1 and screen.damage_numbers.back().text == "3", "Partial block retains actual damage number")
	# The independent shield animation must finish even while gameplay is frozen.
	screen.start_hit_stop(0.8)
	await create_timer(0.65, true, false, true).timeout
	check(Engine.time_scale == 0.0 and enemy_effect.labels.is_empty() and is_zero_approx(enemy_effect.shield.modulate.a), "Block effects expire in real time during hitstop")
	screen.restart()
	d.state = Duel.State.ENEMY_TURN
	d.block = 10
	hp = d.hp
	d.hurt(true, 4)
	d.hurt(true, 6)
	check(player_effect.labels.size() == 1 and screen.pending_hit_feedback.size() == 1, "Player blocks follow queued enemy attacks")
	check(screen.enemy_art.texture == screen.ENEMY_SHOOT_TEXTURE and screen.blood.splats.is_empty(), "Fully blocked enemy shot keeps firing pose without blood")
	check(d.hp == hp and d.block == 0, "Repeated player blocks preserve HP")
	await create_timer(screen.enemy_attack_seconds + 0.05, true, false, true).timeout
	check(not player_effect.labels.is_empty() and player_effect.labels.back().text == "BLOCKED 6", "Second player block appears with its firing animation")
	await screen.wait_for_hit_feedback()
	d.block = 2
	d.hurt(true, 5)
	check(player_effect.labels.back().text == "BLOCKED 2" and d.hp == hp - 3, "Player partial block shows absorbed amount and loses remaining HP")
	await create_timer(0.05, true, false, true).timeout
	check(not screen.blood.splats.is_empty(), "Player partial block still splatters blood")
	screen.restart()
	d.state = Duel.State.SHOT_RESOLUTION
	d.enemy_block = 20
	d.hurt(false, 6)
	check(enemy_effect.labels.is_empty() and screen.pending_shot_damage.size() == 1, "Shot block waits for matching shot event")
	screen.show_shot(ShotRecord.new(), null)
	check(enemy_effect.labels.size() == 1 and screen.pending_shot_damage.is_empty(), "Shot event presents block exactly once")
	screen.restart()
	d.state = Duel.State.COMBO_RESOLUTION
	var combo := ComboDefinition.new()
	combo.pattern.resize(3)
	d.best_match.combo = combo
	d.enemy_block = 2
	d.hurt(false, 5)
	check(enemy_effect.labels.back().text == "BLOCKED 2" and screen.damage_numbers.back().get_theme_font_size("font_size") == 15, "Partial combo block retains triple damage tier")
	d.block = 4
	d.hurt(true, 4)
	check(player_effect.labels.is_empty() and screen.pending_hit_feedback.size() == 1, "Blocked retaliation waits behind combo impact")
	await create_timer(1.05, true, false, true).timeout
	check(player_effect.labels.size() == 1 and player_effect.labels.back().text == "BLOCKED 4", "Blocked retaliation presents after combo feedback")
	screen.restart()
	d.enemy_block = 10
	d.foe_status.burn = 3
	d.foe_status.poison = 2
	d.tick_status(false)
	check(enemy_effect.labels.size() == 1 and enemy_effect.labels.back().text == "BLOCKED 3" and d.enemy_block == 7, "Burn displays absorbed damage while poison bypasses block")
	screen.restart()
	d.enemy_block = 20
	d.hurt(false, 3, true)
	check(enemy_effect.labels.is_empty() and d.enemy_block == 20, "Piercing damage bypasses block feedback")
	screen.restart()
	d.hurt(false, 0)
	check(enemy_effect.labels.is_empty(), "Zero damage does not display a block")
	screen.show_shot(ShotRecord.new(), null)
	check(enemy_effect.labels.is_empty(), "Misfire does not display a block")
	screen.spin_seconds = 0
	d.enemy_block = 10
	d.block = 10
	d.hurt(false, 2)
	d.hurt(true, 2)
	check(enemy_effect.labels.is_empty() and player_effect.labels.is_empty(), "Instant simulation skips all block effects")
	screen.spin_seconds = 0.8
	d.hurt(false, 2)
	screen.restart()
	check(enemy_effect.labels.is_empty() and player_effect.labels.is_empty() and is_zero_approx(enemy_effect.shield.modulate.a), "Restart clears labels and shield pulse")
	d.hurt(false, 1)
	screen.free()
	check(Engine.time_scale == 1.0, "Scene exit restores time")
	await create_timer(0.1).timeout
	print("Block feedback failures: ", failures)
	quit(1 if failures else 0)
