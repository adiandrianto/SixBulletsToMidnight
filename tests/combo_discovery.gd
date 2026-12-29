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
	check(screen.discovered_combo_count() == 0 and ComboResolver.ACTIVE_COMBOS.combos.size() == 20, "Fresh collection count is wrong")
	var button_rect := screen.combo_list_button.get_global_rect()
	check(screen.get_global_rect().encloses(button_rect), "Collection button extends outside combat")
	check(not button_rect.intersects(screen.volley_hud.get_global_rect()), "Collection button overlaps the volley")
	check(not button_rect.intersects(screen.get_node("%PlayerBar").get_global_rect()), "Collection button covers player health")
	check(not "Critical Shot" in screen.chambers[0].tooltip_text, "Chamber tooltip leaks an undiscovered combo")
	check("???" in screen.chamber_odds.tooltip_text and not "Critical Shot" in screen.chamber_odds.tooltip_text, "Odds tooltip leaks an undiscovered combo")
	check(not "AA" in screen.chamber_odds.text and not "Double the damage" in screen.preview.tooltip_text, "Compact odds leak an undiscovered ID or effect")
	check("???" in screen.describe_outcomes(screen.duel.preview_sequence(0)) and not "Critical Shot" in screen.describe_outcomes(screen.duel.preview_sequence(0)), "Sequence preview leaks an undiscovered combo")
	screen.show_sequence_odds()
	var odds_dialog := ""
	for row in screen.dialog.body.get_children():
		if row is Label:
			odds_dialog += (row as Label).text
	check("???" in odds_dialog and not "Critical Shot" in odds_dialog and not "Iron Fortress" in odds_dialog, "Spin-odds dialog leaks an undiscovered combo")
	screen.close_dialog()
	screen.combo_list_button.pressed.emit()
	var legend := screen.dialog.body.get_node("ComboLegend")
	check(legend.get_child_count() == 6, "Combo key shows Empty, Wild and Jam")
	var rows := screen.dialog.body.get_children().slice(legend.get_index() + 2)
	check(rows.size() == ComboResolver.ACTIVE_COMBOS.combos.size() * 3 - 1, "Combo list ends at the last description without a footer button")
	for i in ComboResolver.ACTIVE_COMBOS.combos.size():
		var combo := ComboResolver.ACTIVE_COMBOS.combos[i]
		var row := rows[i * 3] as HBoxContainer
		check(row != null and row.get_child(0) is ComboIconRow and row.get_child(1).text == combo.title, "Missing recipe for " + combo.title)
		check(rows[i * 3 + 1].text == combo.description, "Missing effect for " + combo.title)
	check(screen.discovered_combo_count() == 0, "Reading the list grants discoveries")
	await get_tree().process_frame
	var close_button := screen.dialog.close_button
	var corner := close_button.global_position
	var scroll := screen.dialog.body.get_parent() as ScrollContainer
	scroll.scroll_vertical = 1000
	await get_tree().process_frame
	check(scroll.scroll_vertical > 0 and close_button.global_position == corner, "Close stays pinned as the combo list scrolls")
	check(close_button.is_visible_in_tree() and corner.x > screen.size.x * 0.8 and corner.y < screen.size.y * 0.2, "Close button is at the top right")
	close_button.pressed.emit()
	check(screen.dialog == null and screen.combo_list_button.focus_mode == Control.FOCUS_ALL, "Top close button dismisses the list and restores controls")
	screen.duel.practice_next_chamber = 0
	screen.fire.pressed.emit()
	check(await wait_for(func() -> bool: return screen.duel.state == Duel.State.DEFEAT), "Discovery duel did not end in defeat")
	check(screen.duel.enemy_hp == 80, "First discoveries did not apply Critical Shot")
	check(campaign.data.profile.discovered_combo_ids == PackedStringArray(["AA", "AAA"]), "Losing duel did not retain the discovered combos")
	check(screen.discovered_combo_count() == 2, "Collection button did not update during combat")
	check(screen.combo_list_button.icon != null, "Collection icon remains visible")
	check(screen.visible_combo_title(ComboResolver.ACTIVE_COMBOS.combos[0]) == "Critical Shot", "Discovered combo name remains hidden")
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
