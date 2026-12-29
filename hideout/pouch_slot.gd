class_name PouchSlot
extends Button

## One cartridge of the starting pouch, standing on the shelf. The chosen one is
## lifted out, and a swapped one carries a gold mark.

var bullet: BulletDefinition
var modified := false


func show_round(data: BulletDefinition, swapped: bool, chosen: bool) -> void:
	bullet = data
	modified = swapped
	set_pressed_no_signal(chosen)
	%Round.texture = BulletPresentation.side_art(data)
	%Round.visible = not chosen
	%Raised.texture = %Round.texture
	%Raised.visible = chosen
	%Mark.visible = swapped and not chosen
	%RaisedMark.visible = swapped and chosen
