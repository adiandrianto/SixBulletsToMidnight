extends Node
## Chapter intro scenes: every chapter has one; scripts parse into beats; the
## screen types lines out, finishes a line on click, advances, skips and
## finishes; the Campaign plays it once per chapter before the town, and the
## tutorial still follows it in Chapter 1.

var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func _ready() -> void:
	exercise.call_deferred()

func exercise() -> void:
	check_data()
	await check_screen()
	await check_reveals()
	await check_campaign()
	print("Chapter intro: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))

func check_data() -> void:
	var chapters: Array[ChapterData] = []
	for n in range(1, 7):
		chapters.append(load("res://campaign/chapters/chapter_0%d.tres" % n))
	for n in chapters.size():
		var chapter := chapters[n]
		check(chapter.regular_background != chapter.boss_background, "Chapter %d has distinct encounter scenery" % (n + 1))
		for field in [chapter.regular_background, chapter.boss_background]:
			check(field != null and field.get_size() == Vector2(484, 274), "Chapter %d preserves the combat canvas" % (n + 1))
		var intro := chapters[n].intro
		check(intro != null, "Chapter %d has an intro" % (n + 1))
		if not intro:
			continue
		var beats := intro.beats()
		check(intro.chapter_number == n + 1 and not intro.hour.is_empty() and intro.illustration != null, "Chapter %d intro has its number, hour and art" % (n + 1))
		check(intro.clock_hour == n + 6, "Each chapter advances the hour")
		check(beats.size() >= 6, "Chapter %d intro has a scene (%d beats)" % [n + 1, beats.size()])
		check(not ("Clara" in intro.lines or "Lucien" in intro.lines), "Chapter %d uses Lucille and Tobias Vane" % (n + 1))
		if intro.layout == ChapterIntro.Layout.MONOLOGUE:
			check(beats.all(func(b: Dictionary) -> bool: return b.who == "" and not b.direction), "Chapter %d monologue is all narration" % (n + 1))
		else:
			check(beats.any(func(b: Dictionary) -> bool: return b.who == "GAMBLER"), "Chapter %d dialogue has the Gambler speaking" % (n + 1))
	check(chapters[5].intro.hour == "Eleven O'Clock" and chapters[5].intro.clock_hour == 11 and "Tobias Vane" in chapters[5].intro.lines, "The finale is at eleven with Tobias Vane")
	check(chapters[1].town_name == "Mercy Springs" and chapters[0].town_name == "Dustwater", "Chapters carry their story towns")
	var first := chapters[0].intro.beats()
	check(first[0].direction and first[1].who == "GUNSMITH" and first[1].text == "Lucille's?", "Stage directions and speakers parse")
	var odd := ChapterIntro.new()
	odd.lines = "Two hours left: then midnight.\n\n> A door creaks.\nVANE: Hello."
	var parsed := odd.beats()
	check(parsed.size() == 3 and parsed[0].who == "" and parsed[1].direction and parsed[2].who == "VANE", "Narration with a colon is not read as a speaker; blank lines are skipped")

func check_screen() -> void:
	var screen := (load("res://campaign/story/chapter_intro_screen.tscn") as PackedScene).instantiate() as ChapterIntroScreen
	screen.intro = load("res://campaign/story/chapter_01_intro.tres")
	screen.type_speed = 20.0
	add_child(screen)
	await get_tree().process_frame
	var done := [false]
	screen.finished.connect(func() -> void: done[0] = true)
	check(screen.opening and not screen.dialogue.visible, "Clock precedes captions")
	screen._opening.custom_step(2.0)
	var line := screen._current_line()
	check(screen.index == 0 and line.visible_ratio < 1.0, "The first line types out")
	check(screen.get_node("%Band").visible and not screen.get_node("%Monologue").visible, "Dialogue layout uses the letterbox strip")
	screen.advance()
	check(screen.index == 0 and line.visible_ratio == 1.0, "A click finishes the line first")
	screen.advance()
	check(screen.index == 1 and screen.get_node("%Speaker").text == "GUNSMITH" and screen._current_line().visible, "The next click shows the gunsmith's line")
	check(screen.get_node("%Dots").get_child_count() == screen.beats.size(), "One progress dot per beat")
	screen.skip_to_end()
	check(screen.is_last() and screen.continue_button.text == "Start the Hunt" and not screen.skip_button.visible, "Skip jumps to the last beat")
	screen.advance()
	check(done[0], "The last button finishes the scene")
	screen.queue_free()
	var mono := (load("res://campaign/story/chapter_intro_screen.tscn") as PackedScene).instantiate() as ChapterIntroScreen
	mono.intro = load("res://campaign/story/chapter_02_intro.tres")
	add_child(mono)
	await get_tree().process_frame
	mono.advance()
	check(mono.monologue.visible and mono.band.size.y == 270 and mono.shade.visible, "Monologue layout fills the screen")
	mono.queue_free()
	await get_tree().process_frame

func check_reveals() -> void:
	var screen := preload("res://campaign/story/chapter_intro_screen.tscn").instantiate() as ChapterIntroScreen
	screen.type_speed = 0
	add_child(screen)
	for chapter in range(1, 7):
		var story: ChapterIntro = load("res://campaign/story/chapter_0%d_intro.tres" % chapter)
		screen.show_intro(story)
		screen.advance()
		check(screen.index == 0 and screen.clock.display_hour == story.clock_hour and screen._current_line().visible_ratio == 1, "Click completes opening on first line")
		var art := screen.tableau
		check(screen.art.visible and screen.art.texture == story.illustration, "Chapter %d shows its art under the animation" % chapter)
		check(screen.art.position == art.position and screen.art.texture.get_size() == screen.band.size, "Chapter %d aligns art and overlays" % chapter)
		check(art.ambient.is_playing() and art.reveal == 0, "Chapter %d starts with ambient motion only" % chapter)
		var cue: int = [6, 3, 6, 3, 3, 7][chapter - 1]
		for i in cue:
			check(not art.reveal_player.is_playing(), "No early reveal")
			screen.advance()
		art.reveal_player.advance(0.4)
		check(art.reveal > 0 and art.reveal < 1, "Chapter %d animates its story cue" % chapter)
		screen.skip_to_end()
		check(art.reveal == 1 and not art.reveal_player.is_playing() and screen.is_last(), "Skipping completes the reveal")
		if chapter == 6:
			check(screen.band.size.y == 270 and screen.dialogue.visible and screen.continue_button.text == "Face the Undertaker", "Chapter 6 has full-screen dialogue")
	screen.free()

func check_campaign() -> void:
	var fixture := CampaignFixture.new()
	fixture.intros = true
	var game := fixture.game()
	add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	var profile := runs.campaign.data.profile
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	var intro := runs.current as ChapterIntroScreen
	check(intro != null and intro.intro == runs.data.chapter.intro, "A first Campaign opens on the Chapter 1 intro")
	if intro:
		intro.skip_to_end()
		intro.advance()
		await get_tree().process_frame
	check(runs.current is TownHub, "Finishing the intro goes to town")
	check(ChapterIntroScreen.has_seen(profile, runs.data.chapter), "The intro is saved as seen")
	runs.return_to_menu(runs.current)
	for chapter in runs.campaign.chapters:
		ChapterIntroScreen.mark_seen(profile, chapter)
	check(runs.new_campaign(true) == OK and runs.current is ChapterIntroScreen, "A new Campaign replays the Chapter 1 intro")
	check(not ChapterIntroScreen.has_seen(profile, runs.data.chapter), "A new Campaign resets intro history")
	check(runs.campaign.chapters.all(func(chapter: ChapterData) -> bool: return not ChapterIntroScreen.has_seen(profile, chapter)), "Every chapter intro can play in the new Campaign")
	check(CampaignTutorial.is_complete(profile), "Replaying story keeps tutorial completion")
	intro = runs.current as ChapterIntroScreen
	intro.skip_to_end()
	intro.advance()
	await get_tree().process_frame
	check(runs.return_to_menu(runs.current) == OK and runs.continue_campaign() == OK and runs.current is TownHub, "Continuing a Campaign keeps its town checkpoint")
	game.free()
	fixture.clean()

	# The tutorial still follows the intro in Chapter 1.
	fixture = CampaignFixture.new()
	fixture.intros = true
	fixture.tutorial = true
	game = fixture.game()
	add_child(game)
	runs = game.get_node("RunManager")
	(runs.current.get_node("%StartHunt") as Button).pressed.emit()
	intro = runs.current as ChapterIntroScreen
	check(intro != null and runs.data.tutorial, "The tutorial run opens on the intro")
	if intro:
		intro.skip_to_end()
		intro.advance()
		await get_tree().process_frame
	check(runs.current is TownHub and runs.tutorial_coach and runs.tutorial_coach.current and runs.tutorial_coach.current.id == &"town", "Then the tutorial's town note")
	game.free()
	fixture.clean()
