class_name ShotRecord
extends RefCounted

var shot_id: int
var bullet_id := 0
var category := BulletDefinition.Category.MISFIRE
var chamber_index: int
var turn_number: int
var misfire := true
## The chamber was jammed by an enemy: unlike a plain empty chamber, a jam
## breaks the combo sequence.
var jammed := false
var golden := false
var direct_damage := 0
var values: Dictionary[String, int] = {}
var statuses: Dictionary[String, int] = {}
var combo: ComboDefinition
var protected := false
var jackpot_paid := false
var matched_categories: Array[int] = []

func add(key: String, value: int) -> void:
	values[key] = values.get(key, 0) + value

func add_status(key: String, quantity: int) -> void:
	statuses[key] = statuses.get(key, 0) + quantity
	add(key, quantity)

