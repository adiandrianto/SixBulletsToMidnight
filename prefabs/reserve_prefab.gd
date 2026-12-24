class_name Reserve
extends TextureButton

const CATEGORY_ART := BulletPresentation.CATEGORY_ART

@export var bullet: BulletDefinition:
	set(value):
		if bullet and bullet.changed.is_connected(refresh_display):
			bullet.changed.disconnect(refresh_display)
		bullet = value
		if bullet and not bullet.changed.is_connected(refresh_display):
			bullet.changed.connect(refresh_display)
		if is_node_ready():
			refresh_display()

var icon: Texture2D
var selected := false
@onready var amount_origin: Vector2 = %AmountLabel.offset_transform_position
@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var target_frame: Panel = %TargetFrame

var duel: Duel
var slot_index := -1

func _ready() -> void:
	focus_entered.connect(refresh_display)
	focus_exited.connect(refresh_display)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	pressed.connect(_activate)
	refresh()

func _on_mouse_entered() -> void:
	UiSfx.play("ui_hover")
	animation_player.play("hovered")
	(material as ShaderMaterial).set_shader_parameter("hovered", true)

func _on_mouse_exited() -> void:
	animation_player.play_backwards("hovered")
	(material as ShaderMaterial).set_shader_parameter("hovered", false)

func setup(definition: BulletDefinition) -> void:
	bullet = definition

func refresh_display() -> void:
	icon = BulletPresentation.side_art(bullet)
	texture_normal = icon
	var category := BulletPresentation.category(bullet) if bullet else ""
	tooltip_text = TooltipHelper.colorize("%s - %s\n%s" % [bullet.title, category, bullet.description]) if bullet else "Empty reserve"
	%BulletName.text = bullet.title.trim_suffix(" Round") if bullet else "Empty"
	%Summary.text = category
	%AmountLabel.text = BulletPresentation.effect_values(bullet) if bullet else ""
	if bullet:
		%Summary.modulate = get_theme_color(category.to_lower(), &"Bullet")
	target_frame.visible = selected or not disabled or has_focus()
	var round: RoundInstance
	if duel and duel.ammo and slot_index >= 0 and slot_index < duel.ammo.hand.size():
		round = duel.ammo.hand[slot_index]
	self_modulate = BulletPresentation.WILD_TINT if round and round.wild_card else Color.WHITE
	BulletPresentation.show_wild(self, round)
	%AmountLabel.offset_transform_position = amount_origin + Vector2(0, -5) if round and round.wild_card else amount_origin
	if round and round.wild_card:
		%Summary.text = "WILD"
		%Summary.modulate = BulletPresentation.WILD_TINT

func _make_custom_tooltip(for_text: String) -> Object:
	return TooltipHelper.make_tooltip(for_text)
	
func bind_slot(combat: Duel, index: int) -> void:
	duel = combat
	slot_index = index
	refresh()

func _activate() -> void:
	if not disabled and duel != null:
		UiSfx.play("ui_select")
		duel.target(true, slot_index)

func refresh(reloading := false) -> void:
	selected = false
	disabled = true
	if duel != null:
		var round_in_slot: RoundInstance
		if duel.ammo != null and slot_index >= 0 and slot_index < duel.ammo.hand.size():
			round_in_slot = duel.ammo.hand[slot_index]
		var definition := round_in_slot.definition if round_in_slot != null else null
		if bullet != definition:
			setup(definition)
		disabled = reloading or not duel.valid_target(true, slot_index)
		selected = Trick.target_selected(duel, true, slot_index)
	refresh_display()
