class_name BulletPresentation
extends RefCounted

const WildMarker := preload("res://ui/wild_marker.gd")
const WILD_TINT := Color(0.56, 0.9, 0.84)

const CATEGORY_ART := {
	BulletDefinition.Category.POISON: preload("uid://cx28ini7drad3"),  # res://ui/bullets_side/bullet_poison_side.png
	BulletDefinition.Category.BURN: preload("uid://bu6rwqqktulpl"),  # res://ui/bullets_side/bullet_burn_side.png
	BulletDefinition.Category.DISRUPTION: preload("uid://ev3f00y2dugd"),  # res://ui/bullets_side/bullet_disruption_side.png
	BulletDefinition.Category.ATTACK: preload("uid://ep2shcr2rgum"),  # res://ui/bullets_side/bullet_attack_side.png
	BulletDefinition.Category.GUARD: preload("uid://dyen57gx1k3rt"),  # res://ui/bullets_side/bullet_guard_side.png
	BulletDefinition.Category.RECOVERY: preload("uid://hhlllucq3gug"),  # res://ui/bullets_side/bullet_recovery_side.png
	BulletDefinition.Category.FOCUS: preload("uid://c5qi5flngowxw"),  # res://ui/bullets_side/bullet_focus_side.png
	BulletDefinition.Category.SPECIAL: preload("uid://bycupof5rqmdo"),  # res://ui/bullets_side/bullet_special_side.png
	BulletDefinition.Category.WILD: preload("uid://da323r6ktfvao"),  # res://ui/bullets_side/bullet_wild_side.png
}

static func show_wild(art: Control, round: RoundInstance, golden := false, animate := false) -> void:
	var marker := art.get_node_or_null("WildMarker") as WildMarker
	var active := round != null and round.wild_card
	if active and not marker:
		marker = preload("res://ui/wild_marker.tscn").instantiate() as WildMarker
		art.add_child(marker)
	if marker:
		marker.display(active, golden, animate)
	if active:
		art.tooltip_text = TooltipHelper.colorize("%s\n[color=#8fe6d6]WILD · Wild Chamber[/color]\nActs as a Wild Round until fired.\n%s" % [round.definition.title, EffectResolver.WILD.description])

static func side_art(bullet: BulletDefinition) -> Texture2D:
	if not bullet:
		return null
	match bullet.effect:
		BulletDefinition.Effect.COPY:
			return preload("res://assets/bullets_side/bullet_phantom_side.png")
		BulletDefinition.Effect.LOAD:
			return preload("res://assets/bullets_side/bullet_loaded_side.png")
	return CATEGORY_ART.get(bullet.category)


static func category(data: BulletDefinition) -> String:
	return BulletDefinition.Category.keys()[data.category].capitalize()

static func rarity(data: BulletDefinition) -> String:
	return BulletDefinition.Rarity.keys()[data.rarity].capitalize()

static func primary_value(data: BulletDefinition) -> String:
	match data.effect:
		BulletDefinition.Effect.COPY, BulletDefinition.Effect.INSURE:
			return ""
		BulletDefinition.Effect.LUCKY, BulletDefinition.Effect.RANDOM_TP:
			return "%d–%d" % [data.amount, data.secondary]
		BulletDefinition.Effect.LOAD:
			return "%d%%" % data.amount
	return str(data.amount)

static func effect_values(data: BulletDefinition) -> String:
	var primary := primary_value(data)
	match data.effect:
		BulletDefinition.Effect.DOUBLE_HIT:
			return "%s × %d" % [primary, data.secondary]
		BulletDefinition.Effect.COUNTER, BulletDefinition.Effect.JACKPOT:
			return "%s / %d" % [primary, data.secondary]
	return primary
