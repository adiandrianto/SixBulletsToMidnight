extends Label

@export var poison_icon: TextureRect
@export var burn_icon: TextureRect
@export var burn_count: Label

func display_enemy(foe: EnemyCombatant, poison: int) -> void:
	# The intent row already shows the retaliation amount, even on multi-effect moves.
	var counter_intent := foe.selected_effects.any(func(effect: EnemyActionEffect) -> bool:
		return effect.action_type == EnemyDefinition.Action.COUNTER)
	display(foe.status, poison, not foe.alive, not counter_intent)

func display(status: DuelStatuses, poison: int, defeated := false, include_counter := true) -> void:
	poison_icon.visible = poison > 0 and not defeated
	burn_icon.visible = status.burn > 0 and not defeated
	burn_count.visible = burn_icon.visible
	burn_count.text = str(status.burn)
	var effects := status.labels(false, false, include_counter)
	effects.erase("")
	if poison_icon.visible:
		effects.insert(0, str(poison))
	text = "Defeated" if defeated else " · ".join(effects)
	visible = not text.is_empty()
	# Keep long effect lists from crowding the name out of compact roster panels.
	var width := get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")).x
	custom_minimum_size.x = minf(ceilf(width), 56.0)
	var description := " · ".join(status.labels())
	tooltip_text = description + "\n" + DuelStatuses.TOOLTIP if not defeated else text
	burn_count.tooltip_text = tooltip_text
