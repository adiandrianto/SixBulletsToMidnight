class_name RunData
extends Resource

enum Status { ACTIVE, VICTORY, DEFEAT }

var revolver: RevolverData
## Set when this run is a Last Stand; null in the Campaign.
var stand: LastStandRun
var chapter: ChapterData
# Assigned chapter elites, ordered by their individual unlock thresholds.
var lieutenants: Array[BountyData] = []
# Built once per run for the Veteran hunt so every screen shows the same stats.
var _veteran_enemy: EnemyDefinition
var defeated_lieutenant_ids: Array[StringName] = []
# Contract IDs fought in the current or last showdown, Gang Leader first.
var showdown_roster_ids: Array[StringName] = []

# Lieutenants still standing; they join the Gang Leader in the showdown.
func surviving_lieutenants() -> Array[BountyData]:
	var surviving: Array[BountyData] = []
	for lieutenant in lieutenants:
		if lieutenant.id not in defeated_lieutenant_ids:
			surviving.append(lieutenant)
	return surviving

# Gang Leader first, then surviving lieutenants in hunt order.
func showdown_roster() -> Array[BountyData]:
	var roster: Array[BountyData] = [chapter.gang_leader]
	roster.append_array(surviving_lieutenants())
	return roster

var preparation_complete: bool:
	get: return surviving_lieutenants().is_empty()

## Set when this run completed the last chapter: the Campaign is won.
var campaign_complete := false
var regular_bounty_wins := 0
var boss_completed := false

func can_hunt(contract: BountyData) -> bool:
	if stand:
		return stand.can_hunt(self, contract)
	if not contract or status != Status.ACTIVE or boss_completed:
		return false
	if contract == chapter.gang_leader:
		return preparation_complete
	var slot := lieutenants.find(contract)
	if slot >= 0:
		return contract.id not in defeated_lieutenant_ids and regular_bounty_wins >= contract.enemy.required_bounty_wins
	return regular_bounty_wins < chapter.regular_limit and contract in current_offers

# The lieutenant fielded as a Veteran in its own hunt: the last of two or more.
func veteran_lieutenant() -> BountyData:
	if not chapter or not chapter.veteran_variant or lieutenants.size() < 2:
		return null
	return lieutenants.back()

func is_veteran(contract: BountyData) -> bool:
	return contract != null and contract == veteran_lieutenant()

# Enemy fought when this contract is taken as a standalone hunt. Showdowns use
# each member's base enemy instead (see RunManager.select_contract).
func encounter_enemy(contract: BountyData) -> EnemyDefinition:
	if not is_veteran(contract):
		return contract.enemy
	if not _veteran_enemy or _veteran_enemy.base_definition != contract.enemy:
		_veteran_enemy = chapter.veteran_variant.build_enemy(contract)
	return _veteran_enemy

## Name of the encounter as fought: the group name for a group bounty
## ("Veteran " in front when the Veteran variant applies), else the enemy.
func encounter_name(contract: BountyData) -> String:
	if contract.group_name.is_empty():
		return encounter_enemy(contract).title
	return ("Veteran " if is_veteran(contract) else "") + contract.group_name

func encounter_difficulty(contract: BountyData) -> String:
	return chapter.veteran_variant.difficulty_for(contract) if is_veteran(contract) else contract.difficulty

## Money for winning this contract: the enemy's bounty (a Veteran's includes its
## bonus). A reward profile with money >= 0 overrides it for any hunt; Last Stand
## then applies its cycle multiplier.
func contract_reward(contract: BountyData) -> int:
	var base := encounter_enemy(contract).bounty
	if contract.reward_profile and contract.reward_profile.money >= 0:
		base = contract.reward_profile.money
	# Preserve cycle rounding before converting to tens of dollars.
	return roundi(base / 10.0 * stand.money_multiplier()) * 10 if stand else maxi(0, base)

var owned_trinkets: Array[StringName] = []
var equipped_trinkets: Array[StringName] = []
var max_trinket := TrinketManager.MAX_EQUIPPED
var shop_trinket: TrinketData
var shop_trinket_sold := false
var hunt_stage := 1
var total_hunt_stages := 6
var current_offers: Array[BountyData] = []
var offers_generated := false
var defeated_enemies: Array[StringName] = []
var max_hp := 30
var hp := max_hp
var pouch: Array[BulletDefinition] = DuelCatalog.starting_pouch()
## A first Campaign teaching Chapter 1 (see CampaignTutorial). Saved with checkpoints.
var tutorial := false
## Campaign ownership is unrestricted. Only Last Stand caps individual types.
const LAST_STAND_COPY_LIMITS: Dictionary[BulletDefinition.Rarity, int] = {
	BulletDefinition.Rarity.UNCOMMON: 3,
	BulletDefinition.Rarity.RARE: 2,
}
var pouch_capacity: int:
	get: return BountyRun.MAX_POUCH
var pouch_full: bool:
	get: return pouch.size() >= pouch_capacity

func copies_of(bullet: BulletDefinition) -> int:
	return pouch.reduce(func(total: int, carried: BulletDefinition) -> int: return total + int(carried.id == bullet.id), 0)

## Engraving: +1 to a round's value, at most MAX_ENGRAVING times on one round.
## An engraved round is its own copy of the definition (same id), so it fires,
## counts and packs like any other copy; the level is saved per pouch slot.
const MAX_ENGRAVING := 2
const E := BulletDefinition.Effect

static func supports_engraving(bullet: BulletDefinition) -> bool:
	return bullet != null and bullet.category != BulletDefinition.Category.FOCUS and bullet.effect in [
		E.DAMAGE, E.BLOCK, E.HEAL, E.DOUBLE_HIT, E.COUNTER, E.LUCKY, E.POISON, E.BURN, E.LOAD, E.COPY]

## A temporary copy for previews, purchases, save restoration and Phantom shots.
static func boosted_round(base: BulletDefinition, levels: int) -> BulletDefinition:
	var result := base.duplicate() as BulletDefinition
	result.amount += levels * (25 if base.effect == E.LOAD else 1)
	if base.effect in [E.COUNTER, E.LUCKY]:
		result.secondary += levels
	return result

static func engraving(bullet: BulletDefinition) -> int:
	return int(bullet.get_meta(&"engraving", 0)) if bullet else 0

static func can_engrave(bullet: BulletDefinition) -> bool:
	return supports_engraving(bullet) and engraving(bullet) < MAX_ENGRAVING

## Pouch slots that can take an engraving.
func engravable_slots() -> Array[int]:
	var slots: Array[int] = []
	for i in pouch.size():
		if can_engrave(pouch[i]):
			slots.append(i)
	return slots

## Engraves one more level on the round in this pouch slot. False if it can't.
func engrave(slot: int, levels := 1) -> bool:
	if levels <= 0 or slot < 0 or slot >= pouch.size() or not can_engrave(pouch[slot]):
		return false
	var base := pouch[slot]
	var level := mini(engraving(base) + levels, MAX_ENGRAVING)
	var engraved := boosted_round(base, level - engraving(base))
	engraved.set_meta(&"engraving", level)
	pouch[slot] = engraved
	return true

## Engraving level per pouch slot, for saves.
func engraving_levels() -> Array[int]:
	var levels: Array[int] = []
	for bullet in pouch:
		levels.append(engraving(bullet))
	return levels

func restore_engravings(levels: Array) -> void:
	for i in mini(levels.size(), pouch.size()):
		var level := int(levels[i])
		if level > 0 and engraving(pouch[i]) == 0:
			engrave(i, level)

## Copies kept in town, keyed by round ID. New purchases are packed automatically.
var held_back: Dictionary[int, int] = {}

func has_valid_ammo_count() -> bool:
	var total := loadout_rounds().size()
	return total >= BountyRun.MIN_POUCH and total <= pouch_capacity

func adjust_packed_quantity(bullet: BulletDefinition, delta: int) -> bool:
	var total := loadout_rounds().size()
	var packed := packed_quantity(bullet)
	var quantity := clampi(packed + delta, 0, copies_of(bullet))
	var next_total := total + quantity - packed
	if quantity == packed or (delta < 0 and next_total < BountyRun.MIN_POUCH) or (delta > 0 and next_total > pouch_capacity):
		return false
	set_packed_quantity(bullet, quantity)
	return true

func set_packed_quantity(bullet: BulletDefinition, quantity: int) -> void:
	var owned := copies_of(bullet)
	var reserved := clampi(owned - quantity, 0, owned)
	if reserved == 0:
		held_back.erase(bullet.id)
	else:
		held_back[bullet.id] = reserved

func packed_quantity(bullet: BulletDefinition) -> int:
	return maxi(0, copies_of(bullet) - held_back.get(bullet.id, 0))

## Rounds in the bandolier, or the ones waiting in town. Among copies of the same
## round the least engraved wait in town, so a paid engraving is always packed.
func loadout_rounds(in_town := false) -> Array[BulletDefinition]:
	var remaining := held_back.duplicate()
	var reserved := {}
	for level in MAX_ENGRAVING + 1:
		for i in pouch.size():
			var id := pouch[i].id
			if engraving(pouch[i]) == level and remaining.get(id, 0) > 0:
				remaining[id] -= 1
				reserved[i] = true
	var rounds: Array[BulletDefinition] = []
	for i in pouch.size():
		if reserved.has(i) == in_town:
			rounds.append(pouch[i])
	return rounds

func remove_owned_round(index: int) -> void:
	var bullet := pouch[index]
	var packed := packed_quantity(bullet)
	pouch.remove_at(index)
	set_packed_quantity(bullet, maxi(0, packed - 1))

func copy_limit(bullet: BulletDefinition) -> int:
	return LAST_STAND_COPY_LIMITS.get(bullet.rarity, -1) if stand else -1

func can_add_copies(bullet: BulletDefinition, count := 1) -> bool:
	var limit := copy_limit(bullet)
	return limit < 0 or copies_of(bullet) + count <= limit

## Rounds that may still be added to this pouch (copy limits only; past the
## bandolier's capacity a new round is held back in town).
func addable(bullets: Array[BulletDefinition]) -> Array[BulletDefinition]:
	return bullets.filter(func(bullet: BulletDefinition) -> bool: return bullet and can_add_copies(bullet))
var starting_tricks: Array[TrickDefinition] = []
## Reward eligibility snapshot: permanent unlocks when the run started. Items
## unlocked later join this run only through Campaign Discovery offers.
var eligible_ammunition_ids := PackedStringArray()
var eligible_trinket_ids := PackedStringArray()
## Permanent unlocks gained during this run (summary only; never added to the run).
var campaign_trick_progression := false
var new_trick_ids := PackedStringArray()
var new_ammunition_ids := PackedStringArray()
var new_trinket_ids := PackedStringArray()
var new_revolver_ids := PackedStringArray()
var shop_stock: Array[AmmunitionOffer] = []
var money := 0
var money_earned := 0
## Max HP lent by the Doctor after several defeats in this chapter (EconomyData,
## Retry help). Already part of max_hp; handed back when the chapter's boss falls.
var chapter_help := 0
## Set when this retry brought the Doctor's help: the town shows a note once.
var help_note := false
## Set on a defeat when the next retry brings the Doctor's help.
var help_next := false
var economy: EconomyData
var xp_encounters := 0
var xp_breakdown: Dictionary[String, int] = {}
var ranks_gained: Array[HunterRankData] = []
var completed_ids: Array[StringName] = []
var elapsed_seconds := 0.0
var combo_activations: Dictionary[StringName, int] = {}
var final_opponent := ""
var active_contract: BountyData
var offer_objectives: Dictionary[StringName, BountyObjectiveData] = {}
var active_objective: ObjectiveProgress
var contracts_completed: int:
	get: return completed_ids.size()
var run_seed: int
var status := Status.ACTIVE
