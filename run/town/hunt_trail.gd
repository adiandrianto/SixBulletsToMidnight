class_name HuntTrail
extends HBoxContainer

## The run's path at a glance: every preparation hunt in order, the two
## lieutenant hunts called out by name, and the Gang Showdown at the end.
## Styling comes from the TrailStop* variations in frontier_theme.tres.

const DONE_TEXT := Color(0.165, 0.098, 0.047)
const LINE_IDLE := Color(0.29, 0.227, 0.157)
const LINE_DONE := Color(0.788, 0.592, 0.247)

func display(data: RunData) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var completed := mini(data.hunt_stage - 1, data.total_hunt_stages)
	for stage in range(1, data.total_hunt_stages + 1):
		if stage > 1:
			add_line(stage <= completed + 1)
		var lieutenant := data.lieutenant_for_stage(stage)
		var done := stage <= completed
		var current := stage == data.hunt_stage
		if lieutenant:
			var down := lieutenant.id in data.defeated_lieutenant_ids
			var stop := add_stop("%d %s" % [stage, lieutenant.display_name], &"TrailStopDone" if down else (&"TrailStopCurrent" if current else &"TrailLieutenant"), down)
			stop.tooltip_text = "Hunt %d: lieutenant %s (%s). %s" % [stage, data.encounter_enemy(lieutenant).title,
				data.encounter_difficulty(lieutenant),
				"Defeated, out of the showdown." if down else "Beat them here to keep them out of the showdown."]
			if data.is_veteran(lieutenant) and not down:
				stop.tooltip_text += "\n%s. The showdown fields them at base stats." % data.chapter.veteran_variant.describe(lieutenant)
		else:
			var stop := add_stop(str(stage), &"TrailStopDone" if done else (&"TrailStopCurrent" if current else &"TrailStop"), done)
			stop.tooltip_text = "Hunt %d: %s" % [stage, "done" if done else ("next" if current else "regular bounty")]
	add_line(data.preparation_complete)
	var survivors := data.surviving_lieutenants().size()
	var label := data.chapter.gang_leader.display_name
	if survivors:
		label += " +%d" % survivors
	var showdown := add_stop(label, &"TrailShowdown", false)
	showdown.tooltip_text = "Gang Showdown: %s with %d lieutenant%s. Available any time." % [
		data.chapter.gang_leader.display_name, survivors, "" if survivors == 1 else "s"]

func add_stop(text: String, variation: StringName, filled: bool) -> PanelContainer:
	var stop := PanelContainer.new()
	stop.theme_type_variation = variation
	stop.custom_minimum_size = Vector2(12, 12)
	stop.mouse_filter = Control.MOUSE_FILTER_STOP
	var caption := Label.new()
	caption.text = text
	caption.add_theme_font_size_override("font_size", 8)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if filled:
		caption.add_theme_color_override("font_color", DONE_TEXT)
		caption.add_theme_constant_override("shadow_offset_x", 0)
		caption.add_theme_constant_override("shadow_offset_y", 0)
	stop.add_child(caption)
	add_child(stop)
	return stop

func add_line(reached: bool) -> void:
	var line := ColorRect.new()
	line.color = LINE_DONE if reached else LINE_IDLE
	line.custom_minimum_size = Vector2(6, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
