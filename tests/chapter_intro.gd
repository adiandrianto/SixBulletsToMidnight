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
	await check_campaign()
	print("Chapter intro: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))

func check_data() -> void:
	var chapters: Array[ChapterData] = []
	for n in range(1, 7):
		chapters.append(load("res://campaign/chapters/chapter_0%d.tres" % n))
	for n in chapters.size():
		var intro := chapters[n].intro
		check(intro != null, "Chapter %d has an intro" % (n + 1))
		if not intro:
			continue
		var beats := intro.beats()
		check(intro.chapter_number == n + 1 and not intro.hour.is_empty() and intro.illustration != null, "Chapter %d intro has its number, hour and art" % (n + 1))
		check(beats.size() >= 6, "Chapter %d intro has a scene (%d beats)" % [n + 1, beats.size()])
		check(not ("Clara" in intro.lines or "Lucien" in intro.lines), "Chapter %d uses Lucille and Tobias Vane" % (n + 1))
		if intro.layout == ChapterIntro.Layout.MONOLOGUE:
			check(beats.all(func(b: Dictionary) -> bool: return b.who == "" and not b.direction), "Chapter %d monologue is all narration" % (n + 1))
		else:
			check(beats.any(func(b: Dictionary) -> bool: return b.who == "GAMBLER"), "Chapter %d dialogue has the Gambler speaking" % (n + 1))
	check(chapters[5].intro.hour == "Midnight" and chapters[5].intro.clock_hour == 12 and "Tobias Vane" in chapters[5].intro.lines, "The finale is at midnight with Tobias Vane")
	check(chapters[1].town_name == "Mercy Springs" and chapters[0].town_name == "Dustwater", "Chapters carry their story towns")
	var first := chapters[0].intro.beats()
	check(first[0].direction and first[1].who == "GUNSMITH" and first[1].text == "That's Lucille's.", "Stage directions and speakers parse")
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
	var line := screen._current_line()
	check(screen.index == 0 and line.visible_ratio < 1.0, "The first line types out")
	check(screen.get_node("%Band").visible and not screen.get_node("%Monologue").visible, "Dialogue layout uses the letterbox strip")
	screen.advance()
	check(screen.index == 0 and line.visible_ratio == 1.0, "A click finishes the line first")
	screen.advance()
	check(screen.index == 1 and screen.get_node("%Speaker").text == "GUNSMITH" and screen.get_node("%Previous").visible, "The next click shows the next beat, with the previous one above")
	check(screen.get_node("%Dots").get_child_count() == screen.beats.size(), "One progress dot per beat")
	screen.skip_to_end()
	check(screen.is_last() and screen.continue_button.text == "Start the hunt" and not screen.skip_button.visible, "Skip jumps to the last beat")
	screen.advance()
	check(done[0], "The last button finishes the scene")
	screen.queue_free()
	var mono := (load("res://campaign/story/chapter_intro_screen.tscn") as PackedScene).instantiate() as ChapterIntroScreen
	mono.intro = load("res://campaign/story/chapter_02_intro.tres")
	add_child(mono)
	await get_tree().process_frame
	check(mono.get_node("%Monologue").visible and not mono.get_node("%Band").visible and mono.art.get_parent() == mono, "Monologue layout fills the screen")
	mono.queue_free()
	await get_tree().process_frame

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
	check(runs.new_campaign(true) == OK and runs.current is TownHub, "A seen intro does not play again")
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
