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

const EFFECT_ART := {
	BulletDefinition.Effect.COPY: preload("res://assets/bullets_topdown/phantom_topdown.png"),
	BulletDefinition.Effect.LOAD: preload("res://assets/bullets_topdown/loaded_topdown.png"),
}


static func top_art(bullet: BulletDefinition) -> Texture2D:
	return EFFECT_ART.get(bullet.effect, CATEGORY_ART.get(bullet.category)) if bullet else null


## A Phantom's combo category can change while its artwork stays the same.
static func shot_art(shot: ShotRecord) -> Texture2D:
	var bullet := DuelCatalog.bullet_by_id(str(shot.bullet_id))
	if bullet and EFFECT_ART.has(bullet.effect):
		return EFFECT_ART[bullet.effect]
	return CATEGORY_ART.get(shot.category)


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
## Chamber multiplier used to style the amount label.
## Above 1 the amount turns gold.
var amount_scale := 1.0:
	set(value):
		if amount_scale != value:
			amount_scale = value
			refresh()

## The golden amount: brighter, a size up, with a dark outline, so it reads
## apart from the amber amounts on other chambers.
var _plain_settings: LabelSettings
var _golden_settings: LabelSettings

@onready var amount_label: Label = %AmountLabel

func _ready() -> void:
	refresh()

func setup(definition: BulletDefinition) -> void:
	if def != definition:
		def = definition
	elif def and has_node("WildMarker"):
		tooltip_text = TooltipHelper.colorize(describe(def))

func refresh() -> void:
	if not is_node_ready():
		return
	texture = top_art(def)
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
	if _plain_settings == null:
		_plain_settings = amount_label.label_settings
	if amount_scale > 1.0 and _plain_settings:
		if _golden_settings == null:
			_golden_settings = _plain_settings.duplicate() as LabelSettings
			_golden_settings.font_color = Color(1.0, 0.96, 0.78)
			_golden_settings.font_size = _plain_settings.font_size + 2
			_golden_settings.outline_size = 3
			_golden_settings.outline_color = Color(0.36, 0.2, 0.02)
		amount_label.label_settings = _golden_settings
	else:
		amount_label.label_settings = _plain_settings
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
