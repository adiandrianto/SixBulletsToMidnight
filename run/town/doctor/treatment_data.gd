class_name TreatmentData
extends Resource

@export var title: String
@export_range(1, 10000, 1, "or_greater") var price := 10
@export var healing: int
@export var full_recovery: bool
