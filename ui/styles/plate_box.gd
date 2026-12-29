@tool
class_name PlateBox
extends StyleBox

## The stepped one-pixel frame of the combat screen, as a StyleBox for themes.
@export var fill := Color("0c0a09fa"):
	set(value):
		fill = value
		emit_changed()
@export var edge := Color("5a4731"):
	set(value):
		edge = value
		emit_changed()


static func make(inside: Color, border: Color, padding := Vector2(5, 3)) -> PlateBox:
	var box := PlateBox.new()
	box.fill = inside
	box.edge = border
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y
	return box


func _draw(item: RID, rect: Rect2) -> void:
	var area := Rect2(rect.position.round(), rect.size.round())
	_stepped(item, area, edge)
	_stepped(item, area.grow(-1), fill)


## Three overlapping bars leave the corners cut in one-pixel steps without
## drawing any pixel of a translucent fill twice.
func _stepped(item: RID, area: Rect2, color: Color) -> void:
	if area.size.x < 5 or area.size.y < 5:
		return
	RenderingServer.canvas_item_add_rect(item, area.grow_individual(0, -2, 0, -2), color)
	for side in 2:
		var top := area.position.y if side == 0 else area.end.y - 1
		var inner := area.position.y + 1 if side == 0 else area.end.y - 2
		RenderingServer.canvas_item_add_rect(item, Rect2(area.position.x + 2, top, area.size.x - 4, 1), color)
		RenderingServer.canvas_item_add_rect(item, Rect2(area.position.x + 1, inner, area.size.x - 2, 1), color)
