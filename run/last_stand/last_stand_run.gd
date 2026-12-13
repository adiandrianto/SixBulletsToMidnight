class_name LastStandRun
extends RefCounted

## Drives one Last Stand run on top of the normal run pipeline (RunData, town,
## bounty board, combat, rewards, Doctor, Gunsmith). Each cycle is presented as
## a runtime ChapterData whose contracts are copies of Campaign contracts with
## scaled copies of their enemies; the shared resources are never modified.

const Encounter := LastStandConfig.Encounter
const RUNTIME_ID := &"last_stand"

var config: LastStandConfig
## The save slot. Counters (encounters, XP claims, statistics) live here.
var state: LastStandState
var cycle := 1
var elite_ids := PackedStringArray()
var boss_id := ""
## Enemy IDs of the most recent encounters, newest last.
var recent := PackedStringArray()
var _scaled := {}
## Set when the run ends: summary() plus personal bests, for the result screen.
var final_summary := {}

func _init(stand_config: LastStandConfig, slot: LastStandState) -> void:
	config = stand_config
	state = slot

# --- Statistics -------------------------------------------------------------------------

const STATS := ["encounters_cleared", "elites_defeated", "bosses_defeated", "cycles_completed", "money_earned"]

func stat(key: String) -> int:
	return int(state.statistics.get(key, 0))

func add_stat(key: String, amount := 1) -> void:
	state.statistics[key] = mini(GameLimits.MAX_SAFE_INT, stat(key) + amount)

func summary() -> Dictionary:
	var result := {"cycle": cycle, "hunt_xp_earned": state.hunt_xp_earned}
	for key in STATS:
		result[key] = stat(key)
	return result

# --- Cycle ------------------------------------------------------------------------------

func source_chapters() -> Array[ChapterData]:
	var result: Array[ChapterData] = []
	result.assign(config.chapters.slice(0, config.chapter_count(cycle)))
	return result

static func uses_jam(enemy: EnemyDefinition) -> bool:
	for slot in enemy.actions:
		for option in slot.options:
			if option:
				for effect in option.effects():
					if effect.action_type == EnemyAction.Type.JAM:
						return true
	return false

## Unique base contracts by role from the cycle's source chapters.
func base_contracts(kind: Encounter) -> Array[BountyData]:
	var result: Array[BountyData] = []
	var ids := {}
	for chapter in source_chapters():
		var contracts: Array[BountyData] = []
		match kind:
			Encounter.REGULAR: contracts = chapter.contract_pool
			Encounter.ELITE: contracts = chapter.lieutenant_pool
			Encounter.BOSS:
				if chapter.gang_leader:
					contracts = [chapter.gang_leader]
		for contract in contracts:
			if not contract or ids.has(contract.id):
				continue
			if kind == Encounter.BOSS and config.exclude_multi_phase_bosses and contract.enemy.next_phase:
				continue
			ids[contract.id] = true
			result.append(contract)
	return result

## Picks this cycle's Elites and Boss, avoiding recent enemies and Jam chains.
func plan_cycle(rng: RandomNumberGenerator) -> void:
	var jam_budget := config.max_jam_milestones_per_cycle
	var picked := {}
	elite_ids.clear()
	for i in config.elite_thresholds().size():
		var choice := _pick(base_contracts(Encounter.ELITE), rng, picked, jam_budget)
		if choice:
			elite_ids.append(String(choice.id))
			picked[choice.enemy.get_id()] = true
			if uses_jam(choice.enemy):
				jam_budget -= 1
	var boss := _pick(base_contracts(Encounter.BOSS), rng, picked, jam_budget)
	boss_id = String(boss.id) if boss else ""

func _pick(pool: Array[BountyData], rng: RandomNumberGenerator, taken: Dictionary, jam_budget: int) -> BountyData:
	var tiers: Array = [
		pool.filter(func(c: BountyData) -> bool: return not taken.has(c.enemy.get_id()) and String(c.enemy.get_id()) not in recent and (jam_budget > 0 or not uses_jam(c.enemy))),
		pool.filter(func(c: BountyData) -> bool: return not taken.has(c.enemy.get_id()) and (jam_budget > 0 or not uses_jam(c.enemy))),
		pool.filter(func(c: BountyData) -> bool: return not taken.has(c.enemy.get_id())),
		pool,
	]
	for candidates: Array in tiers:
		if not candidates.is_empty():
			return candidates[rng.randi_range(0, candidates.size() - 1)]
	return null

## The cycle as a chapter for the town, board and rewards. Contracts and
## enemies are scaled copies; build it again from the same plan on resume.
func build_chapter() -> ChapterData:
	var chapter := ChapterData.new()
	chapter.id = RUNTIME_ID
	chapter.display_name = "Last Stand"
	chapter.town_name = "Last Stand  -  Cycle %d" % cycle
	chapter.max_ammunition_rarity = BulletDefinition.Rarity.RARE
	var regulars: Array[BountyData] = []
	for contract in base_contracts(Encounter.REGULAR):
		regulars.append(scaled_contract(contract, 0))
	var thresholds := config.elite_thresholds()
	var elites: Array[BountyData] = []
	var all_elites := base_contracts(Encounter.ELITE)
	for i in elite_ids.size():
		for contract in all_elites:
			if String(contract.id) == elite_ids[i]:
				elites.append(scaled_contract(contract, thresholds[i] if i < thresholds.size() else 0))
	var boss: BountyData
	for contract in base_contracts(Encounter.BOSS):
		if String(contract.id) == boss_id:
			boss = scaled_contract(contract, 0)
	chapter.set_runtime_roster(regulars, elites, boss, config.regular_count())
	return chapter

func scaled_contract(base: BountyData, required_wins: int) -> BountyData:
	var copy := base.duplicate() as BountyData
	copy.enemy = scaled_enemy(base.enemy, required_wins)
	copy.first_stage = 1
	copy.last_stage = 0
	return copy

## A copy of the enemy for this cycle: more HP, Attack/Counter, Poison and
## Block, capped. Heal and Jam keep their amounts. The base is untouched.
func scaled_enemy(base: EnemyDefinition, required_wins := 0) -> EnemyDefinition:
	var key := "%s|%d|%d" % [base.get_instance_id(), cycle, required_wins]
	if _scaled.has(key):
		return _scaled[key]
	var copy := base.duplicate(true) as EnemyDefinition
	copy.base_definition = base.base_definition if base.base_definition else base
	copy.required_bounty_wins = required_wins
	copy.max_hp = maxi(1, roundi(base.max_hp * config.hp_multiplier(cycle)))
	var bonuses: Array[int] = []
	for slot in base.actions:
		var bonus := GameLimits.MAX_SAFE_INT
		for option in slot.options:
			if option:
				for effect in option.effects():
					bonus = mini(bonus, action_bonus(effect.action_type))
		bonuses.append(0 if bonus == GameLimits.MAX_SAFE_INT else bonus)
	copy.action_amount_bonuses = bonuses
	if base.next_phase:
		copy.next_phase = scaled_enemy(base.next_phase)
	_scaled[key] = copy
	return copy

func action_bonus(type: EnemyAction.Type) -> int:
	match type:
		EnemyAction.Type.ATTACK, EnemyAction.Type.COUNTER:
			return LastStandConfig.step_bonus(config.attack_growth, config.attack_bonus_cap, cycle)
		EnemyAction.Type.POISON, EnemyAction.Type.BURN:
			return LastStandConfig.step_bonus(config.status_growth, config.status_bonus_cap, cycle)
		EnemyAction.Type.BLOCK:
			return LastStandConfig.step_bonus(config.block_growth, config.block_bonus_cap, cycle)
	return 0

# --- Encounter order -----------------------------------------------------------------

## The next encounter type in the cycle; Elites and the Boss are mandatory.
func next_step(run: RunData) -> Encounter:
	var position := run.regular_bounty_wins + run.defeated_lieutenant_ids.size()
	return config.cycle[position] if position < config.cycle.size() else Encounter.BOSS

func can_hunt(run: RunData, contract: BountyData) -> bool:
	if not contract or run.status != RunData.Status.ACTIVE or run.boss_completed:
		return false
	match next_step(run):
		Encounter.REGULAR:
			return contract in run.current_offers and contract not in run.lieutenants and contract != run.chapter.gang_leader
		Encounter.ELITE:
			var due := run.defeated_lieutenant_ids.size()
			return due < run.lieutenants.size() and contract == run.lieutenants[due]
	return contract == run.chapter.gang_leader

## Regular offers avoid recent enemies, and Jam right after a Jam encounter.
func filter_offers(pool: Array[BountyData]) -> Array[BountyData]:
	var last_jam := false
	if not recent.is_empty():
		for contract in base_contracts(Encounter.REGULAR) + base_contracts(Encounter.ELITE) + base_contracts(Encounter.BOSS):
			if String(contract.enemy.get_id()) == recent[-1]:
				last_jam = uses_jam(contract.enemy)
	var fresh := pool.filter(func(c: BountyData) -> bool: return String(c.enemy.get_id()) not in recent and not (last_jam and uses_jam(c.enemy)))
	if fresh.size() >= 3:
		var typed: Array[BountyData] = []
		typed.assign(fresh)
		return typed
	var calmer := pool.filter(func(c: BountyData) -> bool: return not (last_jam and uses_jam(c.enemy)) and (recent.is_empty() or String(c.enemy.get_id()) != recent[-1]))
	var result: Array[BountyData] = []
	result.assign(calmer if not calmer.is_empty() else pool)
	return result

func remember(enemy: EnemyDefinition) -> void:
	recent.append(String(enemy.get_id()))
	while recent.size() > maxi(1, config.repeat_window):
		recent.remove_at(0)

## Position in the cycle (0-based) of the next encounter.
func position(run: RunData) -> int:
	return mini(run.regular_bounty_wins + run.defeated_lieutenant_ids.size() + int(run.boss_completed), config.cycle.size() - 1)

## Cycle position (0-based) of this run's Elite at index.
func elite_position(index: int) -> int:
	var seen := -1
	for i in config.cycle.size():
		if config.cycle[i] == Encounter.ELITE:
			seen += 1
			if seen == index:
				return i
	return config.cycle.size() - 1

## "Encounter 2/9  -  Elite in 2" for the town header.
func milestone_text(run: RunData) -> String:
	var at := position(run)
	var upcoming := "Boss"
	var steps := 0
	for i in range(at, config.cycle.size()):
		if config.cycle[i] != Encounter.REGULAR:
			upcoming = "Elite" if config.cycle[i] == Encounter.ELITE else "Boss"
			break
		steps += 1
	var when := "now" if steps == 0 else "in %d" % steps
	return "Encounter %d/%d  -  %s %s" % [at + 1, config.cycle.size(), upcoming, when]

func money_multiplier() -> float:
	return config.money_multiplier(cycle)

func awards_ammunition(contract: BountyData) -> bool:
	match contract.contract_type:
		BountyData.ContractType.BOSS: return config.ammunition_after_boss
		BountyData.ContractType.LIEUTENANT: return config.ammunition_after_elite
	return config.ammunition_after_regular

func awards_trinket(contract: BountyData, rng: RandomNumberGenerator) -> bool:
	match contract.contract_type:
		BountyData.ContractType.BOSS: return config.trinket_after_boss
		BountyData.ContractType.LIEUTENANT: return config.trinket_after_elite
	return config.regular_trinket_chance > 0.0 and rng.randf() < config.regular_trinket_chance

# --- Save -----------------------------------------------------------------------------------

func to_dict(run: RunData) -> Dictionary:
	return {"cycle": cycle, "elites": elite_ids, "boss": boss_id, "recent": recent, "boss_completed": run.boss_completed}

## Restores the plan; false when the saved data is unusable.
func from_dict(saved: Variant) -> bool:
	if not saved is Dictionary:
		return false
	var c: Variant = saved.get("cycle")
	if typeof(c) not in [TYPE_INT, TYPE_FLOAT] or int(c) < 1:
		return false
	for key in ["elites", "recent"]:
		if not saved.get(key) is Array:
			return false
	if not saved.get("boss") is String or not saved.get("boss_completed", false) is bool:
		return false
	cycle = int(c)
	elite_ids = PackedStringArray(saved.elites)
	boss_id = saved.boss
	recent = PackedStringArray(saved.recent)
	return true
