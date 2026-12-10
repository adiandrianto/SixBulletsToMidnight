class_name UnlockRule
extends Resource

## How one collectible (ammunition, trinket, revolver or Trick) becomes
## permanently unlocked. Meeting any condition unlocks it. Query it through
## Collection, never by reading the profile lists directly.
##
## Every item with a Discovery condition should also have a Milestone or Hunt
## Rank condition, so bad luck can never make it permanently missable.
## Collection.problems() reports rules that break this.

@export var conditions: Array[UnlockCondition] = []
## Campaign gate. Before this chapter is reached the item cannot be discovered
## and Hunt Rank conditions do not count. Empty means no gate.
@export var minimum_chapter_id: StringName
## Optional label for a set unlocked together (for example "status").
@export var group: StringName

func has_kind(kind: UnlockCondition.Kind) -> bool:
	return conditions.any(func(c: UnlockCondition) -> bool: return c != null and c.kind == kind)

func is_default() -> bool:
	return has_kind(UnlockCondition.Kind.DEFAULT)

func is_discoverable() -> bool:
	return has_kind(UnlockCondition.Kind.CAMPAIGN_DISCOVERY)

## True when some condition unlocks the item without luck in reward draws.
func has_guaranteed_path() -> bool:
	return conditions.any(func(c: UnlockCondition) -> bool: return c != null and c.is_automatic())

static func make(list: Array[UnlockCondition], minimum_chapter: StringName = &"", label: StringName = &"") -> UnlockRule:
	var rule := UnlockRule.new()
	rule.conditions = list
	rule.minimum_chapter_id = minimum_chapter
	rule.group = label
	return rule
