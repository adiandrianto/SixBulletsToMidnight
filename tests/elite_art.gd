extends Node
## Run with -- --capture-elites on a graphical renderer for native-size previews.
const COMBAT := preload("res://ui/combat_screen.tscn")
const POSES := [&"idle", &"hurt", &"attack"]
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
	var capture := "--capture-elites" in OS.get_cmdline_user_args()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(480, 270)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var seen := {}
	var frames: Array[Image] = []
	var crop_offsets: Array[int] = []
	for number in range(1, 7):
		var chapter: ChapterData = load("res://campaign/chapters/chapter_0%d.tres" % number)
		for contract in chapter.lieutenant_pool:
			var group := contract.group()
			var screen := COMBAT.instantiate() as CombatScreen
			screen.turn_banner_seconds = 0.0
			var background := screen.get_node("Background") as TextureRect
			background.texture = chapter.regular_background
			background.material = chapter.regular_sky
			screen.scene_tint = chapter.scene_tint
			screen.configure_group(group, 30, 30, DuelCatalog.starting_pouch(), 123)
			viewport.add_child(screen)
			await get_tree().process_frame
			check(not screen.get_node("Enemy2").visible, contract.id + " hides the fallback reflection")
			for i in group.size():
				var enemy := group[i]
				if enemy.tier != EnemyDefinition.Tier.ELITE:
					continue
				var id := enemy.resource_path.get_file().get_basename()
				seen[id] = true
				var art := screen.enemy_arts[i]
				check(art.texture == enemy.pose_idle and art.has_node("ContactShadow"), id + " idle and shadow")
				for pose in POSES:
					var texture := screen.enemy_pose(i, pose)
					check(texture.resource_path == "res://assets/enemies/elites/%s_%s.png" % [id, pose], id + " " + pose)
					check(texture.get_size() == Vector2(124, 158), id + " canvas")
					art.texture = texture
					var centre := art.get_global_transform() * (art.size * 0.5)
					check(screen.enemy_sprites.enemy_at(centre) == i, id + " targetable " + pose)
				screen.enemy_sprites.reset(i)
			if chapter.veteran_variant:
				var veteran := chapter.veteran_variant.build_enemy(contract)
				for pose in POSES:
					var field := "pose_" + String(pose)
					check(veteran.get(field) == contract.enemy.get(field), contract.id + " Veteran " + pose)
			if capture:
				# The twins stand lower than solo opponents, beneath two intent icons.
				crop_offsets.append(78 if group.size() > 1 else 40)
				for pose in POSES:
					for i in group.size():
						screen.enemy_arts[i].texture = screen.enemy_pose(i, pose)
					await RenderingServer.frame_post_draw
					var frame := viewport.get_texture().get_image()
					frame.convert(Image.FORMAT_RGB8)
					frames.append(frame)
			screen.free()
	check(seen.size() == 13, "Expected 13 distinct elites including the twin")
	if capture and not frames.is_empty():
		var gallery := Image.create_empty(1440, 270 * ceili(frames.size() / 9.0), false, Image.FORMAT_RGB8)
		var poses := Image.create_empty(636, 140 * crop_offsets.size(), false, Image.FORMAT_RGB8)
		for i in frames.size():
			var row := i / 3
			if i % 3 == 0:
				gallery.blit_rect(frames[i], Rect2i(0, 0, 480, 270), Vector2i(row % 3 * 480, row / 3 * 270))
			poses.blit_rect(frames[i], Rect2i(136, crop_offsets[row], 208, 136), Vector2i(i % 3 * 212 + 2, row * 140 + 2))
		check(gallery.save_png("res://tools/enemy_review/elites.png") == OK, "Save gallery")
		check(poses.save_png("res://tools/enemy_review/elite_combat.png") == OK, "Save combat poses")
	print("Elite art: %d enemies, %d checks, %d failures" % [seen.size(), checks, failures])
	get_tree().quit(int(failures > 0))
