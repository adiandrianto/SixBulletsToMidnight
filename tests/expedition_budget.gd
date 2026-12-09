extends SceneTree

## Expedition budget: allocation in the Hideout, cash-only town spending,
## bounty earnings, settlement on every ending, and crash/save safety.

const M := EconomyData.Currency.MONEY
const F := EconomyData.Currency.FAVORS

var failures := 0

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr(why)

func _initialize() -> void:
	run.call_deferred()

func seed_savings(fixture: CampaignFixture, money: int, extra := {}) -> void:
	var career := CampaignData.new()
	career.money = money
	for key: String in extra:
		career.set(key, extra[key])
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	SaveManager.new(fixture.path).save_campaign(career)

func open_hideout(fixture: CampaignFixture) -> Node:
	var game := fixture.game()
	root.add_child(game)
	await process_frame
	return game

func saved(fixture: CampaignFixture) -> CampaignData:
	return SaveManager.new(fixture.path).load_campaign()

func ride_out(manager: RunManager, budget: int) -> void:
	var hideout := manager.current as HuntersHideout
	hideout.budget_spin.value = budget
	(hideout.get_node("%StartHunt") as Button).pressed.emit()

func win(manager: RunManager, contract: BountyData) -> void:
	manager.data.current_offers.assign([contract])
	manager.data.offer_objectives.clear()
	(manager.current as TownHub).contract_selected.emit(contract)
	var combat := manager.current as CombatScreen
	combat.combat_finished.emit(true, 30, combat.duel.pouch)
	await process_frame

func lose(manager: RunManager) -> void:
	var contract := manager.offered[0] if not manager.offered.is_empty() else manager.data.chapter.gang_leader
	(manager.current as TownHub).contract_selected.emit(contract)
	var combat := manager.current as CombatScreen
	combat.combat_finished.emit(false, 0, combat.duel.pouch)
	await process_frame

func run() -> void:
	await selector_checks()
	await spending_and_settlement()
	await showdown_and_victory()
	await abandonment_and_interruption()
	await migration_checks()
	print("Expedition budget failures: ", failures)
	quit(int(failures > 0))

# Hideout selector: savings, $10 steps, max = min(savings, cap), $0 allowed.
func selector_checks() -> void:
	for row in [[0, 0], [35, 30], [70, 70], [500, 100]]:
		var fixture := CampaignFixture.new()
		seed_savings(fixture, row[0])
		var game := await open_hideout(fixture)
		var manager: RunManager = game.get_node("RunManager")
		var hideout := manager.current as HuntersHideout
		check(manager.economy.expedition_budget_cap == 100 and manager.economy.expedition_budget_step == 10, "Cap $100 in $10 steps")
		check(hideout.budget_spin.step == 10 and hideout.budget_spin.min_value == 0 and hideout.max_budget() == row[1], "Savings $%d: max selectable $%d (got %d)" % [row[0], row[1], hideout.max_budget()])
		hideout.budget_spin.value = 9999
		check(hideout.selected_budget() == row[1], "Selection clamps to the maximum")
		var summary: String = hideout.get_node("%BudgetSummary").text
		check(summary.contains("Savings $%d" % row[0]) and summary.contains("Start cash $%d" % row[1]) and summary.contains("Savings left $%d" % (row[0] - row[1])), "Summary: %s" % summary)
		check(not (hideout.get_node("%StartHunt") as Button).disabled, "Can ride out with $%d savings" % row[0])
		if row[0] == 0:
			check(not hideout.budget_spin.editable, "Nothing to allocate with empty savings")
		game.free()
		fixture.clean()
	# Odd amounts are refused by the ledger itself.
	var fixture := CampaignFixture.new()
	seed_savings(fixture, 80)
	var game := await open_hideout(fixture)
	var campaign: CampaignManager = game.get_node("CampaignManager")
	check(campaign.open_expedition(25, 100, 10) == 0 and campaign.open_expedition(90, 100, 10) == 0 and campaign.open_expedition(-10, 100, 10) == 0, "Off-step, over-savings and negative budgets refused")
	check(campaign.data.money == 80 and campaign.data.expedition_id == 0, "Refusals change nothing")
	game.free()
	fixture.clean()

func spending_and_settlement() -> void:
	# Zero budget: town shows $0 and cannot pay cash, even with savings banked.
	var fixture := CampaignFixture.new()
	seed_savings(fixture, 300)
	var game := await open_hideout(fixture)
	var manager: RunManager = game.get_node("RunManager")
	var campaign := manager.campaign
	ride_out(manager, 0)
	var data := manager.data
	check(data and data.expedition_cash == 0 and campaign.data.money == 300 and data.favors == 0, "Zero budget leaves savings untouched; Favors start at 0")
	check(manager.balance(M) == 0 and not manager.can_pay(Vector2i(0, 10), M), "Zero budget cannot pay cash")
	check((manager.current as TownHub).hud.money_label.text == "$0", "Town HUD shows cash, not savings")
	await lose(manager)
	check(campaign.data.money == 300 and campaign.data.expedition_id == 0, "Zero-budget defeat leaves savings as they were")
	(manager.current as RunResult).hideout_requested.emit()
	await process_frame

	# Maximum budget: $100 withdrawn at once and saved.
	ride_out(manager, 100)
	data = manager.data
	check(data.expedition_cash == 100 and campaign.data.money == 200, "Max budget: $100 cash, $200 left in savings")
	var disk := saved(fixture)
	check(disk.money == 200 and disk.expedition_cash == 100 and disk.expedition_id == data.expedition_id, "Withdrawal saved in one step")
	check(manager.balance(M) == 100, "No access to the remaining savings in town")

	# Both payment methods; prices unchanged.
	var town := manager.current as TownHub
	town.navigation.current_tab = TownHub.Service.DOCTOR
	var doctor := town.services.get_child(0) as Doctor
	data.hp = 10
	doctor.payment.money_button.pressed.emit()
	(doctor.get_node("%TreatmentList").get_child(1) as TreatmentCard).pressed.emit()
	check(data.expedition_cash == 40 and campaign.data.money == 200 and data.hp > 10, "Cash pays the $60 treatment; savings untouched")
	check(doctor.get_node("%HealthDisplay").text.contains("$40") and doctor.payment.money_button.text == "Cash $40", "Doctor shows expedition cash")
	check(saved(fixture).expedition_cash == 40, "Cash spend recorded")
	manager.add_favors(3)
	doctor.payment.favors_button.pressed.emit()
	(doctor.get_node("%TreatmentList").get_child(0) as TreatmentCard).pressed.emit()
	check(data.favors == 0 and data.expedition_cash == 40, "Favors pay the 3F treatment; cash untouched")
	doctor.payment.money_button.pressed.emit()
	(doctor.get_node("%TreatmentList").get_child(2) as TreatmentCard).pressed.emit()
	check(data.expedition_cash == 40 and campaign.data.money == 200, "Insufficient cash refused; savings never tapped")
	town.navigation.current_tab = TownHub.Service.GUNSMITH
	var shop := town.services.get_child(0) as Gunsmith
	check(shop.payment.money_button.text == "Cash $40", "Gunsmith and Trinket Shop show expedition cash")
	town.navigation.current_tab = TownHub.Service.BOARD

	# Bounty earnings: regular and lieutenant money joins the cash.
	var easy := preload("uid://rpc313uuxtxd")  # res://run/contracts/drifter.tres
	await win(manager, easy)
	check(data.expedition_cash == 50 and campaign.data.money == 200, "Easy bounty adds $10 cash")
	(manager.current as RewardScreen).choice_requested.emit(-1)
	await win(manager, data.lieutenants[0])
	check(data.expedition_cash == 80 and campaign.data.money == 200, "Lieutenant adds $30 cash")
	(manager.current as RewardScreen).choice_requested.emit(-1)
	check(saved(fixture).expedition_cash == 80, "Earnings recorded")

	# Defeat: unspent cash returns once; Favors reset.
	manager.add_favors(4)
	await lose(manager)
	check(campaign.data.money == 280 and campaign.data.expedition_id == 0 and data.cash_returned == 80 and data.favors == 0, "Defeat returns $80 to savings, Favors reset")
	check((manager.current as RunResult).get_node("%Summary").text.contains("$80 cash back"), "Result shows the cash returned")
	disk = saved(fixture)
	check(disk.money == 280 and disk.expedition_cash == 0 and disk.expedition_id == 0, "Settlement saved")
	# Duplicate settlement and stale ids do nothing.
	manager.settle_run()
	check(campaign.settle_expedition(data.expedition_id) == -1 and campaign.settle_expedition(1) == -1 and campaign.data.money == 280, "No duplicate refund")
	check(not campaign.record_expedition_cash(1, 999) and campaign.data.money == 280, "Settled expedition cannot be written to")
	manager.earn_money(50)
	check(campaign.data.money == 280 and data.expedition_cash == 0, "No earnings after settlement")

	# Retry from the result screen reuses the last allocation, within savings.
	(manager.current as RunResult).retry_requested.emit()
	await process_frame
	check(manager.data.expedition_cash == 100 and campaign.data.money == 180, "Retry takes the previous $100 allocation")
	game.free()
	fixture.clean()

func showdown_and_victory() -> void:
	var fixture := CampaignFixture.new()
	seed_savings(fixture, 60)
	var game := await open_hideout(fixture)
	var manager: RunManager = game.get_node("RunManager")
	var campaign := manager.campaign
	ride_out(manager, 60)
	check(manager.data.expedition_cash == 60 and campaign.data.money == 0, "Insufficient savings: max is all $60")
	var data := manager.data
	manager.add_favors(9)
	var board := (manager.current as TownHub).services.get_child(0) as BountyBoard
	board.leader_button.pressed.emit()
	board.confirm.confirmed.emit()
	var combat := manager.current as CombatScreen
	var members := combat.duel.enemies.size() - 1
	for foe in combat.duel.enemies:
		foe.hp = 0
	combat.combat_finished.emit(true, 20, combat.duel.pouch)
	combat.combat_finished.emit(true, 20, combat.duel.pouch)
	await process_frame
	var showdown := 300 + 150 * members + data.early_bonus_paid.x
	check(manager.current is RunResult and data.status == RunData.Status.VICTORY, "Showdown won")
	check(campaign.data.money == showdown + 60 and data.cash_returned == 60 and data.favors == 0, "Victory: showdown $%d deposited once, $60 cash returned, Favors reset (savings %d)" % [showdown, campaign.data.money])
	check(saved(fixture).money == showdown + 60 and saved(fixture).expedition_id == 0, "Victory settlement saved")
	game.free()
	fixture.clean()

func abandonment_and_interruption() -> void:
	# Abandonment returns the cash and goes to the Hideout.
	var fixture := CampaignFixture.new()
	seed_savings(fixture, 150)
	var game := await open_hideout(fixture)
	var manager: RunManager = game.get_node("RunManager")
	var campaign := manager.campaign
	ride_out(manager, 50)
	manager.pay(Vector2i(0, 20), M)
	manager.abandon_run()
	await process_frame
	check(manager.current is HuntersHideout and campaign.data.money == 130 and campaign.data.expedition_id == 0, "Abandoning returns the $30 left")
	manager.abandon_run()
	check(campaign.data.money == 130, "Abandoning twice pays nothing more")
	# Starting a new run over an active one abandons it first.
	ride_out(manager, 40)
	manager.earn_money(10)
	manager.start_run()
	check(campaign.data.money == 130 - 40 + 50 - 40 and manager.data.expedition_cash == 40, "Restarting settles the old run first (savings %d)" % campaign.data.money)
	# Closing the window mid-run settles too.
	manager.pay(Vector2i(0, 15), M)
	root.get_node("FeedbackManager").quit_confirmed.emit()
	check(campaign.data.money == 100 + 25 and campaign.data.expedition_id == 0, "Closing the game returns the cash")
	game.free()

	# Interrupted run (process killed): refunded once at next launch.
	game = await open_hideout(fixture)
	manager = game.get_node("RunManager")
	ride_out(manager, 100)
	manager.earn_money(30)
	manager.pay(Vector2i(0, 45), M)
	var savings: int = manager.campaign.data.money
	game.free()   # No settlement: simulates a crash after the last save.
	var disk := saved(fixture)
	check(disk.expedition_cash == 85 and disk.expedition_id != 0 and disk.money == savings, "Crash leaves the cash in the ledger")
	game = await open_hideout(fixture)
	campaign = game.get_node("CampaignManager")
	check(campaign.data.money == savings + 85 and campaign.data.expedition_id == 0 and campaign.data.expedition_cash == 0, "Next launch refunds the $85 once")
	check((game.get_node("RunManager").current as HuntersHideout).get_node("%Status").text.contains("Recovered $85"), "Hideout explains the refund")
	game.free()
	game = await open_hideout(fixture)
	check((game.get_node("CampaignManager") as CampaignManager).data.money == savings + 85, "Relaunching again does not refund twice")
	game.free()
	fixture.clean()

func migration_checks() -> void:
	# A version 3 save (no ledger) keeps its savings and gains an empty ledger.
	var fixture := CampaignFixture.new()
	DirAccess.make_dir_recursive_absolute(fixture.directory)
	var file := FileAccess.open(fixture.path, FileAccess.WRITE)
	file.store_string('{"save_version":3,"money":245,"total_attempts":2,"total_victories":1,"hunter_xp":40}')
	file.close()
	var game := await open_hideout(fixture)
	var campaign: CampaignManager = game.get_node("CampaignManager")
	check(campaign.data.money == 245 and campaign.data.expedition_id == 0 and campaign.data.total_attempts == 2, "Version 3 savings preserved")
	game.free()
	var disk := saved(fixture)
	check(disk.money == 245 and disk.save_version == CampaignData.VERSION, "Save rewritten as version %d with savings intact" % CampaignData.VERSION)
	# Damaged ledgers are rejected rather than trusted.
	var storage := SaveManager.new(fixture.path)
	var bad := CampaignData.new()
	bad.expedition_cash = 50
	storage.save_campaign(bad)
	check(storage.load_campaign().expedition_cash == 0, "Cash without an expedition id is rejected as damaged")
	fixture.clean()
