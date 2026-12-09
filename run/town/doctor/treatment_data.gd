class_name TreatmentData
extends Resource

@export var title: String
## Money price.
@export var cost: int
## Favor price.
@export var favor_cost: int
@export var healing: int
@export var full_recovery: bool

## x = Favors, y = money; see EconomyData.
var price: Vector2i:
	get: return Vector2i(favor_cost, cost)
