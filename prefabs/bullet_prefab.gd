class_name Bullet
extends TextureRect

const CATEGORY_ART := {
	BulletDefinition.Category.POISON: preload("uid://bdcqa483pg46r"),  # res://ui/bullets_topdown/poison_topdown_2.png
	BulletDefinition.Category.BURN: preload("uid://cx404epm5065b"),  # res://ui/bullets_topdown/burn_topdown_2.png
	BulletDefinition.Category.DISRUPTION: preload("uid://by7xpm2vblqh7"),  # res://ui/bullets_topdown/disruption_topdown_2.png
	BulletDefinition.Category.ATTACK: preload("uid://coem5gt8nxmna"),  # res://ui/bullets_topdown/standard_topdown.png
	BulletDefinition.Category.GUARD: preload("uid://ialv541gdce"),  # res://ui/bullets_topdown/guard_topdown.png
	BulletDefinition.Category.RECOVERY: preload("uid://bfrqdtys2gebs"),  # res://ui/bullets_topdown/recovery_topdown.png
	BulletDefinition.Category.FOCUS: preload("uid://dy142vn7sc34y"),  # res://ui/bullets_topdown/focus_topdown.png
	BulletDefinition.Category.SPECIAL: preload("uid://d3s7k4uhk76r7"),  # res://ui/bullets_topdown/special_topdown.png
	BulletDefinition.Category.WILD: preload("uid://bvklcveowhe2k"),  # res://ui/bullets_topdown/wild_topdown.png
}

@export var def: BulletDefinition:
	set(value):
		if def != null and def.changed.is_connected(refresh):
			def.changed.disconnect(refresh)
		def = value
		if def != null:
			def.changed.connect(refresh)
		if is_node_ready():
			refresh()

@export var limit_hover_to_parent := false

@onready var amount_label: Label = %AmountLabel

func _ready() -> void:
	refresh()

func setup(definition: BulletDefinition) -> void:
	if def != definition:
		def = definition

func refresh() -> void:
	if not is_node_ready():
		return
	texture = CATEGORY_ART.get(def.category) if def != null else null
	if material is ShaderMaterial:
		var small_art := def != null and def.category in [
			BulletDefinition.Category.POISON, BulletDefinition.Category.BURN,
		]
		material.set_shader_parameter(&"art_scale", 1.0) #26.0 / 19.0 if small_art else 1.0)
		var center := Vector2(0.5, 0.5)
		if small_art:
			center = Vector2(16.0, 16.5) / 32.0 if def.category == BulletDefinition.Category.POISON else Vector2(15.5, 15.5) / 32.0
		material.set_shader_parameter(&"art_center", center)
	amount_label.visible = texture != null and def.category in [
		BulletDefinition.Category.ATTACK,
		BulletDefinition.Category.GUARD,
		BulletDefinition.Category.RECOVERY,
		BulletDefinition.Category.FOCUS,
		BulletDefinition.Category.POISON,
		BulletDefinition.Category.BURN,
		BulletDefinition.Category.DISRUPTION,
	]

	amount_label.text = str(def.amount) if amount_label.visible else ""
	tooltip_text = TooltipHelper.colorize(describe(def)) if def != null else ""

func _has_point(point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return false
	if limit_hover_to_parent:
		var parent_control := get_parent_control()
		if parent_control:
			var parent_point := parent_control.get_global_transform().affine_inverse() * (get_global_transform() * point)
			return Rect2(Vector2.ZERO, parent_control.size).has_point(parent_point)
	return true

func _make_custom_tooltip(for_text: String) -> Object:
	return TooltipHelper.make_tooltip(for_text)

static func describe(bullet: BulletDefinition) -> String:
	return "%s · %s\n%s" % [bullet.title, BulletPresentation.category(bullet), bullet.description]
