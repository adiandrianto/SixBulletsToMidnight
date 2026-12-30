extends SceneTree

var failures := 0
var fixture := CampaignFixture.new()
var notices: Array[PackedStringArray] = []
var completions := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func _initialize() -> void:
	exercise.call_deferred()

func owned(ammo: Ammunition) -> Array[int]:
	var ids: Array[int] = []
	var rounds := ammo.draw_pile + ammo.discard + ammo.hand
	for chamber in ammo.chambers:
		rounds.append(chamber.bullet)
	for round in rounds:
		if round and not round.temporary:
			ids.append(round.get_instance_id())
	ids.sort()
	return ids

func exercise() -> void:
	var game := fixture.game()
	var disk := SaveManager.new(fixture.path)
	var legacy := CampaignData.new()
	legacy.profile.hunter_xp = 140
	legacy.campaign.starting_loadout["tricks"] = PackedStringArray(["eject"])
	disk.save_campaign(legacy)
	root.add_child(game)
	var runs: RunManager = game.get_node("RunManager")
	var career := runs.campaign
	var defaults := DuelCatalog.default_trick_ids()
	var custom := defaults.duplicate()
	custom[0] = "speed_loader"
	var starter_unlocks := defaults.duplicate()
	starter_unlocks.append("grease")
	check(career.data.profile.unlocked_trick_ids == starter_unlocks and not disk.load_campaign().campaign.starting_loadout.has("tricks"), "Grease is available at the start and legacy loadouts are repaired")
	check(not career.save_tricks(custom).is_empty(), "Locked Speed Loader rejected")
	career.tricks_unlocked.connect(func(ids: PackedStringArray) -> void: notices.append(ids))
	runs.start_run()
	var easy := preload("uid://rpc313uuxtxd")  # res://run/contracts/drifter.tres
	runs.data.current_offers.assign([easy])
	runs.current.contract_selected.emit(easy)
	var screen := runs.current as CombatScreen
	screen.combat_finished.emit(true, 10, screen.duel.pouch)
	screen.combat_finished.emit(true, 10, screen.duel.pouch)
	await process_frame
	# The first promotion unlocks every Trick of that rank (Speed Loader, Wild Card).
	var promoted := PackedStringArray()
	for trick in DuelCatalog.UNLOCKABLE_TRICKS:
		if trick.minimum_hunter_rank == DuelCatalog.SPEED_LOADER.minimum_hunter_rank:
			promoted.append(trick.get_id())
	check(notices.size() == 1 and notices[0] == promoted and "speed_loader" in disk.load_campaign().profile.unlocked_trick_ids, "Persist one promotion unlock")
	check(not career.save_tricks(custom).is_empty() and runs.data.starting_tricks == DuelCatalog.STARTING_TRICKS, "Active hunt cannot edit starting Tricks")
	runs.current.choice_requested.emit(AmmunitionRewards.SKIP)
	runs.current.contract_selected.emit(runs.offered[0])
	screen = runs.current
	screen.combat_finished.emit(false, 0, screen.duel.pouch)
	await process_frame
	check("Speed Loader" in runs.current.get_node("%Unlocks").text and not career.save_tricks(custom).is_empty(), "Result lists unlock and rejects edits")
	runs.current.get_node("%Return").pressed.emit()
	var invalid := defaults.duplicate()
	invalid[1] = invalid[0]
	check(not career.save_tricks(invalid).is_empty(), "Duplicate rejected")
	var home := runs.current as HuntersHideout
	home.open_module(3)
	var editor := home.module
	var picker := editor.get_node("%Picker")
	check(picker.get_node("%Slots").get_child_count() == 5 and not picker.get_node("%Slots").get_child(DuelCatalog.RELOAD_SLOT).disabled, "Quick Load slot is enabled")
	picker.choices[&"quick_load"].pressed.emit()
	check(editor.draft[0] == "quick_load" and editor.draft[1] == defaults[0], "Swap Quick Load into another slot")
	picker.choices[StringName(defaults[0])].pressed.emit()
	picker.choices[&"speed_loader"].pressed.emit()
	check(editor.draft == custom, "Replace selected slot")
	editor.get_node("%Save").pressed.emit()
	check(disk.load_campaign().campaign.starting_loadout["tricks"] == custom, "Save exact order")
	editor.get_node("%Restore").pressed.emit()
	editor.get_node("%Save").pressed.emit()
	check(disk.load_campaign().campaign.starting_loadout["tricks"] == defaults, "Restore defaults")
	picker.choices[&"speed_loader"].pressed.emit()
	editor.get_node("%Save").pressed.emit()
	game.free()
	game = fixture.hunt()
	root.add_child(game)
	runs = game.get_node("RunManager")
	check(runs.data.new_trick_ids.is_empty() and runs.data.starting_tricks[0] == DuelCatalog.SPEED_LOADER, "Reload and snapshot")
	runs.current.contract_selected.emit(runs.offered[0])
	screen = runs.current
	var d := screen.duel
	d.prepare_turn()
	check(not d.assign_tricks(DuelCatalog.STARTING_TRICKS) and screen.tricks.size() == 4 and screen.tricks[0].def == DuelCatalog.SPEED_LOADER, "Combat HUD uses locked snapshot")
	d.tp = d.max_tp
	d.trick_completed.connect(func() -> void: completions += 1)
	var before := owned(d.ammo)
	var outgoing := d.ammo.hand.duplicate()
	var cost_before := d.tp
	screen.tricks[0].pressed.emit()
	check(d.state == Duel.State.PLAYER_PREPARATION and d.tp == cost_before - 1 and completions == 1, "Immediate Speed Loader uses one TP and triggers once")
	check(d.ammo.hand != outgoing and d.ammo.hand.count(null) == 0 and owned(d.ammo) == before, "Full reserve exchanged without ownership changes")
	for i in 8:
		d.tp = 1
		d.use_skill(DuelCatalog.SPEED_LOADER)
		check(owned(d.ammo) == before, "Recycle preserves all owned instances")
	var old := d.ammo.hand[0]
	d.ammo.discard.append(old)
	var temporary := RoundInstance.new(old.definition, true)
	d.ammo.hand[0] = temporary
	d.tp = 1
	d.use_skill(DuelCatalog.SPEED_LOADER)
	check(owned(d.ammo) == before and temporary not in d.ammo.hand + d.ammo.draw_pile + d.ammo.discard, "Temporary round discarded permanently")
	check(not d.can_use(DuelCatalog.SPEED_LOADER), "No TP prevents Speed Loader")
	runs.campaign.data.campaign.starting_loadout["tricks"] = invalid
	runs.start_run()
	check(runs.data.starting_tricks == DuelCatalog.STARTING_TRICKS, "Invalid selection falls back at run start")
	game.free()
	await process_frame
	fixture.clean()
	print("Starting Trick failures: ", failures)
	quit(int(failures > 0))
