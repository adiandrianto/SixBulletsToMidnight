extends Node
## Run with -- --capture-enemies on a graphical renderer for chapter previews.
const Art := preload("res://ui/combat/regular_enemy_art.gd")
const COMBAT := preload("res://ui/combat_screen.tscn")
var failures := 0
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)


func _ready() -> void:
	run.call_deferred()


func check_resume() -> void:
	var fixture := CampaignFixture.new()
	var game := fixture.hunt()
	add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	var contract := runs.offered[0]
	var snapshot := runs.run_snapshot({}, contract.id)
	var chapter := runs.data.chapter
	(runs.current as TownHub).contract_selected.emit(contract)
	var before := (runs.current as CombatScreen).enemy_art.texture.resource_path
	check(before.begins_with("res://assets/enemies/regular/"), "Campaign uses the pool")
	runs.restore_run(snapshot, chapter)
	check(runs.current is CombatScreen and (runs.current as CombatScreen).enemy_art.texture.resource_path == before, "Restore encounter appearance")
	game.free()
	fixture.clean()


func run() -> void:
	check_resume()
	await get_tree().process_frame
	var capture := "--capture-enemies" in OS.get_cmdline_user_args()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(480, 270)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var sheet := Image.create_empty(960, 810, false, Image.FORMAT_RGB8)
	var solos := Image.create_empty(1440, 1620, false, Image.FORMAT_RGB8)
	for style in Art.STYLES:
		for texture: Texture2D in Art.textures(style).values():
			check(texture != null and texture.get_size() == Vector2(124, 158), style + " pose size")
	for n in 6:
		var chapter: ChapterData = load("res://campaign/chapters/chapter_0%d.tres" % (n + 1))
		var data := RunData.new()
		data.chapter = chapter
		data.run_seed = 1729
		var lineup := Art.lineup(chapter, data.run_seed)
		check(lineup.size() >= chapter.contract_pool.size(), "Roster capacity " + chapter.id)
		check(lineup == Art.lineup(chapter, int(str(data.run_seed))), "Restored seed " + chapter.id)
		check(lineup != Art.lineup(chapter, data.run_seed + 1), "New run " + chapter.id)
		var seen := {}
		for contract: BountyData in chapter.contract_pool + chapter.lieutenant_pool + [chapter.gang_leader]:
			var poses := Art.for_encounter(data, contract)
			var group := contract.group()
			for i in group.size():
				check(poses.has(i) == (group[i].tier == EnemyDefinition.Tier.NORMAL), "Tier " + contract.id)
				if poses.has(i):
					var path: String = poses[i].idle.resource_path
					check(not seen.has(path), "Repeated appearance " + path)
					seen[path] = true
					for pose in Art.POSES:
						check(poses[i][pose].resource_path == path.replace("_idle.png", "_%s.png" % pose), "Pose " + path)
		print(chapter.id, " unique sprites ", seen.size())
		for mode in (4 if capture else 1):
			var screen := COMBAT.instantiate() as CombatScreen
			screen.turn_banner_seconds = 0.0
			var bg := screen.get_node("Background") as TextureRect
			bg.texture = chapter.regular_background
			bg.material = chapter.regular_sky
			var enemies: Array[EnemyDefinition] = []
			for i in (3 if mode == 0 else 1):
				var slot := i if mode == 0 else mode - 1
				var contract := chapter.contract_pool[slot]
				enemies.append(contract.enemy)
				screen.enemy_sprites.regular_poses[i] = Art.textures(Art.STYLES[slot]) if capture else Art.for_encounter(data, contract)[0]
			screen.configure_group(enemies, 30, 30, DuelCatalog.starting_pouch(), 123)
			viewport.add_child(screen)
			await get_tree().process_frame
			await get_tree().process_frame
			for i in enemies.size():
				var art := screen.enemy_arts[i]
				check(art.has_node("ContactShadow"), "Shadow")
				for pose in Art.POSES:
					art.texture = screen.enemy_pose(i, pose)
					check(art.texture == screen.enemy_sprites.regular_poses[i][pose], "Active " + pose)
					var point := art.get_global_transform() * (art.size * 0.5)
					check(screen.enemy_sprites.enemy_at(point) == i, "Target " + str(i))
				art.texture = screen.enemy_pose(i, Art.POSES[(i + n) % 3] if mode == 0 else &"idle")
			if capture:
				await RenderingServer.frame_post_draw
				var image := viewport.get_texture().get_image()
				image.convert(Image.FORMAT_RGB8)
				if mode == 0:
					sheet.blit_rect(image, image.get_used_rect(), Vector2i(n % 2 * 480, n / 2 * 270))
				else:
					solos.blit_rect(image, image.get_used_rect(), Vector2i((mode - 1) * 480, n * 270))
			screen.free()
	if capture:
		check(sheet.save_png("res://tools/enemy_review/chapters.png") == OK, "Group capture")
		check(solos.save_png("res://tools/enemy_review/solo.png") == OK, "Solo capture")
	print("Regular art: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
