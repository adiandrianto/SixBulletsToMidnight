extends Node
## Category-based ammunition feedback: every category's revolver, VFX and SFX
## behaviour, status application vs ticks on both sides, Block impacts, the
## resolving-round highlight, and that none of it changes combat values.
## Runs as a scene (tests/ammo_feedback.tscn) so autoloads exist.

const SCENE := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn
const DRIFTER := preload("uid://dyj3bjf1q5m24")  # res://data/enemies/chapter 1/drifter.tres
const FEEDBACK := preload("uid://bbc1pllf1tcpo")  # res://ui/combat_feedback/ammo_feedback.tres
const LOADED := preload("uid://vmi5vd6p5si4")  # res://data/bullets/loaded.tres (was stale path 16.tres)
const C := BulletDefinition.Category

var checks := 0
var failures := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + why)

func _ready() -> void:
	run.call_deferred()

func bullet(title: String) -> BulletDefinition:
	for item in DuelCatalog.BULLETS:
		if item.title == title:
			return item
	return null

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func make_screen() -> CombatScreen:
	var screen := SCENE.instantiate() as CombatScreen
	screen.turn_banner_seconds = 0.0
	get_tree().root.add_child(screen)
	await get_tree().process_frame
	screen.launch(DRIFTER, 40, 5)
	await get_tree().process_frame
	return screen

## Fires one round from chamber 1 through the real resolution path, in the
## revolver's firing pose, as the spin animation would.
func fire(screen: CombatScreen, definition: BulletDefinition, wild := false) -> ShotRecord:
	var d := screen.duel
	if d.state != Duel.State.PLAYER_PREPARATION:
		d.phase(Duel.State.PLAYER_PREPARATION)
	d.enemy_hp = 200
	d.ammo.chambers[0].bullet = RoundInstance.new(definition)
	d.ammo.chambers[0].jammed = false
	d.ammo.chambers[0].bullet.wild_card = wild
	if wild:
		screen.refresh()
		check(screen.chambers[0].get_node("BulletArt/WildMarker").visible, "Converted round has Wild marker before firing")
	d.selected = 0
	d.phase(Duel.State.SPINNING)
	d.begin_shot_sequence()
	d.pending_chambers.assign([0])
	screen.revolver_panel.texture = CombatScreen.REVOLVER_SHOOT_TEXTURE
	screen.revolver_firing = true
	var shots: Array[ShotRecord] = []
	var grab := func(shot: ShotRecord, _c: ComboDefinition) -> void: shots.append(shot)
	d.shot_resolved.connect(grab)
	d.fire_next_shot()
	d.shot_resolved.disconnect(grab)
	return shots[0] if shots else null

func run() -> void:
	await categories()
	await statuses()
	await counters()
	await block_impacts()
	await values_unchanged()
	await animated_volley()
	print("Ammo feedback: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))

func categories() -> void:
	var screen := await make_screen()
	var fx := screen.ammo_feedback
	var rest_screen := screen.position
	var cases := [
		["Standard Round", &"attack", true, ""],
		["Guard Round", &"guard", false, "guard_shot.ogg"],
		["Counter Round", &"guard", false, "guard_shot.ogg"],
		["Recovery Round", &"recovery", false, "heal_shot.ogg"],
		["Medic Round", &"recovery", false, "heal_shot.ogg"],
		["Focus Round", &"focus", false, "focus_shot.ogg"],
		["Gambler's Round", &"focus", false, "focus_shot.ogg"],
		["Venom Round", &"poison", true, "poison_shot.ogg"],
		["Incendiary Round", &"burn", true, "burn_shot.ogg"],
		["Loaded Round", &"special", true, "focus_shot.ogg"],
		["Wild Round", &"special", true, "focus_shot.ogg"],
	]
	for case in cases:
		var title: String = case[0]
		var label: StringName = case[1]
		var fires: bool = case[2]
		var sound_file: String = case[3]
		fx.events.clear()
		screen.reset_hit_feedback()
		screen.reset_revolver()
		screen.shot_sfx.stop()
		for player in screen.cue_feedback.players:
			player.stream = null
		var base_revolver := screen.revolver_panel.position
		var enemy_before := 200
		screen.duel.enemy_block = 0
		var shot := fire(screen, LOADED if title == LOADED.title else bullet(title))
		check(shot != null and not shot.misfire, "%s fired" % title)
		var profile := fx.profile_for(shot)
		check(profile != null and profile.label == label, "%s uses the %s profile, got %s" % [title, label, profile.label if profile else &"none"])
		check(fx.events.has("shot %s %s" % [label, "fires" if fires else "quiet"]), "%s activation recorded: %s" % [title, str(fx.events)])
		check(screen.shot_sfx.playing == (label == &"attack"), "%s uses the standard gunshot only for Attack" % title)
		if not sound_file.is_empty():
			var expected := "res://sounds/sfx/ammo/" + sound_file
			var voices := screen.cue_feedback.players.filter(func(player: AudioStreamPlayer) -> bool:
				return player.stream != null and player.stream.resource_path == expected)
			check(voices.size() == 1 and voices[0].playing, "%s plays %s once" % [title, sound_file])
		check(fx.layer.active(), "%s shows category feedback" % title)
		if fires:
			check(fx.layer.particles.any(func(p): return p.spec == FEEDBACK.smoke), "%s leaves muzzle smoke" % title)
			check(fx.layer.particles.any(func(p): return p.spec == FEEDBACK.golden_sparks), "%s fires from gold" % title)
		check(screen.volley_hud.last_highlight.get("index", -1) == 0 and screen.volley_hud.last_highlight.get("color") == profile.color, "%s highlights its ammunition tile" % title)
		var damaged := screen.duel.enemy_hp < enemy_before
		var hurt_pose := screen.enemy_art.texture == screen.enemy_pose(0, &"hurt")
		check(hurt_pose == damaged, "%s: enemy hurt pose only with HP damage (damaged %s, pose %s)" % [title, damaged, hurt_pose])
		if fires:
			var flash := screen.revolver_panel.texture
			check(flash != CombatScreen.REVOLVER_SHOOT_TEXTURE, "%s shows a muzzle flash" % title)
			if label in [&"attack", &"special"]:
				check(flash == CombatScreen.REVOLVER_FLASH_TEXTURE, "%s keeps the existing flash" % title)
			else:
				check(flash is ImageTexture and flash == fx.flash_texture(profile), "%s uses its recoloured flash" % title)
		else:
			check(screen.revolver_panel.texture == CombatScreen.REVOLVER_SHOOT_TEXTURE, "%s shows no muzzle flash" % title)
			check(fx.events.has("motion %s" % label), "%s moves the revolver without recoil" % title)
			check(screen.position == rest_screen, "%s causes no attack screen shake" % title)
			check(not screen.hit_feedback_tween, "%s starts no hit reaction" % title)
			await wait(0.05)
			check(screen.revolver_panel.texture != CombatScreen.REVOLVER_FLASH_TEXTURE, "%s never flashes mid-motion" % title)
			await wait(profile.motion_seconds)
			check(screen.revolver_panel.position == screen.revolver_rest_position or screen.revolver_panel.position == base_revolver, "%s returns the revolver" % title)
		# Let audio finish and allow for the particle layer's initial frame cap.
		await wait(0.14)
		check(not screen.ricochet_sfx.playing, "%s without Block has no ricochet" % title)
		await wait(0.31)
		check(not fx.layer.active(), "%s effects finish quickly" % title)

	# The round's real category decides, not the combo marks.
	fx.events.clear()
	var wild := fire(screen, bullet("Guard Round"), true)
	check(wild.category == C.WILD and fx.profile_for(wild) == FEEDBACK.fallback, "Converted Guard uses Wild Round feedback")
	fire(screen, bullet("Guard Round"))
	var phantom := fire(screen, preload("uid://bj5mqg4uv2a61"))  # res://data/bullets/phantom.tres (was stale path 18.tres)
	check(phantom.values.has("copied_id") and fx.profile_for(phantom).label == &"guard", "Phantom copying Guard resolves as Guard")
	screen.refresh()
	check(not screen.chambers[0].get_node("BulletArt/WildMarker").visible, "Wild marker clears after firing")
	var lucky := fire(screen, bullet("Wild Round"))
	check(fx.profile_for(lucky) == FEEDBACK.fallback, "Unlisted categories use the special round fallback")
	screen.queue_free()
	await get_tree().process_frame

func statuses() -> void:
	var screen := await make_screen()
	var fx := screen.ammo_feedback
	var d := screen.duel
	# Application by a shot: the impact shows it once, not a second burst.
	fx.events.clear()
	fire(screen, bullet("Venom Round"))
	d.changed.emit()
	check(fx.events.has("apply enemy0 poison"), "Poison application recorded on the enemy: %s" % str(fx.events))
	check(fx.events.count("apply enemy0 poison") == 1, "Poison application is not repeated")
	var played_cues := screen.cue_feedback.last_played
	check(not played_cues.has(&"poison_apply"), "Poison round plays its firing cue for the application")
	# Ticks: separate, smaller feedback on the affected enemy.
	fx.events.clear()
	var before := fx.layer.particles.size()
	d.acting_index = 0
	d.tick_status(false)
	d.acting_index = -1
	check(fx.events.has("tick enemy0 poison"), "Poison tick on the enemy: %s" % str(fx.events))
	var spawned := fx.layer.particles.size() - before
	check(spawned > 0 and spawned < FEEDBACK.statuses[&"poison"].apply_particles.count, "Poison tick is briefer than its application")
	check(played_cues.has(&"poison_apply"), "Poison tick plays the Apply cue")
	fx.events.clear()
	fire(screen, bullet("Incendiary Round"))
	d.changed.emit()
	d.acting_index = 0
	d.tick_status(false)
	d.acting_index = -1
	check(fx.events.has("apply enemy0 burn") and fx.events.has("tick enemy0 burn"), "Burn application and tick on the enemy: %s" % str(fx.events))
	check(played_cues.has(&"burn_apply"), "Burn tick plays the Apply cue")
	# The same feedback on the hunter.
	d.phase(Duel.State.ENEMY_TURN)
	fx.events.clear()
	played_cues.clear()
	d.apply_enemy_support(EnemyDefinition.Action.POISON, 3)
	d.changed.emit()
	check(fx.events.has("apply player poison"), "Enemy poison on the hunter gets application feedback: %s" % str(fx.events))
	d.player_status.burn = 4
	d.changed.emit()
	check(fx.events.has("apply player burn"), "Burn on the hunter gets application feedback: %s" % str(fx.events))
	check(played_cues.has(&"burn_apply") and played_cues.has(&"poison_apply"), "Standalone applications play the same Apply cues as ticks")
	fx.events.clear()
	d.phase(Duel.State.TURN_START)
	d.tick_status(true)
	check(fx.events.has("tick player burn") and fx.events.has("tick player poison"), "Hunter ticks: %s" % str(fx.events))
	screen.queue_free()
	await get_tree().process_frame

func counters() -> void:
	var screen := await make_screen()
	var attacker := DRIFTER.duplicate() as EnemyDefinition
	attacker.opening_action = 0
	screen.launch(attacker, 40, 5)
	var d := screen.duel
	var feedback := screen.cue_feedback
	d.player_status.counter = 3
	d.foe_status.counter = 2
	d.changed.emit()
	check(feedback.last_played.is_empty(), "Readying Counter shows status feedback silently")
	d.phase(Duel.State.SHOT_RESOLUTION)
	d.hurt(false, 1)
	check(d.foe_status.counter == 0 and feedback.last_played.has(&"counter"), "Enemy retaliation plays the Counter cue")
	feedback.last_played.clear()
	d.phase(Duel.State.ENEMY_TURN)
	d.resolve_intent()
	check(d.player_status.counter == 0 and feedback.last_played.has(&"counter"), "Hunter retaliation plays the Counter cue")
	screen.queue_free()
	await get_tree().process_frame

func block_impacts() -> void:
	var screen := await make_screen()
	var fx := screen.ammo_feedback
	var d := screen.duel
	fx.events.clear()
	d.phase(Duel.State.PLAYER_PREPARATION)
	d.ammo.chambers[0].bullet = RoundInstance.new(bullet("Standard Round"))
	d.selected = 0
	d.phase(Duel.State.SPINNING)
	d.begin_shot_sequence()
	d.pending_chambers.assign([0])
	d.enemy_block = 20
	var hp := d.enemy_hp
	d.fire_next_shot()
	check(fx.events.has("shield enemy"), "Block absorbing a shot sparks the enemy shield: %s" % str(fx.events))
	check(d.enemy_hp == hp and screen.enemy_art.texture != screen.enemy_pose(0, &"hurt"), "Fully blocked shot shows no enemy hurt pose")
	check(screen.shot_sfx.playing and not screen.ricochet_sfx.playing, "Gunshot precedes ricochet")
	await wait(0.14)
	check(screen.ricochet_sfx.playing, "Enemy block plays ricochet")
	screen.ricochet_sfx.stop()
	fx.events.clear()
	d.phase(Duel.State.ENEMY_TURN)
	d.block = 2
	d.hurt(true, 3)
	await wait(0.14)
	check(screen.ricochet_sfx.playing, "Partial hunter block plays ricochet")
	check(fx.events.has("shield player"), "Block absorbing an enemy hit sparks the hunter shield: %s" % str(fx.events))
	screen.queue_free()
	await get_tree().process_frame

# The same volleys with and without presentation end in identical combat state.
func values_unchanged() -> void:
	var results: Array[Dictionary] = []
	for animated in [false, true]:
		var screen := await make_screen()
		var d := screen.duel
		screen.spin_seconds = CombatMotion.length(&"wheel_spin") if animated else 0.0
		for title in ["Guard Round", "Venom Round", "Incendiary Round", "Recovery Round", "Focus Round", "Standard Round"]:
			fire(screen, bullet(title))
		d.acting_index = 0
		d.tick_status(false)
		d.acting_index = -1
		results.append({"hp": d.hp, "tp": d.tp, "block": d.block, "enemy_hp": d.enemy_hp, "poison": d.foe_status.poison, "burn": d.foe_status.burn, "logs": d.logs.duplicate()})
		screen.queue_free()
		await get_tree().process_frame
	check(results[0] == results[1], "Feedback never changes combat values: %s vs %s" % [results[0], results[1]])

# A real spin: shoot transition, Guard -> Venom -> Recovery, then the enemy turn.
func animated_volley() -> void:
	var screen := await make_screen()
	var fx := screen.ammo_feedback
	var d := screen.duel
	fx.events.clear()
	var rounds := ["Guard Round", "Venom Round", "Recovery Round"]
	for i in rounds.size():
		d.ammo.chambers[i].bullet = RoundInstance.new(bullet(rounds[i]))
		d.ammo.chambers[i].jammed = false
	d.enemy_hp = 200
	var turn := d.turn
	d.debug_next_chamber = 0
	check(d.spin(), "Animated volley starts")
	var started := Time.get_ticks_msec()
	while d.turn == turn and Time.get_ticks_msec() - started < 12000:
		await get_tree().process_frame
	check(d.turn == turn + 1, "Animated volley reaches the next turn")
	var shots := fx.events.filter(func(e: String) -> bool: return e.begins_with("shot "))
	check(shots == ["shot guard quiet", "shot poison fires", "shot recovery quiet"], "Each round presented in order: %s" % str(shots))
	check(screen.revolver_panel.position == screen.revolver_rest_position and screen.revolver_panel.texture != CombatScreen.REVOLVER_FLASH_TEXTURE, "Revolver back at rest after the volley")
	check(screen.position == screen.screen_rest_position, "Screen back at rest after the volley")
	screen.queue_free()
	await get_tree().process_frame
