class_name MidnightClock
extends Control

## The Gang Leader's midnight clock on the bounty board: six chambers, one per
## hunt, around a hub showing the hours left. Every piece is an ordinary node
## in midnight_clock.tscn (move, resize or restyle them in the editor) and all
## art is a replaceable texture. This script only picks textures and text.

## Frame of an hour already passed: its modifier is active in the showdown.
@export var passed_frame: Texture2D = preload("uid://c46u2kl3mug11")  # res://ui/midnight_clock/chamber_passed_placeholder.png
## Frame of the hour the next completed hunt adds.
@export var next_frame: Texture2D = preload("uid://dwicsdgukf4w0")  # res://ui/midnight_clock/chamber_next_placeholder.png
## Frame of an hour still ahead.
@export var ahead_frame: Texture2D = preload("uid://bkhehucytdniu")  # res://ui/midnight_clock/chamber_ahead_placeholder.png
@export_range(0.0, 1.0, 0.05) var next_icon_alpha := 0.6
@export_range(0.0, 1.0, 0.05) var ahead_icon_alpha := 0.35

@onready var hour_slots: Array[Control] = [%Hour1, %Hour2, %Hour3, %Hour4, %Hour5, %Hour6]
@onready var hours_left_label: Label = %HoursLeft


## Shows the clock for a run; hides itself when the chapter has no clock.
func display(data: RunData) -> void:
	visible = data != null and data.midnight_clock
	if not visible:
		return
	var clock := data.chapter.midnight_clock
	hours_left_label.text = str(data.hours_left)
	tooltip_text = "Midnight clock · %s" % ("MIDNIGHT" if data.hours_left == 0 else "%d hour%s left" % [data.hours_left, "" if data.hours_left == 1 else "s"])
	for i in hour_slots.size():
		var slot := hour_slots[i]
		var modifier := clock.hours[i] if i < clock.hours.size() else null
		slot.visible = modifier != null
		if modifier == null:
			continue
		var passed := i < data.hours_passed
		var next := i == data.hours_passed
		var frame := slot.get_node("Frame") as TextureRect
		var icon := slot.get_node("Icon") as TextureRect
		frame.texture = passed_frame if passed else next_frame if next else ahead_frame
		icon.texture = modifier.icon
		icon.modulate.a = 1.0 if passed else next_icon_alpha if next else ahead_icon_alpha
		var state := " · active" if passed else " · next hunt" if next else ""
		slot.tooltip_text = "Hour %d%s\n%s: %s" % [i + 1, state, modifier.title, modifier.description]
