class_name ComboResolver
extends RefCounted

const C := BulletDefinition.Category
const Mode := ComboDefinition.MatchMode

## Active combos come from this resource; edit it (or use the Combo Lab) instead
## of this file. A Duel may replace definitions for one encounter.
const ACTIVE_COMBOS := preload("uid://28mvukrvx457")  # res://data/combos/active_combos.tres

var definitions: Array[ComboDefinition] = ACTIVE_COMBOS.combos.duplicate()
var history: Array[ShotRecord] = []
var recent: Array[ShotRecord] = []
var last_shot_id := 0
var activated: Dictionary[StringName, bool] = {}

class MatchResult:
	var combo: ComboDefinition
	var substitutions := 0
	var protected := false
	var shot: ShotRecord
	var middle: ShotRecord
	var contributors: Array[ShotRecord] = []

func sequence(shots: Array[ShotRecord] = history) -> Array[int]:
	var categories: Array[int] = []
	for shot in shots:
		categories.append(shot.category)
	return categories

# Pure preview of sequences ending at the next shot, including a real empty.
func evaluate(category: BulletDefinition.Category, _insured: bool = false) -> MatchResult:
	var categories := sequence()
	categories.append(category)
	return evaluate_categories(categories)

func evaluate_categories(categories: Array[int]) -> MatchResult:
	var result := MatchResult.new()
	for combo in definitions:
		var size := combo.pattern.size()
		if activated.has(combo.id) or categories.size() < size:
			continue
		var substitutions := match_suffix(combo, categories.slice(-size))
		if substitutions >= 0 and outranks(combo, substitutions, result):
			result.combo = combo
			result.substitutions = substitutions
	return result

func outranks(combo: ComboDefinition, substitutions: int, other: MatchResult) -> bool:
	if other.combo == null:
		return true
	if combo.pattern.size() != other.combo.pattern.size():
		return combo.pattern.size() > other.combo.pattern.size()
	# "Three different categories" (DISTINCT) is the fallback among triples;
	# specific triples always win.
	if (combo.match_mode == Mode.DISTINCT) != (other.combo.match_mode == Mode.DISTINCT):
		return combo.match_mode != Mode.DISTINCT
	if substitutions != other.substitutions:
		return substitutions < other.substitutions
	if combo.priority != other.combo.priority:
		return combo.priority > other.combo.priority
	return String(combo.id) < String(other.combo.id)

func match_suffix(combo: ComboDefinition, categories: Array[int]) -> int:
	if C.MISFIRE in categories and not ComboDefinition.PatternSlot.EMPTY in combo.pattern:
		return -1
	if combo.match_mode in [Mode.ORDERED, Mode.RAW_ORDERED, Mode.SAME_CATEGORY]:
		return match_prefix(combo, categories)
	# Wild counts toward every combo. Each Wild used is one substitution, so an
	# exact match still outranks the same combo completed with a Wild.
	if combo.match_mode == Mode.DISTINCT:
		# Wild is assigned deterministically to a category not already present,
		# so the pattern holds whenever the non-Wild categories are all distinct.
		var seen := {}
		var wilds := 0
		for category in categories:
			if category == C.WILD:
				wilds += 1
			elif seen.has(category):
				return -1
			else:
				seen[category] = true
		return wilds if categories.size() == combo.pattern.size() else -1
	# One pair: exactly two categories. A Wild joins whichever side is needed,
	# so it fails only when three different non-Wild categories appear.
	var unique := {}
	var wilds := 0
	for category in categories:
		if category == C.WILD:
			wilds += 1
		else:
			unique[category] = true
	if unique.size() > 2 or (unique.size() < 2 and wilds == 0):
		return -1
	return wilds

func match_prefix(combo: ComboDefinition, categories: Array[int]) -> int:
	if categories.size() > combo.pattern.size():
		return -1
	var substitutions := 0
	# Same category: every non-Wild shot shares one category; Wilds fill in.
	var shared := -1
	for i in categories.size():
		var category := categories[i]
		if combo.pattern[i] == ComboDefinition.PatternSlot.EMPTY:
			if category != C.MISFIRE:
				return -1
			continue
		if category == C.MISFIRE:
			return -1
		if category == C.WILD:
			# Wild counts toward any non-E slot. Raw Ordered behaves like Ordered.
			if combo.match_mode == Mode.SAME_CATEGORY or combo.pattern[i] != C.WILD:
				substitutions += 1
		elif combo.match_mode == Mode.SAME_CATEGORY:
			if shared >= 0 and category != shared:
				return -1
			shared = category
		elif combo.pattern[i] != category:
			return -1
	return substitutions

func preview(category: BulletDefinition.Category, insured: bool = false) -> ComboDefinition:
	return evaluate(category, insured).combo

# Recording selects one eligible combo; Duel claims it before applying effects.
func register(shot: ShotRecord, insured: bool = false) -> ComboDefinition:
	return record_candidate(shot, insured).combo

func record_candidate(shot: ShotRecord, _insured: bool = false) -> MatchResult:
	if shot.shot_id <= last_shot_id:
		return MatchResult.new()
	last_shot_id = shot.shot_id
	recent.append(shot)
	if shot.jammed:
		# Enemy jams break the sequence and never fill E.
		history.clear()
		return MatchResult.new()
	history.append(shot)
	var result := evaluate_categories(sequence())
	if result.combo:
		result.shot = shot
		result.contributors = history.slice(-result.combo.pattern.size())
		result.middle = result.contributors[result.contributors.size() - 2]
		shot.matched_categories = sequence().slice(-result.combo.pattern.size())
	return result

func claim(result: MatchResult) -> bool:
	if result.combo == null or result.shot == null or result.shot.combo != null or activated.has(result.combo.id):
		return false
	activated[result.combo.id] = true
	result.shot.combo = result.combo
	return true

func clear_turn() -> void:
	history.clear()
	activated.clear()

func best_candidate(best: MatchResult, candidate: MatchResult) -> MatchResult:
	if candidate.combo and outranks(candidate.combo, candidate.substitutions, best):
		return candidate
	return best
