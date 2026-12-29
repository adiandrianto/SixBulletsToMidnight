extends Node
## Combo Lab: table loading, list import, simulation with edited combos,
## comparison against saved combos, and export. Never saves to the project.

const LAB := preload("uid://cn25bxwy1yorv")  # res://tools/combo_lab/combo_lab.tscn
var checks := 0
var failures := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + why)

func _ready() -> void:
	run.call_deferred()

func entry(lab: Node, title: String) -> Object:
	return lab.find_entry(title)

func run() -> void:
	var lab := LAB.instantiate()
	add_child(lab)
	await get_tree().process_frame
	var saved_files := {}
	for file in DirAccess.get_files_at("res://data/combos"):
		saved_files[file] = FileAccess.get_file_as_string("res://data/combos/" + file)

	var combo_files := Array(DirAccess.get_files_at("res://data/combos")).filter(func(f: String) -> bool: return f.ends_with(".tres") and f != "active_combos.tres")
	var active := load("uid://28mvukrvx457") as ComboSet  # res://data/combos/active_combos.tres
	check(lab.entries.size() == combo_files.size(), "All %d combo resources listed (%d)" % [combo_files.size(), lab.entries.size()])
	var unique_active := {}
	for combo in active.combos:
		unique_active[combo] = true
	check(lab.enabled_combos().size() == unique_active.size(), "The %d active combos start switched on" % unique_active.size())
	check(lab.change_count() == 0, "No changes on open")
	var deadeye = entry(lab, "Deadeye")
	var saved_deadeye: int = deadeye.source.amount
	check(deadeye.sequence_text == "F → A → A" and deadeye.effect_text == "+%d damage" % saved_deadeye, "Deadeye shown as F → A → A, +%d damage" % saved_deadeye)
	var breath = entry(lab, "Breath Hold")
	check(breath and breath.sequence_text == "E → A" and breath.effect_text == "+50% final shot damage", "Breath Hold appears in the Lab with E and the existing final shot reward")
	var empty_sequence := ComboText.parse_sequence("EMPTY -> ATTACK")
	for removed_pattern in ["XX", "XXY", "XYZ"]:
		check(not ComboText.parse_sequence(removed_pattern).ok, "Lab rejects removed placeholder pattern " + removed_pattern)
	var status_sequence := ComboText.parse_sequence("Poison Burn Disruption")
	check(status_sequence.ok and status_sequence.pattern == [7, 8, 9], "Lab accepts independent status categories")
	var status_duel := Duel.new()
	status_duel.start(DuelCatalog.ENEMIES[0], 40, 1)
	var status_effects := preload("uid://b0yj4q21anf4p")  # res://combat/combo_effects.gd
	for path in ["res://data/combos/FPP.tres", "res://data/combos/FBB.tres", "res://data/combos/FGG.tres"]:
		var combo := load(path) as ComboDefinition
		var parsed := ComboText.parse_effect("+1 block " + ComboText.effect_of(combo) + " +1 TP")
		check(parsed.ok and parsed.reward == combo.reward and parsed.amount == combo.amount
			and parsed.bonus_block == 1 and parsed.bonus_tp == 1, "Lab round-trips the status reward and bonuses")
		status_effects.apply(status_duel, combo, ShotRecord.new(), null)
	check(status_duel.foe_status.poison == 3 and status_duel.foe_status.burn == 3,
		"Status combo rewards apply stacks directly to the target")
	check(status_duel.player_status.counter == 4, "Riposte grants Counter to the player")
	status_duel.free()
	var chain := load("uid://c8kpbgdmseh6r") as ComboDefinition  # res://data/combos/SSS.tres
	var percentage_repeat := ComboText.parse_effect(ComboText.effect_of(chain))
	check(chain.reward == ComboDefinition.Reward.PERCENTAGE_REPEAT and chain.amount == 100
		and percentage_repeat.ok and percentage_repeat.reward == chain.reward and percentage_repeat.amount == 100,
		"Chain Reaction loads and round-trips as Percentage Repeat at 100%")
	check(empty_sequence.ok and empty_sequence.pattern == [BulletDefinition.Category.MISFIRE, BulletDefinition.Category.ATTACK], "Lab parses EMPTY as E")
	check(ComboText.sequence_of_pattern(empty_sequence) == "E → A", "Lab writes E sequences back to the table")
	var forecast_duel := Duel.new()
	var forecast_shots: Array[BulletDefinition] = [null, DuelCatalog.BULLETS[0]]
	check(forecast_duel.forecast_combos(forecast_shots).has(breath.source), "Combat forecast includes Breath Hold after a real empty")
	forecast_duel.free()

	# Three existing combos and one new one ("Lab Probe", F → F → A).
	var others := 0
	for e in lab.entries:
		others += int(e.enabled and e.combo.title not in ["Deadeye", "Iron Fortress", "Miracle Cure"])
	var list := "Sequence\tCombo\tEffect\nF → A → A\tDeadeye\t+%d damage\nG → G → G\tIron Fortress\t+6 block\nR → R → R\tMiracle Cure\t+3 heal\nF → F → A\tLab Probe\t+2 TP\n" % (saved_deadeye + 1)
	var summary: String = lab.import_list(list, true)
	check(summary.begins_with("Imported 4 rows: 3 updated, 1 new, %d switched off" % others), summary)
	check(lab.enabled_combos().size() == 4, "Only the pasted combos are on")
	var probe = entry(lab, "Lab Probe")
	check(probe and probe.is_new() and Array(probe.combo.pattern) == [3, 3, 0] and probe.combo.reward == ComboDefinition.Reward.TP and probe.combo.amount == 2, "Lab Probe added as F → F → A, +2 TP")
	check(Array(entry(lab, "Miracle Cure").combo.pattern) == [2, 2, 2], "Miracle Cure updated to R → R")
	check(deadeye.combo.amount == saved_deadeye + 1 and deadeye.source.amount == saved_deadeye, "Edits change the working copy, not the saved resource")
	lab.import_list("A → Q\tBroken\t+1 damage", false)
	check(not entry(lab, "Broken").error.is_empty(), "Bad sequence is flagged")
	lab.entries.erase(entry(lab, "Broken"))

	# Small comparison run: expert, two enemies, 12 battles each.
	for level in lab.skill_boxes:
		lab.skill_boxes[level].button_pressed = level == PlaytestProfile.Skill.EXPERT
	for style in lab.personality_boxes:
		lab.personality_boxes[style].button_pressed = style == PlaytestProfile.Personality.BALANCED
	for id in lab.encounter_boxes:
		lab.encounter_boxes[id].button_pressed = id in ["drifter", "hangman"]
	lab.count_box.value = 12
	var edited = lab.run_now()
	check(edited.battles.size() == 24 and lab.baseline_run.battles.size() == 24, "Edited and saved combos each fought 24 battles")
	var seen := {}
	for battle: PlaytestBattle in edited.battles:
		for id in battle.combos:
			seen[id] = true
	var switched_off := {}
	for e in lab.entries:
		if not e.enabled:
			switched_off[e.combo.id] = true
	var leaked := seen.keys().filter(func(id: StringName) -> bool: return switched_off.has(id))
	check(leaked.is_empty(), "Switched-off combos never fire: %s" % [leaked])
	var saved_seen := {}
	for battle: PlaytestBattle in lab.baseline_run.battles:
		for id in battle.combos:
			saved_seen[id] = true
	var saved_only := saved_seen.keys().filter(func(id: StringName) -> bool: return switched_off.has(id))
	check(not saved_only.is_empty() and not saved_seen.has(probe.combo.id), "Saved-combo run uses the saved list")
	check(lab.baseline_run.battles[0].seed_value == edited.battles[0].seed_value, "Both runs use the same seeds")
	check(lab.results_tree.get_root().get_child_count() >= 2, "Results table filled")
	check(lab.results_tree.get_root().get_child(0).get_text(4).ends_with("pp") or lab.results_tree.get_root().get_child(0).get_text(4).contains("pp "), "Win change vs saved shown: %s" % lab.results_tree.get_root().get_child(0).get_text(4))
	lab.group_menu.select(5)
	lab.refresh_results()
	check(lab.results_tree.get_root().get_child_count() == 3, "Grouping by enemy: total + 2 enemies")
	var rate_text: String = probe.item.get_text(5)
	check(not rate_text.is_empty(), "Per-turn rate shown for Lab Probe: %s" % rate_text)

	# A huge Deadeye must move the win rate: edits really reach combat.
	lab.set_entry_text(deadeye, "F → A → A", "+60 damage")
	lab.compare_box.button_pressed = false
	for id in lab.encounter_boxes:
		lab.encounter_boxes[id].button_pressed = id == "hangman"
	lab.count_box.value = 30
	var buffed = lab.run_now()
	var wins := 0
	var turns := 0
	for battle: PlaytestBattle in buffed.battles:
		wins += int(battle.won)
		turns += battle.turns
	check(float(turns) / buffed.battles.size() < 5.0 and wins >= 28, "+60 Deadeye kills Hangman fast (%d/30 wins, %.1f turns)" % [wins, float(turns) / buffed.battles.size()])

	var csv: String = lab.export_csv()
	check(FileAccess.file_exists(csv) and FileAccess.get_file_as_string(csv).split("\n").size() > 30, "CSV export written")
	DirAccess.remove_absolute(csv)
	DirAccess.remove_absolute(csv.trim_suffix(".csv") + "_combos.csv")

	var untouched := true
	for file in DirAccess.get_files_at("res://data/combos"):
		untouched = untouched and saved_files.get(file, "") == FileAccess.get_file_as_string("res://data/combos/" + file)
	check(untouched and saved_files.size() == DirAccess.get_files_at("res://data/combos").size(), "Project combo files unchanged without Save")
	print("Combo lab: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
