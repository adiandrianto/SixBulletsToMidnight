extends SceneTree

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var prefab := preload("uid://bus88myma3o02").instantiate() as TextureButton  # res://prefabs/bullet_prefab.tscn
	check(prefab != null, "Bullet prefab provides chamber click handling")
	var bullet := prefab.get_node("BulletArt") as Bullet
	bullet.def = DuelCatalog.BULLETS[2]
	root.add_child(prefab)
	check(bullet.texture == preload("uid://ialv541gdce"), "Definition assigned before ready selects Guard art")  # res://ui/bullets_topdown/guard_topdown.png
	check(bullet.amount_label.text == "4", "Guard amount comes from the definition")
	for definition in DuelCatalog.BULLETS:
		bullet.def = definition
		check(bullet.get_node("%CategoryMark").text == BulletPresentation.category(definition).left(1), "Chamber category indicator")
		check(bullet.texture != null, "Missing art for %s" % definition.title)
		check(definition.description in bullet.tooltip_text, "Missing bullet description")
	bullet.def = DuelCatalog.BULLETS[9]
	check(bullet.texture == preload("uid://d3s7k4uhk76r7"), "Special has its own art")  # res://ui/bullets_topdown/special_topdown.png
	check(not bullet.amount_label.visible and bullet.amount_label.text.is_empty(), "Special clears the previous amount")
	bullet.def = DuelCatalog.BULLETS[7]
	check(not bullet.amount_label.visible, "Wild preserves its art without an amount overlay")
	bullet.def = null
	check(bullet.texture == null and not bullet.amount_label.visible, "Empty bullets clear art and amount")
	var misfire := BulletDefinition.new()
	misfire.category = BulletDefinition.Category.MISFIRE
	bullet.def = misfire
	check(bullet.texture == null and not bullet.amount_label.visible, "Misfires have no loaded bullet art")
	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	root.add_child(screen)
	for chamber in screen.chambers:
		check(chamber.get_node("BulletArt") is Bullet, "Combat chamber uses the shared prefab")
	screen.duel.ammo.chambers[0].bullet = RoundInstance.new(DuelCatalog.BULLETS[9])
	screen.refresh()
	var art := screen.chambers[0].get_node("BulletArt") as Bullet
	check(art.def == DuelCatalog.BULLETS[9] and art.texture != null, "Combat refresh assigns Special definition")
	screen.duel.ammo.chambers[0].bullet = null
	screen.refresh()
	check(art.texture == null and not art.amount_label.visible, "Ejection clears the prefab")
	screen.duel.ammo.chambers[0].bullet = RoundInstance.new(DuelCatalog.BULLETS[0])
	screen.refresh()
	screen.show_automatic_reload([0])
	check(is_zero_approx(art.modulate.a), "Reload initially hides both art and its amount label")
	await screen.reload_tween.finished
	check(is_equal_approx(art.modulate.a, 1.0) and art.amount_label.text == "3", "Reload restores the whole bullet prefab")
	prefab.free()
	screen.free()
	# Let the audio server release the reload playback before exiting.
	await create_timer(0.1).timeout
	print("Bullet prefab: %d failures" % failures)
	quit(1 if failures else 0)
