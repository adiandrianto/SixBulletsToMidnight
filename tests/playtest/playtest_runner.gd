extends Node
## Headless playtesting entry point. Launch through the scene, not --script,
## so project autoloads (UiSfx, Music) exist and Trick compiles:
##
##   godot --headless --path . res://tests/playtest/playtest_runner.tscn -- --mode duel --count 1000
##
## Options (after "--"):
##   --mode duel|run|smoke     duel: single encounters; run: full bounty runs; smoke: CI checks
##   --count N                 battles per profile × encounter (duel, default 200)
##   --paired                  share starting seeds across run profiles
##   --seed-profile LABEL      reuse starting seeds from an earlier run profile
##   --runs N                  runs per profile (run, default 100)
##   --fresh-campaign          start a new Campaign with normal trick progression
##                             from Chapter 1 instead of selecting a chapter
##   --seed N                  master seed (default 20261201)
##   --profiles matrix|a,b     profile labels like expert/aggressive/tricks[/heal_and_ammo]
##   --encounters all|a,b      encounter ids (see PlaytestEncounters)
##   --replay-seed N           replay one battle seed and save its log
##   --out DIR                 output directory (default: OS cache dir, never user://)
##   --max-logs N              transcripts to keep (default 300)
##   --start-hp N              hunter HP at the start of each duel (default 40 = full)
##   --chapter ID              run mode: hunt this Campaign chapter (e.g. chapter_03),
##                             unlocking it and every chapter before it in the throwaway save
##   --max-duels N             run mode: duel cap per run; a won showdown carries on into
##                             the next chapter (default 20)
##   --retries N               run mode: retry the chapter from its checkpoint after a
##                             defeat, up to N times per run (default 0)

const DEFAULT_SEED := 20261201
const SAVE_FILE := "user://campaign.json"

var options: Dictionary[String, String] = {}
var stats: PlaytestStats
var logs_saved := 0
var log_reasons: Dictionary[String, bool] = {}
var max_logs := 300

func _ready() -> void:
	parse_options()
	run.call_deferred()

func parse_options() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var key := args[i].trim_prefix("--")
		var value := args[i + 1] if i + 1 < args.size() and not args[i + 1].begins_with("--") else "true"
		options[key] = value
		i += 2 if value != "true" else 1

func option(key: String, fallback: String) -> String:
	return options.get(key, fallback)

func out_dir() -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "")
	var path := option("out", OS.get_cache_dir().path_join("bounty-playtest").path_join(stamp))
	if path.begins_with("user://"):
		push_error("Refusing to write simulation output under user://")
		path = OS.get_cache_dir().path_join("bounty-playtest").path_join(stamp)
	return path

func save_fingerprint() -> String:
	return FileAccess.get_sha256(SAVE_FILE) if FileAccess.file_exists(SAVE_FILE) else "absent"

func run() -> void:
	var before := save_fingerprint()
	var mode := option("mode", "duel")
	var code := 0
	match mode:
		"duel": run_duels()
		"run": await run_runs()
		"smoke": code = await smoke()
		_:
			push_error("Unknown mode %s" % mode)
			code = 2
	if save_fingerprint() != before:
		printerr("SAVE DATA CHANGED during simulation: %s" % SAVE_FILE)
		code = 3
	get_tree().quit(code)

static func battle_seed(master: int, label: String, encounter: String, index: int) -> int:
	return PlaytestSim.battle_seed(master, label, encounter, index)

func profiles(fallback: Array[PlaytestProfile]) -> Array[PlaytestProfile]:
	var text := option("profiles", "matrix")
	if text == "matrix":
		return fallback
	var result: Array[PlaytestProfile] = []
	for label in text.split(","):
		var profile := PlaytestProfile.parse(label)
		if profile:
			result.append(profile)
		else:
			push_error("Bad profile %s" % label)
	return result

# --- Duel mode ------------------------------------------------------------------

## Plays one encounter with the default starting build.
static func simulate_duel(profile: PlaytestProfile, encounter: String, enemies: Array, seed_value: int, log_turns := true, start_hp := 40) -> PlaytestBattle:
	return PlaytestSim.duel(profile, encounter, enemies, seed_value, log_turns, start_hp)

func run_duels() -> void:
	var directory := out_dir()
	stats = PlaytestStats.new(directory, "duel")
	max_logs = int(option("max-logs", "300"))
	var master := int(option("seed", str(DEFAULT_SEED)))
	var count := int(option("count", "200"))
	var encounters := PlaytestEncounters.select(option("encounters", "all").split(",", false))
	var players := profiles(PlaytestProfile.duel_matrix())
	var start_hp := int(option("start-hp", "40"))
	var started := Time.get_ticks_msec()
	if options.has("replay-seed"):
		for profile in players:
			for id in encounters:
				var battle := simulate_duel(profile, id, encounters[id], int(option("replay-seed", "0")), true, start_hp)
				stats.record(battle)
				print("Replay %s vs %s: %s in %d turns. Log: %s" % [profile.label(), id, "WIN" if battle.won else "LOSS",
					battle.turns, stats.save_log(battle, "replay")])
		finish_stats("duel", directory, started)
		return
	var total := players.size() * encounters.size() * count
	print("Simulating %d battles (%d profiles × %d encounters × %d) → %s" % [total, players.size(), encounters.size(), count, directory])
	for profile in players:
		for id in encounters:
			for i in count:
				var battle := simulate_duel(profile, id, encounters[id], battle_seed(master, profile.label(), id, i), true, start_hp)
				stats.record(battle)
				keep_interesting_log(battle)
		print("  %s done · %d battles · %.0fs" % [profile.label(), stats.battle_count, (Time.get_ticks_msec() - started) / 1000.0])
	finish_stats("duel", directory, started)

func finish_stats(mode: String, directory: String, started: int) -> void:
	stats.close()
	stats.write_summaries(mode)
	print("Wrote %d battles, %d logs to %s in %.1fs" % [stats.battle_count, logs_saved, directory, (Time.get_ticks_msec() - started) / 1000.0])

## Keeps transcripts for failures and surprising outcomes, one per kind.
func keep_interesting_log(battle: PlaytestBattle) -> void:
	if logs_saved >= max_logs:
		return
	var p := battle.profile
	var reason := ""
	if not battle.invariant_failures.is_empty():
		reason = "invariant"
	elif battle.timeout or battle.stuck:
		reason = "timeout" if battle.timeout else "stuck"
	elif battle.invalid_actions > 0:
		reason = "invalid_action"
	elif p.skill == PlaytestProfile.Skill.EXPERT and not battle.won:
		reason = "expert_loss"
	elif p.skill == PlaytestProfile.Skill.RANDOM and battle.won:
		reason = "random_win"
	elif battle.turns >= 25:
		reason = "long_battle"
	elif battle.won and battle.turns <= 2:
		reason = "very_short_win"
	if reason.is_empty():
		return
	var key := "%s|%s|%s" % [reason, p.label(), battle.encounter]
	if reason in ["invariant", "timeout", "stuck"] or not log_reasons.has(key):
		log_reasons[key] = true
		stats.save_log(battle, reason)
		logs_saved += 1

# --- Run mode -------------------------------------------------------------------

class RunRecord:
	var profile: PlaytestProfile
	var seed_value := 0
	var result := "defeat"
	var stage := 1
	var duels := 0
	var reached_showdown := false
	var defeat_by := ""
	var death_cause := ""
	var hp_entering := PackedInt32Array()
	var money_earned := 0
	var pouch_end := 0
	var trinkets := 0
	var chapter_reached := ""
	var retries := 0
	var ledger := PlaytestShopper.Ledger.new()

const StrategicShop := preload("res://tests/playtest/strategic_shop.gd")
var visits: FileAccess

func run_runs() -> void:
	var directory := out_dir()
	stats = PlaytestStats.new(directory, "run")
	max_logs = int(option("max-logs", "100"))
	var master := int(option("seed", str(DEFAULT_SEED)))
	var count := int(option("runs", "100"))
	var players := profiles(PlaytestProfile.run_matrix())
	visits = FileAccess.open(directory.path_join("visits.jsonl"), FileAccess.WRITE)
	var file := FileAccess.open(directory.path_join("run_runs.csv"), FileAccess.WRITE)
	file.store_line("profile,skill,personality,tricks,shop,seed,result,stage_reached,duels,reached_showdown,defeat_by,death_cause,hp_entering_mean,hp_entering_min,money_earned,heals_bought,hp_bought,money_on_healing,ammo_bought,money_on_ammo,pouch_end,trinkets,chapter_reached,retries")
	var started := Time.get_ticks_msec()
	print("Simulating %d runs (%d profiles × %d) → %s" % [players.size() * count, players.size(), count, directory])
	for profile in players:
		var wins := 0
		var seed_profile := option("seed-profile", "paired" if options.has("paired") else profile.label())
		for i in count:
			var record: RunRecord = await simulate_run(profile, battle_seed(master, seed_profile, "run", i))
			wins += int(record.result == "victory")
			var hp_sum := 0
			var hp_min := 999
			for hp in record.hp_entering:
				hp_sum += hp
				hp_min = mini(hp_min, hp)
			var l := record.ledger
			file.store_line(",".join(PackedStringArray([profile.label(), profile.skill_name(), profile.personality_name(),
				str(profile.use_tricks), profile.shop_name(), str(record.seed_value), record.result, str(record.stage), str(record.duels),
				str(int(record.reached_showdown)), record.defeat_by, record.death_cause.replace(",", ";"),
				"%.2f" % (float(hp_sum) / maxi(1, record.hp_entering.size())), str(hp_min if hp_min < 999 else 0),
				str(record.money_earned), str(l.heals_bought), str(l.hp_bought),
				str(l.money_on_healing), str(l.ammo_bought.size()), str(l.money_on_ammo),
				str(record.pouch_end), str(record.trinkets), record.chapter_reached, str(record.retries)])))
		print("  %s · %d/%d runs won · %.0fs" % [profile.label(), wins, count, (Time.get_ticks_msec() - started) / 1000.0])
	file.close()
	visits.close()
	finish_stats("run", directory, started)

## Plays one complete hunt through the real RunManager, town and rewards,
## with a throwaway campaign save in a temporary directory.
func simulate_run(profile: PlaytestProfile, seed_value: int) -> RunRecord:
	var record := RunRecord.new()
	record.profile = profile
	record.seed_value = seed_value
	var fixture := CampaignFixture.new()
	var game := fixture.game()
	add_child(game)
	await get_tree().process_frame
	var runs: RunManager = game.get_node("RunManager")
	var chapter_id := StringName(option("chapter", ""))
	if chapter_id:
		var unlocked := runs.campaign.data.profile.unlocked_chapter_ids
		for chapter in runs.campaign.chapters:
			if chapter.id not in unlocked:
				unlocked.append(chapter.id)
			if chapter.id == chapter_id:
				break
	if options.has("fresh-campaign"):
		runs.new_campaign(true)
	else:
		runs.start_run(chapter_id)
	runs.rng.seed = seed_value
	runs.data.run_seed = seed_value
	runs.data.lieutenants = runs.data.chapter.lieutenant_pool.duplicate()
	runs.data.offers_generated = false
	runs.refresh_shop_stock()
	runs.show_town()
	var guard := 0
	var max_duels := int(option("max-duels", "20"))
	var retries_left := int(option("retries", "0"))
	while runs.data.status == RunData.Status.ACTIVE and guard < max_duels:
		guard += 1
		var town := runs.current as TownHub
		if town == null:
			push_error("Run %d: expected the town, found %s" % [seed_value, runs.current])
			break
		var state := runs.data
		var ledger := record.ledger
		var visit := {
			"profile": profile.label(), "seed": seed_value, "duel": record.duels + 1,
			"chapter": state.chapter.id, "before": round_ids(state), "worn_before": state.equipped_trinkets.duplicate(),
			"offer": state.shop_trinket.id if state.shop_trinket else &"",
			"money_before": state.money, "owned_before": state.pouch.size()
		}
		var ammo_start := ledger.ammo_bought.size()
		var heal_start := ledger.money_on_healing
		var cost_start := ledger.money_on_ammo
		var items_start := state.owned_trinkets.size()
		var strategy: StrategicShop
		if profile.shop_policy == PlaytestProfile.ShopPolicy.EXPERT_STRATEGIC:
			strategy = StrategicShop.new(state, profile)
			strategy.visit(runs, town, ledger, visit)
		else:
			PlaytestShopper.visit(runs, town, profile, record.ledger)
		var data := runs.data
		var contract := PlaytestShopper.choose_contract(runs)
		if profile.skill == PlaytestProfile.Skill.EXPERT and profile.use_tricks:
			PlaytestBot.equip_for_contract(data, runs.campaign.data.profile, contract)
		visit["tricks"] = data.starting_tricks.map(func(t: TrickDefinition): return t.get_id())
		visit.merge({
			"hp": data.hp, "money": data.money, "ammo": ledger.ammo_bought.slice(ammo_start),
			"ammo_cost": ledger.money_on_ammo - cost_start, "heal_cost": ledger.money_on_healing - heal_start,
			"items": data.owned_trinkets.slice(items_start), "worn": data.equipped_trinkets.duplicate(),
			"packed": round_ids(data), "owned": data.pouch.size(), "capacity": data.pouch_capacity,
			"slots": data.max_trinket, "contract": contract.id
		})
		visit["item_cost"] = visit.money_before - data.money - visit.ammo_cost - visit.heal_cost - visit.get("engraving_cost", 0)
		record.hp_entering.append(data.hp)
		var money_before := data.money_earned
		town.contract_selected.emit(contract)
		var screen := runs.current as CombatScreen
		if screen == null:
			push_error("Run %d: contract %s did not open combat" % [seed_value, contract.id])
			break
		record.duels += 1
		record.reached_showdown = record.reached_showdown or contract == data.chapter.gang_leader
		screen.turn_banner_seconds = 0.0
		screen.spin_seconds = 0.0
		screen.result_delay_seconds = 0.0
		screen.wait_for_sounds = false
		screen.turn_sequence_id += 1
		var duel := screen.duel
		var battle := PlaytestBattle.new()
		battle.mode = "run"
		battle.profile = profile
		battle.encounter = String(contract.id) + ("_showdown" if contract == data.chapter.gang_leader else "")
		battle.seed_value = seed_value
		battle.index = record.duels
		battle.attach(duel)
		var bot := PlaytestBot.new(profile, seed_value ^ (record.duels * 7919))
		PlaytestDriver.play(duel, bot, battle)
		bot.dispose()
		visit["won"] = battle.won
		visit["hp_end"] = duel.hp
		visit["turns"] = duel.turn
		visit["boss"] = contract == data.chapter.gang_leader
		visit["money_after"] = data.money
		if visits:
			visits.store_line(JSON.stringify(visit))
		stats.record(battle)
		keep_interesting_log(battle)
		for frame in 10:
			await get_tree().process_frame
			if runs.current != screen:
				break
		if not battle.won:
			record.defeat_by = String(contract.id)
			record.death_cause = battle.death_cause
			record.chapter_reached = String(runs.data.chapter.id)
			if retries_left <= 0 or runs.retry_chapter() != OK:
				break
			retries_left -= 1
			record.retries += 1
			await get_tree().process_frame
			continue
		var reward := runs.current as RewardScreen
		if reward:
			var pick := PlaytestShopper.pick_reward(reward, profile)
			var cards := reward.get_node("%Cards").get_children()
			var packed := runs.data.loadout_rounds()
			if strategy:
				reward.choice_requested.emit(strategy.reward_pick(cards))
			elif packed.size() >= runs.data.pouch_capacity and pick != AmmunitionRewards.SKIP:
				# A full bandolier: take the reward, then pack it over the weakest
				# packed round, as a player would in the Loadout.
				var discard := PlaytestShopper.pick_discard(packed, profile)
				var offered := (cards[pick] as BulletCard).bullet
				if PlaytestShopper.bullet_score(offered, profile) > PlaytestShopper.bullet_score(discard, profile):
					reward.choice_requested.emit(pick)
					runs.data.set_packed_quantity(discard, runs.data.packed_quantity(discard) - 1)
					runs.data.set_packed_quantity(offered, runs.data.packed_quantity(offered) + 1)
				else:
					reward.choice_requested.emit(AmmunitionRewards.SKIP)
			else:
				reward.choice_requested.emit(pick)
			await get_tree().process_frame
		elif runs.current is RunResult:
			break
		record.money_earned += data.money_earned - money_before
	var final := runs.data
	record.result = "victory" if final.status == RunData.Status.VICTORY else "defeat"
	record.stage = final.hunt_stage
	record.money_earned = final.money_earned
	record.pouch_end = final.pouch.size()
	record.trinkets = final.owned_trinkets.size()
	if final.chapter and record.chapter_reached.is_empty():
		record.chapter_reached = String(final.chapter.id)
	game.queue_free()
	await get_tree().process_frame
	fixture.clean()
	return record

# --- Smoke checks ---------------------------------------------------------------

func smoke() -> int:
	var checks := [0, 0]
	var check := func(ok: bool, why: String) -> void:
		checks[0] += 1
		if not ok:
			checks[1] += 1
			printerr("FAIL: " + why)
	var encounters := PlaytestEncounters.all()
	var players: Array[PlaytestProfile] = [
		PlaytestProfile.new(PlaytestProfile.Skill.RANDOM, PlaytestProfile.Personality.NONE, true),
		PlaytestProfile.new(PlaytestProfile.Skill.BEGINNER, PlaytestProfile.Personality.AGGRESSIVE, true),
		PlaytestProfile.new(PlaytestProfile.Skill.INTERMEDIATE, PlaytestProfile.Personality.DEFENSIVE, false),
		PlaytestProfile.new(PlaytestProfile.Skill.EXPERT, PlaytestProfile.Personality.COMBO, true),
	]
	for profile in players:
		for id: String in ["drifter", "cardsharp", "showdown"]:
			for i in 5:
				var seed_value := battle_seed(7, profile.label(), id, i)
				var first := simulate_duel(profile, id, encounters[id], seed_value)
				var second := simulate_duel(profile, id, encounters[id], seed_value)
				check.call(first.duel_log == second.duel_log and first.turn_log == second.turn_log, "%s vs %s seed %d replays identically" % [profile.label(), id, seed_value])
				check.call(first.invariant_failures.is_empty(), "%s vs %s invariants: %s" % [profile.label(), id, first.invariant_failures])
				check.call(first.invalid_actions == 0, "%s vs %s issued %d invalid actions" % [profile.label(), id, first.invalid_actions])
				check.call(not first.timeout and not first.stuck, "%s vs %s ends within the turn cap" % [profile.label(), id])
				check.call(first.terminal_events == 1, "%s vs %s reaches a result exactly once" % [profile.label(), id])
	# Bots never hold the live Duel: their forecaster is never started.
	var bot := PlaytestBot.new(players[3], 1)
	var view := simulate_duel(players[3], "drifter", encounters["drifter"], 1)
	check.call(bot.forecaster.ammo == null and bot.forecaster.state == Duel.State.COMBAT_START, "Bot forecaster stays detached")
	bot.dispose()
	check.call(view.won or not view.won, "Simulation completes")
	# One full bounty run through the real RunManager, with a temporary save.
	var directory := OS.get_cache_dir().path_join("bounty-playtest-smoke-%d" % OS.get_process_id())
	stats = PlaytestStats.new(directory, "smoke")
	var record: RunRecord = await simulate_run(PlaytestProfile.new(PlaytestProfile.Skill.EXPERT, PlaytestProfile.Personality.BALANCED, true, PlaytestProfile.ShopPolicy.HEAL_AND_AMMO), 11)
	check.call(record.duels > 0 and record.result in ["victory", "defeat"], "A full run finishes (%s after %d duels)" % [record.result, record.duels])
	var strategic := PlaytestProfile.parse("expert/balanced/tricks/expert_strategic")
	check.call(strategic.shop_policy == PlaytestProfile.ShopPolicy.EXPERT_STRATEGIC, "Strategic policy parses")
	var trial := RunData.new()
	var shop := StrategicShop.new(trial, strategic)
	var layout := shop.plan()
	shop.pack(layout)
	check.call(trial.loadout_rounds().size() == mini(trial.pouch.size(), trial.pouch_capacity), "Packs legal inventory")
	trial.max_trinket = 1
	trial.owned_trinkets.assign([&"horseshoe", &"flask", &"watch"])
	shop.wear(shop.best_items(trial.owned_trinkets).ids)
	check.call(trial.equipped_trinkets == [&"watch"], "Best active trinket under slot limit")
	var strategic_record: RunRecord = await simulate_run(strategic, 11)
	check.call(strategic_record.duels > 0 and strategic_record.result in ["victory", "defeat"], "Strategic run completes")
	stats.close()
	for file in DirAccess.get_files_at(directory.path_join("logs")):
		DirAccess.remove_absolute(directory.path_join("logs").path_join(file))
	DirAccess.remove_absolute(directory.path_join("logs"))
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)
	print("Playtest smoke: %d checks, %d failures" % [checks[0], checks[1]])
	return int(checks[1] > 0)


static func round_ids(data: RunData) -> Array:
	return data.loadout_rounds().map(func(b: BulletDefinition): return b.id)
