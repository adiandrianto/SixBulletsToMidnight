class_name ComboIconRow
extends HBoxContainer

const ICON_SIZE := 18
const BULLET_SPRITE := preload("uid://behqemxiy7867")  # res://prefabs/bullet_sprite.tscn
const CATEGORY_NAMES := {
	BulletDefinition.Category.POISON: "Poison",
	BulletDefinition.Category.BURN: "Burn",
	BulletDefinition.Category.DISRUPTION: "Disruption",
	BulletDefinition.Category.ATTACK: "Attack",
	BulletDefinition.Category.GUARD: "Guard",
	BulletDefinition.Category.RECOVERY: "Recovery",
	BulletDefinition.Category.FOCUS: "Focus",
	BulletDefinition.Category.SPECIAL: "Special",
	BulletDefinition.Category.WILD: "Wild",
	BulletDefinition.Category.MISFIRE: "Empty",
}

func set_pattern(pattern: Array) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	visible = not pattern.is_empty()
	for slot in pattern:
		## panah combo
		#if get_child_count() > 0:
			#var arrow := Label.new()
			#arrow.text = "→"
			#add_child(arrow)
		var category := int(slot)
		if not Bullet.CATEGORY_ART.has(category):
			var empty := Label.new()
			empty.text = "—" if category == BulletDefinition.Category.MISFIRE else "?"
			empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			empty.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
			empty.tooltip_text = CATEGORY_NAMES.get(category, "Unknown")
			add_child(empty)
		else:
			var icon := BULLET_SPRITE.instantiate() as Bullet
			icon.def = null
			icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
			icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			icon.mouse_filter = Control.MOUSE_FILTER_STOP
			add_child(icon)
			icon.texture = Bullet.CATEGORY_ART[category]
			icon.amount_label.hide()
			icon.tooltip_text = CATEGORY_NAMES[category]
