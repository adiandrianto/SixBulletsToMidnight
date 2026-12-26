class_name CombatDialogs
extends Node

## Overlays on the combat screen: combo list, spin odds, pouch, the debug
## workbench, and the workbench run's reward and defeat dialogs. Opening a
## dialog takes keyboard focus away from everything underneath it.

const DIALOG := preload("uid://fbjnbp036d8v")  # res://ui/duel_dialog.tscn
const BULLET_CARD := preload("uid://c8pndexpqy8y1")  # res://prefabs/bullet_card.tscn

var screen: CombatScreen
var dialog: DuelDialog
var blocked_focus: Array[Control] = []
var debug := DuelDebugPanel.new()

var duel: Duel:
	get: return screen.duel
var run: BountyRun:
	get: return screen.run


func _init(owner_screen: CombatScreen) -> void:
	screen = owner_screen
	name = "Dialogs"


func is_open() -> bool:
	return is_instance_valid(dialog)


func open(title: String, fixed_header := false) -> DuelDialog:
	close()
	for control: Node in screen.find_children("*", "Control", true, false):
		var b := control as Control
		if b.focus_mode == Control.FOCUS_ALL:
			blocked_focus.append(b)
			b.focus_mode = Control.FOCUS_NONE
	dialog = DIALOG.instantiate() as DuelDialog
	screen.add_child(dialog)
	# Remove keyboard focus from controls underneath the overlay.
	var focused := screen.get_viewport().gui_get_focus_owner()
	if focused:
		focused.release_focus()
	if fixed_header:
		dialog.show_header(title, close)
	else:
		dialog.line(title, true)
	return dialog


func close() -> void:
	for item in blocked_focus:
		if is_instance_valid(item):
			item.focus_mode = Control.FOCUS_ALL
	blocked_focus.clear()
	if is_instance_valid(dialog):
		screen.remove_child(dialog)
		dialog.queue_free()
	dialog = null


## Keeps a control created while a dialog is open from taking focus.
func block_focus(control: Control) -> void:
	if is_open():
		blocked_focus.append(control)
		control.focus_mode = Control.FOCUS_NONE


func show_combo_list() -> void:
	open("Combos · %d/%d discovered" % [screen.discovered_combo_count(), ComboResolver.ACTIVE_COMBOS.combos.size()], true)
	var legend := dialog.row()
	legend.name = "ComboLegend"
	for category in [BulletDefinition.Category.MISFIRE, BulletDefinition.Category.WILD]:
		var icon := ComboIconRow.new()
		legend.add_child(icon)
		icon.set_pattern([category])
		var label := Label.new()
		label.text = ComboIconRow.CATEGORY_NAMES[category]
		label.add_theme_font_size_override("font_size", 9)
		legend.add_child(label)
	var jam := TextureRect.new()
	jam.texture = CombatHitFeedback.JAMMED_ICON
	jam.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	jam.custom_minimum_size = Vector2.ONE * ComboIconRow.ICON_SIZE
	legend.add_child(jam)
	var jam_label := Label.new()
	jam_label.text = "Jam breaks the chain"
	jam_label.add_theme_font_size_override("font_size", 9)
	legend.add_child(jam_label)
	dialog.line("Read left to right. Wild can replace a round, never an Empty.")
	var combos := ComboResolver.ACTIVE_COMBOS.combos
	for index in combos.size():
		var combo: ComboDefinition = combos[index]
		var title_row := dialog.row()
		var icons := ComboIconRow.new()
		title_row.add_child(icons)
		icons.set_pattern(combo.pattern)
		var title := Label.new()
		title.text = combo.title
		title.add_theme_font_size_override("font_size", 9)
		title_row.add_child(title)
		dialog.line(combo.description)
		if index < combos.size() - 1:
			var separator := HSeparator.new()
			var line_style := StyleBoxLine.new()
			line_style.color = Color("#645355")
			separator.add_theme_stylebox_override("separator", line_style)
			separator.add_theme_constant_override("separation", 6)
			dialog.body.add_child(separator)
	dialog.button(dialog.body, "Close", close)


func show_sequence_odds() -> void:
	open("Spin odds · six possible starts")
	dialog.line("Each start has a 1 in 6 chance. Listed rounds show the loaded cylinder. Odds include possible transmutations.")
	for start in screen.chambers.size():
		var sequence := duel.preview_sequence(start)
		dialog.line("%s    ·    %s" % [screen.describe_sequence(sequence), screen.describe_outcomes(sequence)])
	var odds := screen.chamber_odds.tooltip_text
	dialog.line(odds if not odds.is_empty() else "No combos available.")
	dialog.button(dialog.body, "Close", close)


func show_pouch() -> void:
	open("Master pouch · %d rounds" % run.pouch.size())
	for b in DuelCatalog.BULLETS:
		var count := run.pouch.count(b)
		if count:
			var card := BULLET_CARD.instantiate() as BulletCard
			card.interactive = false
			dialog.body.add_child(card)
			card.setup(b)
			card.set_context("%d owned" % count)
			card.set_action("OWNED", "×%d" % count)
	dialog.button(dialog.body, "Close", close)


func show_debug() -> void:
	if screen.contract_enemy:
		return
	if duel.state not in [Duel.State.PLAYER_PREPARATION, Duel.State.SELECT_SKILL_TARGET]:
		return
	duel.cancel_target()
	debug.populate(screen, open("Duel workbench"))


# --- Workbench run ------------------------------------------------------------------

func show_rewards() -> void:
	open("Bounty collected · " + duel.enemy.title)
	dialog.line("Bounty +$%d    ·    Total $%d    ·    Next encounter HP %d / %d" % [duel.enemy.bounty, run.bounty, run.carry_hp, duel.max_hp])
	dialog.line("Choose one round for your pouch", true)
	for i in run.rewards.size():
		var b := run.rewards[i]
		var choice := BULLET_CARD.instantiate() as BulletCard
		dialog.body.add_child(choice)
		choice.setup(b)
		choice.pressed.connect(claim_reward.bind(i))
		choice.disabled = run.reward_chosen or run.pouch.size() >= BountyRun.MAX_POUCH
	dialog.button(dialog.body, "Skip rewards", claim_reward.bind(-1)).disabled = run.reward_chosen
	dialog.line("Optional · remove one round (minimum %d)" % BountyRun.MIN_POUCH)
	var row := dialog.row()
	var titles := PackedStringArray()
	for b in run.pouch:
		titles.append(b.title)
	var menu := dialog.choices(row, titles)
	var remove := dialog.button(row, "Remove", func() -> void:
		run.remove_one(menu.selected)
		show_rewards())
	remove.disabled = run.removed or run.pouch.size() <= BountyRun.MIN_POUCH
	var last := run.encounter == DuelCatalog.ENEMIES.size() - 1
	dialog.button(dialog.body, "Finish run" if last else "Continue", advance).disabled = not run.reward_chosen


func claim_reward(i: int) -> void:
	if run.choose(i):
		show_rewards()


func advance() -> void:
	if not run.reward_chosen or duel.state != Duel.State.VICTORY:
		return
	if run.encounter + 1 == DuelCatalog.ENEMIES.size():
		open("All four bounties collected")
		dialog.line("Total bounty $%d   ·   Final pouch %d rounds" % [run.bounty, run.pouch.size()])
		dialog.button(dialog.body, "New run", screen.initialize_run)
	else:
		run.encounter += 1
		screen.launch(DuelCatalog.ENEMIES[run.encounter], run.carry_hp, duel.rng.randi())


func show_defeat() -> void:
	open("Duel lost · " + duel.enemy.title)
	dialog.line("Reached turn %d. Bounty collected $%d." % [duel.turn, run.bounty])
	dialog.button(dialog.body, "Retry encounter", screen.restart)
	dialog.button(dialog.body, "New run", screen.initialize_run)
