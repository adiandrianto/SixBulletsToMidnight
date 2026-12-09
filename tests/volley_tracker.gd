extends SceneTree
# Volley tracker tiles and combo feedback labels, driven by real Duel events.

const C := BulletDefinition.Category

var failures := 0
var checks := 0
var screen: CombatScreen
var duel: Duel
var hud: VolleyHud

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func bullet(category: C) -> BulletDefinition:
	for definition: BulletDefinition in DuelCatalog.BULLETS:
		if definition.category == category and definition.effect in [BulletDefinition.Effect.DAMAGE, BulletDefinition.Effect.BLOCK, BulletDefinition.Effect.HEAL, BulletDefinition.Effect.TP]:
			return definition
	for definition: BulletDefinition in DuelCatalog.BULLETS:
		if definition.category == category:
			return definition
	return null

func tile(index: int) -> PanelContainer:
	return hud.tiles()[index]

func icon(index: int) -> TextureRect:
	return tile(index).get_node("Icon")

func border(index: int) -> Color:
	return hud.tile_styles[index].border_color

func labels() -> PackedStringArray:
	var texts := PackedStringArray()
	for label: Label in hud.combo_log.get_children():
		texts.append(label.text)
	return texts

# Loads chambers 0..n from `rounds` (null = empty) and starts a landed volley.
func load_volley(rounds: Array) -> void:
	screen.launch(DuelCatalog.ENEMIES[0], 40, 123)
	duel.enemy_hp = 999
	for index in rounds.size():
		screen.debug.set_slot(duel.ammo, index, rounds[index])
	duel.selected = 0
	duel.phase(Duel.State.SPINNING)

# The resolver's own record of which shots carried a combo, in order.
func resolved_titles() -> PackedStringArray:
	var titles := PackedStringArray()
	for shot in duel.combos.recent:
		if shot.combo:
			titles.append(shot.combo.title)
	return titles

func label_titles() -> PackedStringArray:
	var titles := PackedStringArray()
	for label: Label in hud.combo_log.get_children():
		titles.append(label.text)
	var matched := PackedStringArray()
	for shot in duel.combos.recent:
		if shot.combo:
			for text in titles:
				if text.begins_with(shot.combo.title + " "):
					matched.append(shot.combo.title)
					break
	return matched

func contributors() -> Array[int]:
	var indices: Array[int] = []
	for shot in duel.best_match.contributors:
		indices.append(duel.combos.recent.find(shot))
	return indices

func run() -> void:
	screen = preload("uid://7vp1qae610lr").instantiate() as CombatScreen  # res://ui/combat_screen.tscn
	screen.turn_banner_seconds = 0.0
	screen.spin_seconds = 0.0
	root.add_child(screen)
	duel = screen.duel
	hud = screen.volley_hud
	var attack := bullet(C.ATTACK)
	var focus := bullet(C.FOCUS)
	var wild := bullet(C.WILD)
	check(attack != null and focus != null and wild != null, "Catalogue has Attack, Focus and Wild rounds")

	# --- Tile states -----------------------------------------------------
	load_volley([attack, attack, attack])
	for chamber in duel.ammo.chambers:
		chamber.modifier = Chamber.Modifier.GOLDEN if chamber.index == 1 else Chamber.Modifier.NORMAL
	screen.refresh()
	for index in 3:
		check(icon(index).texture == null and not tile(index).get_node("Dash").visible and border(index) == hud.placeholder_border, "Before the spin lands, tiles are empty placeholders")
	duel.begin_shot_sequence()
	for index in 3:
		check(icon(index).texture == Bullet.CATEGORY_ART[C.ATTACK] and is_equal_approx(icon(index).modulate.a, hud.upcoming_alpha), "After the spin, upcoming shots show dimmed category icons")
		check(border(index) != hud.current_border, "No shot is current before the first fires")
	check(tile(1).get_node("GoldenFrame").visible and not tile(0).get_node("GoldenFrame").visible, "Golden chamber keeps its golden frame while upcoming")
	duel.fire_next_shot()
	check(is_equal_approx(icon(0).modulate.a, 1.0) and border(0) == hud.current_border, "Current shot is full brightness with a highlighted border")
	check(is_equal_approx(icon(1).modulate.a, hud.upcoming_alpha), "Later shots stay dimmed")
	check(labels().is_empty(), "One Attack shows no combo label")

	# --- AAA: Double Tap then Critical Shot --------------------------------
	duel.fire_next_shot()
	var pair := duel.combos.recent[1].combo
	check(pair != null and labels() == PackedStringArray([pair.title + " " + VolleyHud.bonus_text(pair, duel.combos.recent[1])]), "Shot 2 appends the resolved pair with its bonus")
	check(labels()[0].contains("+%d DMG" % pair.amount), "Pair bonus comes from the combo resource amount")
	check(hud.last_flash.indices == [0, 1] and is_equal_approx(hud.last_flash.scale, hud.basic_punch), "Pair flashes its two contributing tiles with the basic punch")
	check(border(1) == hud.current_border and border(0) == hud.tile_border and tile(1).get_node("GoldenFrame").visible, "Highlight moves to shot 2; golden frame stays after firing")
	duel.fire_next_shot()
	var triple := duel.combos.recent[2].combo
	check(triple != null and triple.pattern.size() == 3 and labels().size() == 2 and labels()[1].begins_with(triple.title + " "), "Shot 3 appends the advanced combo below the first")
	check(labels()[1].contains("+%d DMG" % duel.combos.recent[2].direct_damage), "Critical-style bonus reads the resolved shot's direct damage")
	check(hud.last_flash.indices == [0, 1, 2] and hud.advanced_punch > hud.basic_punch and is_equal_approx(hud.last_flash.scale, hud.advanced_punch), "Advanced combo uses the stronger punch on all contributors")
	await process_frame
	await process_frame
	check(tile(2).scale.x > 1.0, "Contributing tile scale-punches")
	for index in 3:
		for child in tile(index).get_children():
			check(not (child is Label and (child as Label).visible and (child as Label).text.is_valid_int()), "Tiles never show ammunition numbers")

	# --- Duplicate protection ------------------------------------------------
	duel.combo_resolved.emit(triple)
	screen.refresh()
	check(labels().size() == 2, "Re-emitted or refreshed combo does not duplicate its label")

	# --- Persistence and turn reset ----------------------------------------
	duel.finish_shot_sequence(true)
	check(labels().size() == 2 and border(2) != hud.current_border, "Labels stay after the volley and the highlight clears")
	duel.resolve_enemy_turn(true)
	check(labels().size() == 2, "Labels persist through the enemy turn")
	duel.complete_turn(true)
	check(labels().is_empty(), "Next player turn clears combo labels")
	for index in 3:
		check(icon(index).texture == null and border(index) == hud.placeholder_border, "Next player turn resets tiles to placeholders")

	# --- Empty shot between a pair ------------------------------------------
	load_volley([attack, null, attack])
	duel.begin_shot_sequence()
	check(tile(1).get_node("Dash").visible and icon(1).texture == null, "Upcoming empty chamber shows the dash")
	duel.fire_next_shot()
	duel.fire_next_shot()
	check(tile(1).get_node("Dash").visible and is_equal_approx(tile(1).get_node("Dash").modulate.a, 1.0), "Fired empty shot shows a full-brightness dash")
	duel.fire_next_shot()
	check(label_titles() == resolved_titles() and labels().size() == resolved_titles().size(), "Labels match resolver activations across an empty shot")
	check(hud.last_flash.indices == contributors() and not 1 in hud.last_flash.indices, "Empty shot never flashes as a contributor")

	# --- Wild substitution ---------------------------------------------------
	load_volley([attack, wild, attack])
	duel.begin_shot_sequence()
	for index in 3:
		duel.fire_next_shot()
		check(label_titles() == resolved_titles() and labels().size() == resolved_titles().size(), "Wild volley labels follow resolver activations")
	check(icon(1).texture == Bullet.CATEGORY_ART[C.WILD], "Wild tile keeps the Wild category icon")
	check(resolved_titles().size() > 0 and hud.last_flash.indices == contributors() and 1 in hud.last_flash.indices, "Wild substitute flashes as a contributor")

	# --- Overlapping basic and advanced combos -----------------------------
	load_volley([focus, attack, attack])
	duel.begin_shot_sequence()
	var flashes: Array = []
	for index in 3:
		duel.fire_next_shot()
		flashes.append(hud.last_flash.duplicate())
	check(resolved_titles().size() == 2 and label_titles() == resolved_titles(), "Overlapping pair and triple both log once, in order")
	check(flashes[1].indices == [0, 1] and flashes[2].indices == [0, 1, 2], "Overlapping combos flash their own contributor sets")

	screen.free()
	await create_timer(0.5, true, false, true).timeout
	print("Volley tracker: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
