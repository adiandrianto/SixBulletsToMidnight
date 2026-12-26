extends Node
## Pass -- --capture-bosses with a graphical renderer for in-game previews.
const COMBAT := preload("res://ui/combat_screen.tscn")
const REGULAR := preload("res://ui/combat/regular_enemy_art.gd")
const FORMS := ["rook", "mercy", "jack", "ash", "crowe", "vane", "grave", "rites"]
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)


func _ready() -> void:
	run.call_deferred()


func run() -> void:
	var capture := "--capture-bosses" in OS.get_cmdline_user_args()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(480, 270)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var gallery := Image.create_empty(960, 1080, false, Image.FORMAT_RGB8)
	var poses := Image.create_empty(1440, 2160, false, Image.FORMAT_RGB8)
	var form := 0
	for number in range(1, 7):
		var chapter: ChapterData = load("res://campaign/chapters/chapter_0%d.tres" % number)
		var data := RunData.new()
		data.chapter = chapter
		var screen := COMBAT.instantiate() as CombatScreen
		screen.turn_banner_seconds = 0.0
		var bg := screen.get_node("Background") as TextureRect
		bg.texture = chapter.boss_background
		bg.material = chapter.boss_sky
		var contract := chapter.gang_leader
		screen.enemy_sprites.regular_poses = REGULAR.for_encounter(data, contract)
		screen.configure_group(contract.group(), 30, 30, DuelCatalog.starting_pouch(), 123)
		viewport.add_child(screen)
		await get_tree().process_frame
		await get_tree().process_frame
		var foe := screen.duel.enemies[0]
		var art := screen.enemy_art
		check(art.has_node("ContactShadow") and not screen.get_node("Enemy2").visible, "Boss shadow")
		if number == 4:
			check(screen.enemy_arts[1].texture != screen.enemy_arts[2].texture, "Distinct deputies")
		while form < FORMS.size():
			var id: String = FORMS[form]
			check(art.texture == foe.definition.pose_idle, id + " opens in idle")
			for column in 3:
				var pose: StringName = [&"idle", &"hurt", &"attack"][column]
				var texture := screen.enemy_pose(0, pose)
				check(texture.resource_path == "res://assets/enemies/bosses/%s_%s.png" % [id, pose], id + " " + pose)
				check(texture.get_size() == Vector2(200, 158), id + " frame size")
				art.texture = texture
				var centre := art.get_global_transform() * (art.size * 0.5)
				check(screen.enemy_sprites.enemy_at(centre) == 0, id + " torso is targetable")
				if capture:
					await RenderingServer.frame_post_draw
					var image := viewport.get_texture().get_image()
					image.convert(Image.FORMAT_RGB8)
					poses.blit_rect(image, image.get_used_rect(), Vector2i(column * 480, form * 270))
					if column == 0:
						gallery.blit_rect(image, image.get_used_rect(), Vector2i(form % 2 * 480, form / 2 * 270))
			screen.enemy_sprites.reset(0)
			check(art.texture == foe.definition.pose_idle, id + " returns to idle")
			screen.hit_feedback.queue(false, 1, 0)
			check(art.texture == foe.definition.pose_hurt, id + " reacts to damage")
			await get_tree().create_timer(0.30, true, false, true).timeout
			check(art.texture == foe.definition.pose_hurt, id + " holds hurt after impact")
			await screen.hit_feedback.wait()
			screen.hit_feedback.queue(true, 0, 0, true)
			check(art.texture == foe.definition.pose_attack, id + " attacks")
			await get_tree().create_timer(0.40, true, false, true).timeout
			check(art.texture == foe.definition.pose_attack, id + " holds attack after impact")
			await screen.hit_feedback.wait()
			await get_tree().process_frame
			check(art.texture == foe.definition.pose_idle, id + " resets after attack")
			form += 1
			if not foe.definition.next_phase:
				break
			if capture:
				for damage_number in screen.hit_feedback.damage_numbers:
					damage_number.hide()
			var next := foe.definition.next_phase
			screen.spin_seconds = 0.0 # Keep damage numbers out of the next preview.
			screen.duel.hurt_enemy(foe, foe.hp, true)
			check(foe.definition == next and art.texture == next.pose_idle, id + " transforms on lethal damage")
			screen.duel.changed.emit()
			await get_tree().process_frame
		if number == 6:
			var group := contract.group()
			for lieutenant in chapter.lieutenant_pool:
				if group.size() < 3:
					group.append(lieutenant.enemy)
			screen.launch_group(group, 30, 123)
			foe = screen.duel.enemies[0]
			for phase in 2:
				screen.duel.hurt_enemy(foe, foe.hp, true)
			screen.duel.changed.emit()
			await get_tree().process_frame
			for i in group.size():
				var figure := screen.enemy_arts[i]
				var point := figure.get_global_transform() * (figure.size * 0.5)
				check(screen.enemy_sprites.enemy_at(point) == i, "Bat form leaves each enemy targetable")
			if capture:
				await RenderingServer.frame_post_draw
				viewport.get_texture().get_image().save_png("res://tools/enemy_review/bat_group.png")
		screen.free()
	check(form == FORMS.size(), "All eight boss forms")
	if capture:
		check(gallery.save_png("res://tools/enemy_review/bosses.png") == OK, "Save gallery")
		check(poses.save_png("res://tools/enemy_review/boss_combat.png") == OK, "Save poses")
	print("Boss art: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
