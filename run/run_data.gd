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

## Midnight clock: one hour per completed hunt, up to the chapter's hunt count.
var hours_passed: int:
	get: return clampi(hunt_stage - 1, 0, total_hunt_stages)
## Hunts still possible before midnight; each pays the early-showdown bonus.
var hours_left: int:
	get: return total_hunt_stages - hours_passed
var midnight_clock: bool:
	get: return chapter != null and chapter.has_method("has_midnight_clock") and chapter.has_midnight_clock()

## Boss modifiers the Gang Leader brings to the showdown at this hour.
func midnight_modifiers() -> Array[BossModifierData]:
	if not midnight_clock:
		var none: Array[BossModifierData] = []
		return none
	return chapter.midnight_modifiers_at(hours_passed)

## Showdown-victory bonus for the hours left: x = money, y = XP.
func early_showdown_bonus() -> Vector2i:
	if not midnight_clock:
		return Vector2i.ZERO
	return chapter.midnight_clock.early_bonus_per_hour() * hours_left

## Hunt XP for beating the Gang Leader early: per_hour for every hour left.
func early_showdown_xp(per_hour: int) -> int:
	return maxi(0, per_hour) * hours_left if midnight_clock else 0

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

func encounter_difficulty(contract: BountyData) -> String:
	return chapter.veteran_variant.difficulty_for(contract) if is_veteran(contract) else contract.difficulty

## Profile overrides apply equally to regular, elite, Veteran and boss hunts.
func contract_reward(contract: BountyData) -> int:
	if stand:
		var base := contract.reward_profile.money if contract.reward_profile and contract.reward_profile.money >= 0 else economy.reward_for(contract, chapter)
		return roundi(base * stand.money_multiplier())
	if contract.reward_profile and contract.reward_profile.money >= 0:
		return contract.reward_profile.money
	if is_veteran(contract):
		return chapter.veteran_variant.money
	return economy.reward_for(contract, chapter)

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
var max_hp := 25
var hp := max_hp
var pouch: Array[BulletDefinition] = DuelCatalog.starting_pouch()
var starting_tricks: Array[TrickDefinition] = []
## Reward eligibility snapshot: permanent unlocks when the run started. Items
## unlocked later join this run only through Campaign Discovery offers.
var eligible_ammunition_ids := PackedStringArray()
var eligible_trinket_ids := PackedStringArray()
## Permanent unlocks gained during this run (summary only; never added to the run).
var new_trick_ids := PackedStringArray()
var new_ammunition_ids := PackedStringArray()
var new_trinket_ids := PackedStringArray()
var new_revolver_ids := PackedStringArray()
var shop_stock: Array[AmmunitionOffer] = []
var money := 0
var money_earned := 0
var economy: EconomyData
var xp_encounters := 0
var xp_breakdown: Dictionary[String, int] = {}
## Midnight-clock bonus paid on a showdown victory: x = money, y = XP.
var early_bonus_paid := Vector2i.ZERO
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
