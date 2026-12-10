extends SceneTree

var failures := 0
var fixture := CampaignFixture.new()
const QUICK := preload("uid://bpvvbht4j22lg")  # res://data/revolvers/quickdraw.tres
const LONG := preload("uid://bx64n5u3b4gax")  # res://data/revolvers/longshot.tres
const RELOAD := preload("uid://c8f0xa0an3xxw")  # res://data/tricks/quick_load.tres

func _initialize() -> void:
	exercise.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr(detail)

func open_game() -> RunManager:
	var game := fixture.game()
	root.add_child(game)
	return game.get_node("RunManager")

func exercise() -> void:
	var runs := open_game()
	var career := runs.campaign
	check(career.data.profile.unlocked_revolver_ids == PackedStringArray(["peacemaker"]), "Fresh collection")
	check(not career.equip_revolver(QUICK.id).is_empty(), "Locked revolver rejected")
	# Quickdraw's Hunt Rank unlock waits for its minimum chapter (Chapter 2).
	career.data.profile.unlocked_chapter_ids.append("chapter_02")
	career.data.profile.hunter_xp = QUICK.minimum_rank.xp_threshold - 1
	career.data.emit_changed()
	runs.start_run()
	var first := runs.data
	check(first.revolver.id == &"peacemaker" and first.revolver != DuelCatalog.DEFAULT_REVOLVER, "Independent starter snapshot")
	var opponent := runs.offered[0]
	first.completed_ids.append(opponent.id)
	career.reward_encounter(first, opponent, false)
	check(QUICK.id in career.data.profile.unlocked_revolver_ids and LONG.id not in career.data.profile.unlocked_revolver_ids, "Rank unlock during a run")
	check(not career.equip_revolver(QUICK.id).is_empty() and first.revolver.id == &"peacemaker", "Run locks equipment")
	first.hunt_stage = first.total_hunt_stages + 1
	first.defeated_lieutenant_ids.assign(first.lieutenants.map(func(l: BountyData) -> StringName: return l.id))
	runs.current.contract_selected.emit(first.chapter.gang_leader)
	var screen := runs.current as CombatScreen
	screen.combat_finished.emit(true, 10, screen.duel.pouch)
	await process_frame
	check(LONG.id in career.data.profile.unlocked_revolver_ids, "Chapter I boss victory unlocks the Longshot")
	runs.current.hideout_requested.emit()
	var home := runs.current as HuntersHideout
	home.open_module(1)
	var picker: OptionButton = home.module.get_node("%Picker")
	picker.item_selected.emit(DuelCatalog.REVOLVERS.find(LONG))
	home.module.get_node("%Equip").pressed.emit()
	check(SaveManager.new(fixture.path).load_campaign().campaign.starting_loadout["revolver"] == PackedStringArray(["longshot"]), "Armory equip persisted")
	runs.get_parent().free()
	runs = open_game()
	runs.start_run()
	runs.current.contract_selected.emit(runs.offered[0])
	screen = runs.current
	var d := screen.duel
	check(d.revolver.id == LONG.id and d.max_tp == 5 and d.ammo.hand.size() == 2 and not screen.hand[2].visible, "Longshot combat and reserve display")
	check(d.ammo.chambers.size() == 6 and d.ammo.chambers[0].modifier == Chamber.Modifier.GOLDEN, "Golden chamber initialization")
	d.prepare_turn()
	d.enemy_hp = 100
	d.enemy_block = 0
	d.shots_per_turn = 2
	for i in [5, 0]:
		screen.debug.set_slot(d.ammo, i, DuelCatalog.BULLETS[0])
	d.debug_next_chamber = 5
	d.spin()
	d.begin_shot_sequence()
	d.fire_next_shot()
	d.trinkets.equipped.assign([&"tooth"])
	d.fire_next_shot()
	check(d.enemy_hp == 100 - 3 - 9 - 3 - 3, "Longshot scales only ammo damage alongside Tooth and Double Tap")
	check(not d.valid_target(true, 2), "No third reserve target")
	runs.get_parent().free()
	# Simulate an existing campaign predating revolvers, with rank and chapter history.
	var disk := SaveManager.new(fixture.path)
	var legacy := disk.load_campaign()
	legacy.profile.unlocked_revolver_ids.clear()
	legacy.campaign.starting_loadout["revolver"] = PackedStringArray(["standard"])
	disk.save_campaign(legacy)
	runs = open_game()
	career = runs.campaign
	check(career.data.profile.unlocked_revolver_ids.size() == 3 and career.data.campaign.starting_loadout["revolver"][0] == "peacemaker", "Restore collection from historical progression")
	check(career.equip_revolver(QUICK.id).is_empty(), "Equip Quickdraw")
	runs.start_run()
	runs.current.contract_selected.emit(runs.offered[0])
	screen = runs.current
	d = screen.duel
	d.prepare_turn()
	check(d.max_tp == 4 and d.tp == d.starting_tp and d.ammo.hand.size() == 3 and screen.hand[2].visible, "Quickdraw starts with fresh stats")
	d.tp = 0
	d.player_status.free_trick = true
	d.use_skill(RELOAD)
	d.target(true, 99)
	d.target(true, 0)
	d.cancel_target()
	check(not d.revolver_free_trick_used and d.player_status.free_trick, "Invalid target and cancel preserve triggers")
	reload_once(d)
	check(d.revolver_free_trick_used and d.player_status.free_trick and d.tp == 0, "Only matching revolver trigger spent")
	reload_once(d)
	check(not d.player_status.free_trick and not d.can_use(RELOAD) and d.tp == 0, "Remaining combo trigger spent on second reload")
	d.phase(Duel.State.TURN_END)
	d.complete_turn()
	check(d.trick_cost(RELOAD) == 0, "New turn refreshes Quickdraw")
	reload_once(d)
	check(d.trick_cost(RELOAD) == RELOAD.cost, "Next reload uses normal cost")
	runs.start_run()
	runs.current.contract_selected.emit(runs.offered[0])
	screen = runs.current
	check(screen.duel.tp == screen.duel.starting_tp and not screen.duel.revolver_free_trick_used and screen.duel.trick_cost(RELOAD) == 0, "New run resets TP and passive")
	runs.get_parent().free()
	fixture.clean()
	await create_timer(0.25).timeout
	print("Revolver failures: ", failures)
	quit(int(failures > 0))

func reload_once(duel: Duel) -> void:
	duel.use_skill(RELOAD)
	duel.target(true, 0)
	duel.target(false, 1)
