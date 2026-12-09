class_name TrinketManager
extends RefCounted

signal activated(item: TrinketData)
const MAX_EQUIPPED := 3
const ITEMS: Dictionary[StringName, TrinketData] = {
	&"horseshoe": preload("uid://0hmx3yny8p7q"),  # res://trinkets/horseshoe.tres
	&"spur": preload("uid://1jx158unv015"),  # res://trinkets/spur.tres
	&"blood_money": preload("uid://b6eknrvh403yv"),  # res://trinkets/blood_money.tres
	&"ace": preload("uid://e4g0nexgcrpp"),  # res://trinkets/ace.tres
	&"resolve": preload("uid://d32scb8gvbw5i"),  # res://trinkets/resolve.tres
	&"tooth": preload("uid://cbbbbhvwk6guf"),  # res://trinkets/tooth.tres
	&"fang": preload("uid://bi730bmsjiq1v"),  # res://trinkets/fang.tres
	&"flask": preload("uid://xi087vxjd67"),  # res://trinkets/flask.tres
	&"badge": preload("uid://bjmvt2by7aq1u"),  # res://trinkets/badge.tres
	&"bandolier": preload("uid://dkupinvsf1fvo"),  # res://trinkets/bandolier.tres
	&"medal": preload("uid://2optas2s0xwo"),  # res://trinkets/medal.tres
	&"cylinder": preload("uid://bsgqb1x4s7xgk"),  # res://trinkets/cylinder.tres
	&"casing": preload("uid://dsf2loqfvxfik"),  # res://trinkets/casing.tres
	&"watch": preload("uid://bvkv5w5npqe0x"),  # res://trinkets/watch.tres
}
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

static func random_unowned(run: RunData, rng: RandomNumberGenerator) -> TrinketData:
	var pool: Array[TrinketData] = []
	for id in ITEMS:
		if id not in run.owned_trinkets and not ITEMS[id].requires_redesign:
			pool.append(ITEMS[id])
	return null if pool.is_empty() else pool[rng.randi_range(0, pool.size()-1)]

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
