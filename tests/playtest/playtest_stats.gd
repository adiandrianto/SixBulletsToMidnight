class_name PlaytestStats
extends RefCounted
## Streams per-battle rows to CSV and keeps the aggregates for summaries.

## Combo ids exported as columns: the game's active combos.
static var COMBO_IDS: Array[StringName] = _active_combo_ids()

static func _active_combo_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for combo in ComboResolver.ACTIVE_COMBOS.combos:
		if combo.id not in ids:
			ids.append(combo.id)
	return ids
const TRICKS := ["Switcheroo", "Quick Load", "Eject", "Chamber Reroll", "Speed Loader", "Fan the Hammer", "Wild Chamber", "Steady Hand", "Grease", "Reverse Spin"]

class Group:
	var profile: PlaytestProfile
	var encounter := ""
	var battles := 0
	var wins := 0
	var timeouts := 0
	var stuck := 0
	var invalid := 0
	var invariant_failures := 0
	var turns := PackedInt32Array()
	var hp_end_wins := PackedInt32Array()
	var sums: Dictionary[String, float] = {}
	var combos: Dictionary[StringName, int] = {}
	var combo_battles: Dictionary[StringName, int] = {}
	var tricks: Dictionary[String, int] = {}
	var deaths: Dictionary[String, int] = {}

	func add(battle: PlaytestBattle) -> void:
		battles += 1
		wins += int(battle.won)
		timeouts += int(battle.timeout)
		stuck += int(battle.stuck)
		invalid += battle.invalid_actions
		invariant_failures += int(not battle.invariant_failures.is_empty())
		turns.append(battle.turns)
		if battle.won:
			hp_end_wins.append(battle.hp_end)
		for key: String in PlaytestStats.SUM_FIELDS:
			sums[key] = sums.get(key, 0.0) + float(battle.get(key))
		sums["combos"] = sums.get("combos", 0.0) + battle.combo_total()
		for id in battle.combos:
			combos[id] = combos.get(id, 0) + battle.combos[id]
			combo_battles[id] = combo_battles.get(id, 0) + 1
		for title in battle.trick_counts:
			tricks[title] = tricks.get(title, 0) + battle.trick_counts[title]
		if not battle.won:
			deaths[battle.death_cause] = deaths.get(battle.death_cause, 0) + 1

	func means() -> Dictionary:
		var result := {}
		for key in sums:
			result[key] = mean(key)
		return result

	func mean(key: String) -> float:
		return sums.get(key, 0.0) / maxf(1.0, battles)

const SUM_FIELDS := ["damage_dealt", "damage_received", "damage_from_attacks", "damage_from_counter", "damage_from_poison", "damage_from_burn",
	"player_blocked", "enemy_blocked", "healed", "tp_regen", "tp_volley", "tp_spent", "shots", "misfires", "jams", "golden_shots", "tricks_used"]

var out_dir := ""
var battle_file: FileAccess
var groups: Dictionary[String, Group] = {}
## profile label -> bullet id -> [fired, golden, damage, block, healing, tp, status]
var bullets: Dictionary[String, Dictionary] = {}
var battle_count := 0

func _init(directory: String, mode: String) -> void:
	out_dir = directory
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("logs"))
	battle_file = FileAccess.open(out_dir.path_join("%s_battles.csv" % mode), FileAccess.WRITE)
	var header := PackedStringArray(["mode", "profile", "skill", "personality", "tricks", "shop", "encounter", "seed", "won",
		"turns", "hp_start", "hp_end", "max_hp", "timeout", "stuck", "invalid_actions", "invariant_failures", "death_cause", "combos"])
	header.append_array(PackedStringArray(SUM_FIELDS))
	for id in COMBO_IDS:
		header.append("combo_%s" % id)
	for title: String in TRICKS:
		header.append("trick_%s" % title.to_snake_case())
	battle_file.store_line(",".join(header))

func record(battle: PlaytestBattle) -> void:
	battle_count += 1
	var p := battle.profile
	var row := PackedStringArray([battle.mode, p.label(), p.skill_name(), p.personality_name(), str(p.use_tricks), p.shop_name(),
		battle.encounter, str(battle.seed_value), str(int(battle.won)), str(battle.turns), str(battle.hp_start), str(battle.hp_end),
		str(battle.max_hp), str(int(battle.timeout)), str(int(battle.stuck)), str(battle.invalid_actions),
		str(battle.invariant_failures.size()), battle.death_cause.replace(",", ";"), str(battle.combo_total())])
	for key: String in SUM_FIELDS:
		row.append(str(battle.get(key)))
	for id in COMBO_IDS:
		row.append(str(battle.combos.get(id, 0)))
	for title: String in TRICKS:
		row.append(str(battle.trick_counts.get(title, 0)))
	battle_file.store_line(",".join(row))
	for key in [p.label() + "|" + battle.encounter, p.label() + "|ALL"]:
		if not groups.has(key):
			var group := Group.new()
			group.profile = p
			group.encounter = key.get_slice("|", 1)
			groups[key] = group
		groups[key].add(battle)
	var per_profile: Dictionary = bullets.get(p.label(), {})
	for id in battle.bullets:
		var stats: PackedInt32Array = per_profile.get(id, PackedInt32Array([0, 0, 0, 0, 0, 0, 0]))
		var add := battle.bullets[id]
		for i in stats.size():
			stats[i] += add[i]
		per_profile[id] = stats
	bullets[p.label()] = per_profile

## Saves a reproducible turn-by-turn transcript.
func save_log(battle: PlaytestBattle, reason: String) -> String:
	var name := "%s__%s__%s__%d.txt" % [reason, battle.profile.label().replace("/", "-"), battle.encounter, battle.seed_value]
	var file := FileAccess.open(out_dir.path_join("logs").path_join(name), FileAccess.WRITE)
	file.store_line("Reason: %s" % reason)
	file.store_line("Profile: %s · Encounter: %s · Seed: %d · Result: %s in %d turns · HP %d/%d" % [battle.profile.label(),
		battle.encounter, battle.seed_value, "WIN" if battle.won else "LOSS (%s)" % battle.death_cause, battle.turns, battle.hp_end, battle.max_hp])
	file.store_line("Replay: --mode duel --profiles %s --encounters %s --replay-seed %d" % [battle.profile.label(), battle.encounter, battle.seed_value])
	if not battle.invariant_failures.is_empty():
		file.store_line("Invariant failures:\n  " + "\n  ".join(battle.invariant_failures))
	file.store_line("\n== Turn snapshots and bot actions ==")
	file.store_line("\n".join(battle.turn_log))
	file.store_line("\n== Combat log ==")
	file.store_line("\n".join(battle.duel_log))
	return name

func close() -> void:
	battle_file.close()

static func percentile(values: PackedInt32Array, q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var position := q * (sorted.size() - 1)
	var low := floori(position)
	var high := mini(low + 1, sorted.size() - 1)
	return lerpf(sorted[low], sorted[high], position - low)

## 95% Wilson score interval for a win rate.
static func wilson(wins: int, n: int) -> Vector2:
	if n == 0:
		return Vector2.ZERO
	var z := 1.96
	var p := float(wins) / n
	var denominator := 1.0 + z * z / n
	var centre := (p + z * z / (2.0 * n)) / denominator
	var margin := z * sqrt(p * (1.0 - p) / n + z * z / (4.0 * n * n)) / denominator
	return Vector2(centre - margin, centre + margin)

func write_summaries(mode: String) -> void:
	var csv := FileAccess.open(out_dir.path_join("%s_summary.csv" % mode), FileAccess.WRITE)
	var columns := PackedStringArray(["profile", "skill", "personality", "tricks", "shop", "encounter", "battles", "wins", "win_rate",
		"win_ci_low", "win_ci_high", "turns_mean", "turns_median", "turns_p10", "turns_p90", "turns_p95", "hp_end_wins_mean",
		"hp_end_wins_median", "combos_per_battle", "timeouts", "stuck", "invalid_actions", "battles_with_invariant_failures"])
	for key: String in SUM_FIELDS:
		columns.append(key + "_mean")
	for id in COMBO_IDS:
		columns.append("combo_%s_per_battle" % id)
	csv.store_line(",".join(columns))
	var json_groups := []
	for key in groups:
		var g := groups[key]
		var p := g.profile
		var ci := wilson(g.wins, g.battles)
		var turn_sum := 0
		for t in g.turns:
			turn_sum += t
		var hp_sum := 0
		for h in g.hp_end_wins:
			hp_sum += h
		var row := PackedStringArray([p.label(), p.skill_name(), p.personality_name(), str(p.use_tricks), p.shop_name(), g.encounter,
			str(g.battles), str(g.wins), "%.4f" % (float(g.wins) / g.battles), "%.4f" % ci.x, "%.4f" % ci.y,
			"%.2f" % (float(turn_sum) / g.battles), "%.1f" % percentile(g.turns, 0.5), "%.1f" % percentile(g.turns, 0.1),
			"%.1f" % percentile(g.turns, 0.9), "%.1f" % percentile(g.turns, 0.95),
			"%.2f" % (float(hp_sum) / maxi(1, g.hp_end_wins.size())), "%.1f" % percentile(g.hp_end_wins, 0.5),
			"%.3f" % (g.sums.get("combos", 0.0) / g.battles), str(g.timeouts), str(g.stuck), str(g.invalid), str(g.invariant_failures)])
		for field: String in SUM_FIELDS:
			row.append("%.3f" % g.mean(field))
		for id in COMBO_IDS:
			row.append("%.4f" % (float(g.combos.get(id, 0)) / g.battles))
		csv.store_line(",".join(row))
		json_groups.append({
			"profile": p.label(), "skill": p.skill_name(), "personality": p.personality_name(), "tricks": p.use_tricks,
			"shop": p.shop_name(), "encounter": g.encounter, "battles": g.battles, "wins": g.wins,
			"win_rate": float(g.wins) / g.battles, "win_ci95": [ci.x, ci.y],
			"turns": {"mean": float(turn_sum) / g.battles, "median": percentile(g.turns, 0.5), "p10": percentile(g.turns, 0.1),
				"p90": percentile(g.turns, 0.9), "p95": percentile(g.turns, 0.95)},
			"hp_end_wins": {"mean": float(hp_sum) / maxi(1, g.hp_end_wins.size()), "median": percentile(g.hp_end_wins, 0.5)},
			"means": g.means(),
			"combo_activations": g.combos, "battles_with_combo": g.combo_battles, "trick_uses": g.tricks, "death_causes": g.deaths,
			"timeouts": g.timeouts, "stuck": g.stuck, "invalid_actions": g.invalid, "battles_with_invariant_failures": g.invariant_failures,
		})
	csv.close()
	var bullet_csv := FileAccess.open(out_dir.path_join("%s_ammunition.csv" % mode), FileAccess.WRITE)
	bullet_csv.store_line("profile,bullet_id,bullet,category,fired,golden,damage,block,healing,tp,status_stacks")
	for label in bullets:
		for id: int in bullets[label]:
			var stats: PackedInt32Array = bullets[label][id]
			var definition := DuelCatalog.bullet_by_id(str(id))
			var title := definition.title if definition else str(id)
			var category: String = BulletDefinition.Category.keys()[definition.category] if definition else "?"
			bullet_csv.store_line("%s,%d,%s,%s,%s" % [label, id, title, category, ",".join(PackedStringArray(Array(stats).map(str)))])
	bullet_csv.close()
	var json := FileAccess.open(out_dir.path_join("%s_summary.json" % mode), FileAccess.WRITE)
	json.store_string(JSON.stringify({"mode": mode, "battles": battle_count, "groups": json_groups}, "  "))
	json.close()
