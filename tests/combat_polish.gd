extends SceneTree

## Health trails, blood splatter, cinematic shots and pacing, and optional
## post-bounty recovery.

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

func wait(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout

func run() -> void:
	await combat_checks()
	await economy_checks()
	print("Combat polish failures: ", failures)
	quit(int(failures > 0))

func combat_checks() -> void:
	var screen := SCENE.instantiate() as CombatScreen
	screen.turn_banner_seconds = 0.0
	root.add_child(screen)
	await process_frame
	screen.launch(preload("uid://dyj3bjf1q5m24"), 40, 11)  # res://data/enemies/chapter 1/drifter.tres
	var d := screen.duel

	# White trail: the red fill drops at once, the white holds, then follows.
	var trail := screen.player_trail
	check(trail.trail_value == screen.player_bar.value and screen.player_bar.value == d.hp, "Trail starts level with HP: trail %s bar %s hp %d" % [trail.trail_value, screen.player_bar.value, d.hp])
	var full := float(d.hp)
	d.hurt(true, 10)
	d.changed.emit()
	check(screen.player_bar.value == full - 10.0 and trail.trail_value == full, "Red drops instantly, white stays: bar %s trail %s" % [screen.player_bar.value, trail.trail_value])
	await wait(0.2)
	check(trail.trail_value == full, "White holds briefly")
	await wait(CombatMotion.length(&"health_trail"))
	check(is_equal_approx(trail.trail_value, full - 10.0), "White catches up to current HP: %s" % trail.trail_value)
	d.hp = int(full) - 5
	d.changed.emit()
	check(trail.trail_value == full - 5.0, "Healing snaps the trail")
	check(screen.enemy_trail != null, "Single enemy bar has a trail")

	# Blood: appears on damage, holds, then fades away completely.
	await wait(0.6)
	screen.blood.clear()
	d.hurt(true, 6)
	await wait(0.3)
	check(not screen.blood.splats.is_empty() and screen.blood.alpha_of(screen.blood.splats[0]) == 1.0, "Damage splatters blood")
	await wait(CombatMotion.length(&"blood_splatter") * 0.65)
	var fading := screen.blood.splats.filter(func(s: Dictionary) -> bool: return screen.blood.alpha_of(s) < 1.0 and screen.blood.alpha_of(s) > 0.0)
	check(not fading.is_empty(), "Blood fades gradually")
	await wait(CombatMotion.length(&"blood_splatter") * 0.6)
	check(screen.blood.splats.is_empty(), "Blood dissipates")
	check(screen.modulate == screen.screen_rest_modulate, "No red screen tint")

	# Spin moves preparation controls aside without shifting the status panels.
	screen.launch(preload("uid://hvtcumjavjmm"), 40, 12)  # res://data/enemies/chapter 2/hangman.tres
	d.prepare_turn()
	for i in 3:
		screen.debug.set_slot(d.ammo, i, bullet("Standard Round"))
	d.debug_next_chamber = 0
	var fired: Array[int] = []
	d.shot_resolved.connect(func(_s: ShotRecord, _c: ComboDefinition) -> void: fired.append(Time.get_ticks_msec()))
	var impact_icon_seen := false
	var combo_in_volley := false
	var banner_named := false
	var prep_panel := screen.get_node("%LoadoutFrame") as Control
	var tricks_title := screen.get_node("%TPHBoxContainer/TricksTitle") as Label
	var right_panel := screen.get_node("MarginContainer/RightPanel") as Control
	var player_status := screen.get_node("MarginContainer/LeftPanel/PlayerStatus") as Control
	var prep_position := prep_panel.global_position
	var fire_focus := screen.fire.focus_mode
	var combo_filter := screen.combo_list_button.mouse_filter
	var combo_focus := screen.combo_list_button.focus_mode
	var status_position := player_status.global_position
	var enemy_status_position := screen.enemy_status.global_position
	check(screen.hand_animation.has_animation(&"ui/attack_ui"), "Attack slide uses the existing AnimationPlayer")
	d.spin()
	check(screen.attack_presentation_active and prep_panel.visible, "Spin starts a slide without hiding the preparation panel")
	await wait(screen.hand_animation.get_animation(&"ui/attack_ui").length + 0.05)
	check(not prep_panel.get_global_rect().intersects(screen.get_viewport_rect()), "Preparation panel slides offscreen")
	check(not tricks_title.get_global_rect().intersects(screen.get_viewport_rect()) and not screen.trick_slots.get_global_rect().intersects(screen.get_viewport_rect()), "Tricks heading and slots slide offscreen together")
	check(not right_panel.get_global_rect().intersects(screen.get_viewport_rect()), "Fire controls slide offscreen on the right")
	check(screen.fire.focus_mode == Control.FOCUS_NONE, "Offscreen controls cannot receive focus")
	check(player_status.global_position.distance_to(status_position) < 1.0 and screen.enemy_status.global_position.distance_to(enemy_status_position) < 1.0, "Status panels stay in place")
	check(player_status.is_visible_in_tree() and screen.enemy_status.is_visible_in_tree(), "Full status panels stay visible")
	check(screen.player_bar.is_visible_in_tree() and screen.enemy_bar.is_visible_in_tree() and screen.volley_hud.is_visible_in_tree(), "HP and volley remain visible")
	var start := Time.get_ticks_msec()
	while fired.size() < 3 and Time.get_ticks_msec() - start < 6000:
		await process_frame
		banner_named = banner_named or screen.banner.text.contains("Critical Shot")
		for number in screen.damage_numbers:
			impact_icon_seen = impact_icon_seen or number.get_node_or_null("ImpactIcon") != null
		for label in screen.volley_hud.get_node("ComboLog").get_children():
			combo_in_volley = combo_in_volley or (label as Label).text.contains("Critical Shot")
	check(d.combos.activated.size() >= 1, "Critical Shot resolved")
	check(impact_icon_seen, "Shot icon appears beside damage")
	check(combo_in_volley, "Combo name appears in the right-side volley log")
	check(not banner_named, "Combo name no longer goes to the banner")
	check(fired.size() == 3, "Volley finished")
	if fired.size() == 3:
		# Base gap is 0.42 s plus the shot step; the combo adds hit-stop and the follow-up pause.
		var after_combo := fired[2] - fired[1]
		var minimum := int((CombatMotion.length(&"shot_hold") + CombatMotion.length(&"hit_stop_combo") + screen.combo_follow_up_seconds) * 1000.0) - 60
		check(after_combo >= minimum, "Next shot waits after a combo (%d ms, expected >= %d)" % [after_combo, minimum])
	var return_start := Time.get_ticks_msec()
	while (screen.attack_presentation_active or screen.attack_ui_returning) and Time.get_ticks_msec() - return_start < 6000:
		await process_frame
	check(not screen.attack_presentation_active and prep_panel.global_position.distance_to(prep_position) < 1.0, "Preparation controls return on the next player turn")
	check(screen.fire.focus_mode == fire_focus, "Preparation controls regain their focus settings")
	check(screen.combo_list_button.mouse_filter == combo_filter and screen.combo_list_button.focus_mode == combo_focus and not screen.combo_list_button.disabled, "Combo List regains mouse and keyboard input after firing")
	check(screen.combo_list_button.get_global_rect().intersects(screen.get_viewport_rect()), "Combo List returns onscreen after firing")

	# Group fights: each enemy panel has its own trail.
	var group: Array[EnemyDefinition] = [preload("uid://hvtcumjavjmm"), preload("uid://b0mv2ca68f7m2")]  # res://data/enemies/chapter 2/hangman.tres, res://data/enemies/chapter 1/quickdraw.tres
	screen.launch_group(group, 40, 13)
	var view := screen.enemy_views[1]
	screen.set_attack_presentation(true)
	await wait(screen.hand_animation.get_animation(&"ui/attack_ui").length + 0.05)
	check(view.title.is_visible_in_tree() and view.bar.is_visible_in_tree() and view.effects.is_visible_in_tree() and view.intent.is_visible_in_tree(), "Group enemy status stays fully visible")
	screen.set_attack_presentation(false)
	await wait(screen.hand_animation.get_animation(&"ui/attack_ui").length + 0.05)
	check(view.effects.is_visible_in_tree() and view.intent.is_visible_in_tree(), "Group enemy status stays visible after the transition")
	var panel_trail: HealthTrail
	for child in view.bar.get_children():
		if child is HealthTrail:
			panel_trail = child
	check(panel_trail != null, "Enemy panels have a health trail")
	screen.queue_free()
	await process_frame

func economy_checks() -> void:
	var fixture := CampaignFixture.new()
	var career := CampaignData.new()
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	SaveManager.new(fixture.path).save_campaign(career)
	var game := fixture.hunt()
	root.add_child(game)
	await process_frame
	var manager: RunManager = game.get_node("RunManager")
	var town: TownHub
	# Post-bounty recovery: off by default, optional.
	check(not manager.economy.bounty_recovery_enabled, "Auto recovery is off by default")
	for enabled in [false, true]:
		manager.economy.bounty_recovery_enabled = enabled
		var contract: BountyData = manager.offered[0]
		town = manager.current as TownHub
		town.contract_selected.emit(contract)
		var combat := manager.current as CombatScreen
		combat.combat_finished.emit(true, 20, combat.duel.pouch)
		await process_frame
		var expected := 20 + (manager.economy.bounty_recovery_hp if enabled else 0)
		check(manager.data.hp == expected, "Recovery %s: HP %d (expected %d)" % ["on" if enabled else "off", manager.data.hp, expected])
		var summary := (manager.current as RewardScreen).get_node("%Summary") as Label
		check(summary.text.contains("HP") == enabled, "Reward summary mentions HP only when healed: %s" % summary.text)
		(manager.current as RewardScreen).choice_requested.emit(AmmunitionRewards.SKIP)
		await process_frame
	manager.economy.bounty_recovery_enabled = false
	# The Medicine Flask still heals with auto recovery off.
	manager.data.owned_trinkets.assign([&"flask"])
	manager.data.equipped_trinkets.assign([&"flask"])
	town = manager.current as TownHub
	town.contract_selected.emit(manager.offered[0])
	var flask_combat := manager.current as CombatScreen
	flask_combat.combat_finished.emit(true, 20, flask_combat.duel.pouch)
	await process_frame
	check(manager.data.hp == 23, "Flask heals 3 without auto recovery (HP %d)" % manager.data.hp)
	game.free()
	fixture.clean()
