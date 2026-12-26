extends RefCounted
## Artwork is reconstructed from the saved run seed, independent of combat RNG.
const STYLES := ["drifter", "bandit", "gunslinger", "rancher", "desperado",
	"brawler", "widow", "tracker", "gambler", "rustler"]
const POSES := [&"idle", &"hurt", &"attack"]


static func textures(style: String) -> Dictionary:
	var result := {}
	for pose in POSES:
		result[pose] = load("res://assets/enemies/regular/%s_%s.png" % [style, pose])
	return result


## Include normal escorts by slot. The Marshal has two copies of one deputy.
static func slots(chapter: ChapterData) -> Array[String]:
	var keys: Array[String] = []
	var contracts := chapter.contract_pool + chapter.lieutenant_pool
	if chapter.gang_leader:
		contracts.append(chapter.gang_leader)
	for contract in contracts:
		var group := contract.group()
		for i in group.size():
			if group[i].tier == EnemyDefinition.Tier.NORMAL:
				if chapter.runtime_regular_limit >= 0 and i == 0:
					continue
				keys.append("%s/%d" % [contract.id, i])
	keys.sort()
	# Last Stand draws six fights from a much larger cross-chapter pool.
	for i in maxi(0, chapter.runtime_regular_limit):
		keys.append("hunt/%d" % i)
	return keys


static func lineup(chapter: ChapterData, run_seed: int, cycle := 0) -> Dictionary:
	var keys := slots(chapter)
	if keys.size() > STYLES.size():
		push_error("Chapter %s needs %d unique regular enemy sprites" % [chapter.id, keys.size()])
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ hash("%s/%d" % [chapter.id, cycle])
	var pool := STYLES.duplicate()
	var result := {}
	for key in keys:
		result[key] = pool.pop_at(rng.randi_range(0, pool.size() - 1))
	return result


static func for_encounter(data: RunData, contract: BountyData) -> Dictionary:
	var styles := lineup(data.chapter, data.run_seed, data.stand.cycle if data.stand else 0)
	var result := {}
	var group := contract.group()
	for i in group.size():
		if group[i].tier != EnemyDefinition.Tier.NORMAL:
			continue
		var key := "%s/%d" % [contract.id, i]
		if data.stand and i == 0:
			key = "hunt/%d" % data.regular_bounty_wins
		if styles.has(key):
			result[i] = textures(styles[key])
	return result
