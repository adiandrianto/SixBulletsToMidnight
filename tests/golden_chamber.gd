extends SceneTree
## Golden chamber presentation: the doubled amount and ×2 badge on the golden
## chamber only, the glow only while it holds a round, gold kept by the noir
## grade, and the golden shot feedback firing once per golden shot.

var failures := 0
var checks := 0
var screen: CombatScreen
var duel: Duel

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func amount_of(index: int) -> Label:
	return screen.chambers[index].get_node("BulletArt/AmountLabel")

func run() -> void:
	root.size = Vector2i(480, 270)
	screen = preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	screen.spin_seconds = 0.0
	root.add_child(screen)
	duel = screen.duel
	await process_frame
	screen.launch(DuelCatalog.ENEMIES[0], 40, 7)
	await process_frame
	var golden := -1
	for chamber in duel.ammo.chambers:
		if chamber.modifier == Chamber.Modifier.GOLDEN:
			golden = chamber.index
	check(golden >= 0, "The revolver has a golden chamber")
	if golden < 0:
		finish()
		return
	# Put a Standard Round there so the doubled amount is predictable.
	var standard: BulletDefinition = DuelCatalog.starting_pouch().filter(func(b: BulletDefinition) -> bool: return b.category == BulletDefinition.Category.ATTACK).front()
	duel.ammo.chambers[golden].bullet = RoundInstance.new(standard)
	screen.refresh()
	var times := duel.golden_multiplier
	var node := screen.chambers[golden]
	check(amount_of(golden).text == str(roundi(standard.amount * times)), "Golden chamber shows the doubled amount (%s)" % amount_of(golden).text)
	check(amount_of(golden).label_settings.font_size > (amount_of((golden + 1) % 6).label_settings.font_size), "Golden amount is a size up from the others")
	check(node.get_node("GoldenFrame").visible and node.get_node("GoldenFrame/GoldenBadge").text == GoldenShotFeedback.times(times), "Golden frame and ×%s badge show" % String.num(times))
	check(node.get_node("GoldenGlow").visible, "Glow shows while the golden chamber holds a round")
	for chamber in duel.ammo.chambers:
		if chamber.index != golden:
			var other := screen.chambers[chamber.index]
			check(not other.get_node("GoldenFrame").visible and not other.get_node("GoldenGlow").visible, "Only the golden chamber is gold (%d)" % chamber.index)
			if chamber.bullet:
				check(amount_of(chamber.index).text == str(chamber.bullet.definition.amount) or not amount_of(chamber.index).visible, "Other chambers show their plain amount (%d)" % chamber.index)
	check(GoldenShotFeedback.times(2.0) == "×2" and GoldenShotFeedback.times(1.5) == "×1.5", "Badge text drops a trailing .0")
	duel.ammo.chambers[golden].bullet = null
	screen.refresh()
	check(not node.get_node("GoldenGlow").visible and node.get_node("GoldenFrame").visible, "An empty golden chamber keeps its frame but drops the glow")

	# A golden shot is presented once; a plain shot is not.
	duel.ammo.chambers[golden].bullet = RoundInstance.new(standard)
	screen.refresh()
	var shown := screen.golden_feedback.shown
	duel.practice_next_chamber = golden
	screen.fire.pressed.emit()
	for i in 60:
		await process_frame
	var fired_golden := duel.combos.recent.filter(func(s: ShotRecord) -> bool: return s.golden and not s.misfire).size()
	check(fired_golden >= 1 and screen.golden_feedback.shown == shown + fired_golden, "Golden feedback counts each golden shot (%d/%d)" % [screen.golden_feedback.shown - shown, fired_golden])

	# The noir grade keeps gold saturated.
	var grade := load("res://ui/post/noir_post.gdshader") as Shader
	check("gold_keep" in grade.code and "goldness" in grade.code, "Noir grade has a gold exemption")
	finish()

func finish() -> void:
	print("Golden chamber: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
