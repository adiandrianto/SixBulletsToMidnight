class_name TrinketManager
extends RefCounted

signal activated(item: TrinketData)
const MAX_EQUIPPED := 3
static var ITEMS: Dictionary[StringName, TrinketData] = _available_items()

static func _available_items() -> Dictionary[StringName, TrinketData]:
	var items: Dictionary[StringName, TrinketData] = {}
	if BuildConfig.is_demo:
		for chapter in BuildConfig.load_chapters():
			for item in chapter.reward_pool.trinkets:
				items[item.id] = item
	else:
		# Preserve the full collection's original display and draw order.
		for id in ["horseshoe", "spur", "coin", "ledger", "second_chance", "ace", "fang",
				"flask", "badge", "bandolier", "medal", "casing", "watch"]:
			items[id] = load("res://trinkets/%s.tres" % id)
	return items

var equipped: Array[StringName] = []
var used: Dictionary[StringName, int] = {}
var activating := false

func available(id: StringName, turn: int) -> bool:
	if activating or id not in equipped or ITEMS[id].requires_redesign:
		return false
	var limit := ITEMS[id].limit
	return limit == TrinketData.Limit.UNLIMITED or not used.has(id) or (limit == TrinketData.Limit.TURN and used[id] != turn)

func trigger(id: StringName, turn: int) -> int:
	if not available(id, turn):
		return 0
	var item := ITEMS[id]
	used[id] = turn
	activating = true
	activated.emit(item)
	activating = false
	return item.amount

## A trinket the run does not own, uniformly from candidates (default: every
## active trinket). Pass Collection eligibility to respect unlocks.
static func random_unowned(run: RunData, rng: RandomNumberGenerator, candidates: Array = ITEMS.values()) -> TrinketData:
	var pool := unowned(candidates, run.owned_trinkets)
	return null if pool.is_empty() else pool[rng.randi_range(0, pool.size()-1)]

## Campaign shops and rewards roll rarity first. Empty tiers take no weight.
static func campaign_draw(rng: RandomNumberGenerator, candidates: Array, owned: Array) -> TrinketData:
	var tiers := {}
	for item in unowned(candidates, owned):
		if not tiers.has(item.rarity):
			tiers[item.rarity] = []
		tiers[item.rarity].append(item)
	if tiers.is_empty():
		return null
	var rarities := tiers.keys()
	var weights := PackedFloat32Array()
	for rarity in rarities:
		weights.append(RewardRules.TRINKET_WEIGHTS[rarity])
	var selected: int = rarities[rng.rand_weighted(weights)]
	var pool: Array = tiers[selected]
	return pool[rng.randi_range(0, pool.size() - 1)]

## A trinket not in owned, weighted by the profile's rarity weights. Null when
## nothing is eligible; uniform when every eligible rarity weighs 0.
static func draw(rng: RandomNumberGenerator, candidates: Array, owned: Array, profile: RewardProfile = null) -> TrinketData:
	var pool := unowned(candidates, owned)
	if pool.is_empty():
		return null
	var weights := PackedFloat32Array()
	for item: TrinketData in pool:
		weights.append(profile.rarity_weight(item.rarity) if profile else 1.0)
	return pool[AmmunitionRewards.pick(rng, weights)]

static func unowned(candidates: Array, owned: Array) -> Array[TrinketData]:
	var pool: Array[TrinketData] = []
	for item in candidates:
		if item is TrinketData and item.id not in owned and not item.requires_redesign and item not in pool:
			pool.append(item)
	return pool

static func equip(run: RunData, id: StringName, slot: int) -> bool:
	if run.active_contract or id not in run.owned_trinkets or id not in ITEMS or slot < 0 or slot >= run.max_trinket:
		return false
	if id in run.equipped_trinkets:
		run.equipped_trinkets.erase(id)
	elif slot >= run.equipped_trinkets.size():
		if run.equipped_trinkets.size() >= run.max_trinket:
			return false
		run.equipped_trinkets.append(id)
	else:
		run.equipped_trinkets[slot] = id
	return true
