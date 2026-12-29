class_name RoundChoice
extends Button

## A round that can go into the chosen pouch slot.
const BRIGHT := Color("f2c26e")
const MUTED := Color("a8957a")

var bullet: BulletDefinition


func show_round(data: BulletDefinition) -> void:
	bullet = data
	%Art.texture = BulletPresentation.side_art(data)
	%Title.text = data.title.trim_suffix(" Round")
	%Effect.text = ("%s %s" % [BulletPresentation.effect_values(data), BulletPresentation.category(data)]).strip_edges()


## An empty reason means it can be packed.
func show_state(packed: bool, reason: String) -> void:
	disabled = not packed and not reason.is_empty()
	set_pressed_no_signal(packed)
	modulate.a = 0.55 if disabled else 1.0
	%Cost.text = "In slot" if packed else "Cost %d" % bullet.replacement_cost()
	%Cost.add_theme_color_override("font_color", MUTED if packed else BRIGHT)
	tooltip_text = "%s\n%s\nCost %d, at most %d in the pouch" % [
		bullet.title, bullet.description, bullet.replacement_cost(), StartingPouch.copy_limit(bullet)]
	if disabled:
		tooltip_text += "\n" + reason
