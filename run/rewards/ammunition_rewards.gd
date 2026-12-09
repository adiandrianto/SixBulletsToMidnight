class_name AmmunitionRewards
extends RefCounted

const SKIP := -1

static func draw(rng: RandomNumberGenerator, profile: RewardProfile = null,
		eligible: Array[BulletDefinition] = DuelCatalog.BULLETS) -> Array[BulletDefinition]:
	var pool := eligible.duplicate()
	var options: Array[BulletDefinition] = []
	for i in mini(3, pool.size()):
		var weights := PackedFloat32Array()
		var total_weight := 0.0
		for bullet in pool:
			var weight := profile.weight(bullet) if profile else 1.0
			weights.append(weight)
			total_weight += weight
		var index := rng.rand_weighted(weights) if total_weight > 0 else rng.randi_range(0, pool.size() - 1)
		options.append(pool.pop_at(index))
	return options

static func apply_choice(index: int, options: Array[BulletDefinition], pouch: Array[BulletDefinition]) -> bool:
	if index == SKIP:
		return true
	if index < 0 or index >= options.size():
		return false
	pouch.append(options[index])
	return true
