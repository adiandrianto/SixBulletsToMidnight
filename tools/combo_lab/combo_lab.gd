extends Control
## Combo Lab: tune combos in a table, simulate battles with the real combat
## engine and bots, and compare against the saved combos.
##
## Run this scene with F6 (Run Current Scene). Edits live in memory until
## "Save to project" writes res://data/combos/ and active_combos.tres.

const COMBO_DIR := "res://data/combos"
const ACTIVE_PATH := "res://data/combos/active_combos.tres"
const RESULTS_DIR := "res://tools/combo_lab/results"
const FRAME_BUDGET_MS := 25
const Skill := PlaytestProfile.Skill
const Personality := PlaytestProfile.Personality

enum Col { ON, SEQUENCE, COMBO, EFFECT, PRIORITY, RATE, DELTA }
enum Group { ALL, PROFILE, SKILL, PERSONALITY, TRICKS, ENCOUNTER, PROFILE_ENCOUNTER }

## One table row: a working copy of a combo plus what is saved on disk.
class Entry:
	var combo: ComboDefinition
	var source: ComboDefinition
	var path := ""
	var enabled := false
	var saved_enabled := false
	var sequence_text := ""
	var effect_text := ""
	var error := ""
	var item: TreeItem

	func is_new() -> bool:
		return source == null

	func changed() -> bool:
		if is_new():
			return true
		if enabled != saved_enabled:
			return true
		var c := combo
		var s := source
		return c.title != s.title or Array(c.pattern) != Array(s.pattern) or c.match_mode != s.match_mode \
			or c.priority != s.priority or c.reward != s.reward or c.amount != s.amount \
			or c.bonus_block != s.bonus_block or c.bonus_tp != s.bonus_tp

## Battles from one simulation pass.
class LabRun:
	var label := ""
	var key := ""
	var battles: Array[PlaytestBattle] = []

var entries: Array[Entry] = []
var saved_version := 0
var edited_run: LabRun
var baseline_run: LabRun
var jobs: Array[Dictionary] = []
var job_index := 0
var running: LabRun
var running_combos: Array[ComboDefinition] = []
var run_started := 0
var queued_edited_key := ""

var combo_tree: Tree
var results_tree: Tree
var changes_label: Label
var status_label: Label
var progress: ProgressBar
var count_box: SpinBox
var seed_box: SpinBox
var hp_box: SpinBox
var compare_box: CheckBox
var total_label: Label
var group_menu: OptionButton
var run_button: Button
var stop_button: Button
var encounter_boxes: Dictionary[String, CheckBox] = {}
var skill_boxes: Dictionary[int, CheckBox] = {}
var personality_boxes: Dictionary[int, CheckBox] = {}
var tricks_on: CheckBox
var tricks_off: CheckBox
var import_dialog: ConfirmationDialog
var import_text: TextEdit
var import_disable_missing: CheckBox
var save_dialog: ConfirmationDialog
var message_dialog: AcceptDialog

func _ready() -> void:
	if get_tree().current_scene == self:
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var lab_theme := Theme.new()
	lab_theme.default_font = ThemeDB.fallback_font
	lab_theme.default_font_size = 15
	theme = lab_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Below this size Tree column layout breaks (and can crash the engine), so a
	# smaller window clips the lab instead of squeezing it.
	custom_minimum_size = Vector2(1200, 680)
	build_ui()
	load_entries()
	refresh_combo_table()
	update_total()

# --- Data ---------------------------------------------------------------------

func load_entries() -> void:
	entries.clear()
	var active := load(ACTIVE_PATH) as ComboSet
	var files := Array(DirAccess.get_files_at(COMBO_DIR))
	files.sort()
	for file: String in files:
		file = file.trim_suffix(".remap")
		if not file.ends_with(".tres") or COMBO_DIR.path_join(file) == ACTIVE_PATH:
			continue
		var source := load(COMBO_DIR.path_join(file)) as ComboDefinition
		if source == null:
			continue
		var entry := Entry.new()
		entry.source = source
		entry.path = COMBO_DIR.path_join(file)
		entry.combo = source.duplicate() as ComboDefinition
		entry.enabled = source in active.combos
		entry.saved_enabled = entry.enabled
		entry.sequence_text = ComboText.sequence_of(source)
		entry.effect_text = ComboText.effect_of(source)
		entries.append(entry)
	# Active combos first, in their saved order; the rest after.
	entries.sort_custom(func(a: Entry, b: Entry) -> bool:
		var ia := active.combos.find(a.source)
		var ib := active.combos.find(b.source)
		if (ia >= 0) != (ib >= 0):
			return ia >= 0
		if ia >= 0:
			return ia < ib
		return a.combo.title < b.combo.title)

## Switched-on combos first, then the rest by name. Only on load and import,
## so rows do not jump while you toggle them.
func sort_entries() -> void:
	var order := entries.duplicate()
	entries.sort_custom(func(a: Entry, b: Entry) -> bool:
		if a.enabled != b.enabled:
			return a.enabled
		if a.enabled:
			return order.find(a) < order.find(b)
		return a.combo.title < b.combo.title)

func enabled_combos() -> Array[ComboDefinition]:
	var result: Array[ComboDefinition] = []
	for entry in entries:
		if entry.enabled and entry.error.is_empty():
			result.append(entry.combo)
	return result

func next_id() -> StringName:
	var used := {}
	for entry in entries:
		used[String(entry.combo.id)] = true
	var n := 1
	while used.has("C%02d" % n):
		n += 1
	return StringName("C%02d" % n)

func add_entry(title: String, sequence: String, effect: String) -> Entry:
	var entry := Entry.new()
	entry.combo = ComboDefinition.new()
	entry.combo.id = next_id()
	entry.combo.title = title
	entry.enabled = true
	set_entry_text(entry, sequence, effect)
	entry.combo.priority = 200 if entry.combo.pattern.size() == 2 else 300
	entries.append(entry)
	return entry

func set_entry_text(entry: Entry, sequence: String, effect: String) -> void:
	entry.sequence_text = sequence
	entry.effect_text = effect
	entry.error = ComboText.apply(entry.combo, sequence, effect)

## Name of an existing combo that looks like a typo of this one, else "".
func similar_title(title: String) -> String:
	var best := ""
	var best_score := 0.7
	for entry in entries:
		var score := title.to_lower().similarity(entry.combo.title.to_lower())
		if score > best_score:
			best_score = score
			best = entry.combo.title
	return best

func find_entry(title: String) -> Entry:
	for entry in entries:
		if entry.combo.title.strip_edges().to_lower() == title.strip_edges().to_lower():
			return entry
	return null

## Switched-on combos whose sequence or effect text could not be read.
func error_count() -> int:
	var n := 0
	for entry in entries:
		n += int(entry.enabled and not entry.error.is_empty())
	return n

func change_count() -> int:
	var n := 0
	for entry in entries:
		n += int(entry.changed())
	return n

# --- UI -----------------------------------------------------------------------

func build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("1d1a22")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	margin.add_child(page)

	var header := HBoxContainer.new()
	page.add_child(header)
	var title := Label.new()
	title.text = "Combo Lab"
	title.add_theme_font_size_override("font_size", 22)
	header.add_child(title)
	changes_label = Label.new()
	changes_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	changes_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(changes_label)
	header.add_child(button("Paste list...", open_import))
	header.add_child(button("Add combo", func() -> void:
		add_entry("New Combo", "A → A", "+1 damage")
		refresh_combo_table()))
	header.add_child(button("Revert", revert))
	header.add_child(button("Save to project...", open_save))

	var split := VSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(split)
	var top := HSplitContainer.new()
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top.split_offset = 380
	split.add_child(top)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(left)
	var hint := Label.new()
	hint.text = "Double-click a cell to edit (Enter to confirm, Esc to cancel). Sequence: type A->G, A G or AG; it shows as A → G. A Attack · G Guard · R Recovery · F Focus · S Special · W Wild · P Poison · B Burn · D Disruption · E Empty.  Effect: +N damage · +N block · +N heal · +N TP · free trick · +final shot damage"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", Color("a99fb3"))
	hint.add_theme_font_size_override("font_size", 13)
	left.add_child(hint)
	combo_tree = Tree.new()
	combo_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	combo_tree.columns = Col.size()
	combo_tree.column_titles_visible = true
	combo_tree.hide_root = true
	combo_tree.select_mode = Tree.SELECT_ROW
	for col: int in Col.values():
		combo_tree.set_column_title(col, ["On", "Sequence", "Combo", "Effect", "Priority", "Per turn", "Δ vs saved"][col])
		combo_tree.set_column_expand(col, col in [Col.SEQUENCE, Col.COMBO, Col.EFFECT])
	combo_tree.set_column_custom_minimum_width(Col.ON, 44)
	combo_tree.set_column_custom_minimum_width(Col.PRIORITY, 80)
	combo_tree.set_column_custom_minimum_width(Col.RATE, 84)
	combo_tree.set_column_custom_minimum_width(Col.DELTA, 104)
	combo_tree.set_column_expand_ratio(Col.EFFECT, 2)
	combo_tree.item_edited.connect(_on_combo_edited)
	left.add_child(combo_tree)

	top.add_child(build_settings())

	var bottom := VBoxContainer.new()
	bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(bottom)
	var bar := HBoxContainer.new()
	bottom.add_child(bar)
	var group_label := Label.new()
	group_label.text = "Group results by"
	bar.add_child(group_label)
	group_menu = OptionButton.new()
	for name in ["Everything", "Profile", "Skill", "Personality", "Tricks", "Enemy", "Profile × Enemy"]:
		group_menu.add_item(name)
	group_menu.select(Group.PROFILE)
	group_menu.item_selected.connect(func(_i: int) -> void: refresh_results())
	bar.add_child(group_menu)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(button("Export CSV", export_csv))
	bar.add_child(button("Open results folder", func() -> void:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RESULTS_DIR))
		OS.shell_open(ProjectSettings.globalize_path(RESULTS_DIR))))
	results_tree = Tree.new()
	results_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	results_tree.hide_root = true
	results_tree.column_titles_visible = true
	results_tree.select_mode = Tree.SELECT_ROW
	var columns := ["Group", "Battles", "Win %", "95% range", "Δ win vs saved", "Turns (avg / median)", "HP left on win",
		"Combos / turn", "Damage dealt / turn", "Damage taken / turn", "Blocked / turn", "Healed / turn", "Most frequent combo"]
	results_tree.columns = columns.size()
	for i in columns.size():
		results_tree.set_column_title(i, columns[i])
		results_tree.set_column_expand(i, i == 12)
		results_tree.set_column_custom_minimum_width(i, 300 if i == 0 else (240 if i == 12 else 104))
	bottom.add_child(results_tree)

	import_dialog = ConfirmationDialog.new()
	import_dialog.title = "Paste combo list"
	import_dialog.ok_button_text = "Import"
	import_dialog.min_size = Vector2i(760, 460)
	var box := VBoxContainer.new()
	import_dialog.add_child(box)
	var help := Label.new()
	help.text = "Paste rows of Sequence, Combo, Effect (tab-separated, as copied from a spreadsheet, or separated by |).\nExisting combos are matched by name and updated; new names are added."
	box.add_child(help)
	import_text = TextEdit.new()
	import_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	import_text.placeholder_text = "Sequence\tCombo\tEffect\nF → A → A\tDeadeye\t+8 damage\nG → G → G\tIron Fortress\t+8 block"
	box.add_child(import_text)
	import_disable_missing = CheckBox.new()
	import_disable_missing.text = "Switch off combos that are not in this list"
	import_disable_missing.button_pressed = true
	box.add_child(import_disable_missing)
	import_dialog.confirmed.connect(func() -> void: import_list(import_text.text, import_disable_missing.button_pressed))
	add_child(import_dialog)

	save_dialog = ConfirmationDialog.new()
	save_dialog.title = "Save combos to project"
	save_dialog.ok_button_text = "Save"
	save_dialog.confirmed.connect(save_to_project)
	add_child(save_dialog)
	message_dialog = AcceptDialog.new()
	add_child(message_dialog)

func build_settings() -> Control:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 520
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	box.add_child(heading("Simulation"))
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	count_box = spin(grid, "Battles per player × enemy", 1, 5000, 100)
	seed_box = spin(grid, "Seed", 0, 99999999, 20261201)
	hp_box = spin(grid, "Hunter HP at start", 1, 40, 40)
	compare_box = CheckBox.new()
	compare_box.text = "Compare with saved combos (same seeds)"
	compare_box.button_pressed = true
	box.add_child(compare_box)
	total_label = Label.new()
	box.add_child(total_label)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	run_button = button("Run simulation", start_run)
	run_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(run_button)
	stop_button = button("Stop", stop_run)
	stop_button.disabled = true
	actions.add_child(stop_button)
	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 18
	box.add_child(progress)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.text = "Ready."
	box.add_child(status_label)

	box.add_child(heading("Players"))
	var skills := HFlowContainer.new()
	box.add_child(skills)
	for level: int in [Skill.RANDOM, Skill.BEGINNER, Skill.INTERMEDIATE, Skill.EXPERT]:
		skill_boxes[level] = check(skills, Skill.keys()[level].capitalize(), level in [Skill.BEGINNER, Skill.EXPERT])
	var styles := HFlowContainer.new()
	box.add_child(styles)
	for style: int in [Personality.AGGRESSIVE, Personality.DEFENSIVE, Personality.COMBO, Personality.BALANCED]:
		personality_boxes[style] = check(styles, Personality.keys()[style].capitalize(), style in [Personality.COMBO, Personality.BALANCED])
	var trick_row := HFlowContainer.new()
	box.add_child(trick_row)
	tricks_on = check(trick_row, "Uses Tricks", true)
	tricks_off = check(trick_row, "No Tricks", false)

	var enemy_head := HBoxContainer.new()
	enemy_head.add_child(heading("Enemies"))
	enemy_head.add_child(button("All", func() -> void: set_all_enemies(true)))
	enemy_head.add_child(button("None", func() -> void: set_all_enemies(false)))
	box.add_child(enemy_head)
	var enemies := GridContainer.new()
	enemies.columns = 4
	box.add_child(enemies)
	for id: String in PlaytestEncounters.all():
		var label := id.capitalize() if id != "showdown" else "Showdown (3)"
		encounter_boxes[id] = check(enemies, label, id != "showdown")
	return scroll

func heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", Color("ffd36b"))
	return label

func button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	return b

func check(parent: Control, text: String, on: bool) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	box.button_pressed = on
	box.toggled.connect(func(_on: bool) -> void: update_total())
	parent.add_child(box)
	return box

func spin(grid: GridContainer, text: String, low: float, high: float, value: float) -> SpinBox:
	var label := Label.new()
	label.text = text
	grid.add_child(label)
	var box := SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.value = value
	box.custom_minimum_size.x = 140
	box.value_changed.connect(func(_v: float) -> void: update_total())
	grid.add_child(box)
	return box

func set_all_enemies(on: bool) -> void:
	for id in encounter_boxes:
		encounter_boxes[id].button_pressed = on
	update_total()

# --- Combo table ----------------------------------------------------------------

func refresh_combo_table() -> void:
	combo_tree.clear()
	var root := combo_tree.create_item()
	var edited_rates := combo_rates(edited_run)
	var saved_rates := combo_rates(baseline_run)
	for entry in entries:
		var item := combo_tree.create_item(root)
		entry.item = item
		item.set_metadata(0, entries.find(entry))
		item.set_cell_mode(Col.ON, TreeItem.CELL_MODE_CHECK)
		item.set_editable(Col.ON, true)
		item.set_checked(Col.ON, entry.enabled)
		item.set_text(Col.SEQUENCE, entry.sequence_text)
		item.set_text(Col.COMBO, entry.combo.title)
		item.set_text(Col.EFFECT, entry.effect_text)
		for col: int in [Col.SEQUENCE, Col.COMBO, Col.EFFECT]:
			item.set_editable(col, true)
		item.set_cell_mode(Col.PRIORITY, TreeItem.CELL_MODE_RANGE)
		item.set_range_config(Col.PRIORITY, 0, 1000, 10)
		item.set_range(Col.PRIORITY, entry.combo.priority)
		item.set_editable(Col.PRIORITY, true)
		item.set_tooltip_text(Col.PRIORITY, "Breaks ties between combos of the same length that match together; longer combos always win.")
		var id := entry.combo.id
		if edited_rates.has(id) or saved_rates.has(id):
			var rate: float = edited_rates.get(id, saved_rates.get(id, 0.0))
			item.set_text(Col.RATE, "%.3f" % rate)
			if edited_rates.has(id) and saved_rates.has(id):
				item.set_text(Col.DELTA, "%+.3f" % (edited_rates[id] - saved_rates[id]))
			elif edited_rates.has(id):
				item.set_text(Col.DELTA, "new")
		var color := Color.WHITE
		var tip := entry.combo.description
		if not entry.error.is_empty():
			color = Color("ff6b6b")
			tip = entry.error
		elif not entry.enabled:
			color = Color("8a8193")
		elif entry.is_new():
			color = Color("8fe38f")
		elif entry.changed():
			color = Color("ffd36b")
		for col: int in Col.values():
			item.set_custom_color(col, color)
			if col != Col.PRIORITY:
				item.set_tooltip_text(col, tip)
	var changes := change_count()
	var errors := error_count()
	changes_label.text = ("%d unsaved change%s" % [changes, "" if changes == 1 else "s"]) if changes else "All combos saved"
	if errors:
		changes_label.text += " · %d combo%s with errors (red)" % [errors, "" if errors == 1 else "s"]
	changes_label.add_theme_color_override("font_color", Color("ff6b6b") if errors else (Color("ffd36b") if changes else Color("8fe38f")))

func _on_combo_edited() -> void:
	var item := combo_tree.get_edited()
	var col := combo_tree.get_edited_column()
	var entry := entries[item.get_metadata(0)]
	match col:
		Col.ON:
			entry.enabled = item.is_checked(Col.ON)
		Col.COMBO:
			entry.combo.title = item.get_text(Col.COMBO).strip_edges()
		Col.PRIORITY:
			entry.combo.priority = int(item.get_range(Col.PRIORITY))
		Col.SEQUENCE, Col.EFFECT:
			set_entry_text(entry, item.get_text(Col.SEQUENCE), item.get_text(Col.EFFECT))
			if entry.error.is_empty():
				entry.sequence_text = ComboText.sequence_of(entry.combo)
				entry.effect_text = ComboText.effect_of(entry.combo)
	refresh_combo_table.call_deferred()

func open_import() -> void:
	import_dialog.popup_centered()

## Imports pasted rows. Returns a summary.
func import_list(text: String, disable_missing: bool) -> String:
	var rows := ComboText.parse_table(text)
	var updated := 0
	var added := 0
	var problems := PackedStringArray()
	var listed: Array[Entry] = []
	for row in rows:
		if row.has("error"):
			problems.append("\"%s\": %s" % [row.sequence, row.error])
			continue
		var entry := find_entry(row.title)
		if entry:
			set_entry_text(entry, row.sequence, row.effect)
			entry.enabled = true
			updated += 1
		else:
			var similar := similar_title(row.title)
			if not similar.is_empty():
				problems.append("\"%s\" was added as a new combo. Did you mean \"%s\"? If so, fix the name and switch the new row off." % [row.title, similar])
			entry = add_entry(row.title, row.sequence, row.effect)
			added += 1
		if entry.error.is_empty():
			entry.sequence_text = ComboText.sequence_of(entry.combo)
			entry.effect_text = ComboText.effect_of(entry.combo)
		else:
			problems.append("%s: %s" % [row.title, entry.error])
		listed.append(entry)
	var disabled := 0
	if disable_missing and not listed.is_empty():
		for entry in entries:
			if entry not in listed and entry.enabled:
				entry.enabled = false
				disabled += 1
	sort_entries()
	refresh_combo_table()
	var summary := "Imported %d row%s: %d updated, %d new, %d switched off." % [rows.size(), "" if rows.size() == 1 else "s", updated, added, disabled]
	if not problems.is_empty():
		summary += "\n\nPlease check:\n" + "\n".join(problems)
	status_label.text = summary
	if is_inside_tree() and not problems.is_empty():
		message_dialog.dialog_text = summary
		message_dialog.popup_centered()
	return summary

func revert() -> void:
	load_entries()
	refresh_combo_table()
	status_label.text = "Reverted to the saved combos."

func open_save() -> void:
	if error_count() > 0:
		message_dialog.dialog_text = "Fix the combos shown in red before saving."
		message_dialog.popup_centered()
		return
	var lines := PackedStringArray()
	for entry in entries:
		if not entry.changed():
			continue
		var what := "new" if entry.is_new() else ("switched %s" % ("on" if entry.enabled else "off") if entry.enabled != entry.saved_enabled else "changed")
		lines.append("• %s (%s): %s  %s" % [entry.combo.title, what, entry.sequence_text, entry.effect_text])
	if lines.is_empty():
		message_dialog.dialog_text = "Nothing to save."
		message_dialog.popup_centered()
		return
	save_dialog.dialog_text = "Write these changes to res://data/combos/?\nThis changes the game's real combos.\n\n" + "\n".join(lines)
	save_dialog.popup_centered()

## Writes changed and new combos and the active list. Returns saved paths.
func save_to_project() -> PackedStringArray:
	var written := PackedStringArray()
	for entry in entries:
		if not entry.error.is_empty() or not entry.changed():
			continue
		if entry.is_new():
			var slug := entry.combo.title.to_snake_case().validate_filename()
			var path := COMBO_DIR.path_join(slug + ".tres")
			var n := 2
			while FileAccess.file_exists(path):
				path = COMBO_DIR.path_join("%s_%d.tres" % [slug, n])
				n += 1
			var fresh := entry.combo.duplicate() as ComboDefinition
			if ResourceSaver.save(fresh, path, ResourceSaver.FLAG_CHANGE_PATH) == OK:
				entry.source = fresh
				entry.path = path
				written.append(path)
		else:
			var s := entry.source
			var c := entry.combo
			if s.title != c.title or Array(s.pattern) != Array(c.pattern) or s.match_mode != c.match_mode or s.priority != c.priority \
					or s.reward != c.reward or s.amount != c.amount or s.bonus_block != c.bonus_block or s.bonus_tp != c.bonus_tp:
				s.title = c.title
				s.pattern.assign(c.pattern)
				s.match_mode = c.match_mode
				s.priority = c.priority
				s.reward = c.reward
				s.amount = c.amount
				s.bonus_block = c.bonus_block
				s.bonus_tp = c.bonus_tp
				s.description = ComboText.describe(c)
				if ResourceSaver.save(s, entry.path) == OK:
					written.append(entry.path)
	var active := load(ACTIVE_PATH) as ComboSet
	var list: Array[ComboDefinition] = []
	for entry in entries:
		if entry.enabled and entry.source:
			list.append(entry.source)
		entry.saved_enabled = entry.enabled
	if list != active.combos:
		active.combos = list
		if ResourceSaver.save(active, ACTIVE_PATH) == OK:
			written.append(ACTIVE_PATH)
	for entry in entries:
		if entry.source:
			entry.combo = entry.source.duplicate() as ComboDefinition
	saved_version += 1
	baseline_run = null
	refresh_combo_table()
	refresh_results()
	status_label.text = "Saved %d file%s. The saved combos are now the comparison baseline." % [written.size(), "" if written.size() == 1 else "s"]
	return written

# --- Simulation ---------------------------------------------------------------

func profiles() -> Array[PlaytestProfile]:
	var result: Array[PlaytestProfile] = []
	for tricks: bool in [true, false]:
		if not (tricks_on.button_pressed if tricks else tricks_off.button_pressed):
			continue
		for level: int in skill_boxes:
			if not skill_boxes[level].button_pressed:
				continue
			if level == Skill.RANDOM:
				result.append(PlaytestProfile.new(Skill.RANDOM, Personality.NONE, tricks))
				continue
			for style: int in personality_boxes:
				if personality_boxes[style].button_pressed:
					result.append(PlaytestProfile.new(level as Skill, style as Personality, tricks))
	return result

func encounters() -> PackedStringArray:
	var ids := PackedStringArray()
	for id in encounter_boxes:
		if encounter_boxes[id].button_pressed:
			ids.append(id)
	return ids

func update_total() -> void:
	if total_label == null:
		return
	var matchups := profiles().size() * encounters().size()
	var total := matchups * int(count_box.value)
	total_label.text = "%d player profile%s × %d enem%s × %d = %d battles%s" % [profiles().size(), "" if profiles().size() == 1 else "s",
		encounters().size(), "y" if encounters().size() == 1 else "ies", int(count_box.value), total,
		" (×2 with comparison)" if compare_box and compare_box.button_pressed else ""]

func config_key() -> String:
	var labels := PackedStringArray()
	for profile in profiles():
		labels.append(profile.label())
	return "%s|%s|%d|%d|%d|v%d" % [",".join(labels), ",".join(encounters()), int(count_box.value), int(seed_box.value), int(hp_box.value), saved_version]

func make_jobs() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var all := PlaytestEncounters.all()
	for profile in profiles():
		for id in encounters():
			for i in int(count_box.value):
				list.append({"profile": profile, "encounter": id, "enemies": all[id],
					"seed": PlaytestSim.battle_seed(int(seed_box.value), profile.label(), id, i)})
	return list

func start_run() -> void:
	if running:
		return
	if error_count() > 0:
		status_label.text = "Fix the combos shown in red first."
		return
	if profiles().is_empty() or encounters().is_empty():
		status_label.text = "Choose at least one player type and one enemy."
		return
	queued_edited_key = config_key()
	if compare_box.button_pressed and (baseline_run == null or baseline_run.key != queued_edited_key):
		begin_pass("saved", [])
	else:
		begin_pass("edited", enabled_combos())

func begin_pass(label: String, combos: Array[ComboDefinition]) -> void:
	running = LabRun.new()
	running.label = label
	running.key = queued_edited_key
	running_combos = combos
	jobs = make_jobs()
	job_index = 0
	run_started = Time.get_ticks_msec()
	progress.max_value = jobs.size()
	progress.value = 0
	run_button.disabled = true
	stop_button.disabled = false

func stop_run() -> void:
	if running:
		status_label.text = "Stopped after %d of %d battles (%s combos)." % [job_index, jobs.size(), running.label]
	running = null
	jobs.clear()
	run_button.disabled = false
	stop_button.disabled = true

func _process(_delta: float) -> void:
	if running == null:
		return
	var frame_start := Time.get_ticks_msec()
	while job_index < jobs.size() and Time.get_ticks_msec() - frame_start < FRAME_BUDGET_MS:
		run_job(jobs[job_index])
		job_index += 1
	progress.value = job_index
	var elapsed := (Time.get_ticks_msec() - run_started) / 1000.0
	var remaining := elapsed / maxf(1, job_index) * (jobs.size() - job_index)
	status_label.text = "Simulating %s combos: %d / %d battles · %.0fs elapsed · about %.0fs left" % [running.label, job_index, jobs.size(), elapsed, remaining]
	if job_index >= jobs.size():
		finish_pass()

func run_job(job: Dictionary) -> void:
	var battle := PlaytestSim.duel(job.profile, job.encounter, job.enemies, job.seed, false, int(hp_box.value), running_combos)
	battle.duel_log = PackedStringArray()
	running.battles.append(battle)

func finish_pass() -> void:
	var done := running
	running = null
	if done.label == "saved":
		baseline_run = done
		begin_pass("edited", enabled_combos())
		return
	edited_run = done
	progress.value = progress.max_value
	run_button.disabled = false
	stop_button.disabled = true
	status_label.text = "Done: %d battles with your edited combos%s in %.0fs." % [done.battles.size(),
		" and %d with the saved combos" % baseline_run.battles.size() if baseline_run and baseline_run.key == done.key else "",
		(Time.get_ticks_msec() - run_started) / 1000.0]
	refresh_combo_table()
	refresh_results()

## Synchronous run for tests and scripts: returns the edited-combo battles.
func run_now() -> LabRun:
	start_run()
	while running:
		run_job(jobs[job_index])
		job_index += 1
		if job_index >= jobs.size():
			finish_pass()
	return edited_run

# --- Results --------------------------------------------------------------------

func combo_rates(run: LabRun) -> Dictionary[StringName, float]:
	var rates: Dictionary[StringName, float] = {}
	if run == null or run.battles.is_empty():
		return rates
	var turns := 0
	var counts: Dictionary[StringName, int] = {}
	for battle in run.battles:
		turns += battle.turns
		for id in battle.combos:
			counts[id] = counts.get(id, 0) + battle.combos[id]
	for id in counts:
		rates[id] = float(counts[id]) / maxi(1, turns)
	return rates

func group_key(battle: PlaytestBattle, mode: int) -> String:
	var p := battle.profile
	match mode:
		Group.PROFILE: return p.label()
		Group.SKILL: return p.skill_name().capitalize()
		Group.PERSONALITY: return p.personality_name().capitalize()
		Group.TRICKS: return "Uses Tricks" if p.use_tricks else "No Tricks"
		Group.ENCOUNTER: return battle.encounter.capitalize()
		Group.PROFILE_ENCOUNTER: return "%s · %s" % [p.label(), battle.encounter.capitalize()]
	return "All battles"

func group_battles(run: LabRun, mode: int) -> Dictionary[String, PlaytestStats.Group]:
	var groups: Dictionary[String, PlaytestStats.Group] = {}
	if run == null:
		return groups
	for battle in run.battles:
		for key: String in ["All battles", group_key(battle, mode)]:
			if not groups.has(key):
				groups[key] = PlaytestStats.Group.new()
				groups[key].profile = battle.profile
			groups[key].add(battle)
	return groups

func refresh_results() -> void:
	results_tree.clear()
	var root := results_tree.create_item()
	if edited_run == null:
		return
	var mode := group_menu.selected
	var edited := group_battles(edited_run, mode)
	var saved := group_battles(baseline_run if baseline_run and baseline_run.key == edited_run.key else null, mode)
	var titles := {}
	for entry in entries:
		titles[entry.combo.id] = entry.combo.title
	var keys := edited.keys()
	keys.erase("All battles")
	keys.sort()
	keys.push_front("All battles")
	for key: String in keys:
		var g := edited[key]
		var item := results_tree.create_item(root)
		var turn_sum := 0
		for t in g.turns:
			turn_sum += t
		var per_turn := func(field: String) -> String: return "%.2f" % (g.sums.get(field, 0.0) / maxi(1, turn_sum))
		var win := float(g.wins) / g.battles
		var ci := PlaytestStats.wilson(g.wins, g.battles)
		var hp_sum := 0
		for hp in g.hp_end_wins:
			hp_sum += hp
		var top := ""
		var top_count := 0
		for id in g.combos:
			if g.combos[id] > top_count:
				top_count = g.combos[id]
				top = titles.get(id, String(id))
		var cells := [key, str(g.battles), "%.1f%%" % (100 * win), "%.0f–%.0f%%" % [100 * ci.x, 100 * ci.y], "",
			"%.1f / %.0f" % [float(turn_sum) / g.battles, PlaytestStats.percentile(g.turns, 0.5)],
			"%.1f" % (float(hp_sum) / maxi(1, g.hp_end_wins.size())), "%.2f" % (g.sums.get("combos", 0.0) / maxi(1, turn_sum)),
			per_turn.call("damage_dealt"), per_turn.call("damage_received"), per_turn.call("player_blocked"), per_turn.call("healed"),
			"%s (%.2f / turn)" % [top, float(top_count) / maxi(1, turn_sum)] if top else "—"]
		if saved.has(key):
			var s := saved[key]
			var base := float(s.wins) / s.battles
			var delta := 100.0 * (win - base)
			var pooled := float(g.wins + s.wins) / (g.battles + s.battles)
			var se := sqrt(maxf(1e-9, pooled * (1.0 - pooled) * (1.0 / g.battles + 1.0 / s.battles)))
			var significant := absf(win - base) / se > 1.96
			cells[4] = "%+.1f pp%s" % [delta, " *" if significant else ""]
			item.set_tooltip_text(4, "Saved combos: %.1f%% win. * = unlikely to be chance (95%%)." % (100 * base))
			if significant:
				item.set_custom_color(4, Color("8fe38f") if delta > 0 else Color("ff6b6b"))
		for i in cells.size():
			item.set_text(i, cells[i])
		if key == "All battles":
			for i in cells.size():
				item.set_custom_bg_color(i, Color(1, 1, 1, 0.06))

func export_csv() -> String:
	if edited_run == null:
		status_label.text = "Run a simulation first."
		return ""
	var folder := ProjectSettings.globalize_path(RESULTS_DIR)
	DirAccess.make_dir_recursive_absolute(folder)
	# Keep Godot from importing exported CSVs as translations.
	if not FileAccess.file_exists(folder.path_join(".gdignore")):
		FileAccess.open(folder.path_join(".gdignore"), FileAccess.WRITE).close()
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	var path := folder.path_join("combo_lab_%s.csv" % stamp)
	var file := FileAccess.open(path, FileAccess.WRITE)
	var ids: Array[StringName] = []
	for entry in entries:
		ids.append(entry.combo.id)
	var header := PackedStringArray(["combos", "profile", "skill", "personality", "tricks", "enemy", "seed", "won", "turns", "hp_end",
		"damage_dealt", "damage_received", "player_blocked", "healed", "tp_spent", "tricks_used", "combos_total", "death_cause"])
	for entry in entries:
		header.append("combo_" + entry.combo.title.to_snake_case())
	file.store_line(",".join(header))
	for run in [baseline_run, edited_run]:
		if run == null or run.key != edited_run.key:
			continue
		for b: PlaytestBattle in run.battles:
			var p := b.profile
			var row := PackedStringArray([run.label, p.label(), p.skill_name(), p.personality_name(), str(p.use_tricks), b.encounter,
				str(b.seed_value), str(int(b.won)), str(b.turns), str(b.hp_end), str(b.damage_dealt), str(b.damage_received),
				str(b.player_blocked), str(b.healed), str(b.tp_spent), str(b.tricks_used), str(b.combo_total()), b.death_cause.replace(",", ";")])
			for id in ids:
				row.append(str(b.combos.get(id, 0)))
			file.store_line(",".join(row))
	file.close()
	var combos_file := FileAccess.open(path.trim_suffix(".csv") + "_combos.csv", FileAccess.WRITE)
	combos_file.store_line("on,sequence,combo,effect,priority,id")
	for entry in entries:
		combos_file.store_line("%s,\"%s\",\"%s\",\"%s\",%d,%s" % [entry.enabled, entry.sequence_text, entry.combo.title, entry.effect_text, entry.combo.priority, entry.combo.id])
	combos_file.close()
	status_label.text = "Exported to %s" % path
	return path
