extends SceneTree

const QUICK := preload("uid://c8f0xa0an3xxw")  # res://data/tricks/quick_load.tres

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var reserve := preload("uid://ckx11l15fv85a").instantiate() as Reserve  # res://prefabs/reserve_prefab.tscn
	reserve.bullet = preload("res://data/bullets/guard.tres")
	root.add_child(reserve)
	check(reserve.texture_normal == BulletPresentation.CATEGORY_ART[BulletDefinition.Category.GUARD], "Preassigned reserve uses side-view Guard art")
	for definition in DuelCatalog.BULLETS:
		reserve.bullet = definition
		check(reserve.icon != null and reserve.texture_normal == BulletPresentation.side_art(definition), "Side-view art for %s" % definition.title)
		check(reserve.get_node("%BulletName").text == definition.title.trim_suffix(" Round") and BulletPresentation.category(definition) in reserve.get_node("%Summary").text, "Compact card labels")
		check(definition.title in reserve.tooltip_text and definition.description in reserve.tooltip_text, "Tooltip describes %s" % definition.title)
		check((not reserve.has_node("%RarityFrame") or not reserve.get_node("%RarityFrame").visible), "Combat reserve does not show the rarity frame")
	var second := preload("uid://ckx11l15fv85a").instantiate() as Reserve  # res://prefabs/reserve_prefab.tscn
	root.add_child(second)
	check(reserve.material != second.material, "Reserve hover materials are independent")
	reserve.mouse_entered.emit()
	check((reserve.material as ShaderMaterial).get_shader_parameter("hovered") and not (second.material as ShaderMaterial).get_shader_parameter("hovered"), "Only hovered reserve receives the outline")
	var outline_color: Color = (reserve.material as ShaderMaterial).get_shader_parameter("outline_color")
	check(outline_color.is_equal_approx(Color("#d9ae5f")), "Reserve hover outline uses the requested color")
	reserve.mouse_exited.emit()
	check(not (reserve.material as ShaderMaterial).get_shader_parameter("hovered"), "Reserve outline clears after hover")
	second.free()
	var edited := DuelCatalog.BULLETS[0].duplicate() as BulletDefinition
	reserve.bullet = edited
	edited.category = BulletDefinition.Category.FOCUS
	edited.description = "Updated reserve description"
	edited.emit_changed()
	check(reserve.icon == Reserve.CATEGORY_ART[BulletDefinition.Category.FOCUS] and edited.description in reserve.tooltip_text, "Resource changes refresh the prefab")
	reserve.bullet = null
	edited.emit_changed()
	check(reserve.texture_normal == null and reserve.icon == null and reserve.tooltip_text == "Empty reserve", "Clearing a slot removes stale art and tooltip")
	reserve.free()

	var screen := preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	root.add_child(screen)
	screen.turn_banner_seconds = 0.0
	screen.spin_seconds = 0.0
	screen.launch(DuelCatalog.ENEMIES[0], 20, 123)
	var d := screen.duel
	d.assign_tricks([QUICK])
	await process_frame
	await process_frame
	check(screen.hand.size() == Ammunition.HAND_SIZE, "Combat has one prefab for each reserve slot")
	for index in screen.hand.size():
		var slot := screen.hand[index]
		check(slot is Reserve and slot.slot_index == index and slot.duel == d, "Each reserve prefab is bound to its combat slot")
		check(slot.bullet == d.ammo.hand[index].definition and slot.disabled, "Preparation displays reserves without enabling invalid targets")
		check(slot.pressed.get_connections().size() == 1, "Reserve click has one handler")
		check(screen.get_global_rect().encloses(slot.get_global_rect()), "Reserve slot stays within the combat screen")
		check(slot.target_frame.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Highlight cannot block icon input")
	check(not screen.hand[0].get_global_rect().intersects(screen.hand[1].get_global_rect()), "Reserve icons do not overlap")

	var incoming := d.ammo.hand[1]
	var outgoing := d.ammo.chambers[0].bullet
	var starting_tp := d.tp
	screen.tricks[0].pressed.emit()
	check(not screen.hand[1].disabled and screen.hand[1].target_frame.visible, "Quick Load highlights usable reserves")
	screen.hand[1].pressed.emit()
	check(d.first_target == 1 and screen.hand[1].selected and screen.hand[1].target_frame.visible, "Reserve click selects the correct slot")
	screen.chambers[0].pressed.emit()
	check(d.ammo.chambers[0].bullet == incoming and d.ammo.hand[1] == outgoing and d.tp == starting_tp - QUICK.cost, "Quick Load swaps once and charges TP once")
	check(screen.hand[1].bullet == outgoing.definition and not screen.hand[1].selected and not screen.hand[1].target_frame.visible, "Swapping refreshes reserve art and clears selection")

	d.ammo.chambers[2].bullet = null
	d.tp = 3
	d.changed.emit()
	screen.tricks[0].pressed.emit()
	screen.hand[0].pressed.emit()
	screen.chambers[2].pressed.emit()
	check(d.ammo.hand[0] == null and screen.hand[0].bullet == null and screen.hand[0].icon == null, "Quick Load into an empty chamber clears its reserve slot")
	screen.tricks[0].pressed.emit()
	check(screen.hand[0].disabled and not screen.hand[0].target_frame.visible and not screen.hand[1].disabled, "Empty reserves cannot be selected")
	screen.hand[0].pressed.emit()
	check(d.first_target == -1, "Disabled empty reserve ignores clicks")
	screen.hand[1].refresh(true)
	screen.hand[1].pressed.emit()
	check(d.first_target == -1 and screen.hand[1].disabled, "Reload lock prevents reserve clicks")
	screen.refresh()
	screen.hand[1].pressed.emit()
	d.cancel_target()
	check(not screen.hand[1].selected and not screen.hand[1].target_frame.visible, "Cancelling clears reserve selection")

	d.ammo.refill_hand()
	d.changed.emit()
	check(screen.hand[0].bullet == d.ammo.hand[0].definition and screen.hand[0].icon != null, "Refilling updates the empty reserve")
	d.ammo.hand[2] = RoundInstance.new(DuelCatalog.BULLETS[7])
	d.changed.emit()
	check(screen.hand[2].icon == Reserve.CATEGORY_ART[BulletDefinition.Category.WILD], "Changed reserve data updates its category art")
	screen.restart()
	for index in screen.hand.size():
		check(screen.hand[index].bullet == d.ammo.hand[index].definition and not screen.hand[index].selected, "Restart resets reserve display and selection")
		check(screen.hand[index].pressed.get_connections().size() == 1, "Restart does not duplicate reserve click handlers")
	screen.free()
	await process_frame
	print("Reserve prefab failures: ", failures)
	quit(1 if failures else 0)
