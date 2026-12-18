class_name BountyRun
extends RefCounted

const MIN_POUCH := 15
const MAX_POUCH := 24

var encounter := 0
var pouch: Array[BulletDefinition] = DuelCatalog.starting_pouch()
var rewards: Array[BulletDefinition] = []
var reward_chosen := false
var removed := false
var claimed := false
var bounty := 0
var carry_hp := 40

func open_rewards(duel: Duel) -> void:
	if claimed or duel.state != Duel.State.VICTORY:
		return
	claimed = true
	bounty += duel.enemy.bounty
	carry_hp = mini(duel.max_hp, duel.hp + duel.victory_recovery)
	rewards = AmmunitionRewards.draw(duel.rng, null, DuelCatalog.ammunition_for_ids(DuelCatalog.ammunition_ids_for_xp(0)))

func choose(index: int) -> bool:
	if not claimed or reward_chosen:
		return false
	if index != AmmunitionRewards.SKIP and pouch.size() >= MAX_POUCH:
		return false
	reward_chosen = AmmunitionRewards.apply_choice(index, rewards, pouch)
	return reward_chosen

func remove_one(index: int) -> bool:
	if not claimed or removed or pouch.size() <= MIN_POUCH or index < 0 or index >= pouch.size():
		return false
	pouch.remove_at(index)
	removed = true
	return true

func reset_rewards() -> void:
	rewards.clear()
	reward_chosen = false
	removed = false
	claimed = false
