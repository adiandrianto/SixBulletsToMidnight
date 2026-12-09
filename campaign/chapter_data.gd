class_name ChapterData
extends Resource

@export var id: StringName
@export var display_name: String
## Name of the town where this chapter's run is based.
@export var town_name := "Dustwater"
@export_multiline var description: String
@export var artwork: Texture2D
## EnemyDefinition and BountyData resources immediately inside this folder join the chapter.
@export_dir var enemy_folder := ""
## Additional chapter contracts, or custom rewards/difficulty for enemies in the folder.
@export var assigned_contracts: Array[BountyData] = []

var _built := false
var _boss: BountyData
var _normals: Array[BountyData] = []
var _elites: Array[BountyData] = []
var _errors := PackedStringArray()
var gang_leader: BountyData:
	get:
		build_roster()
		return _boss
var contract_pool: Array[BountyData]:
	get:
		build_roster()
		return _normals
var lieutenant_pool: Array[BountyData]:
	get:
		build_roster()
		return _elites
var regular_limit: int:
	get:
		var limit := 0
		for elite in lieutenant_pool:
			limit = maxi(limit, elite.enemy.required_bounty_wins)
		return limit
## Applied to the lieutenant of the last lieutenant hunt, in that hunt only.
## Leave empty to field every lieutenant at base stats.
@export var veteran_variant: VeteranVariantData
@export var next_chapter_id: StringName
var total_hunt_stages: int:
	get: return regular_limit + lieutenant_pool.size()
# Early, middle and late stage difficulty weights. Zero excludes a difficulty.
@export var difficulty_weights: Array[Dictionary] = [
	{"Easy": 5.0, "Medium": 4.0, "Hard": 1.0},
	{"Easy": 1.0, "Medium": 1.0, "Hard": 1.0},
	{"Easy": 1.0, "Medium": 4.0, "Hard": 5.0},
]

func roster_problem() -> String:
	build_roster()
	return "; ".join(_errors)


func build_roster() -> void:
	if _built:
		return
	_built = true
	var contracts := assigned_contracts.duplicate()
	var enemies: Array[EnemyDefinition] = []
	if not enemy_folder.is_empty():
		var files := ResourceLoader.list_directory(enemy_folder)
		files.sort()
		for file in files:
			if file.get_extension() not in ["tres", "res"]:
				continue
			var entry := load(enemy_folder.path_join(file))
			if entry is EnemyDefinition:
				enemies.append(entry)
			elif entry is BountyData and entry not in contracts:
				contracts.append(entry)
	var ids := {}
	var assigned := {}
	for contract in contracts:
		if not contract or not contract.enemy or contract.id.is_empty():
			_errors.append("Each contract needs an ID and an enemy")
			continue
		if ids.has(contract.id) or assigned.has(contract.enemy):
			_errors.append("Duplicate bounty or enemy: %s" % contract.id)
			continue
		ids[contract.id] = true
		assigned[contract.enemy] = true
		add_to_roster(contract)
	for enemy in enemies:
		if assigned.has(enemy):
			continue
		var contract := BountyData.new()
		contract.id = enemy.get_id()
		if ids.has(contract.id):
			_errors.append("Duplicate bounty ID: %s" % contract.id)
			continue
		ids[contract.id] = true
		contract.enemy = enemy
		contract.difficulty = "Medium"
		add_to_roster(contract)
	_elites.sort_custom(func(a: BountyData, b: BountyData) -> bool:
		if a.enemy.required_bounty_wins == b.enemy.required_bounty_wins:
			return a.id < b.id
		return a.enemy.required_bounty_wins < b.enemy.required_bounty_wins)
	if not _boss:
		_errors.append("Assign one Boss")
	if _elites.is_empty() or _elites.size() > 3:
		_errors.append("Assign 1 to 3 Elites")
	if _normals.is_empty():
		_errors.append("Assign at least one Normal")

func add_to_roster(contract: BountyData) -> void:
	match contract.enemy.tier:
		EnemyDefinition.Tier.NORMAL:
			_normals.append(contract)
		EnemyDefinition.Tier.ELITE:
			_elites.append(contract)
		EnemyDefinition.Tier.BOSS:
			if _boss:
				_errors.append("Multiple bosses: %s and %s" % [_boss.id, contract.id])
			else:
				_boss = contract
