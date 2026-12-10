extends Node

const COMBAT := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn
const ATTACK := preload("uid://cp2yt4niei8so")  # res://data/bullets/attack.tres
const GUARD := preload("uid://dgpjgsuru7s6h")  # res://data/bullets/guard.tres

var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("run_checks")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)

func wait_for(predicate: Callable, frames := 600) -> bool:
	for i in frames:
		if predicate.call():
			return true
		await get_tree().process_frame
	return false

func run_checks() -> void:
	var fixture := CampaignFixture.new()
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	var legacy := FileAccess.open(fixture.path, FileAccess.WRITE)
	legacy.store_string('{"save_version":4,"total_attempts":1}')
	legacy.close()
	var game := fixture.game()
	add_child(game)
	await get_tree().process_frame
	var campaign := game.get_node("CampaignManager") as CampaignManager
	check(campaign.data.save_version == CampaignData.VERSION and campaign.data.profile.discovered_combo_ids.is_empty(), "Version 4 save did not load with an empty collection")
	var target := EnemyDefinition.new()
	target.title = "Discovery Target"
	target.max_hp = 100
	var lethal := EnemyAction.new()
	lethal.amount = 100
	target.actions = [EnemyActionSlot.new([lethal])]
	var screen := COMBAT.instantiate() as CombatScreen
	screen.campaign = campaign
	screen.practice_mode = true
	screen.spin_seconds = 0.0
	screen.turn_banner_seconds = 0.0
	(screen.get_node("Duel") as Duel).starting_trinkets.clear()
	screen.configure_encounter(target, 40, 40, DuelCatalog.starting_pouch(), 1)
	add_child(screen)
	check(await wait_for(func() -> bool: return screen.duel.state == Duel.State.PLAYER_PREPARATION), "Discovery duel did not reach preparation")
	await get_tree().process_frame
	for i in screen.duel.ammo.chambers.size():
		screen.duel.ammo.chambers[i].bullet = RoundInstance.new(ATTACK if i < 3 else GUARD)
	screen.duel.changed.emit()
	check(screen.combo_list_button.text == "Combos 0/13", "Fresh collection count is wrong")
	var button_rect := screen.combo_list_button.get_global_rect()
	check(screen.get_global_rect().encloses(button_rect), "Collection button extends outside combat")
	check(button_rect.end.y <= screen.volley_hud.get_global_rect().position.y, "Collection button is not above the volley")
	check(not button_rect.intersects(screen.get_node("%PlayerBar").get_global_rect()), "Collection button covers player health")
	check("???" in screen.chambers[0].tooltip_text and not "Double Tap" in screen.chambers[0].tooltip_text, "Chamber tooltip leaks an undiscovered combo")
	check("???" in screen.chamber_odds.tooltip_text and not "Critical Shot" in screen.chamber_odds.tooltip_text, "Odds tooltip leaks an undiscovered combo")
	check(not "AA" in screen.chamber_odds.text and not "Triple the damage" in screen.preview.tooltip_text, "Compact odds leak an undiscovered ID or effect")
	check("???" in screen.describe_outcomes(screen.duel.preview_sequence(0)) and not "Double Tap" in screen.describe_outcomes(screen.duel.preview_sequence(0)), "Sequence preview leaks an undiscovered combo")
	screen.show_sequence_odds()
	var odds_dialog := ""
	for row in screen.dialog.body.get_children():
		if row is Label:
			odds_dialog += (row as Label).text
	check("???" in odds_dialog and not "Double Tap" in odds_dialog and not "Critical Shot" in odds_dialog, "Spin-odds dialog leaks an undiscovered combo")
	screen.close_dialog()
	screen.combo_list_button.pressed.emit()
	var unknown := 0
	for row in screen.dialog.body.get_children():
		if row is Label and (row as Label).text == "???":
			unknown += 1
	check(unknown == 13, "Fresh collection does not have 13 hidden entries")
	screen.close_dialog()
	screen.duel.practice_next_chamber = 0
	screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return screen.duel.state == Duel.State.DEFEAT), "Discovery duel did not end in defeat")
	check(screen.duel.enemy_hp == 79, "First discoveries did not apply both combo effects")
	check(campaign.data.profile.discovered_combo_ids == PackedStringArray(["AA", "AAA"]), "Losing duel did not retain both discovered combos")
	check(screen.combo_list_button.text == "Combos 2/13", "Collection button did not update during combat")
	var combo_button := screen.combo_list_button
	var combo_font := combo_button.get_theme_font("font")
	var combo_font_size := combo_button.get_theme_font_size("font_size")
	var combo_text_width := combo_font.get_string_size("Combos 13/13", HORIZONTAL_ALIGNMENT_LEFT, -1, combo_font_size).x
	var hover_style := combo_button.get_theme_stylebox("hover")
	check(combo_button.size.x >= combo_text_width + hover_style.content_margin_left + hover_style.content_margin_right, "Collection count can clip when the button is hovered")
	check(screen.visible_combo_title(ComboResolver.ACTIVE_COMBOS.combos[0]) == "Double Tap", "Discovered combo name remains hidden")
	var saved := SaveManager.new(fixture.path).load_campaign()
	check(saved.profile.discovered_combo_ids == PackedStringArray(["AA", "AAA"]), "Loss discoveries were not saved immediately")
	campaign.record_combo(ComboResolver.ACTIVE_COMBOS.combos[0])
	var inactive := load("uid://c8kpbgdmseh6r") as ComboDefinition  # res://data/combos/SSS.tres
	campaign.record_combo(inactive)
	check(campaign.data.profile.discovered_combo_ids.size() == 2, "Duplicate or inactive combo changed the collection")
	screen.queue_free()
	game.queue_free()
	await get_tree().process_frame
	fixture.clean()
	print("Combo discovery checks: %d, %d failures" % [checks, failures])
	await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)
