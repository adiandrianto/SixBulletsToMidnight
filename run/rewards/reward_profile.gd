class_name RewardProfile
extends Resource

## Fixed Money for this contract. -1 pays the enemy's bounty (EnemyDefinition.bounty).
@export_range(-1, 10000, 1, "or_greater") var money := -1
@export var lieutenant_ammunition := true
@export var lieutenant_trinket := false
@export var title := "Balanced"
@export var rarity_weights: Array[float] = [6.0, 3.0, 1.0]
@export var category_weights: Dictionary[int, float] = {}

func weight(bullet: BulletDefinition) -> float:
	var rarity := rarity_weights[bullet.rarity] if bullet.rarity < rarity_weights.size() else 0.0
	return maxf(0, rarity) * maxf(0, category_weights.get(bullet.category, 1.0))

func rarity_weight(rarity: int) -> float:
	return maxf(0, rarity_weights[rarity]) if rarity >= 0 and rarity < rarity_weights.size() else 0.0
