class_name StartingPouch
extends RefCounted

var rounds: Array[BulletDefinition] = []
var replacements := 0
var cost := 0
var problem := ""

# Starting-loadout copy limits. During a run RunData.COPY_LIMITS and the revolver's
# pouch_capacity apply to rewards and the Gunsmith.
## Basic (zero-cost) starter ammunition: max(default starter copies, BASIC_COPY_FLOOR).
const BASIC_COPY_FLOOR := 3
## Everything else, by rarity. Wild Round overrides this with starting_copy_limit = 2.
const RARITY_COPY_LIMITS: Dictionary[BulletDefinition.Rarity, int] = {
	BulletDefinition.Rarity.COMMON: 3,
	BulletDefinition.Rarity.UNCOMMON: 2,
	BulletDefinition.Rarity.RARE: 1,
}

## Copies of this type allowed in the starting pouch. The default pouch is always valid.
static func copy_limit(bullet: BulletDefinition) -> int:
	var default_copies := DuelCatalog.starting_pouch().count(bullet)
	if bullet.starting_copy_limit >= 0:
		return maxi(bullet.starting_copy_limit, default_copies)
	if bullet.replacement_cost() == 0:
		return maxi(default_copies, BASIC_COPY_FLOOR)
	return maxi(RARITY_COPY_LIMITS.get(bullet.rarity, 1), default_copies)

static func default_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for bullet in DuelCatalog.starting_pouch():
		ids.append(str(bullet.id))
	return ids

func _init(ids: PackedStringArray, career: HunterProfile, rank: HunterRankData) -> void:
	var defaults := DuelCatalog.starting_pouch()
	if ids.size() != defaults.size():
		problem = "The starting pouch must contain %d rounds." % defaults.size()
		return
	for i in ids.size():
		if ids[i] == str(defaults[i].id):
			rounds.append(defaults[i])
			continue
		var bullet := DuelCatalog.bullet_by_id(ids[i])
		if not bullet or not bullet.starting_loadout_eligible or bullet.requires_redesign or ids[i] not in career.unlocked_ammunition_ids:
			problem = "This round is unavailable for the starting pouch."
			return
		rounds.append(bullet)
		replacements += 1
		cost += bullet.replacement_cost()
	var copies: Dictionary[BulletDefinition, int] = {}
	for bullet in rounds:
		copies[bullet] = copies.get(bullet, 0) + 1
		if copies[bullet] > copy_limit(bullet):
			problem = "Copy limit reached: at most %d %s." % [copy_limit(bullet), bullet.title]
			return
	if replacements > (rank.pouch_replacements if rank else 0):
		problem = "Replacement limit reached."
	elif cost > (rank.pouch_budget if rank else 0):
		problem = "Replacement exceeds the pouch budget."
