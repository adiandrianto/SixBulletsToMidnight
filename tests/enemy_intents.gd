extends SceneTree

const C := EnemyIntentData.Category
const T := EnemyIntentData.Timing
var failures := 0
var checks := 0
var screen: CombatScreen
var duel: Duel

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func opponent(action: EnemyDefinition.Action, amount := 7, hits := 1) -> EnemyDefinition:
	var enemy := DuelCatalog.ENEMIES[0].duplicate() as EnemyDefinition
	enemy.max_hp = 100
	var move := EnemyAction.new()
	move.action_type = action
	move.amount = amount
	move.hits = hits
	enemy.actions.assign([EnemyActionSlot.new([move])])
	return enemy

func launch(enemy: EnemyDefinition) -> void:
	screen.launch(enemy, 40, 42)
	duel.hp = 100

func empty_volley() -> void:
	for i in 3: screen.debug.set_slot(duel.ammo, i, null)
	duel.debug_next_chamber = 0
	duel.spin()
	duel.begin_shot_sequence()
	for i in 3:
		duel.fire_next_shot()
		check(screen.intent.items.has(&"primary") and screen.intent.is_visible_in_tree(), "Intents stay visible throughout firing")
	duel.finish_shot_sequence(true)

func primary() -> EnemyIntentDisplay:
	return screen.intent.items[&"primary"]

func run() -> void:
	screen = preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	screen.spin_seconds = 0.0
	root.add_child(screen)
	duel = screen.duel
	duel.shot_selected.disconnect(screen.animate_spin)
	launch(opponent(EnemyDefinition.Action.ATTACK, 7, 3))
	check(primary().data.category == C.MULTI_ATTACK and primary().value.text == "7 \u00d7 3", "Multi-hit intent formats per-hit damage times hit count")
	check(primary().data.timing == T.PENDING and primary().tooltip_text.contains("21 total"), "Pending attack has detailed damage tooltip")
	var rng_before := duel.rng.state
	screen.intent.refresh()
	screen.intent.refresh()
	check(duel.hp == 100 and duel.enemy_hp == 100 and duel.rng.state == rng_before, "Intent refresh is read-only")
	empty_volley()
	duel.resolve_enemy_turn(true)
	check(duel.hp == 79 and primary().data.timing == T.RESOLVED, "Displayed multi-hit value matches actual damage and execution status")
	check(primary().feedback != null and primary().feedback.is_running(), "Execution starts brief Tween feedback")
	duel.resolve_enemy_turn(true)
	check(duel.hp == 79, "Presentation notification cannot repeat enemy actions")
	launch(opponent(EnemyDefinition.Action.BLOCK, 10))
	check(duel.enemy_block == 10 and primary().data.amount == 10 and primary().data.timing == T.ACTIVE, "Defensive block is already active during preparation")
	duel.hurt(false, 3)
	check(primary().data.amount == 7 and primary().tooltip_text.contains("7 block remains"), "Block intent tracks live remaining protection")
	empty_volley()
	check(primary().data.timing == T.SPENT, "Defensive stance expires before enemy offense")
	duel.resolve_enemy_turn(true)
	check(duel.enemy_block == 0 and duel.hp == 100, "Resolved defensive action is never applied twice")
	var counter := opponent(EnemyDefinition.Action.COUNTER, 8)
	counter.counter_block = 5
	var start_block := BossModifierData.new()
	start_block.effect = BossModifierData.Effect.START_BLOCK
	start_block.amount = 15
	duel.boss_modifiers.assign([start_block])
	launch(counter)
	check(screen.intent.items.size() == 2 and primary().data.amount == 8 and screen.intent.items[&"guard"].data.amount == 20, "Counter and combined starting block display horizontally without duplicating the block pool")
	duel.phase(Duel.State.SHOT_RESOLUTION)
	duel.hurt(false, 22)
	check(primary().data.timing == T.SPENT and primary().data.amount == 0 and duel.hp == 92, "Counter icon becomes spent after one actual retaliation")
	check(screen.intent.items[&"guard"].data.amount == 0, "Starting block reflects damage consumed during firing")
	duel.boss_modifiers.clear()
	var enemy := opponent(EnemyDefinition.Action.ATTACK, 7, 3)
	enemy.low_health_attack_bonus = 4
	var attack := BossModifierData.new()
	attack.effect = BossModifierData.Effect.ATTACK_BONUS
	attack.title = "Firepower"
	attack.amount = 3
	var poison := BossModifierData.new()
	poison.effect = BossModifierData.Effect.POISON
	poison.title = "Venom"
	poison.amount = 2
	var heal := BossModifierData.new()
	heal.effect = BossModifierData.Effect.HEAL
	heal.title = "Recovery"
	heal.amount = 5
	duel.boss_modifiers.assign([attack, poison, heal])
	launch(enemy)
	check(primary().data.amount == 10 and screen.intent.items.size() == 1, "Always-active boss damage bonus included; periodic modifiers hidden when not due")
	duel.enemy_hp = 50
	screen.intent.refresh()
	check(primary().data.amount == 10, "Conditional attack bonus does not apply at exactly half HP")
	duel.hurt(false, 1)
	check(primary().data.amount == 14 and primary().tooltip_text.contains("Firepower: +3") and primary().tooltip_text.contains("active"), "Conditional bonus updates immediately below half HP without polling")
	duel.turn = 3
	duel.begin_turn()
	check(screen.intent.items.size() == 3, "Attack, scheduled poison and scheduled heal appear simultaneously")
	for item in screen.intent.items.values():
		check(item.data.timing == T.PENDING, "Scheduled actions show pending timing")
	empty_volley()
	duel.resolve_enemy_turn(true)
	check(duel.hp == 58 and duel.player_status.poison == 2 and duel.enemy_hp == 54, "Simultaneous displayed attack and modifiers match actual effects")
	for item in screen.intent.items.values():
		check(item.data.timing == T.RESOLVED, "Each executed action is marked Done")
	duel.complete_turn()
	check(screen.intent.items.size() == 1 and primary().data.timing == T.PENDING, "Next turn clears execution state and hides non-due modifiers")
	launch(enemy)
	duel.turn = 3
	duel.begin_turn()
	duel.hp = 1
	empty_volley()
	duel.resolve_enemy_turn(true)
	check(duel.state == Duel.State.DEFEAT, "Lethal primary action preserves existing combat outcome")
	for key in screen.intent.items:
		if key != &"primary": check(screen.intent.items[key].data.timing == T.SKIPPED, "Modifiers skipped after lethal attack are never marked executed")
	duel.boss_modifiers.clear()
	launch(opponent(EnemyDefinition.Action.HEAL, 6))
	duel.enemy_hp = 98
	screen.intent.refresh()
	check(primary().data.amount == 6 and primary().tooltip_text.contains("missing 2 HP"), "Heal tooltip explains nominal recovery and HP cap")
	empty_volley()
	duel.resolve_enemy_turn(true)
	check(duel.enemy_hp == 100, "Healing remains capped")
	launch(opponent(EnemyDefinition.Action.POISON, 3))
	check(primary().data.category == C.POISON and primary().data.amount == 3, "Poison uses action data without enemy-specific UI")
	for category in range(C.size()):
		var data := EnemyIntentData.entry(&"sample", category as EnemyIntentData.Category, 4, "Category details")
		primary().display(data)
		check(primary().icon.texture == primary().style.icons[category] and not primary().tooltip_text.is_empty(), "All nine presentation categories use their assigned art and detailed tooltip")
	check(primary().style.icons[C.ATTACK] == primary().style.icons[C.MULTI_ATTACK], "Single and multi-hit attacks share the attack icon")
	check(primary().style.icons[C.BLOCK] == preload("uid://dyv2d0ri3trxo"), "Block uses the dedicated block icon")  # res://ui/action_icons/block_action.png
	var custom_style := EnemyIntentStyle.new()
	custom_style.icons[C.BURN] = preload("uid://bgmk2r7sc31jg")  # res://ui/shield_icon.png
	custom_style.colors[C.BURN] = Color.CYAN
	primary().style = custom_style
	primary().display(EnemyIntentData.entry(&"sample", C.BURN, 5, "Burn details"))
	check(primary().icon.texture == custom_style.icons[C.BURN] and primary().icon.modulate == Color.CYAN, "Per-category textures and colors are configurable")
	primary().grab_focus()
	await process_frame
	check(primary().focus_tooltip.visible and primary().focus_details.text.contains("Burn details"), "Keyboard/gamepad focus reveals the detailed tooltip")
	primary().release_focus()
	await process_frame
	check(not primary().focus_tooltip.visible, "Focus tooltip closes when focus leaves")
	primary().grab_focus()
	screen.show_pouch()
	check(primary().focus_mode == Control.FOCUS_NONE and not primary().focus_tooltip.visible, "Intent focus respects combat modal dialogs")
	screen.close_dialog()
	check(primary().focus_mode == Control.FOCUS_ALL, "Closing modal restores intent focus")
	for viewport_size in [Vector2i(480, 270), Vector2i(640, 360)]:
		root.content_scale_size = viewport_size
		duel.boss_modifiers.assign([poison, heal])
		launch(opponent(EnemyDefinition.Action.ATTACK, 7, 2))
		duel.turn = 3
		duel.begin_turn()
		await process_frame
		await process_frame
		var hp_bar := screen.enemy_bar.get_global_rect()
		check(screen.intent.get_global_rect().position.y >= hp_bar.end.y, "Intent row sits below enemy HP at %s" % viewport_size)
		var previous_right := -1.0
		for display: EnemyIntentDisplay in screen.intent.items.values():
			var rect := display.get_global_rect()
			check(rect.position.x >= previous_right and rect.end.x <= screen.get_viewport_rect().end.x, "Multiple intents occupy distinct horizontal slots at %s" % viewport_size)
			previous_right = rect.end.x
		var sprite_top := screen.enemy_art.get_global_rect().get_center().y - screen.enemy_art.texture.get_height() / 2.0
		check(screen.intent.get_global_rect().end.y <= sprite_top + 6.0, "Intent row stays above visible enemy sprite at %s" % viewport_size)
	screen.free()
	await create_timer(1.0, true, false, true).timeout
	print("Enemy intents: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
