class_name DuelCatalog
extends RefCounted

## Code-facing view of data/catalog.tres (CatalogData). Edit the resource to
## add content; these lists are filled from it when the class first loads.

const DATA_PATH := "uid://dh4kf4bkgjsxj"  # res://data/catalog.tres
## Quick Load's fixed slot in every starting loadout.
const RELOAD_SLOT := 2

static var DATA: CatalogData = _load_data()

static var REVOLVERS: Array[RevolverData] = DATA.revolvers
static var DEFAULT_REVOLVER: RevolverData = DATA.revolvers[0]
static var BULLETS: Array[BulletDefinition] = DATA.bullets
static var STARTING_TRICKS: Array[TrickDefinition] = DATA.starting_tricks
## Tricks beyond the starting four, unlocked by Hunter Rank.
static var UNLOCKABLE_TRICKS: Array[TrickDefinition] = DATA.unlockable_tricks
static var ENEMIES: Array[EnemyDefinition] = DATA.enemies
static var SPEED_LOADER: TrickDefinition = DATA.speed_loader
static var FAN_THE_HAMMER: TrickDefinition = DATA.fan_the_hammer
static var WILD_CARD: TrickDefinition = DATA.wild_card
static var STEADY_HAND: TrickDefinition = DATA.steady_hand
static var GREASE: TrickDefinition = DATA.grease


static func _load_data() -> CatalogData:
	var data := load(DATA_PATH) as CatalogData
	assert(data != null, "Missing catalog resource at %s." % DATA_PATH)
	var problems := data.validate()
	if not problems.is_empty():
		push_error("Catalog is misconfigured: %s" % "; ".join(problems))
	return data


static func revolver_for_id(id: StringName) -> RevolverData:
	for revolver in REVOLVERS:
		if revolver.id == id:
			return revolver
	return null


## Starting and unlockable Tricks, each listed once.
static func all_tricks() -> Array[TrickDefinition]:
	var catalogue: Array[TrickDefinition] = []
	for trick in STARTING_TRICKS + UNLOCKABLE_TRICKS:
		if trick not in catalogue:
			catalogue.append(trick)
	return catalogue


static func default_trick_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for trick in STARTING_TRICKS:
		ids.append(trick.get_id())
	return ids


static func ammunition_ids_for_xp(xp: int) -> PackedStringArray:
	var defaults := starting_pouch()
	var ids := PackedStringArray()
	for bullet in BULLETS:
		if bullet in defaults or (not bullet.requires_redesign and bullet.minimum_hunter_rank and xp >= bullet.minimum_hunter_rank.xp_threshold):
			ids.append(str(bullet.id))
	return ids


static func ammunition_for_ids(ids: PackedStringArray) -> Array[BulletDefinition]:
	var eligible: Array[BulletDefinition] = []
	for bullet in BULLETS:
		if not bullet.requires_redesign and str(bullet.id) in ids:
			eligible.append(bullet)
	return eligible


static func bullet_by_id(id: String) -> BulletDefinition:
	for bullet in BULLETS:
		if str(bullet.id) == id:
			return bullet
	return null


static func starting_pouch() -> Array[BulletDefinition]:
	return DATA.starting_pouch.rounds.duplicate()
