class_name UnlockCondition
extends Resource

## One way a collectible becomes permanently unlocked. An UnlockRule lists one
## or more; meeting any of them unlocks the item.

enum Kind {
	## Unlocked from the start.
	DEFAULT,
	## Unlocked by a Campaign event (see milestone).
	CAMPAIGN_MILESTONE,
	## Can be offered while locked in Campaign reward pools; acquiring it unlocks it.
	CAMPAIGN_DISCOVERY,
	## Unlocked at a Hunt Rank, but never before the rule's minimum chapter is reached.
	HUNT_RANK,
}
enum Milestone {
	## chapter_id has been completed at least once.
	CHAPTER_COMPLETED,
	## chapter_id has been unlocked (reached).
	CHAPTER_REACHED,
	## The Gang Leader `boss` was beaten (its chapter completed).
	BOSS_DEFEATED,
}

@export var kind := Kind.DEFAULT

@export_group("Campaign milestone")
@export var milestone := Milestone.CHAPTER_COMPLETED
@export var chapter_id: StringName
@export var boss: EnemyDefinition

@export_group("Hunt Rank")
@export var rank: HunterRankData

static func default() -> UnlockCondition:
	return UnlockCondition.new()

static func at_rank(required: HunterRankData) -> UnlockCondition:
	var condition := UnlockCondition.new()
	condition.kind = Kind.HUNT_RANK
	condition.rank = required
	return condition

static func on_milestone(type: Milestone, chapter: StringName = &"", defeated: EnemyDefinition = null) -> UnlockCondition:
	var condition := UnlockCondition.new()
	condition.kind = Kind.CAMPAIGN_MILESTONE
	condition.milestone = type
	condition.chapter_id = chapter
	condition.boss = defeated
	return condition

static func discovery() -> UnlockCondition:
	var condition := UnlockCondition.new()
	condition.kind = Kind.CAMPAIGN_DISCOVERY
	return condition

## Unlocks without the player acquiring the item.
func is_automatic() -> bool:
	return kind != Kind.CAMPAIGN_DISCOVERY
