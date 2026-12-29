extends SceneTree

const CombatFixture := preload("uid://ooj15esij3i")  # res://tests/combat_fixture.gd

const DRIFTER := preload("uid://dyj3bjf1q5m24")  # res://data/enemies/chapter 1/drifter.tres
const GAMBLER := preload("uid://bn81sslxqiner")  # res://data/enemies/chapter 2/gambler.tres
const RUSTLER := preload("uid://cy624p1n3s4u1")  # res://data/enemies/chapter 1/rustler.tres
var failures := 0
var checks := 0
var d: Duel

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func fresh(group: Array[EnemyDefinition], health := 40) -> void:
	if d:
		d.free()
	d = Duel.new()
	d.pouch = DuelCatalog.starting_pouch()
	d.max_hp = 40
	d.start_group(group, health, 5)

func force(start: int, ids: Array[int]) -> void:
	var debug := DuelDebugPanel.new()
	for offset in ids.size():
		var index := (start + offset) % Ammunition.CHAMBER_COUNT
		debug.set_slot(d.ammo, index, DuelCatalog.BULLETS[ids[offset] - 1] if ids[offset] else null)
	d.debug_next_chamber = start
	for chamber in d.ammo.chambers:
		chamber.modifier = Chamber.Modifier.NORMAL

func open_volley(start: int, ids: Array[int]) -> void:
	force(start, ids)
	d.spin()
	d.begin_shot_sequence()

func run() -> void:
	engine_rules()
	d.free()
	d = null
	await screen_rules()
	if d:
		d.free()
	await process_frame
	await process_frame
	print("Multi-enemy: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func engine_rules() -> void:
	# Single-enemy encounters keep their legacy shape.
	fresh([DRIFTER])
	check(d.enemies.size() == 1 and d.enemy == DRIFTER and d.enemy_hp == DRIFTER.max_hp and d.target_index == 0, "Single enemy start")
	# Two enemies: independent HP and targeted damage.
	fresh([DRIFTER, GAMBLER])
	check(d.enemies[0].hp == DRIFTER.max_hp and d.enemies[1].hp == GAMBLER.max_hp and d.enemies[0].status != d.enemies[1].status, "Two enemies own independent state")
	open_volley(1, [1, 0, 0])
	d.fire_next_shot()
	check(d.enemies[0].hp == 27 and d.enemies[1].hp == GAMBLER.max_hp, "Shot hits the selected enemy only")
	check(d.select_enemy(1), "Target switch between shots")
	d.fire_next_shot()
	check(d.enemies[1].hp == GAMBLER.max_hp, "Misfire after switching does nothing")
	d.fire_next_shot()
	d.finish_shot_sequence(true)
	check(not d.select_enemy(0), "Target is locked after the volley")
	# Independent statuses: burn on one, poison on another.
	fresh([DRIFTER, GAMBLER])
	open_volley(1, [DuelCatalog.BULLETS.find(DuelCatalog.bullet_by_id("14")) + 1, 10, 0])
	d.fire_next_shot()
	d.select_enemy(1)
	d.fire_next_shot()
	check(d.enemies[0].status.burn > 0 and d.enemies[0].status.poison == 0, "Burn stays on its target")
	check(d.enemies[1].status.poison > 0 and d.enemies[1].status.burn == 0, "Poison stays on its target")
	# Self-targeted rounds resolve normally regardless of target.
	var block_before := d.block
	d.fire_next_shot()
	d.select_enemy(0)
	fresh([DRIFTER, GAMBLER])
	open_volley(1, [DuelCatalog.BULLETS.find(DuelCatalog.bullet_by_id("4")) + 1, 0, 0])
	d.select_enemy(1)
	d.fire_next_shot()
	check(d.block == block_before + 3 and d.enemies[0].hp == DRIFTER.max_hp and d.enemies[1].hp == GAMBLER.max_hp, "Self-targeted Guard ignores enemies")
	# Lethal shot with two survivors pauses for retargeting.
	fresh([DRIFTER, GAMBLER, RUSTLER])
	d.enemies[0].hp = 1
	open_volley(1, [1, 1, 1])
	d.fire_next_shot()
	check(not d.enemies[0].alive and d.awaiting_target and d.pending_chambers.size() == 2, "Lethal shot requires a new target")
	d.fire_next_shot()
	d.finish_shot_sequence(true)
	check(d.pending_chambers.size() == 2 and d.state == Duel.State.SHOT_RESOLUTION, "Volley holds while waiting")
	check(not d.select_enemy(0) and d.awaiting_target, "Dead enemy cannot be targeted")
	check(d.select_enemy(2) and not d.awaiting_target, "Living enemy accepted")
	d.continue_volley()
	check(d.enemies[1].hp == GAMBLER.max_hp and d.enemies[2].hp < RUSTLER.max_hp, "Remaining shots follow the new target")
	check(d.state != Duel.State.VICTORY, "Boss-first elimination does not win early")
	# Last survivor is selected automatically.
	fresh([DRIFTER, GAMBLER])
	d.enemies[0].hp = 1
	open_volley(1, [1, 1, 0])
	d.fire_next_shot()
	check(not d.awaiting_target and d.target_index == 1, "Single survivor is retargeted automatically")
	d.fire_next_shot()
	check(d.enemies[1].hp < GAMBLER.max_hp, "Volley continues on the survivor")
	# Deterministic action order; dead enemies do not act.
	var attacker := RUSTLER.duplicate() as EnemyDefinition
	attacker.opening_action = 0
	fresh([DRIFTER, GAMBLER, attacker])
	var actors: Array[int] = []
	d.enemy_action_resolved.connect(func(_a: int, _m: int, _h: int) -> void: actors.append(d.acting_index))
	d.enemies[1].hp = 0
	d.target_index = 0
	open_volley(1, [0, 0, 0])
	for i in 3:
		d.fire_next_shot()
	d.finish_shot_sequence()
	check(actors == [0, 2], "Living enemies act in roster order, dead enemies skip: %s" % [actors])
	check(d.hp == 40 - 5 - 3 * 2, "Every living attacker resolves its own intent")
	check(d.turn == 2 and d.state == Duel.State.PLAYER_PREPARATION, "Turn advances while enemies remain")
	# Defeat stops later enemies immediately.
	fresh([DRIFTER, GAMBLER, RUSTLER], 4)
	actors.clear()
	d.enemy_action_resolved.connect(func(_a: int, _m: int, _h: int) -> void: actors.append(d.acting_index))
	open_volley(1, [0, 0, 0])
	for i in 3:
		d.fire_next_shot()
	d.finish_shot_sequence()
	check(d.state == Duel.State.DEFEAT and actors == [0], "Defeat is immediate: %s" % [actors])
	# Victory requires every enemy defeated.
	fresh([DRIFTER, GAMBLER])
	d.enemies[0].hp = 1
	d.enemies[1].hp = 1
	open_volley(1, [1, 1, 0])
	d.continue_volley()
	check(d.state == Duel.State.VICTORY and d.all_defeated(), "All enemies defeated wins")
	# Target lost outside a volley must be replaced before spinning.
	fresh([DRIFTER, GAMBLER, RUSTLER])
	d.enemies[0].status.burn = 50
	open_volley(1, [0, 0, 0])
	for i in 3:
		d.fire_next_shot()
	d.finish_shot_sequence()
	check(not d.enemies[0].alive and d.awaiting_target and not d.spin(), "Status death blocks the next spin until retargeting")
	check(d.select_enemy(1) and d.spin(), "Spin allowed after choosing a target")
	# Defensive actions resolve for every living enemy in preparation.
	fresh([DRIFTER, RUSTLER])
	d.turn = 3
	d.begin_turn()
	check(d.enemies[0].block == 4 and d.enemies[1].block == 3, "Each enemy raises its own guard in preparation")

func screen_rules() -> void:
	var screen := CombatFixture.create(root)
	await process_frame
	screen.launch_group([DRIFTER, GAMBLER, RUSTLER], 40, 9)
	await process_frame
	var duel := screen.duel
	check(screen.enemy_roster.visible and not screen.enemy_status.visible and screen.enemy_views.size() == 3, "Group shows one EnemyView per enemy")
	var view := screen.enemy_views[2]
	check(view.intent.items.size() > 0 and view.hp_label.text == "%d/%d" % [RUSTLER.max_hp, RUSTLER.max_hp], "Each view shows its own HP and intent")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	view._gui_input(click)
	check(duel.target_index == 2 and view.marker.text.contains("TARGET") and not screen.enemy_views[0].marker.text.contains("TARGET"), "Clicking a view selects and highlights it")
	screen.enemy_views[1]._gui_input(click)
	check(duel.target_index == 1, "Clicking the second panel selects the enemy")
	screen.launch_group([DRIFTER], 40, 9)
	await process_frame
	check(not screen.enemy_roster.visible and screen.enemy_status.visible and screen.enemy_views.is_empty(), "Single enemy keeps the original panel")
	screen.free()
	# Animated volley pauses on a lethal shot and resumes after retargeting.
	screen = CombatFixture.create(root, false)
	screen.spin_seconds = 0.05
	screen.chamber_step_seconds = 0.05
	await process_frame
	screen.launch_group([DRIFTER, GAMBLER, RUSTLER], 40, 9)
	duel = screen.duel
	d = duel
	for i in 30:
		if duel.state == Duel.State.PLAYER_PREPARATION:
			break
		await process_frame
	duel.enemies[0].hp = 1
	force(1, [1, 1, 1])
	duel.spin()
	for i in 240:
		if duel.awaiting_target:
			break
		await process_frame
	check(duel.awaiting_target and not screen.spin_tween.is_running() and duel.pending_chambers.size() == 2, "Animated volley pauses for a target")
	check(screen.fire.disabled, "Fire disabled while choosing")
	var hp_before := duel.enemies[1].hp
	await create_timer(0.3).timeout
	check(duel.pending_chambers.size() == 2, "Paused volley does not fire")
	check(screen.request_target(1), "Retarget through the screen")
	for i in 400:
		if duel.pending_chambers.is_empty():
			break
		await process_frame
	check(duel.pending_chambers.is_empty() and duel.enemies[1].hp < hp_before and duel.enemies[2].hp == RUSTLER.max_hp, "Volley resumes on the new target")
	d = null
	screen.free()
	Engine.time_scale = 1.0
