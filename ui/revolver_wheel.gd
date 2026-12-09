@tool
class_name RevolverWheel
extends Control
## Lays out every child chamber evenly around this node's origin and draws the
## cylinder as flat-colored circles. Runs in the editor, so changing any value
## in the Inspector moves the chambers immediately and keeps them symmetric.
##
## The node's origin (0, 0) is the cylinder center and the spin pivot, so
## move the Wheel node itself to reposition the whole cylinder.

@export_group("Layout")
## Distance from the cylinder center to the center of each chamber.
@export_range(0.0, 200.0, 0.5, "or_greater") var chamber_radius := 30.0:
	set(value):
		chamber_radius = value
		_relayout()
## Where the first chamber sits. -90 = straight up; the rest follow clockwise.
@export_range(-180.0, 180.0, 1.0, "degrees") var start_angle := -90.0:
	set(value):
		start_angle = value
		_relayout()
## Size of each chamber button (click area). Chambers are centered on their slot.
@export var chamber_size := Vector2(64, 26):
	set(value):
		chamber_size = value
		_relayout()

@export_group("Look")
## Outer radius of the cylinder body.
@export_range(0.0, 200.0, 0.5, "or_greater") var cylinder_radius := 53.0:
	set(value):
		cylinder_radius = value
		queue_redraw()
## Radius of each chamber hole.
@export_range(0.0, 100.0, 0.5, "or_greater") var hole_radius := 13.0:
	set(value):
		hole_radius = value
		queue_redraw()
## Radius of the center pin. 0 hides it.
@export_range(0.0, 50.0, 0.5, "or_greater") var pin_radius := 5.0:
	set(value):
		pin_radius = value
		queue_redraw()
## Rim line drawn around the body and each hole. 0 hides it.
@export_range(0.0, 8.0, 1.0) var rim_width := 1.0:
	set(value):
		rim_width = value
		queue_redraw()
@export var cylinder_color := Color(0.42, 0.15, 0.13):
	set(value):
		cylinder_color = value
		queue_redraw()
@export var hole_color := Color(0.17, 0.05, 0.09):
	set(value):
		hole_color = value
		queue_redraw()
@export var pin_color := Color(0.84, 0.64, 0.31):
	set(value):
		pin_color = value
		queue_redraw()
@export var rim_color := Color(0.84, 0.64, 0.31):
	set(value):
		rim_color = value
		queue_redraw()

func _ready() -> void:
	_relayout()

func _notification(what: int) -> void:
	# Adding, removing or reordering chambers in the editor re-spaces them.
	if what == NOTIFICATION_CHILD_ORDER_CHANGED:
		_relayout()

## Chambers in clockwise order, starting at start_angle.
func get_chambers() -> Array[Control]:
	var result: Array[Control] = []
	for child in get_children():
		if child is Control:
			result.append(child)
	return result

## Center of chamber `index` in this node's local (unrotated) space.
func slot_position(index: int, count: int) -> Vector2:
	var angle := deg_to_rad(start_angle) + TAU * index / maxi(count, 1)
	return Vector2.from_angle(angle) * chamber_radius

func _relayout() -> void:
	if not is_inside_tree():
		return
	var slots := get_chambers()
	for i in slots.size():
		var chamber := slots[i]
		chamber.size = chamber_size
		chamber.pivot_offset = chamber_size / 2
		chamber.position = slot_position(i, slots.size()) - chamber_size / 2
	queue_redraw()

func _draw() -> void:
	var count := get_chambers().size()
	draw_circle(Vector2.ZERO, cylinder_radius, cylinder_color, true, -1.0, false)
	if rim_width > 0.0:
		draw_circle(Vector2.ZERO, cylinder_radius, rim_color, false, rim_width, false)
	for i in count:
		var center := slot_position(i, count)
		draw_circle(center, hole_radius, hole_color, true, -1.0, false)
		if rim_width > 0.0:
			draw_circle(center, hole_radius, rim_color, false, rim_width, false)
	if pin_radius > 0.0:
		draw_circle(Vector2.ZERO, pin_radius, pin_color, true, -1.0, false)
