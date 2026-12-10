class_name RunManager
extends Node

## Decides which screen comes next in a run and applies encounter results.
## Money and Favors live in RunWallet; screen swapping lives in ScreenRouter.

signal money_changed(balance: int)
signal favors_changed(balance: int)
signal hp_changed(hp: int)
signal run_finished(run: RunData)

const STOCK_COUNTS: Dictionary[BulletDefinition.Rarity, int] = {
	BulletDefinition.Rarity.COMMON: 3,
	BulletDefinition.Rarity.UNCOMMON: 2,
	BulletDefinition.Rarity.RARE: 1,
}
const Currency := EconomyData.Currency
const UiSfxPlayer := preload("uid://mbu8saa7k4j3")  # res://sounds/ui_sfx.gd
const HIDEOUT := preload("uid://cm52u13dnl680")  # res://hideout/hideout.tscn
const TOWN := preload("uid://6y8pnvtsngoi")  # res://run/town/town_hub.tscn
const COMBAT := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn
const PRACTICE := preload("uid://gp3dc8adpep2")  # res://tutorial/tutorial_screen.tscn
const RESULT := preload("uid://btjlli41hckxj")  # res://run/run_result.tscn
const REWARD := preload("uid://fupkhf4gspp3")  # res://run/rewards/reward_screen.tscn
const OBJECTIVE_TRACKER := preload("uid://c7qlxnqk6hvie")  # res://objectives/objective_tracker.tscn

@export var objectives: Array[BountyObjectiveData] = [
	preload("uid://x1oao5h58t4a"),  # res://objectives/combos.tres
	preload("uid://d3kjr8jelxerc"),  # res://objectives/turns.tres
	preload("uid://bs5q0piel2fcq"),  # res://objectives/block.tres
	preload("uid://o437fycabl7n"),  # res://objectives/hp_loss.tres
	preload("uid://5dduu6y1lupf"),  # res://objectives/golden.tres
	preload("uid://uasw8xxmevqr"),  # res://objectives/tricks.tres
	preload("uid://cpwo28u0sxtbh"),  # res://objectives/combo_discipline.tres
]
## Rewards and prices for both currencies.
@export var economy: EconomyData = preload("uid://cwqhm18bsmpaj")  # res://run/economy/default_economy.tres
## Combat rules shared with every Duel (slots, volley length).
@export var duel_config: DuelConfig = DuelConfig.default_config()

var data: RunData
var wallet: RunWallet
var router: ScreenRouter
var rng := RandomNumberGenerator.new()
## Allocation for runs started without the Hideout selector (e.g. Retry):
## the last chosen amount, limited to what savings allow at the time.
var planned_budget := 0

## The screen currently shown (see ScreenRouter).
var current: Node:
	get: return router.current if router else null
var offered: Array[BountyData]:
	get: return data.current_offers

@onready var container: Node = $"../SceneContainer"
@onready var campaign: CampaignManager = $"../CampaignManager"


func _ready() -> void:
	router = ScreenRouter.new(container)
	FeedbackManager.quit_confirmed.connect(save_before_quit)
	campaign.money_changed.connect(money_changed.emit)
	if container.is_node_ready():
		open_campaign()
	else:
		container.ready.connect(open_campaign, CONNECT_ONE_SHOT)


func _process(delta: float) -> void:
	if is_active() and not get_tree().paused:
		data.elapsed_seconds += delta


func is_active() -> bool:
	return data != null and data.status == RunData.Status.ACTIVE


func replace_scene(next: Node) -> void:
	router.show(next)


# --- Screens ----------------------------------------------------------------------

func show_hideout() -> void:
	if is_active():
		return
	data = null
	wallet = null
	Music.stop_music()
	router.open(HIDEOUT, setup_hideout, bind_hideout)


func setup_hideout(hideout: HuntersHideout) -> void:
	hideout.campaign = campaign
	hideout.economy = economy
	if campaign.data.expedition_id != 0:
		hideout.resume_chapter = campaign.find_chapter(campaign.data.checkpoint.get("chapter", ""))
	hideout.initial_budget = mini(planned_budget, max_budget())


func bind_hideout(hideout: HuntersHideout) -> void:
	hideout.hunt_requested.connect(start_from_hideout.bind(hideout))
	hideout.practice_requested.connect(start_practice.bind(hideout))


func start_practice(screen: HuntersHideout) -> void:
	if not router.is_current(screen) or data != null:
		return
	router.open(PRACTICE, setup_practice)


func setup_practice(practice: TutorialScreen) -> void:
	practice.campaign = campaign
	practice.exit_requested.connect(return_from_practice.bind(practice))


func return_from_practice(practice: TutorialScreen) -> void:
	if router.is_current(practice):
		show_hideout()


func start_from_hideout(screen: HuntersHideout) -> void:
	if router.is_current(screen):
		if campaign.data.expedition_id != 0 and not campaign.data.checkpoint.is_empty():
			resume_expedition()
		else:
			start_chapter(campaign.preferred_chapter(), screen.selected_budget())


func show_town() -> void:
	Music.stop_music()
	if not data.offers_generated:
		generate_offers()
	router.open(TOWN, Callable(), bind_town)
	checkpoint()


func bind_town(town: TownHub) -> void:
	town.display(data, offered, data.chapter.gang_leader, can_buy_treatment, balance)
	town.contract_selected.connect(select_contract.bind(town))
	town.treatment_requested.connect(try_buy_treatment.bind(town))
	town.gunsmith_opened.connect(open_gunsmith)
	money_changed.connect(town.refresh_stats.unbind(1))
	favors_changed.connect(town.refresh_stats.unbind(1))
	hp_changed.connect(town.refresh_stats.unbind(1))


func refresh_town() -> void:
	checkpoint()
	if current is TownHub:
		(current as TownHub).refresh_stats()


func show_reward(contract: BountyData, recovered: int, payout: Vector2i, progress: ObjectiveProgress) -> void:
	var item := TrinketManager.random_unowned(data, rng) if contract.awards_trinket() else null
	if item:
		data.owned_trinkets.append(item.id)
	var options := AmmunitionRewards.draw(rng, contract.reward_profile, DuelCatalog.ammunition_for_ids(data.eligible_ammunition_ids))
	if not contract.awards_ammunition():
		options.clear()
	refresh_shop_stock()
	var pending := {"contract": contract.id, "options": options.map(func(b: BulletDefinition): return str(b.id)),
		"objective": progress.objective.id if progress else "",
		"objective_status": progress.status if progress else 0, "recovered": recovered, "favor": payout.x, "money": payout.y, "item": item.id if item else ""}
	checkpoint(pending)
	open_reward(contract, recovered, options, payout, item, progress)


func open_reward(contract: BountyData, recovered: int, options: Array[BulletDefinition], payout: Vector2i, item: TrinketData, progress: ObjectiveProgress) -> void:
	var screen := router.open(REWARD) as RewardScreen
	screen.display(contract, recovered, options, payout, item, progress)
	screen.choice_requested.connect(claim_reward.bind(screen, options))


func claim_reward(index: int, screen: RewardScreen, options: Array[BulletDefinition]) -> void:
	if not router.is_current(screen):
		return
	if AmmunitionRewards.apply_choice(index, options, data.pouch):
		UiSfxPlayer.cue(self, &"reward_collected" if index != AmmunitionRewards.SKIP else &"ui_click")
		show_town()


func show_result(won: bool) -> void:
	var next_id := data.chapter.next_chapter_id if won and campaign.find_chapter(data.chapter.next_chapter_id) else data.chapter.id
	var result := router.open(RESULT) as RunResult
	result.display(data)
	# Favors expire with the run (the summary above shows what was left).
	wallet.clear_favors()
	result.retry_requested.connect(retry_from_result.bind(result, next_id))
	result.hideout_requested.connect(return_from_result.bind(result))


func retry_from_result(result: RunResult, chapter_id: StringName) -> void:
	if router.is_current(result):
		start_run(chapter_id)


func return_from_result(result: RunResult) -> void:
	if router.is_current(result):
		show_hideout()


# --- Run lifecycle -------------------------------------------------------------------

## budget: expedition cash to withdraw from savings; -1 uses planned_budget.
func start_run(chapter_id: StringName = &"", budget := -1) -> void:
	var chapter := campaign.find_chapter(chapter_id) if chapter_id else campaign.preferred_chapter()
	start_chapter(chapter, budget)


func max_budget() -> int:
	return campaign.max_expedition_budget(economy.expedition_budget_cap, economy.expedition_budget_step)


func start_chapter(chapter: ChapterData, budget := -1) -> void:
	if not chapter or chapter not in campaign.chapters or chapter.id not in campaign.data.unlocked_chapter_ids:
		return
	if not chapter.roster_problem().is_empty():
		push_error("%s: %s" % [chapter.display_name, chapter.roster_problem()])
		return
	var loadout := StartingLoadout.new(campaign.data, campaign.current_rank())
	if not loadout.problem.is_empty():
		return
	# Validate the allocation before touching an active run, counting the cash
	# that run would return, so a refused start never strands the player.
	var refund := 0
	if is_active() and data.expedition_id != 0 and data.expedition_id == campaign.data.expedition_id:
		refund = campaign.data.expedition_cash
	var cap := economy.expedition_budget_cap
	var step := economy.expedition_budget_step
	if budget < 0:
		budget = mini(planned_budget, campaign.max_expedition_budget(cap, step, refund))
	if not campaign.expedition_budget_allowed(budget, cap, step, refund):
		return
	if is_active():
		# Starting over abandons the current run, settling its cash first.
		abandon_run(false)
	var expedition := campaign.open_expedition(budget, cap, step)
	if expedition == 0:
		return
	planned_budget = budget
	var previous := data
	data = RunData.new()
	bind_wallet()
	data.max_trinket = duel_config.max_trinket
	data.expedition_id = expedition
	data.expedition_budget = budget
	data.expedition_cash = budget
	for bullet in DuelCatalog.ammunition_for_ids(campaign.data.unlocked_ammunition_ids):
		data.eligible_ammunition_ids.append(str(bullet.id))
	data.revolver = loadout.revolver.duplicate(true) as RevolverData
	data.chapter = chapter
	data.economy = economy
	data.pouch = loadout.pouch
	data.starting_tricks = loadout.tricks
	data.total_hunt_stages = chapter.total_hunt_stages
	rng.randomize()
	data.run_seed = rng.seed
	data.lieutenants = chapter.lieutenant_pool.duplicate()
	campaign.begin_attempt(data)
	UiSfxPlayer.cue(self, &"ride_out")
	refresh_shop_stock()
	show_town()
	if previous and previous.favors != data.favors:
		favors_changed.emit(data.favors)
	if previous and previous.hp != data.hp:
		hp_changed.emit(data.hp)


## Ends the run: unspent cash back to savings (once).
func settle_run() -> void:
	if data and wallet:
		wallet.settle()


## Leaves an active run without finishing it; it counts as a defeat.
func abandon_run(to_hideout := true) -> void:
	if not is_active():
		return
	data.active_contract = null
	data.active_objective = null
	data.status = RunData.Status.DEFEAT
	settle_run()
	data.favors = 0
	run_finished.emit(data)
	if to_hideout:
		show_hideout()


# --- Payments (RunWallet) ----------------------------------------------------------
# Favors belong to the run; money belongs to the campaign and saves at once.
# Every purchase validates stock, eligibility and the chosen balance first,
# then charges exactly one currency in full.

func balance(currency: Currency) -> int:
	return wallet.balance(currency)


func can_pay(price: Vector2i, currency: Currency) -> bool:
	return wallet.can_pay(price, currency)


func pay(price: Vector2i, currency: Currency) -> bool:
	return wallet.pay(price, currency)


func add_favors(amount: int) -> bool:
	return wallet.add_favors(amount)


func earn_money(amount: int) -> void:
	wallet.earn_money(amount)


func deposit_savings(amount: int) -> void:
	wallet.deposit_savings(amount)


func set_hp(health: int) -> void:
	if health == data.hp:
		return
	data.hp = health
	hp_changed.emit(health)


## Plays the transaction's cue, or a dry click when it was refused.
func sound(ok: bool, cue: StringName = &"") -> bool:
	UiSfxPlayer.cue(self, cue if ok else &"ui_denied")
	return ok


# --- Town services -------------------------------------------------------------------

func refresh_shop_stock() -> void:
	data.shop_trinket = TrinketManager.random_unowned(data, rng)
	data.shop_trinket_sold = false
	data.shop_stock.clear()
	var eligible := DuelCatalog.ammunition_for_ids(data.eligible_ammunition_ids)
	for rarity: BulletDefinition.Rarity in STOCK_COUNTS:
		var pool: Array[BulletDefinition] = []
		for bullet in eligible:
			if bullet.rarity == rarity:
				pool.append(bullet)
		for i in mini(STOCK_COUNTS[rarity], pool.size()):
			var offer := AmmunitionOffer.new()
			offer.bullet = pool.pop_at(rng.randi_range(0, pool.size() - 1))
			offer.price = economy.ammunition_prices[rarity]
			data.shop_stock.append(offer)


func open_gunsmith(shop: Gunsmith) -> void:
	shop.trinket_requested.connect(buy_trinket.bind(shop))
	shop.display(data, can_buy_ammunition, can_remove_ammunition, can_buy_trinket, balance)
	shop.purchase_requested.connect(try_buy_ammunition.bind(shop))
	shop.removal_requested.connect(try_remove_ammunition.bind(shop))


## The gunsmith only acts while it is the open service of the town currently shown.
func active_shop(shop: Gunsmith) -> bool:
	var town := current as TownHub
	return town != null and shop != null and town.services.get_child_count() > 0 and town.services.get_child(0) == shop


func can_buy_trinket(currency: Currency) -> bool:
	var item := data.shop_trinket
	return item != null and not data.shop_trinket_sold and item.id not in data.owned_trinkets and can_pay(economy.trinket_price, currency)


func buy_trinket(currency: Currency, shop: Gunsmith) -> bool:
	if not active_shop(shop) or not can_buy_trinket(currency) or not pay(economy.trinket_price, currency):
		return sound(false)
	data.owned_trinkets.append(data.shop_trinket.id)
	data.shop_trinket_sold = true
	refresh_town()
	return sound(true, &"trinket_purchase")


func can_buy_ammunition(offer: AmmunitionOffer, currency: Currency) -> bool:
	return offer in data.shop_stock and not offer.sold and can_pay(offer.price, currency)


func try_buy_ammunition(offer: AmmunitionOffer, currency: Currency, shop: Gunsmith) -> bool:
	if not active_shop(shop) or not can_buy_ammunition(offer, currency) or not pay(offer.price, currency):
		return sound(false)
	offer.sold = true
	data.pouch.append(offer.bullet)
	refresh_town()
	return sound(true, &"purchase")


func can_remove_ammunition(bullet: BulletDefinition, currency: Currency) -> bool:
	return data.pouch.size() > BountyRun.MIN_POUCH and bullet in data.pouch and can_pay(economy.removal_price, currency)


func try_remove_ammunition(bullet: BulletDefinition, currency: Currency, shop: Gunsmith) -> bool:
	if not active_shop(shop) or not can_remove_ammunition(bullet, currency) or not pay(economy.removal_price, currency):
		return sound(false)
	data.pouch.erase(bullet)
	refresh_town()
	return sound(true, &"round_removed")


func can_buy_treatment(treatment: TreatmentData, currency: Currency) -> bool:
	return treatment in Doctor.TREATMENTS and data.hp < data.max_hp and can_pay(treatment.price, currency)


func try_buy_treatment(treatment: TreatmentData, currency: Currency, town: TownHub) -> bool:
	if not router.is_current(town) or town.navigation.current_tab != TownHub.Service.DOCTOR:
		return false
	if not can_buy_treatment(treatment, currency) or not pay(treatment.price, currency):
		return sound(false)
	set_hp(data.max_hp if treatment.full_recovery else mini(data.max_hp, data.hp + treatment.healing))
	return sound(true, &"heal")


# --- Bounties ----------------------------------------------------------------------------

func generate_offers() -> void:
	data.offer_objectives.clear()
	data.current_offers.clear()
	data.offers_generated = true
	# Preparation ends after the configured hunts; only the showdown remains.
	if data.regular_bounty_wins >= data.chapter.regular_limit:
		return
	var pool: Array[BountyData] = []
	var enemies: Array[StringName] = [data.chapter.gang_leader.enemy.get_id()]
	for chosen in data.lieutenants:
		enemies.append(chosen.enemy.get_id())
	@warning_ignore("integer_division")
	var band := mini(2, (data.hunt_stage - 1) / 2)
	var weights: Dictionary = data.chapter.difficulty_weights[band]
	for contract in data.chapter.contract_pool:
		var enemy_id := contract.enemy.get_id()
		if contract.contract_type != BountyData.ContractType.REGULAR or data.hunt_stage < contract.first_stage:
			continue
		if contract.last_stage > 0 and data.hunt_stage > contract.last_stage:
			continue
		if contract.selection_weight * weights.get(contract.difficulty, 0.0) <= 0:
			continue
		if enemy_id not in enemies:
			pool.append(contract)
			enemies.append(enemy_id)
	while offered.size() < 3 and not pool.is_empty():
		var candidates: Array[BountyData] = []
		for contract in pool:
			if contract.enemy.get_id() not in data.defeated_enemies:
				candidates.append(contract)
		if candidates.is_empty():
			candidates.assign(pool)
		var chances := PackedFloat32Array()
		for contract in candidates:
			chances.append(contract.selection_weight * weights.get(contract.difficulty, 0.0))
		var chosen := candidates[rng.rand_weighted(chances)]
		data.current_offers.append(chosen)
		pool.erase(chosen)
	generate_objectives()


## Optional objectives for regular offers, checked against the run's loadout
## and the shared combat rules, without building a combat scene.
func generate_objectives() -> void:
	for contract in offered:
		if contract in data.lieutenants or contract.contract_type in [BountyData.ContractType.BOSS, BountyData.ContractType.LIEUTENANT] or rng.randf() >= 0.5:
			continue
		var compatible: Array[BountyObjectiveData] = []
		for objective in objectives:
			if objective.eligible_for(contract.enemy, data.pouch, data.revolver, data.starting_tricks, duel_config):
				compatible.append(objective)
		if not compatible.is_empty():
			data.offer_objectives[contract.id] = compatible[rng.randi_range(0, compatible.size() - 1)]


func select_contract(contract: BountyData, town: TownHub) -> void:
	if not router.is_current(town) or data.active_contract or data.status != RunData.Status.ACTIVE:
		return
	# Reject stale board signals before constructing an encounter.
	var showdown := contract == data.chapter.gang_leader
	if not data.can_hunt(contract):
		return
	if showdown:
		var next := campaign.find_chapter(data.chapter.next_chapter_id)
		if next and not next.roster_problem().is_empty():
			push_error("%s: %s" % [next.display_name, next.roster_problem()])
			return
	checkpoint()
	data.active_contract = contract
	UiSfxPlayer.cue(self, &"showdown_started" if showdown else &"contract_accepted")
	var group: Array[EnemyDefinition] = []
	if showdown:
		data.showdown_roster_ids.clear()
		for member in data.showdown_roster():
			group.append(member.enemy)
			data.showdown_roster_ids.append(member.id)
	else:
		# Standalone hunts field the Veteran variant where it applies; the
		# showdown above always uses base stats.
		group.append(data.encounter_enemy(contract))
	var seed_value := rng.randi()
	var screen := COMBAT.instantiate() as CombatScreen
	screen.campaign = campaign
	screen.cylinder_spin_count = campaign.current_spin_count
	screen.configure_group(group, data.hp, data.max_hp, data.pouch, seed_value)
	bind_combat(screen, contract)
	router.show(screen)


## Configures the encounter's Duel before the screen enters the tree.
func bind_combat(screen: CombatScreen, contract: BountyData) -> void:
	var duel: Duel = screen.get_node("Duel")
	duel.config = duel_config
	duel.revolver = data.revolver
	duel.tricks = data.starting_tricks
	duel.trick_loadout_locked = true
	var objective: BountyObjectiveData = data.offer_objectives.get(contract.id)
	if objective:
		data.active_objective = ObjectiveProgress.new()
		data.active_objective.track(objective, duel)
		var tracker := OBJECTIVE_TRACKER.instantiate()
		screen.get_node("%ObjectiveSlot").add_child(tracker)
		tracker.display(data.active_objective)
	if contract == data.chapter.gang_leader:
		# The midnight clock: every hunt so far has made the Gang Leader bolder.
		duel.boss_modifiers.assign(data.midnight_modifiers())
	duel.starting_trinkets.clear()
	duel.trinkets.equipped.assign(data.equipped_trinkets)
	screen.combat_finished.connect(finish_combat.bind(screen), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	duel.combo_resolved.connect(record_run_combo.bind(screen))


func record_run_combo(combo: ComboDefinition, screen: CombatScreen) -> void:
	if not router.is_current(screen) or not is_active() or not combo:
		return
	data.combo_activations[combo.id] = data.combo_activations.get(combo.id, 0) + 1


func finish_combat(won: bool, remaining_hp: int, pouch: Array[BulletDefinition], screen: CombatScreen) -> void:
	if not router.is_current(screen) or not data.active_contract:
		return
	campaign.resolving_encounter = true
	var contract := data.active_contract
	var duel := screen.duel
	var opponent_index := duel.target_index if won else duel.acting_index
	data.final_opponent = duel.enemies[opponent_index].definition.title if duel.has_enemy(opponent_index) else data.encounter_enemy(contract).title
	var progress := data.active_objective
	data.active_contract = null
	data.active_objective = null
	var objective_complete := false
	if progress:
		progress.finish(won)
		objective_complete = progress.status == ObjectiveProgress.Status.COMPLETE
	var health := clampi(remaining_hp, 0, data.max_hp)
	data.pouch = pouch
	if won:
		var showdown := contract == data.chapter.gang_leader
		data.completed_ids.append(contract.id)
		campaign.reward_encounter(data, contract, objective_complete)
		var payout := economy.reward_for(contract, data.chapter) if showdown else data.contract_reward(contract)
		payout.y += duel.trinkets.trigger(&"blood_money", duel.turn)
		payout.x += duel.trinkets.trigger(&"badge", duel.turn)
		# Objective bonuses are paid in permanent money.
		if objective_complete:
			payout.y += progress.objective.bonus_money
		if showdown:
			# Riding out before midnight pays for every hour left on the clock.
			data.early_bonus_paid = data.early_showdown_bonus()
			payout.y += data.early_bonus_paid.x
		add_favors(payout.x)
		if showdown:
			data.boss_completed = true
			deposit_savings(payout.y)
			var next := campaign.find_chapter(data.chapter.next_chapter_id)
			if next:
				campaign.complete_chapter(data.chapter)
				data.chapter = next
				campaign.setup_chapter_spin_count(next)
				campaign.data.selected_chapter_id = next.id
				data.hunt_stage = 1
				data.total_hunt_stages = next.total_hunt_stages
				data.regular_bounty_wins = 0
				data.boss_completed = false
				data.defeated_lieutenant_ids.clear()
				data.defeated_enemies.clear()
				data.showdown_roster_ids.clear()
				data.lieutenants = next.lieutenant_pool.duplicate()
				data.offers_generated = false
				set_hp(health)
				refresh_shop_stock()
				show_town()
				return
		else:
			earn_money(payout.y)
			complete_hunt(contract, health, payout, progress, duel)
			return
	set_hp(health)
	data.status = RunData.Status.VICTORY if won else RunData.Status.DEFEAT
	settle_run()
	campaign.resolving_encounter = false
	run_finished.emit(data)
	screen.handoff_music_to_result = true
	show_result(won)


## A regular or lieutenant hunt was won: advance the stage and show its reward.
func complete_hunt(contract: BountyData, health: int, payout: Vector2i, progress: ObjectiveProgress, duel: Duel) -> void:
	data.defeated_enemies.append(contract.enemy.get_id())
	if contract in data.lieutenants and contract.id not in data.defeated_lieutenant_ids:
		data.defeated_lieutenant_ids.append(contract.id)
	else:
		data.regular_bounty_wins += 1
	data.hunt_stage += 1
	data.current_offers.clear()
	data.offer_objectives.clear()
	data.offers_generated = false
	# Automatic recovery is optional (EconomyData); the Flask always applies.
	var recovery := economy.bounty_recovery_hp if economy.bounty_recovery_enabled else 0
	recovery += duel.trinkets.trigger(&"flask", duel.turn)
	set_hp(mini(health + recovery, data.max_hp))
	show_reward(contract, data.hp - health, payout, progress)


func bind_wallet() -> void:
	wallet = RunWallet.new(data, campaign)
	wallet.money_changed.connect(money_changed.emit)
	wallet.favors_changed.connect(favors_changed.emit)


func save_before_quit() -> void:
	if current is TownHub:
		checkpoint()

const CHECKPOINT_COUNTS := ["regular_bounty_wins", "hunt_stage", "hp", "expedition_budget",
	"favors", "favors_earned", "money_earned", "money_deposited", "xp_encounters"]
const CHECKPOINT_LISTS := ["defeated_lieutenant_ids", "defeated_enemies", "completed_ids",
	"owned_trinkets", "equipped_trinkets"]

func checkpoint(pending := {}) -> void:
	var state := {"chapter": data.chapter.id, "expedition_id": data.expedition_id,
		"seed": str(data.run_seed), "rng": str(rng.state), "pending": pending,
		"pouch": data.pouch.map(func(b: BulletDefinition): return str(b.id)),
		"assigned_elites": true, "lieutenants": data.lieutenants.map(func(target: BountyData): return target.id),
		"combos": data.combo_activations, "new_tricks": data.new_trick_ids, "new_ammo": data.new_ammunition_ids,
		"ranks": data.ranks_gained.map(func(rank: HunterRankData): return rank.id),
		"revolver": data.revolver.id, "tricks": data.starting_tricks.map(func(t: TrickDefinition): return t.get_id()),
		"eligible": data.eligible_ammunition_ids, "xp": data.xp_breakdown,
		"elapsed": data.elapsed_seconds, "stock": [], "offers": [], "objectives": {},
		"shop_item": data.shop_trinket.id if data.shop_trinket else "", "sold": data.shop_trinket_sold}
	for field in CHECKPOINT_COUNTS + CHECKPOINT_LISTS:
		state[field] = data.get(field)
	for offer in data.shop_stock:
		state.stock.append([str(offer.bullet.id), offer.sold])
	for contract in data.current_offers:
		state.offers.append(contract.id)
		if data.offer_objectives.has(contract.id):
			state.objectives[contract.id] = data.offer_objectives[contract.id].id
	campaign.data.checkpoint = state
	campaign.resolving_encounter = false
	campaign.data.emit_changed()


func open_campaign() -> void:
	var state := campaign.data.checkpoint
	if campaign.data.expedition_id != 0:
		if not campaign.find_chapter(state.get("chapter", "")):
			campaign.settle_expedition(campaign.data.expedition_id)
		elif not state.has("revolver"):
			# Older checkpoints derived equipment from the Hideout loadout.
			# Capture it before the player can edit equipment for future runs.
			var loadout := StartingLoadout.new(campaign.data, campaign.current_rank())
			state.revolver = loadout.revolver.id
			state.tricks = loadout.tricks.map(func(t: TrickDefinition): return t.get_id())
			campaign.data.emit_changed()
	show_hideout()


func resume_expedition() -> void:
	var state := campaign.data.checkpoint
	if state.is_empty() or campaign.data.expedition_id == 0:
		show_hideout()
		return
	var chapter := campaign.find_chapter(state.get("chapter", ""))
	if not chapter or state.get("expedition_id") != campaign.data.expedition_id:
		campaign.settle_expedition(campaign.data.expedition_id)
		show_hideout()
		return
	data = RunData.new()
	data.chapter = chapter
	data.economy = economy
	data.total_hunt_stages = chapter.total_hunt_stages
	data.run_seed = int(state.seed)
	data.lieutenants = chapter.lieutenant_pool.duplicate()
	for id: String in state.combos:
		data.combo_activations[id] = int(state.combos[id])
	data.new_ammunition_ids = PackedStringArray(state.new_ammo)
	data.new_trick_ids = PackedStringArray(state.new_tricks)
	for rank in campaign.ranks:
		if rank.id in state.ranks:
			data.ranks_gained.append(rank)
	rng.state = int(state.rng)
	data.expedition_id = campaign.data.expedition_id
	data.expedition_cash = campaign.data.expedition_cash
	data.max_trinket = duel_config.max_trinket
	var revolver := DuelCatalog.revolver_for_id(state.revolver)
	data.revolver = (revolver if revolver else DuelCatalog.DEFAULT_REVOLVER).duplicate(true)
	data.starting_tricks = StartingLoadout.resolve_tricks(PackedStringArray(state.tricks), campaign.data)
	if data.starting_tricks.is_empty():
		data.starting_tricks = DuelCatalog.STARTING_TRICKS.duplicate()
	data.eligible_ammunition_ids = PackedStringArray(state.eligible)
	data.elapsed_seconds = state.elapsed
	for source: String in state.xp:
		data.xp_breakdown[source] = int(state.xp[source])
	for field in CHECKPOINT_COUNTS:
		data.set(field, int(state[field]))
	for field in CHECKPOINT_LISTS:
		var list: Array = data.get(field)
		list.assign(state[field])
	# Earlier saves drew different elites into these same chapter threshold slots.
	if not state.has("assigned_elites"):
		var previous := data.defeated_lieutenant_ids.duplicate()
		data.defeated_lieutenant_ids.clear()
		for i in mini(state.lieutenants.size(), data.lieutenants.size()):
			if state.lieutenants[i] in previous:
				data.defeated_lieutenant_ids.append(data.lieutenants[i].id)
	else:
		for id in data.defeated_lieutenant_ids.duplicate():
			if not data.lieutenants.any(func(elite: BountyData): return elite.id == id):
				data.defeated_lieutenant_ids.erase(id)
	data.pouch.clear()
	for id: String in state.pouch:
		data.pouch.append(DuelCatalog.bullet_by_id(id))
	for row: Array in state.stock:
		var offer := AmmunitionOffer.new()
		offer.bullet = DuelCatalog.bullet_by_id(row[0])
		offer.price = economy.ammunition_prices[offer.bullet.rarity]
		offer.sold = row[1]
		data.shop_stock.append(offer)
	data.shop_trinket = TrinketManager.ITEMS.get(StringName(state.shop_item))
	data.shop_trinket_sold = state.sold
	bind_wallet()
	campaign.active_attempt = data
	campaign.setup_chapter_spin_count(chapter)
	var pending: Dictionary = state.pending
	var reward_contracts := chapter.contract_pool + data.lieutenants
	# The pending choice can belong to a contract removed from this chapter.
	if not pending.is_empty() and not reward_contracts.any(func(b: BountyData): return b.id == pending.contract):
		for file in ResourceLoader.list_directory("res://run/contracts"):
			if file.get_basename() == pending.contract and file.get_extension() == "tres":
				reward_contracts.append(load("res://run/contracts".path_join(file)))
	for contract in reward_contracts:
		if pending.get("contract", "") == contract.id:
			var options: Array[BulletDefinition] = []
			for id: String in pending.options:
				options.append(DuelCatalog.bullet_by_id(id))
			var progress: ObjectiveProgress
			for objective in objectives:
				if objective.id == pending.objective:
					progress = ObjectiveProgress.new()
					progress.objective = objective
					progress.status = int(pending.objective_status) as ObjectiveProgress.Status
					break
			open_reward(contract, pending.recovered, options, Vector2i(pending.favor, pending.money),
				TrinketManager.ITEMS.get(StringName(pending.item)), progress)
			return
	for id: String in state.offers:
		for contract in chapter.contract_pool:
			if contract.id == id:
				data.current_offers.append(contract)
				break
		for objective in objectives:
			if state.objectives.get(id, "") == objective.id:
				data.offer_objectives[StringName(id)] = objective
				break
	data.offers_generated = not offered.is_empty() or data.regular_bounty_wins >= chapter.regular_limit
	show_town()
