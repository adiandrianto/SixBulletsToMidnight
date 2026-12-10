class_name HuntProgressionData
extends Resource

## Hunt XP rewards and Hunt Rank thresholds, shared by Campaign and Last Stand.
##
## Hunt XP is permanent profile data. Rank is derived from total Hunt XP and
## never decreases. Hunt Rank is prestige only: it never gates Campaign
## progression and never grants HP, damage or defense.

## Every rank, any order; sorted by threshold when read. The lowest must be 0 XP.
@export var ranks: Array[HunterRankData] = []

@export_group("Victory XP")
## A regular bounty (enemy tier Normal).
@export_range(0, 1000, 1, "or_greater") var regular_victory_xp := 10
## A lieutenant or Veteran hunt (enemy tier Elite).
@export_range(0, 1000, 1, "or_greater") var elite_victory_xp := 25
## A Gang Leader showdown or any Boss-tier contract.
@export_range(0, 1000, 1, "or_greater") var boss_victory_xp := 50
## Paid once when a run ends in defeat (or is abandoned).
@export_range(0, 1000, 1, "or_greater") var defeat_xp := 0

@export_group("Campaign")
## Paid once per profile, the first time each chapter is completed.
@export_range(0, 1000, 1, "or_greater") var chapter_first_clear_xp := 50
## Optional bounty objective completed. 0 keeps objectives money-only.
@export_range(0, 1000, 1, "or_greater") var objective_bonus_xp := 0
## Per hour left on the midnight clock when its Gang Leader falls. 0 = money only.
@export_range(0, 1000, 1, "or_greater") var midnight_hour_xp := 0

@export_group("Last Stand")
## Victory XP multiplier by Last Stand cycle (difficulty). Entry 0 is cycle 1;
## higher difficulties reuse the last entry. Empty means 1.0.
@export var last_stand_difficulty_multipliers := PackedFloat32Array([1.0])

func sorted_ranks() -> Array[HunterRankData]:
	var sorted: Array[HunterRankData] = []
	for rank in ranks:
		if rank:
			sorted.append(rank)
	sorted.sort_custom(func(a: HunterRankData, b: HunterRankData) -> bool: return a.xp_threshold < b.xp_threshold)
	return sorted

## 1-based rank number reached with this much XP (0 only when no rank is configured).
func rank_number(xp: int) -> int:
	var number := 0
	for rank in sorted_ranks():
		if xp < rank.xp_threshold:
			break
		number += 1
	return number

func victory_xp(tier: EnemyDefinition.Tier) -> int:
	match tier:
		EnemyDefinition.Tier.ELITE: return elite_victory_xp
		EnemyDefinition.Tier.BOSS: return boss_victory_xp
		_: return regular_victory_xp

func last_stand_multiplier(difficulty: int) -> float:
	if last_stand_difficulty_multipliers.is_empty():
		return 1.0
	var index := clampi(difficulty - 1, 0, last_stand_difficulty_multipliers.size() - 1)
	return maxf(0.0, last_stand_difficulty_multipliers[index])

func last_stand_victory_xp(tier: EnemyDefinition.Tier, difficulty: int) -> int:
	return maxi(0, roundi(victory_xp(tier) * last_stand_multiplier(difficulty)))

## Empty when the data is usable; otherwise the first problem found.
func problem() -> String:
	var sorted := sorted_ranks()
	if sorted.is_empty():
		return "No Hunt Ranks configured."
	if sorted[0].xp_threshold != 0:
		return "The first Hunt Rank must start at 0 XP."
	var ids := {}
	for i in sorted.size():
		if sorted[i].id in ids:
			return "Duplicate Hunt Rank id %s." % sorted[i].id
		ids[sorted[i].id] = true
		if i > 0 and sorted[i].xp_threshold == sorted[i - 1].xp_threshold:
			return "Hunt Ranks %s and %s share a threshold." % [sorted[i - 1].id, sorted[i].id]
	return ""
