class_name PlaytestEncounters
extends RefCounted
## Encounters available to duel simulations. Uses the enemy resources
## directly, because DuelCatalog.ENEMIES lists only four of them.

const IDS := ["drifter", "rustler", "dusty_pete", "sodbuster_sam", "quickdraw",
	"bootlegger", "gravedigger", "gambler", "snake_oil", "snakebite", "hangman",
	"cardsharp", "stagecoach_guard", "posse_rider", "duelist", "undertaker", "silver_tongue",
	"claim_jumper", "dynamiter", "bushwhacker", "mule_skinner", "sheriff", "saboteur",
	"powder_monkey", "berserker", "hellfire_preacher", "scalp_hunter", "night_rider", "iron_widow", "hex_gunner", "bounty_killer",
	"hollow_gunman", "revenant", "plague_rider", "gravekeeper", "coroner"]

## id -> enemies in roster order. "showdown" is the Gang Leader with the two
## highest-threat lieutenants, the hardest showdown a run can produce.
static func all() -> Dictionary[String, Array]:
	var result: Dictionary[String, Array] = {}
	for id: String in IDS:
		result[id] = [enemy(id)]
	result["showdown"] = [enemy("hangman"), enemy("snakebite"), enemy("sheriff")]
	return result

static func enemy(id: String) -> EnemyDefinition:
	var filename := "%s.tres" % id
	var directory := "res://data/enemies"
	if ResourceLoader.exists(directory.path_join(filename)):
		return load(directory.path_join(filename)) as EnemyDefinition
	for entry in ResourceLoader.list_directory(directory):
		var path := directory.path_join(entry).path_join(filename)
		if entry.ends_with("/") and ResourceLoader.exists(path):
			return load(path) as EnemyDefinition
	return null

static func select(ids: PackedStringArray) -> Dictionary[String, Array]:
	var everything := all()
	if ids.is_empty() or "all" in ids:
		return everything
	var picked: Dictionary[String, Array] = {}
	for id in ids:
		if everything.has(id):
			picked[id] = everything[id]
		else:
			push_warning("Unknown encounter %s" % id)
	return picked
