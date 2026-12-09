class_name PlaytestShopper
extends RefCounted
## Town behaviour for run simulations, driven through RunManager's own
## purchase methods so prices, stock and payment rules stay production rules.
##
## Policies differ ONLY in what they buy; contract choice, reward picks and
## Trinket equipping are identical, so the comparison isolates healing.

const Policy := PlaytestProfile.ShopPolicy
const Currency := EconomyData.Currency
const E := BulletDefinition.Effect
const HEAL_BELOW := 0.7
const AMMO_PER_VISIT := 2
const AMMO_MIN_SCORE := 5.0

class Ledger:
	var favors_on_healing := 0
	var money_on_healing := 0
	var hp_bought := 0
	var heals_bought := 0
	var favors_on_ammo := 0
	var money_on_ammo := 0
	var ammo_bought := PackedStringArray()

static func visit(runs: RunManager, town: TownHub, profile: PlaytestProfile, ledger: Ledger) -> void:
	equip_trinkets(runs.data)
	if profile.shop_policy in [Policy.HEAL_AND_AMMO, Policy.HEAL_ONLY]:
		heal(runs, town, ledger)
	if profile.shop_policy in [Policy.HEAL_AND_AMMO, Policy.AMMO_ONLY]:
		buy_ammo(runs, town, profile, ledger)
	if town.navigation.current_tab != TownHub.Service.BOARD:
		town.navigation.current_tab = TownHub.Service.BOARD

## Owned Trinkets are free to wear, so every policy equips up to the run limit.
static func equip_trinkets(data: RunData) -> void:
	for id in data.owned_trinkets:
		if id not in data.equipped_trinkets and data.equipped_trinkets.size() < data.max_trinket:
			TrinketManager.equip(data, id, data.equipped_trinkets.size())

static func currency_for(runs: RunManager, price: Vector2i) -> int:
	if runs.can_pay(price, Currency.FAVORS):
		return Currency.FAVORS
	if runs.can_pay(price, Currency.MONEY):
		return Currency.MONEY
	return -1

static func heal(runs: RunManager, town: TownHub, ledger: Ledger) -> void:
	town.navigation.current_tab = TownHub.Service.DOCTOR
	for attempt in 4:
		var data := runs.data
		var missing := data.max_hp - data.hp
		if data.hp >= data.max_hp * HEAL_BELOW:
			return
		var choice: TreatmentData
		var currency := -1
		# Cheapest treatment that covers the wound, else the biggest affordable one.
		var sorted := Doctor.TREATMENTS.duplicate()
		sorted.sort_custom(func(a: TreatmentData, b: TreatmentData) -> bool: return a.favor_cost < b.favor_cost)
		for treatment: TreatmentData in sorted:
			var paid := currency_for(runs, treatment.price)
			if paid < 0:
				continue
			if choice == null or treatment.full_recovery or treatment.healing > choice.healing:
				choice = treatment
				currency = paid
			if treatment.full_recovery or treatment.healing >= missing:
				break
		if choice == null:
			return
		var before := Vector3i(data.favors, data.expedition_cash, data.hp)
		if not runs.try_buy_treatment(choice, currency as Currency, town):
			return
		ledger.heals_bought += 1
		ledger.favors_on_healing += before.x - data.favors
		ledger.money_on_healing += before.y - data.expedition_cash
		ledger.hp_bought += data.hp - before.z

static func buy_ammo(runs: RunManager, town: TownHub, profile: PlaytestProfile, ledger: Ledger) -> void:
	town.navigation.current_tab = TownHub.Service.GUNSMITH
	var shop := town.services.get_child(0) as Gunsmith
	if shop == null:
		return
	for purchase in AMMO_PER_VISIT:
		var data := runs.data
		var best: AmmunitionOffer
		var best_score := AMMO_MIN_SCORE
		for offer in data.shop_stock:
			if offer.sold or currency_for(runs, offer.price) < 0:
				continue
			var value := bullet_score(offer.bullet, profile)
			if value > best_score:
				best_score = value
				best = offer
		if best == null:
			return
		var before := Vector2i(data.favors, data.expedition_cash)
		if not runs.try_buy_ammunition(best, currency_for(runs, best.price) as Currency, shop):
			return
		ledger.favors_on_ammo += before.x - data.favors
		ledger.money_on_ammo += before.y - data.expedition_cash
		ledger.ammo_bought.append(best.bullet.title)

## Rough per-round value a player would see on the card, tilted by style.
static func bullet_score(bullet: BulletDefinition, profile: PlaytestProfile) -> float:
	var value := 0.0
	match bullet.effect:
		E.DAMAGE, E.JACKPOT: value = bullet.amount
		E.LUCKY: value = (bullet.amount + bullet.secondary) * 0.5
		E.DOUBLE_HIT: value = bullet.amount * bullet.secondary
		E.BURN: value = DuelStatuses.burn_potential(bullet.amount) * 0.7
		E.POISON: value = DuelStatuses.poison_potential(bullet.amount) * 0.7
		E.BLOCK: value = bullet.amount * 0.6
		E.COUNTER: value = bullet.amount * 0.6 + bullet.secondary * 0.5
		E.HEAL: value = bullet.amount * 0.8
		E.CLEANSE: value = bullet.amount * 0.8 + 1.0
		E.TP: value = bullet.amount * 2.0
		E.RANDOM_TP: value = (bullet.amount + bullet.secondary)
		E.LOAD: value = 4.0
		E.COPY: value = 5.0
		E.TRANSMUTE: value = 4.0
	var category := bullet.category
	match profile.personality:
		PlaytestProfile.Personality.AGGRESSIVE:
			if category == BulletDefinition.Category.ATTACK:
				value *= 1.3
		PlaytestProfile.Personality.DEFENSIVE:
			if category in [BulletDefinition.Category.GUARD, BulletDefinition.Category.RECOVERY]:
				value *= 1.3
	return value

## The visible reward card worth the most, or SKIP.
static func pick_reward(screen: RewardScreen, profile: PlaytestProfile) -> int:
	var cards := screen.get_node("%Cards").get_children()
	var best := AmmunitionRewards.SKIP
	var best_score := 0.0
	for i in cards.size():
		var card := cards[i] as BulletCard
		if card and card.bullet:
			var value := bullet_score(card.bullet, profile)
			if value > best_score:
				best_score = value
				best = i
	return best

## Same contract rule for every policy: the gang leader once preparation is
## over, otherwise the easiest offer on the board.
static func choose_contract(runs: RunManager) -> BountyData:
	var data := runs.data
	if data.preparation_complete or runs.offered.is_empty():
		return data.chapter.gang_leader
	var rank := {"Easy": 0, "Medium": 1, "Hard": 2}
	var best: BountyData = runs.offered[0]
	for contract in runs.offered:
		if rank.get(data.encounter_difficulty(contract), 3) < rank.get(data.encounter_difficulty(best), 3):
			best = contract
	return best
