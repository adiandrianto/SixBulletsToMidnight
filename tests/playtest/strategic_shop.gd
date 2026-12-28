extends RefCounted
## Visible inventory only. Scores are heuristic utility points, not damage predictions.
const C := BulletDefinition.Category
const E := BulletDefinition.Effect
var data: RunData
var profile: PlaytestProfile
var tricks := []
var boss := false
var finale := false
var chapters_left := 0

func _init(state: RunData, player: PlaytestProfile) -> void:
	data = state
	profile = player
	if profile.use_tricks:
		for trick in data.starting_tricks:
			tricks.append(trick.kind)

func item_value(id: StringName, _worn: Array, rounds: Array) -> float:
	var heals := 0
	var poisons := 0
	for b: BulletDefinition in rounds:
		heals += int(b.effect == E.HEAL)
		poisons += int(b.effect == E.POISON)
	match id:
		&"ace":
			var gold := data.revolver.golden_indices.size() if data.revolver else 1
			return minf(10, 4 * gold) if profile.use_tricks else 0
		&"casing": return 10 if TrickDefinition.Kind.QUICK_LOAD in tricks else 0
		&"spur": return 4 if TrickDefinition.Kind.SWITCHEROO in tricks else 0
		&"watch": return 7 if profile.use_tricks else 0
		&"fang": return minf(8, poisons * 4)
		&"medal": return minf(9, heals * 2)
		&"flask": return 10 if data.hp < data.max_hp else 6
		&"bandolier": return 5 if profile.use_tricks else 1
		&"coin": return 6 if data.hp * 2 <= data.max_hp else 2
		&"ledger": return 7 if boss else 3
		&"second_chance": return 4
		&"horseshoe": return 4 if profile.use_tricks else 0
		&"badge":
			return 0 if finale else TrinketManager.ITEMS[id].amount * mini(4, chapters_left + 1)
	return 0

## Search all legal subsets, keeping the current equipment on ties.
func item_score(ids: Array, rounds: Array) -> float:
	var score := 0.0
	for id in ids:
		score += item_value(id, ids, rounds)
	return score

func search(pool: Array, start: int, ids: Array, rounds: Array, best: Dictionary) -> void:
	var score := item_score(ids, rounds)
	if score > best.score:
		best.score = score
		best.ids = ids.duplicate()
	if ids.size() >= data.max_trinket:
		return
	for i in range(start, pool.size()):
		var id: StringName = pool[i]
		if not TrinketManager.ITEMS.has(id) or TrinketManager.ITEMS[id].requires_redesign:
			continue
		ids.append(id)
		search(pool, i + 1, ids, rounds, best)
		ids.pop_back()

func best_items(pool: Array) -> Dictionary:
	var rounds := data.loadout_rounds()
	var best := {"ids": data.equipped_trinkets.duplicate(), "score": item_score(data.equipped_trinkets, rounds)}
	search(pool, 0, [], rounds, best)
	return best

func wear(ids: Array) -> void:
	for id in data.equipped_trinkets.duplicate():
		if id not in ids:
			TrinketManager.equip(data, id, 0)
	for id in ids:
		if id not in data.equipped_trinkets:
			TrinketManager.equip(data, id, data.equipped_trinkets.size())

## The first few guard and recovery rounds protect against poor draws.
## Same-category triples support volley combos.
func value(b: BulletDefinition, count: int) -> float:
	var score := PlaytestShopper.bullet_score(b, profile)
	if b.category == C.GUARD:
		score += 3.0 if count < 4 else 0.0
	if b.effect == E.HEAL:
		score += 3.0 if count < 3 else 0.0
		if &"medal" in data.equipped_trinkets:
			score += 1.5
	if b.effect == E.POISON and &"fang" in data.equipped_trinkets:
		score += 1.5
	if b.effect in [E.TP, E.RANDOM_TP]:
		score *= 1.2 if profile.use_tricks else 0.0
	return score + (0.6 if count in [1, 2] else 0.0)

## Build a candidate loadout without modifying inventory or consuming RNG.
func plan(extra: BulletDefinition = null) -> Dictionary:
	var pool := data.pouch.duplicate()
	if extra:
		pool.append(extra)
	var counts := {}
	var quantities := {}
	var score := 0.0
	for slot in mini(data.pouch_capacity, pool.size()):
		var best := -INF
		var index := 0
		for i in pool.size():
			var b: BulletDefinition = pool[i]
			var points := value(b, counts.get(b.category, 0))
			if points > best:
				index = i
				best = points
		var pick: BulletDefinition = pool.pop_at(index)
		score += best
		counts[pick.category] = counts.get(pick.category, 0) + 1
		quantities[pick.id] = quantities.get(pick.id, 0) + 1
	return {"score": score, "qty": quantities}

func pack(layout: Dictionary) -> void:
	for b in data.pouch:
		data.set_packed_quantity(b, layout.qty.get(b.id, 0))

func gain(b: BulletDefinition, current: Dictionary) -> float:
	var next := plan(b)
	if next.qty.get(b.id, 0) <= current.qty.get(b.id, 0):
		return 0
	return next.score - current.score

func reward_pick(cards: Array) -> int:
	var current := plan()
	var best := 0.001
	var pick := AmmunitionRewards.SKIP
	for i in cards.size():
		var card := cards[i] as BulletCard
		if card and card.bullet:
			var improvement := gain(card.bullet, current)
			if improvement > best:
				best = improvement
				pick = i
	return pick

func visit(runs: RunManager, town: TownHub, ledger: PlaytestShopper.Ledger, log: Dictionary) -> void:
	boss = data.preparation_complete
	chapters_left = runs.campaign.chapters.size() - 1 - runs.campaign.chapters.find(data.chapter)
	finale = boss and chapters_left == 0
	var reserve := 0
	for treatment: TreatmentData in Doctor.TREATMENTS:
		if treatment.healing == 12 and not finale:
			reserve = treatment.price
	log["hp_before"] = data.hp
	log["max_hp"] = data.max_hp
	var treatments := ledger.heals_bought
	PlaytestShopper.heal(runs, town, ledger, 1.0 if boss else 0.8)
	log["treatments"] = ledger.heals_bought - treatments
	log["hp_restored"] = data.hp - log.hp_before
	town.select_service(TownHub.Service.GUNSMITH)
	var shop := town.services.get_child(0) as Gunsmith
	log["purchases"] = []
	log["reserve"] = reserve
	pack(plan())
	wear(best_items(data.owned_trinkets).ids)
	pack(plan())
	for attempt in data.shop_stock.size() + 1:
		if not shop:
			break
		wear(best_items(data.owned_trinkets).ids)
		var current := plan()
		pack(current)
		var budget := data.money - reserve
		var best := 0.001
		var buy_item := false
		var offer: AmmunitionOffer
		if runs.can_buy_trinket() and runs.economy.price_of_trinket(runs.data.shop_trinket) <= budget:
			var candidate := data.owned_trinkets.duplicate()
			candidate.append(data.shop_trinket.id)
			var diff: float = best_items(candidate).score - item_score(data.equipped_trinkets, data.loadout_rounds())
			if diff > 0:
				best = diff / maxi(1, runs.economy.price_of_trinket(runs.data.shop_trinket))
				buy_item = true
		for stock in data.shop_stock:
			if stock.price > budget or not runs.can_buy_ammunition(stock):
				continue
			var ratio := gain(stock.bullet, current) / maxi(1, stock.price)
			if ratio > best:
				best = ratio
				offer = stock
				buy_item = false
		if buy_item:
			if not runs.buy_trinket(shop):
				push_error("Strategic trinket transaction failed")
				break
			wear(best_items(data.owned_trinkets).ids)
			pack(plan())
		elif offer:
			var before := data.packed_quantity(offer.bullet)
			if not runs.try_buy_ammunition(offer, shop):
				push_error("Strategic ammo transaction failed")
				break
			ledger.ammo_bought.append(offer.bullet.title)
			ledger.money_on_ammo += offer.price
			var next := plan()
			pack(next)
			log.purchases.append({"id": offer.bullet.id, "gain": next.score - current.score,
				"packed_delta": data.packed_quantity(offer.bullet) - before})
		else:
			break
	wear(best_items(data.owned_trinkets).ids)
	pack(plan())
	# Spend surplus on strong rounds that are actually packed.
	log["engravings"] = []
	var price := runs.economy.engraving_price
	while shop and data.money - reserve >= price:
		var packed := data.loadout_rounds()
		var slot := -1
		var best_value := -INF
		for i in data.engravable_slots():
			var bullet := data.pouch[i]
			if bullet in packed and value(bullet, 0) > best_value:
				best_value = value(bullet, 0)
				slot = i
		if slot < 0 or not runs.try_buy_engraving(slot, shop):
			break
		log.engravings.append(data.pouch[slot].id)
	log["engraving_cost"] = log.engravings.size() * price
	town.select_service(TownHub.Service.BOARD)
