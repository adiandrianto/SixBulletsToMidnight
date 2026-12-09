class_name DuelDebugPanel
extends RefCounted

func names(bullets: Array[RoundInstance]) -> String:
	var result := PackedStringArray()
	for bullet in bullets:
		result.append(round_name(bullet))
	return ", ".join(result) if result else "—"

func round_name(bullet: RoundInstance) -> String:
	return bullet.definition.title + (" (temp)" if bullet.temporary else "") if bullet else "Empty"

func populate(screen: CombatScreen, view: DuelDialog) -> void:
	var d := screen.duel
	var titles := PackedStringArray()
	for bullet in DuelCatalog.BULLETS:
		titles.append(bullet.title)
	var opponents := PackedStringArray()
	for enemy in DuelCatalog.ENEMIES:
		opponents.append(enemy.title)
	view.line("Encounter and RNG")
	var line := view.row()
	var enemy_pick := view.choices(line, opponents, screen.run.encounter)
	var seed_box := LineEdit.new()
	seed_box.text = str(screen.current_seed)
	seed_box.custom_minimum_size.x = 76
	seed_box.tooltip_text = "Integer RNG seed"
	line.add_child(seed_box)
	view.button(line, "Restart with seed", func() -> void:
		if seed_box.text.is_valid_int():
			screen.run.encounter = enemy_pick.selected
			screen.launch(DuelCatalog.ENEMIES[enemy_pick.selected], screen.start_health, seed_box.text.to_int()))
	view.line("Hunter HP / TP   ·   Spin duration (seconds)")
	line = view.row()
	var hp := view.number(line, d.hp, 1, d.max_hp)
	var tp := view.number(line, d.tp, 0, d.max_tp)
	var speed := view.number(line, 0, 0, 2)
	speed.step = 0.05
	speed.value = screen.spin_seconds
	var skip := CheckBox.new()
	skip.text = "Skip animations"
	skip.button_pressed = screen.spin_seconds == 0
	line.add_child(skip)
	view.button(line, "Apply", func() -> void:
		d.hp = int(hp.value)
		d.tp = int(tp.value)
		screen.spin_seconds = 0 if skip.button_pressed else speed.value
		d.changed.emit())
	view.line("Shots per turn")
	var shot_count := view.number(view.row(), d.shots_per_turn, 1, 3)
	shot_count.value_changed.connect(func(value: float) -> void:
		d.shots_per_turn = int(value)
		d.changed.emit())
	view.line("Next spin override   ·   Golden chamber")
	line = view.row()
	var options := PackedStringArray(["Random"])
	var golden_options := PackedStringArray(["None"])
	var golden := 0
	for slot in d.ammo.chambers:
		options.append("Force #%d" % (slot.index + 1))
		golden_options.append("Gold #%d" % (slot.index + 1))
		if slot.modifier == Chamber.Modifier.GOLDEN:
			golden = slot.index + 1
	var force := view.choices(line, options, d.debug_next_chamber + 1)
	var gold := view.choices(line, golden_options, golden)
	view.button(line, "Apply", func() -> void:
		d.debug_next_chamber = force.selected - 1
		for slot in d.ammo.chambers:
			slot.modifier = Chamber.Modifier.GOLDEN if slot.index + 1 == gold.selected else Chamber.Modifier.NORMAL
		d.changed.emit())
	view.line("Master pouch · changes appear on encounter restart")
	line = view.row()
	var bullet_pick := view.choices(line, titles)
	view.button(line, "Add", func() -> void:
		d.pouch.append(DuelCatalog.BULLETS[bullet_pick.selected])
		screen.show_debug())
	view.button(line, "Remove one", func() -> void:
		if d.pouch.size() > BountyRun.MIN_POUCH:
			d.pouch.erase(DuelCatalog.BULLETS[bullet_pick.selected])
		screen.show_debug())
	view.line("Set live ammunition · uses a pile round when available, otherwise a temporary copy")
	line = view.row()
	var locations := PackedStringArray()
	for i in d.ammo.chambers.size():
		locations.append("Chamber #%d" % (i + 1))
	for i in d.ammo.hand.size():
		locations.append("Reserve #%d" % (i + 1))
	var location := view.choices(line, locations)
	var contents := PackedStringArray(["Empty"])
	contents.append_array(titles)
	var content := view.choices(line, contents)
	view.button(line, "Set", func() -> void:
		set_slot(d.ammo, location.selected, DuelCatalog.BULLETS[content.selected - 1] if content.selected else null)
		d.changed.emit()
		screen.show_debug())
	var pouch_names := PackedStringArray()
	for b in d.pouch:
		pouch_names.append(b.title)
	view.line("Pouch (%d)   %s" % [d.pouch.size(), ", ".join(pouch_names)])
	var chamber_names := PackedStringArray()
	for slot in d.ammo.chambers:
		chamber_names.append(round_name(slot.bullet))
	view.line("Cylinder   " + ", ".join(chamber_names))
	view.line("Reserve   " + names(d.ammo.hand))
	view.line("Draw   " + names(d.ammo.draw_pile))
	view.line("Discard   " + names(d.ammo.discard))
	view.button(view.body, "Return to duel", screen.close_dialog)

func set_slot(ammo: Ammunition, location: int, definition: BulletDefinition) -> void:
	var reserve_index := location - ammo.chambers.size()
	if location < 0 or reserve_index >= ammo.hand.size():
		return
	if reserve_index < 0:
		ammo.eject(location)
	else:
		var old := ammo.hand[reserve_index]
		if old and not old.temporary:
			ammo.discard.append(old)
		ammo.hand[reserve_index] = null
	if not definition:
		return
	var replacement: RoundInstance
	for pile: Array[RoundInstance] in [ammo.draw_pile, ammo.discard]:
		for i in pile.size():
			if pile[i].definition == definition:
				replacement = pile.pop_at(i)
				break
		if replacement:
			break
	if not replacement:
		replacement = RoundInstance.new(definition, true)
	if reserve_index < 0:
		ammo.chambers[location].bullet = replacement
	else:
		ammo.hand[reserve_index] = replacement
