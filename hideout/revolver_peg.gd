class_name RevolverPeg
extends Button

## A revolver hanging on the cabin wall. Locked ones are only an outline.
const BRIGHT := Color("f2c26e")
const CREAM := Color("efe1c7")
const DIM := Color("8d7d66")
const EQUIPPED := Color("58bba7")
var revolver: RevolverData
var inspected := false


func _ready() -> void:
	for signal_: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		signal_.connect(update_line)


func show_revolver(data: RevolverData, unlocked: bool, equipped: bool, open: bool) -> void:
	revolver = data
	inspected = open
	var art := data.icon.get_size() if data.icon else Vector2(154, 76)
	custom_minimum_size.x = art.x
	for rect: TextureRect in [%Shadow, %Art]:
		rect.texture = data.icon
		rect.size = art
	%Art.modulate = Color.WHITE if unlocked else Color(0.03, 0.025, 0.02)
	%Title.text = data.display_name
	%Title.add_theme_color_override("font_color", BRIGHT if open else (CREAM if unlocked else DIM))
	%State.text = "Equipped" if equipped else ("Owned" if unlocked else "Locked")
	if equipped:
		%State.add_theme_color_override("font_color", EQUIPPED)
	else:
		%State.remove_theme_color_override("font_color")
	update_line()


func update_line() -> void:
	%Selected.visible = inspected
	%Hover.visible = not inspected and (is_hovered() or has_focus())
