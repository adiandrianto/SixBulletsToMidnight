class_name Collection
extends RefCounted

## Read-only queries over permanent collectible unlocks and reward eligibility.
##
## Three separate layers:
## - Permanent unlock status: the profile's unlocked_*_ids lists (stable IDs).
## - Reward eligibility: what a Campaign chapter or a Last Stand may offer now.
## - Run ownership: the run's pouch and owned trinkets (RunData / LastStandState).
## This class never changes any of them; CampaignManager applies unlocks.
##
## Stable IDs: ammunition str(BulletDefinition.id), trinkets TrinketData.id,
## revolvers RevolverData.id, Tricks TrickDefinition.get_id() (file name).

enum Kind { AMMUNITION, TRINKET, REVOLVER, TRICK }
const KINDS: Array[Kind] = [Kind.AMMUNITION, Kind.TRINKET, Kind.REVOLVER, Kind.TRICK]
const PROFILE_LISTS := {
	Kind.AMMUNITION: &"unlocked_ammunition_ids",
	Kind.TRINKET: &"unlocked_trinket_ids",
	Kind.REVOLVER: &"unlocked_revolver_ids",
	Kind.TRICK: &"unlocked_trick_ids",
}
const KIND_NAMES := {Kind.AMMUNITION: "ammunition", Kind.TRINKET: "trinket", Kind.REVOLVER: "revolver", Kind.TRICK: "Trick"}

var profile: HunterProfile
var chapters: Array[ChapterData] = []
var ranks: Array[HunterRankData] = []

static var _legacy_rules := {}

func _init(career: HunterProfile, campaign_chapters: Array[ChapterData] = [], hunt_ranks: Array[HunterRankData] = []) -> void:
	profile = career
	chapters = campaign_chapters
	ranks = hunt_ranks

# --- Catalogue ------------------------------------------------------------------------

## Every collectible of a kind, in display order. Retired items are included.
static func items(kind: Kind) -> Array:
	match kind:
		Kind.AMMUNITION: return DuelCatalog.BULLETS.duplicate()
		Kind.TRINKET: return TrinketManager.ITEMS.values()
		Kind.REVOLVER: return DuelCatalog.REVOLVERS.duplicate()
		Kind.TRICK: return DuelCatalog.all_tricks()
	return []

static func kind_of(item: Resource) -> Kind:
	if item is TrinketData:
		return Kind.TRINKET
	if item is RevolverData:
		return Kind.REVOLVER
	if item is TrickDefinition:
		return Kind.TRICK
	return Kind.AMMUNITION

static func id_of(item: Resource) -> String:
	if item is BulletDefinition:
		return str(item.id)
	if item is TrickDefinition:
		return String(item.get_id())
	if item is TrinketData or item is RevolverData:
		return String(item.id)
	return ""

static func title_of(item: Resource) -> String:
	if item is RevolverData:
		return item.display_name
	return item.title if item and "title" in item else ""

static func find(kind: Kind, id: String) -> Resource:
	for item: Resource in items(kind):
		if id_of(item) == id:
			return item
	return null

## Retired items (requires_redesign) are never unlocked, offered or owned anew.
static func retired(item: Resource) -> bool:
	return item == null or ("requires_redesign" in item and item.requires_redesign)

## The item's rule, or one derived from its legacy fields when it has none.
static func rule_for(item: Resource) -> UnlockRule:
	if item and "unlock" in item and item.unlock:
		return item.unlock
	if _legacy_rules.has(item):
		return _legacy_rules[item]
	var conditions: Array[UnlockCondition] = []
	if item is BulletDefinition:
		if item in DuelCatalog.starting_pouch():
			conditions.append(UnlockCondition.default())
		elif item.minimum_hunter_rank:
			conditions.append(UnlockCondition.at_rank(item.minimum_hunter_rank))
	elif item is TrickDefinition:
		if item in DuelCatalog.STARTING_TRICKS:
			conditions.append(UnlockCondition.default())
		elif item.minimum_hunter_rank:
			conditions.append(UnlockCondition.at_rank(item.minimum_hunter_rank))
	elif item is RevolverData:
		if item.minimum_rank:
			conditions.append(UnlockCondition.at_rank(item.minimum_rank))
		if item.required_defeat:
			conditions.append(UnlockCondition.on_milestone(UnlockCondition.Milestone.BOSS_DEFEATED, &"", item.required_defeat))
		if conditions.is_empty():
			conditions.append(UnlockCondition.default())
	else:
		conditions.append(UnlockCondition.default())
	var rule := UnlockRule.make(conditions)
	_legacy_rules[item] = rule
	return rule

# --- Permanent unlock status ----------------------------------------------------------

func unlocked_ids(kind: Kind) -> PackedStringArray:
	return profile.get(PROFILE_LISTS[kind]) if profile else PackedStringArray()

func is_unlocked(kind: Kind, id: String) -> bool:
	return id in unlocked_ids(kind)

## Unlocked catalogue items of a kind, retired ones excluded.
func unlocked_items(kind: Kind) -> Array:
	var ids := unlocked_ids(kind)
	return items(kind).filter(func(item: Resource) -> bool: return not retired(item) and id_of(item) in ids)

func chapter_index(id: StringName) -> int:
	for i in chapters.size():
		if chapters[i].id == id:
			return i
	return -1

func chapter_reached(id: StringName) -> bool:
	return id.is_empty() or (profile and String(id) in profile.unlocked_chapter_ids)

func rank_reached(rank: HunterRankData) -> bool:
	if not rank:
		return true
	var index := ranks.find(rank)
	if index >= 0:
		return profile.hunter_rank >= index + 1
	return profile.hunter_xp >= rank.xp_threshold

func condition_met(condition: UnlockCondition, rule: UnlockRule) -> bool:
	if not condition or not BuildConfig.allows_condition(condition):
		return false
	match condition.kind:
		UnlockCondition.Kind.DEFAULT:
			return true
		UnlockCondition.Kind.HUNT_RANK:
			return rank_reached(condition.rank) and chapter_reached(rule.minimum_chapter_id)
		UnlockCondition.Kind.CAMPAIGN_MILESTONE:
			match condition.milestone:
				UnlockCondition.Milestone.CHAPTER_COMPLETED:
					return String(condition.chapter_id) in profile.completed_chapter_ids
				UnlockCondition.Milestone.CHAPTER_REACHED:
					return chapter_reached(condition.chapter_id)
				UnlockCondition.Milestone.BOSS_DEFEATED:
					for chapter in chapters:
						if chapter.gang_leader and chapter.gang_leader.enemy == condition.boss and String(chapter.id) in profile.completed_chapter_ids:
							return true
	return false

## Items whose automatic conditions are met now (unlocked or not), retired excluded.
func satisfied_ids(kind: Kind) -> PackedStringArray:
	var ids := PackedStringArray()
	for item: Resource in items(kind):
		if retired(item):
			continue
		var rule := rule_for(item)
		if rule.conditions.any(func(c: UnlockCondition) -> bool: return c != null and c.is_automatic() and condition_met(c, rule)):
			ids.append(id_of(item))
	return ids

## Automatic unlocks that are due but not yet recorded on the profile.
func pending_unlocks(kind: Kind) -> PackedStringArray:
	var owned := unlocked_ids(kind)
	var due := PackedStringArray()
	for id in satisfied_ids(kind):
		if id not in owned:
			due.append(id)
	return due

# --- Unlock requirements --------------------------------------------------------------

func chapter_name(id: StringName) -> String:
	var index := chapter_index(id)
	return chapters[index].display_name if index >= 0 and not chapters[index].display_name.is_empty() else String(id)

func condition_text(condition: UnlockCondition, rule: UnlockRule) -> String:
	var gate := "" if rule.minimum_chapter_id.is_empty() else " (from %s)" % chapter_name(rule.minimum_chapter_id)
	match condition.kind:
		UnlockCondition.Kind.DEFAULT:
			return "Available from the start"
		UnlockCondition.Kind.HUNT_RANK:
			return "Reach %s rank%s" % [condition.rank.display_name if condition.rank else "?", gate]
		UnlockCondition.Kind.CAMPAIGN_DISCOVERY:
			return "Claim it as a Campaign reward%s" % gate
		UnlockCondition.Kind.CAMPAIGN_MILESTONE:
			match condition.milestone:
				UnlockCondition.Milestone.CHAPTER_COMPLETED:
					return "Complete %s" % chapter_name(condition.chapter_id)
				UnlockCondition.Milestone.CHAPTER_REACHED:
					return "Reach %s" % chapter_name(condition.chapter_id)
				UnlockCondition.Milestone.BOSS_DEFEATED:
					return "Defeat %s" % (condition.boss.title if condition.boss else "?")
	return "?"

## One entry per condition: {kind, text, met}. Discovery is met once unlocked.
func requirements(kind: Kind, id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var item := find(kind, id)
	if not item:
		return result
	var rule := rule_for(item)
	for condition in rule.conditions:
		if condition and BuildConfig.allows_condition(condition):
			var met := is_unlocked(kind, id) if condition.kind == UnlockCondition.Kind.CAMPAIGN_DISCOVERY else condition_met(condition, rule)
			result.append({"kind": condition.kind, "text": condition_text(condition, rule), "met": met})
	return result

## Compact form for small cards: "Gunslinger rank, Ch 3+ / Campaign reward".
func requirement_short(kind: Kind, id: String) -> String:
	var item := find(kind, id)
	if retired(item):
		return "Pending redesign"
	if is_unlocked(kind, id):
		return "Unlocked"
	var rule := rule_for(item)
	var gate := "" if rule.minimum_chapter_id.is_empty() else ", from %s" % chapter_name(rule.minimum_chapter_id)
	var ways := PackedStringArray()
	for condition in rule.conditions:
		if not condition or not BuildConfig.allows_condition(condition):
			continue
		match condition.kind:
			UnlockCondition.Kind.HUNT_RANK:
				ways.append("%s rank%s" % [condition.rank.display_name if condition.rank else "?", gate])
			UnlockCondition.Kind.CAMPAIGN_DISCOVERY:
				ways.append("Campaign reward")
			UnlockCondition.Kind.CAMPAIGN_MILESTONE:
				ways.append(condition_text(condition, rule))
	return " / ".join(ways) if not ways.is_empty() else "Locked"

## "Unlocked", "Retired", or every way to unlock it joined by " or ".
func requirement_text(kind: Kind, id: String) -> String:
	var item := find(kind, id)
	if retired(item):
		return "Pending redesign"
	if is_unlocked(kind, id):
		return "Unlocked"
	var ways := PackedStringArray()
	for entry in requirements(kind, id):
		ways.append(entry.text)
	return "Locked" if ways.is_empty() else " or ".join(ways)

# --- Reward eligibility ---------------------------------------------------------------

## A locked item may be offered in this chapter's Campaign rewards.
func can_discover(item: Resource, chapter: ChapterData) -> bool:
	if retired(item) or not chapter:
		return false
	var rule := rule_for(item)
	if not rule.is_discoverable():
		return false
	if rule.minimum_chapter_id.is_empty():
		return true
	var gate := chapter_index(rule.minimum_chapter_id)
	var here := chapter_index(chapter.id)
	return gate < 0 or (here >= gate)

## False while a chapter is earlier than the item's minimum chapter.
func chapter_allows(item: Resource, chapter: ChapterData) -> bool:
	var gate := chapter_index(rule_for(item).minimum_chapter_id)
	var here := chapter_index(chapter.id) if chapter else -1
	return gate < 0 or here < 0 or here >= gate

## Campaign reward candidates for a chapter. run_unlocked is the run's snapshot
## of permanent unlocks (taken at run start); locked items join only through Discovery.
func campaign_rewards(kind: Kind, chapter: ChapterData, run_unlocked: PackedStringArray) -> Array:
	if BuildConfig.is_demo and chapter and not BuildConfig.allows_chapter(chapter.id):
		return []
	var available := items(kind)
	var source: Array = available
	if chapter and chapter.reward_pool:
		source = chapter.reward_pool.ammunition if kind == Kind.AMMUNITION else chapter.reward_pool.trinkets if kind == Kind.TRINKET else []
	var result := []
	for item: Resource in source:
		if BuildConfig.is_demo and item not in available:
			continue
		if not item or retired(item) or item in result:
			continue
		var rule := rule_for(item)
		var gate := chapter_index(rule.minimum_chapter_id)
		if chapter and gate >= 0 and chapter_index(chapter.id) >= 0 and chapter_index(chapter.id) < gate:
			continue
		# Chapter limits apply even to permanently unlocked rounds.
		if item is BulletDefinition and chapter and not chapter.allows_ammunition(item):
			continue
		if id_of(item) in run_unlocked or can_discover(item, chapter):
			result.append(item)
	return result

func campaign_ammunition(chapter: ChapterData, run_unlocked: PackedStringArray) -> Array[BulletDefinition]:
	var result: Array[BulletDefinition] = []
	result.assign(campaign_rewards(Kind.AMMUNITION, chapter, run_unlocked))
	return result

func campaign_trinkets(chapter: ChapterData, run_unlocked: PackedStringArray) -> Array[TrinketData]:
	var result: Array[TrinketData] = []
	result.assign(campaign_rewards(Kind.TRINKET, chapter, run_unlocked))
	return result

## Last Stand offers permanently unlocked items only.
func last_stand_ammunition() -> Array[BulletDefinition]:
	var result: Array[BulletDefinition] = []
	result.assign(unlocked_items(Kind.AMMUNITION))
	return result

func last_stand_trinkets() -> Array[TrinketData]:
	var result: Array[TrinketData] = []
	result.assign(unlocked_items(Kind.TRINKET))
	return result

# --- Data checks ----------------------------------------------------------------------

## Configuration problems, including collectibles that could be missed forever.
func problems() -> PackedStringArray:
	var found := PackedStringArray()
	for kind in KINDS:
		for item: Resource in items(kind):
			if retired(item):
				continue
			var label := "%s %s" % [KIND_NAMES[kind], title_of(item)]
			var rule := rule_for(item)
			if rule.conditions.is_empty() or rule.conditions.has(null):
				found.append("%s has an empty unlock condition" % label)
				continue
			if not rule.has_guaranteed_path():
				found.append("%s can only be discovered: add a Milestone or Hunt Rank condition so it is never missable" % label)
			var gate := -1
			if not rule.minimum_chapter_id.is_empty():
				gate = chapter_index(rule.minimum_chapter_id)
				if gate < 0:
					found.append("%s minimum chapter %s does not exist" % [label, rule.minimum_chapter_id])
			if rule.is_discoverable():
				if kind not in [Kind.AMMUNITION, Kind.TRINKET]:
					found.append("%s: only ammunition and trinkets are Campaign rewards" % label)
				elif not _offered_somewhere(item, gate):
					found.append("%s is discoverable but in no chapter reward pool at or after its minimum chapter" % label)
			for condition in rule.conditions:
				if condition.kind == UnlockCondition.Kind.HUNT_RANK and (not condition.rank or (not ranks.is_empty() and condition.rank not in ranks)):
					found.append("%s needs a Hunt Rank from the progression table" % label)
				if condition.kind == UnlockCondition.Kind.CAMPAIGN_MILESTONE:
					if condition.milestone == UnlockCondition.Milestone.BOSS_DEFEATED:
						if not chapters.any(func(c: ChapterData) -> bool: return c.gang_leader and c.gang_leader.enemy == condition.boss):
							found.append("%s milestone boss leads no chapter" % label)
					elif not BuildConfig.allows_condition(condition):
						continue
					elif chapter_index(condition.chapter_id) < 0:
						found.append("%s milestone chapter %s does not exist" % [label, condition.chapter_id])
					elif gate >= 0 and chapter_index(condition.chapter_id) < gate:
						found.append("%s milestone comes before its minimum chapter" % label)
	return found

func _offered_somewhere(item: Resource, gate: int) -> bool:
	for i in range(maxi(gate, 0), chapters.size()):
		var chapter := chapters[i]
		if item is BulletDefinition and not chapter.allows_ammunition(item):
			continue
		var pool := chapter.reward_pool
		if not pool or (item is BulletDefinition and item in pool.ammunition) or (item is TrinketData and item in pool.trinkets):
			return true
	return false
