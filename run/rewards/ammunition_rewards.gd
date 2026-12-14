class_name AmmunitionRewards
extends RefCounted

const SKIP := -1

## Up to three different rounds from an already-filtered eligible pool, using
## the profile's rarity (and category) weights, scaled by the chapter's rarity multipliers. Rarities with no eligible round
## simply drop out; an empty pool returns no options.
static func draw(rng: RandomNumberGenerator, profile: RewardProfile = null,
		eligible: Array[BulletDefinition] = DuelCatalog.BULLETS, count := 3,
		chapter: ChapterData = null) -> Array[BulletDefinition]:
	var pool := eligible.filter(func(bullet: BulletDefinition) -> bool: return bullet != null)
	var options: Array[BulletDefinition] = []
	for i in mini(count, pool.size()):
		var weights := PackedFloat32Array()
		for bullet: BulletDefinition in pool:
			var weight := profile.weight(bullet) if profile else 1.0
			weights.append(weight * (chapter.rarity_multiplier(bullet.rarity) if chapter else 1.0))
		options.append(pool.pop_at(pick(rng, weights)))
	return options

## Up to count different rounds of a set rarity: each option is Rare with
## rare_chance, otherwise base_rarity. When that rarity has run out the other
## one is used, then any eligible round, so an option is never lost.
static func draw_by_rarity(rng: RandomNumberGenerator, eligible: Array[BulletDefinition], count: int,
		rare_chance: float, base_rarity := BulletDefinition.Rarity.UNCOMMON) -> Array[BulletDefinition]:
	var pool := eligible.filter(func(bullet: BulletDefinition) -> bool: return bullet != null)
	var options: Array[BulletDefinition] = []
	for i in count:
		if pool.is_empty():
			break
		var wanted := BulletDefinition.Rarity.RARE if rng.randf() < rare_chance else base_rarity
		var fallback := base_rarity if wanted == BulletDefinition.Rarity.RARE else BulletDefinition.Rarity.RARE
		var candidates := pool.filter(func(b: BulletDefinition) -> bool: return b.rarity == wanted)
		if candidates.is_empty():
			candidates = pool.filter(func(b: BulletDefinition) -> bool: return b.rarity == fallback)
		if candidates.is_empty():
			candidates = pool
		var chosen: BulletDefinition = candidates[rng.randi_range(0, candidates.size() - 1)]
		pool.erase(chosen)
		options.append(chosen)
	return options

## Index chosen by weight. Negative weights count as 0; when every weight is 0
## the choice is uniform. weights must not be empty.
static func pick(rng: RandomNumberGenerator, weights: PackedFloat32Array) -> int:
	var total := 0.0
	for i in weights.size():
		weights[i] = maxf(0.0, weights[i])
		total += weights[i]
	return rng.rand_weighted(weights) if total > 0.0 else rng.randi_range(0, weights.size() - 1)

static func apply_choice(index: int, options: Array[BulletDefinition], pouch: Array[BulletDefinition]) -> bool:
	if index == SKIP:
		return true
	if index < 0 or index >= options.size():
		return false
	pouch.append(options[index])
	return true
