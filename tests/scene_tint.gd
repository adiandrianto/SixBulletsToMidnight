extends Node
## Chapter colour moods stay subtle, reach the scene and never the HUD, and town
## numbers come from the readable digit font.
## godot --headless --path . res://tests/scene_tint.tscn

var checks := 0
var failures := 0
var fixture := CampaignFixture.new()

func _ready() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + what)

func run() -> void:
	var game := fixture.game()
	add_child(game)
	await get_tree().process_frame
	var runs: RunManager = game.get_node("RunManager")
	runs.new_campaign(true)
	runs.campaign.data.profile.completed_onboarding_milestones.append(CampaignTutorial.SKIPPED)
	var moods := {}
	for chapter: ChapterData in runs.campaign.chapters:
		moods[chapter.scene_tint] = true
		check(chapter.scene_tint.a > 0.0 and chapter.scene_tint.a <= 0.6, "%s has a subtle mood" % chapter.town_name)
		if chapter.id not in runs.campaign.data.profile.unlocked_chapter_ids:
			runs.campaign.data.profile.unlocked_chapter_ids.append(chapter.id)
	check(moods.size() == 6, "Every chapter has its own mood")
	for showdown in [false, true]:
		runs.start_run(&"chapter_06")
		if showdown:
			for elite in runs.data.lieutenants:
				runs.data.defeated_lieutenant_ids.append(elite.id)
			runs.show_town()
		(runs.current as TownHub).contract_selected.emit(runs.data.chapter.gang_leader if showdown else runs.offered[0])
		await get_tree().process_frame
		var screen := runs.current as CombatScreen
		var tint := runs.data.chapter.scene_tint
		for item: ShaderMaterial in [screen.get_node("Background").material, screen.get_node("CombatFog").material, screen.enemy_sprites.materials[0]]:
			check(item != null and item.get_shader_parameter(&"scene_tint") == tint, "The %s takes the mood" % ("chapel" if showdown else "street"))
		check(screen.get_node("%Fire").material == null and screen.get_node("RevolverPanel/Visual").material != screen.get_node("Background").material, "The HUD keeps its own colours")
	var text_server := TextServerManager.get_primary_interface()
	var font: Font = preload("res://ui/styles/frontier_theme.tres").get_font(&"font", &"FigureLabel")
	for character in "0123456789$A":
		var line := text_server.create_shaped_text()
		text_server.shaped_text_add_string(line, character, font.get_rids(), 12)
		var used: String = text_server.font_get_name(text_server.shaped_text_get_glyphs(line)[0].font_rid)
		check((used == "Six Bullets Numerals") == (character != "A"), "'%s' is drawn with %s" % [character, used])
		text_server.free_rid(line)
	game.queue_free()
	await get_tree().process_frame
	fixture.clean()
	print("Scene tint: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
