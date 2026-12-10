class_name LastStandConfig
extends Resource

## Last Stand: an endless run of bounty cycles built from the Campaign's own
## chapter enemies and contracts. Every value here is tuning; no combat rules
## live in this resource.

enum Encounter { REGULAR, ELITE, BOSS }

## One cycle, repeated forever. Regular steps offer a choice of bounties; Elite
## and Boss steps are mandatory. The cycle must end with exactly one Boss.
@export var cycle: Array[Encounter] = [
	Encounter.REGULAR, Encounter.REGULAR, Encounter.REGULAR, Encounter.ELITE,
	Encounter.REGULAR, Encounter.REGULAR, Encounter.REGULAR, Encounter.ELITE,
	Encounter.BOSS,
]

@export_group("Enemy pools")
## Campaign chapters whose regular bounties, elites and Gang Leaders are used.
@export var chapters: Array[ChapterData] = []
## How many of those chapters (from the first) feed cycle 1, 2, 3...; the last
## entry applies to every later cycle. Introduces complex enemies gradually.
@export var chapters_by_cycle := PackedInt32Array([2, 4, 6])
## An enemy fought in the last N encounters is not offered again when the pool
## has enough alternatives.
@export_range(0, 10) var repeat_window := 4
## Leave out bosses that rise in further phases (long fights, damage sponges).
@export var exclude_multi_phase_bosses := true
## At most this many Jam-using elites and bosses per cycle, and no Jam regular
## straight after a Jam encounter, so Jam never chains into a loop.
@export_range(0, 3) var max_jam_milestones_per_cycle := 1

@export_group("Scaling per cycle")
## Cycle 1 is unscaled. Each later cycle adds these, up to the caps.
@export_range(0.0, 1.0, 0.01) var hp_growth := 0.10
@export_range(1.0, 3.0, 0.05) var hp_multiplier_cap := 1.6
## Added to Attack and Counter amounts.
@export_range(0.0, 3.0, 0.05) var attack_growth := 1.0
@export_range(0, 10) var attack_bonus_cap := 4
## Added to Poison amounts.
@export_range(0.0, 3.0, 0.05) var status_growth := 0.5
@export_range(0, 10) var status_bonus_cap := 2
## Added to Block amounts.
@export_range(0.0, 3.0, 0.05) var block_growth := 0.5
@export_range(0, 10) var block_bonus_cap := 2
## Heal and Jam amounts are never scaled.

@export_group("Rewards")
## Bounty Money multiplier growth per cycle, capped.
@export_range(0.0, 1.0, 0.01) var money_growth := 0.10
@export_range(1.0, 3.0, 0.05) var money_multiplier_cap := 1.5
@export var ammunition_after_regular := true
@export var ammunition_after_elite := true
@export var ammunition_after_boss := true
@export var trinket_after_elite := true
@export var trinket_after_boss := true
## Chance of a trinket after a regular bounty.
@export_range(0.0, 1.0, 0.01) var regular_trinket_chance := 0.0

## Bonus for cycle number (1-based): floor(growth * (cycle - 1)), capped.
static func step_bonus(growth: float, cap: int, cycle_number: int) -> int:
	return mini(cap, floori(growth * maxi(0, cycle_number - 1) + 0.0001))

func hp_multiplier(cycle_number: int) -> float:
	return minf(hp_multiplier_cap, 1.0 + hp_growth * maxi(0, cycle_number - 1))

func money_multiplier(cycle_number: int) -> float:
	return minf(money_multiplier_cap, 1.0 + money_growth * maxi(0, cycle_number - 1))

func chapter_count(cycle_number: int) -> int:
	if chapters_by_cycle.is_empty():
		return chapters.size()
	return clampi(chapters_by_cycle[clampi(cycle_number - 1, 0, chapters_by_cycle.size() - 1)], 1, chapters.size())

## Regular steps before each Elite, in cycle order (the Elites' thresholds).
func elite_thresholds() -> PackedInt32Array:
	var thresholds := PackedInt32Array()
	var regulars := 0
	for step in cycle:
		if step == Encounter.REGULAR:
			regulars += 1
		elif step == Encounter.ELITE:
			thresholds.append(regulars)
	return thresholds

func regular_count() -> int:
	return cycle.count(Encounter.REGULAR)

func problems() -> PackedStringArray:
	var found := PackedStringArray()
	if cycle.is_empty() or cycle.back() != Encounter.BOSS or cycle.count(Encounter.BOSS) != 1:
		found.append("The cycle must end with exactly one Boss")
	if chapters.is_empty():
		found.append("No enemy chapters")
	return found
