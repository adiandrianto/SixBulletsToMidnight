extends Node
## Retries: new luck each time, and the Doctor's help after several defeats.
## godot --headless --path . res://tests/retry_help.tscn

var checks := 0
var failures := 0
var fixture := CampaignFixture.new()

func _ready() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + what)

func lose(runs: RunManager) -> void:
	(runs.current as TownHub).contract_selected.emit(runs.offered[0])
	var screen := runs.current as CombatScreen
	screen.combat_finished.emit(false, 0, screen.duel.pouch)
	for i in 3:
		await get_tree().process_frame

func entry(runs: RunManager) -> Dictionary:
	return runs.campaign.data.campaign.chapter_checkpoint

func run() -> void:
	var game := fixture.game()
	add_child(game)
	await get_tree().process_frame
	var runs: RunManager = game.get_node("RunManager")
	var deaths := runs.economy.retry_help_deaths
	var bonus := runs.economy.retry_help_max_hp
	check(runs.new_campaign(true) == OK, "Campaign starts")
	var max_hp := runs.data.max_hp
	var seeds := {}
	var boards := {}
	for i in deaths:
		await lose(runs)
		var last := i == deaths - 1
		check(int(entry(runs).get("deaths", 0)) == i + 1, "Defeat %d counted" % (i + 1))
		check(runs.data.help_next == last, "Help announced only before the helped retry (%d)" % (i + 1))
		check(runs.retry_chapter() == OK, "Retry %d" % (i + 1))
		seeds[entry(runs).rng] = true
		boards[str(runs.offered.map(func(b: BountyData): return b.id)) + str(runs.data.shop_stock.map(func(o: AmmunitionOffer): return o.bullet.id))] = true
		check(runs.data.max_hp == max_hp + (bonus if last else 0), "Max HP after retry %d" % (i + 1))
	check(seeds.size() == deaths, "Every retry has its own seed")
	check(boards.size() > 1, "Board and stock change between retries")
	check(runs.data.hp == max_hp + bonus and runs.data.chapter_help == bonus, "Help also fills the new HP")
	# Quit to the menu and continue: same help, same luck, no second gift.
	var board := runs.offered.duplicate()
	var stock := runs.data.shop_stock.map(func(o: AmmunitionOffer): return o.bullet.id)
	runs.return_to_menu(runs.current)
	check(runs.continue_campaign() == OK and runs.data.max_hp == max_hp + bonus, "Continue keeps the help")
	check(runs.offered == board and runs.data.shop_stock.map(func(o: AmmunitionOffer): return o.bullet.id) == stock, "Continue keeps the retry's board and stock")
	await lose(runs)
	check(not runs.data.help_next and runs.retry_chapter() == OK and runs.data.max_hp == max_hp + bonus, "Not again right after")
	var disk := SaveManager.new(fixture.path).load_campaign()
	check(disk != null and int(disk.campaign.chapter_checkpoint.get("help", 0)) == bonus and int(disk.campaign.chapter_checkpoint.get("deaths", 0)) == deaths + 1, "Saved with the chapter")
	# It comes back after every three further defeats, up to its limit.
	var expected := bonus
	for i in range(deaths + 2, deaths * (runs.economy.retry_help_times + 2) + 1):
		await lose(runs)
		var due := i % deaths == 0 and i / deaths <= runs.economy.retry_help_times
		check(runs.data.help_next == due, "Help announced on defeat %d: %s" % [i, due])
		check(runs.retry_chapter() == OK, "Retry %d" % i)
		expected += bonus if due else 0
		check(runs.data.chapter_help == expected and runs.data.max_hp == max_hp + expected, "Help after defeat %d is %d" % [i, expected])
	check(expected == bonus * runs.economy.retry_help_times, "Help stops at its limit")
	# Beating the boss hands it back, then pays the usual +3.
	for elite in runs.data.lieutenants:
		runs.data.defeated_lieutenant_ids.append(elite.id)
	runs.show_town()
	(runs.current as TownHub).contract_selected.emit(runs.data.chapter.gang_leader)
	var screen := runs.current as CombatScreen
	screen.combat_finished.emit(true, runs.data.max_hp, screen.duel.pouch)
	for i in 3:
		await get_tree().process_frame
	check(runs.data.max_hp == max_hp + RewardRules.BOSS_MAX_HP and runs.data.hp <= runs.data.max_hp and runs.data.chapter_help == 0, "Help ends with the chapter")
	var choices := (runs.current as RewardScreen).choices
	check(choices.filter(func(c: RewardChoice): return c.kind == RewardChoice.Kind.TRINKET).size() == RewardRules.FIRST_BOSS_TRINKETS, "First boss offers a choice of trinkets")
	check(choices.all(func(c: RewardChoice): return c.trinket == null or c.trinket.id != &"casing"), "Copper Casing waits for chapter 2")
	check(choices.any(func(c: RewardChoice): return c.bullet and c.bullet.rarity == BulletDefinition.Rarity.UNCOMMON), "First boss offers an Uncommon round")
	(runs.current as RewardScreen).choice_requested.emit(-1)
	for i in 2:
		await get_tree().process_frame
	check(int(entry(runs).get("deaths", 0)) == 0 and int(entry(runs).get("help", 0)) == 0, "A new chapter starts with a clean count")
	var gambler := DuelCatalog.bullet_by_id("7")
	check(gambler.amount == 1 and gambler.secondary == 3 and "1–3 TP" in gambler.description, "Gambler's Round restores 1-3 TP")
	game.queue_free()
	await get_tree().process_frame
	fixture.clean()
	print("Retry help: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))
