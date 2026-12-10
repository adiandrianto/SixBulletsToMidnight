@tool
class_name TPDiamond
extends Control

## The combat screen sets this for each point of TP.
@export var filled := true:
	set(value):
		if filled == value:
			return
		filled = value
		if is_node_ready():
			apply_visuals()
			if animate_on_change and not Engine.is_editor_hint():
				animation_player.stop()
				animation_player.play(&"change")

@export var filled_color := Color("efe1c7"):
	set(value):
		filled_color = value
		if is_node_ready():
			apply_visuals()

@export var empty_color := Color("101010"):
	set(value):
		empty_color = value
		if is_node_ready():
			apply_visuals()

@export var animate_on_change := true

@onready var fill_layer: Polygon2D = $Visual/Fill
@onready var animation_player: AnimationPlayer = $AnimationPlayer

func _ready() -> void:
	apply_visuals()

func apply_visuals() -> void:
	fill_layer.color = filled_color if filled else empty_color
