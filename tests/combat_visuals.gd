extends Node

const SWITCH := preload("uid://dca6hn2e6ba88")  # res://data/tricks/switcheroo.tres
const LOAD := preload("uid://c8f0xa0an3xxw")  # res://data/tricks/quick_load.tres
const REROLL := preload("uid://p841mij68rn2")  # res://data/tricks/chamber_reroll.tres
var SPEED := DuelCatalog.SPEED_LOADER
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	get_window().size = Vector2i(480, 270)
	var screen := preload("uid://ooj15esij3i").create(self)  # res://tests/combat_fixture.gd
	check_editor_timelines(screen)
	var d := screen.duel
	d.max_trick = 4
	d.tricks = [SWITCH, LOAD, REROLL, SPEED]
	d.tp = 10
	d.player_status.poison = 3
	d.block = 8
	d.apply_poison(4)
	d.changed.emit()
	await get_tree().process_frame
	check(screen.player_trail.poison == 3 and screen.enemy_effects.text == "4", "Independent poison forecasts")
	check_enemy_particles(screen, 0, false, true, "Solo enemy shows ongoing Poison")
	check(screen.enemy_effects.poison_icon.is_visible_in_tree() and screen.get_global_rect().encloses(screen.enemy_effects.poison_icon.get_global_rect()), "Enemy poison fits on screen")
	check(screen.player_effects.text == "3" and screen.player_effects.poison_icon.get_parent() == screen.player_effects.get_parent(), "Player name row shows the poison icon and count")
	check(screen.enemy_effects.poison_icon.get_parent() == screen.get_node("%EnemyName").get_parent(), "Enemy poison shares the name row")
	d.player_status.burn = 5
	d.foe_status.burn = 7
	d.changed.emit()
	await get_tree().process_frame
	check(screen.player_trail.burn == 5 and screen.enemy_trail.burn == 7, "Independent burn forecasts")
	check_enemy_particles(screen, 0, true, true, "Solo enemy shows Burn and Poison together")
	check_status_icons(screen, screen.player_effects, "5")
	check_status_icons(screen, screen.enemy_effects, "7")
	d.player_status.burn = 0
	d.foe_status.burn = 0
	d.changed.emit()
	check(screen.player_trail.burn == 0 and not screen.player_effects.burn_icon.visible
		and not screen.player_effects.burn_count.visible, "Clearing burn hides its forecast and badge")
	check_enemy_particles(screen, 0, false, true, "Clearing enemy Burn leaves Poison running")
	var hp := d.hp
	d.tick_status(true)
	d.changed.emit()
	check(d.hp == hp - 3 and screen.player_trail.poison == 2 and screen.player_trail.trail_value >= hp, "Tick ignores block and updates the trail and preview")
	screen.player_trail.tween.custom_step(0.575)
	check(is_equal_approx(screen.player_trail.trail_value, hp - 1.5), "Damage trail follows its timeline midpoint")
	var banner_pose: Node2D = screen.get_node("FeedbackPreview/MotionPreview")
	var preview_player: AnimationPlayer = screen.hand_animation
	preview_player.assigned_animation = &"feedback/turn_banner"
	preview_player.seek(0.09, true)
	check(is_equal_approx(banner_pose.modulate.a, 0.5), "Editor preview interpolates the turn banner")
	d.player_status.poison = 0
	d.changed.emit()
	check(not screen.player_effects.poison_icon.visible, "Cleanse hides badge")

	var ammo := d.ammo
	var round := ammo.chambers[0].bullet
	ammo.chambers[1].bullet = null
	d.use_skill(SWITCH)
	d.target(false, 0)
	d.target(false, 0)
	check(not screen.trick_feedback.playing, "Invalid swap creates no animation")
	d.target(false, 1)
	check(screen.trick_feedback.rig.find_children("RoundArt", "", true, false).size() == 1 and screen.fire.disabled, "Swap into empty animates one round and gates fire")
	var swap_player: AnimationPlayer = screen.trick_feedback.player
	swap_player.seek(0.15, true)
	check(screen.trick_feedback.rig.get_node("Slot1/Outgoing").position.is_equal_approx(Vector2(32, -8)), "Switcheroo uses its editable midpoint")
	var fog: ShaderMaterial = screen.get_node("CombatFog").material
	var drift_before: float = fog.get_shader_parameter("drift_seconds")
	await screen.trick_feedback.finished
	check(fog.get_shader_parameter("drift_seconds") > drift_before, "Fog keeps moving during Switcheroo")
	check(ammo.chambers[1].bullet == round and not screen.fire.disabled, "Swap settles and unlocks controls")

	var reserve_round := ammo.hand[0]
	d.use_skill(LOAD)
	d.target(true, 0)
	d.target(false, 0)
	check(screen.trick_feedback.rig.find_children("RoundArt", "", true, false).size() == 2 and ammo.hand[0] == null, "Quick Load crossfades an outgoing and incoming image")
	await screen.trick_feedback.finished
	check(ammo.chambers[0].bullet == reserve_round and screen.hand[0].modulate.a == 1, "Quick Load restores reserve")

	ammo.draw_pile.clear()
	ammo.discard.clear()
	var replacement := RoundInstance.new(round.definition)
	ammo.draw_pile.append(replacement)
	d.use_skill(REROLL)
	d.target(false, 1)
	check(ammo.chambers[1].bullet == replacement and screen.trick_feedback.rig.find_children("RoundArt", "", true, false).size() == 2, "Identical-looking reroll animates both faces")
	await screen.trick_feedback.finished
	var tp := d.tp
	d.use_skill(SPEED)
	check(screen.trick_feedback.playing and d.free_quick_load and d.tp == tp - SPEED.cost and screen.fire.disabled, "Speed Loader charges once and grants free load")
	await screen.trick_feedback.finished
	for i in ammo.hand.size():
		var expected := ammo.hand[i].definition if ammo.hand[i] else null
		check(screen.hand[i].bullet == expected and screen.hand[i].modulate.a == 1, "Redrawn slot matches resolved reserve")
	tp = d.tp
	d.use_skill(LOAD)
	d.target(true, 0)
	d.target(false, 1)
	check(d.tp == tp and not d.free_quick_load and screen.trick_feedback.rig.find_children("RoundArt", "", true, false).size() == 4, "Free Quick Load crossfades both occupied slots")
	await screen.trick_feedback.finished
	d.use_skill(SWITCH)
	d.target(false, 0)
	d.target(false, 1)
	screen.launch_group([DuelCatalog.ENEMIES[0], DuelCatalog.ENEMIES[1]], 20, 4)
	check(not screen.trick_feedback.playing, "Restart clears animation")
	d.enemies[0].status.poison = 3
	d.enemies[1].status.poison = 100
	d.enemies[1].status.burn = 6
	check(d.select_enemy(1), "Switch to the second enemy")
	d.changed.emit()
	await get_tree().process_frame
	check(screen.enemy_views[1].effects.text.begins_with("100") and screen.enemy_views[1].effects.poison_icon.get_parent() == screen.enemy_views[1].title.get_parent(), "Group enemy name row shows its own stacks")
	var lethal := screen.enemy_views[1].trail
	check(screen.enemy_views[0].trail.burn == 0 and lethal.burn == 6, "Group burn forecasts stay with their enemies")
	check_status_icons(screen, screen.enemy_views[1].effects, "6")
	check(screen.enemy_views[0].trail.poison == 3 and lethal.poison == 100 and lethal.fill_x(lethal.bar.value - lethal.poison) == 0, "Group previews stay with their enemies and clamp lethal damage")
	check_enemy_particles(screen, 0, false, true, "Untargeted enemy keeps its own Poison")
	check_enemy_particles(screen, 1, true, true, "Targeted enemy shows both effects")
	d.enemies[0].status.burn = 3
	d.enemies[0].status.poison = 1
	check(d.select_enemy(0), "Switch to the first enemy before its status tick")
	d.tick_status(false)
	d.changed.emit()
	check_enemy_particles(screen, 0, true, false, "Poison expires while Burn is still active")
	check_enemy_particles(screen, 1, true, true, "Changing target leaves the other enemy's effects active")
	d.enemies[1].hp = 0
	d.changed.emit()
	check(not screen.enemy_views[1].effects.poison_icon.visible, "Defeat clears poison badge")
	check(lethal.burn == 0 and not screen.enemy_views[1].effects.burn_icon.visible, "Defeat clears burn forecast and badge")
	check_enemy_particles(screen, 1, false, false, "Defeat hides both loops even with stacks remaining")
	check_enemy_particles(screen, 0, true, false, "Defeat leaves the surviving enemy's Burn active")
	screen.show_revolver_shot(false)
	check(screen.revolver_panel.texture == screen.REVOLVER_FLASH_TEXTURE, "Muzzle flash applies the first texture key immediately")
	screen.revolver_flash_tween.custom_step(0.05)
	check(screen.revolver_panel.texture == screen.REVOLVER_FLASH_TEXTURE, "Muzzle flash holds its texture")
	screen.spin_seconds = 0.8
	for index in 2:
		d.ammo.eject(index)
		d.ammo.chambers[index].jammed = false
	d.phase(Duel.State.TURN_START)
	d.prepare_turn()
	var first: Bullet = screen.chambers[0].get_node("BulletArt")
	var second: Bullet = screen.chambers[1].get_node("BulletArt")
	check(first.modulate.a == 0.0 and second.modulate.a == 0.0, "Turn-start refresh keeps refilled rounds hidden")
	screen.reload_tween.custom_step(0.05)
	screen.refresh()
	check(first.scale.x > 0 and first.scale.x < 1 and is_equal_approx(first.modulate.a, 0.5) and second.modulate.a == 0, "First round flips while the second waits through a refresh")
	screen.reload_tween.custom_step(0.20)
	check(is_equal_approx(first.scale.x, 1) and second.scale.x > 0 and second.scale.x < 1, "Second round flips after the first settles")
	screen.blood.splat(5)
	screen.blood.fades.back().custom_step(1.8)
	check(is_equal_approx(screen.blood.splats.back().alpha, 0.5), "Blood follows its opacity keys")
	screen.player_block_feedback.show_block(5)
	screen.player_block_feedback.pulse.custom_step(0.1)
	check(screen.player_block_feedback.shield.scale.is_equal_approx(Vector2.ONE * 1.1), "Shield follows its pulse keys")
	check_golden_volley(screen)
	screen.free()
	await get_tree().process_frame
	print("Combat visuals: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))

func check_enemy_particles(screen: CombatScreen, index: int, burn: bool, poison: bool, message: String) -> void:
	var particles: CombatEnemySprites.EnemyStatusParticles = screen.enemy_status_particles[index]
	check(particles.get_parent() == screen.enemy_arts[index]
		and particles.burn.local_coords and particles.poison.local_coords
		and particles.burn.emitting == burn and particles.burn.visible == burn
		and particles.poison.emitting == poison and particles.poison.visible == poison, message)

func check_status_icons(screen: CombatScreen, effects: Label, burn_stacks: String) -> void:
	check(effects.poison_icon.texture.resource_path.ends_with("/poison_topdown_2.png"), "Poison uses the top-down icon")
	check(effects.burn_icon.texture.resource_path.ends_with("/burn_topdown_2.png"), "Burn uses the top-down icon")
	check(effects.burn_icon.is_visible_in_tree() and effects.burn_count.is_visible_in_tree()
		and effects.burn_count.text == burn_stacks, "Burn icon shows its stack count")
	check(screen.get_global_rect().encloses(effects.burn_icon.get_global_rect())
		and screen.get_global_rect().encloses(effects.poison_icon.get_global_rect()), "Both status icons fit on screen")

func check_golden_volley(screen: CombatScreen) -> void:
	screen.spin_seconds = 0
	screen.launch(DuelCatalog.ENEMIES[0], 40, 7)
	check(screen.enemy_status_particles.size() == 1, "Solo relaunch discards group status emitters")
	check_enemy_particles(screen, 0, false, false, "Relaunch clears the reused enemy sprite's effects")
	var duel := screen.duel
	duel.enemy_hp = 999
	for index in 3:
		screen.debug.set_slot(duel.ammo, index, preload("uid://cp2yt4niei8so"))  # res://data/bullets/attack.tres
		duel.ammo.chambers[index].jammed = false
		duel.ammo.chambers[index].modifier = Chamber.Modifier.GOLDEN if index == 1 else Chamber.Modifier.NORMAL
	duel.selected = 0
	duel.phase(Duel.State.SPINNING)
	duel.begin_shot_sequence()
	var tiles := screen.volley_hud.tiles()
	var frame: Panel = tiles[1].get_node("GoldenFrame")
	check(frame.visible and not tiles[0].get_node("GoldenFrame").visible, "Only the upcoming golden chamber has a gold frame")
	duel.fire_next_shot()
	duel.fire_next_shot()
	check(frame.visible and frame.get_index() > tiles[1].get_node("Flash").get_index(), "Golden shot stays framed above the combo flash")
	duel.fire_next_shot()
	check(frame.visible and not tiles[2].get_node("GoldenFrame").visible, "Gold frame stays with the fired shot when the volley advances")

func check_editor_timelines(screen: CombatScreen) -> void:
	var editor := screen.hand_animation
	check(screen.get_children().filter(func(child: Node) -> bool: return child is AnimationPlayer) == [editor], "Combat has one scene-level AnimationPlayer in the editor")
	var track_root := editor.get_node(editor.root_node)
	for library in [&"tricks", &"feedback", &"weapon", &"atmosphere", &"lighting"]:
		var paths_valid := true
		for clip in editor.get_animation_library(library).get_animation_list():
			var animation := editor.get_animation("%s/%s" % [library, clip])
			for track in animation.get_track_count():
				var path := animation.track_get_path(track)
				paths_valid = paths_valid and track_root.has_node(NodePath(path.get_concatenated_names()))
		check(paths_valid, "%s editor tracks resolve" % library)
	var tricks := editor
	for clip in [&"switcheroo", &"quick_load", &"speed_loader", &"chamber_reroll"]:
		var full_name := StringName("tricks/" + String(clip))
		tricks.assigned_animation = full_name
		tricks.seek(tricks.get_animation(full_name).length * 0.5, true)
		var preview := screen.trick_feedback.get_node("%s/Slot1/Outgoing/Preview" % clip) as Sprite2D
		check(preview.is_visible_in_tree() and preview.texture != null, "%s shows sample rounds when scrubbed before combat input" % clip)
	tricks.assigned_animation = &"tricks/RESET"
	tricks.seek(0, true)
