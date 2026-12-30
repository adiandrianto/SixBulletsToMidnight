class_name Trick
extends TextureButton

const DEFAULT_ICON := preload("uid://ou0vx5fagcdl")  # res://ui/trick_icons/switcheroo.png

@export var tp_cost: int:
	set(value):
		tp_cost = maxi(0, value)
		if tp_cost_label != null:
			tp_cost_label.text = str(tp_cost)

@onready var tp_cost_label: Label = %TPCost

@export var def: TrickDefinition:
	set(value):
		if def != null and def.changed.is_connected(refresh):
			def.changed.disconnect(refresh)
		def = value
		if def != null:
			def.changed.connect(refresh)
		if is_node_ready():
			texture_normal = def.icon if def else DEFAULT_ICON
			texture_hover = def.hovered_icon if def else DEFAULT_ICON
			refresh()
			
@onready var animation_player: AnimationPlayer = $AnimationPlayer

var duel: Duel
var reloading := false

func _ready() -> void:
	texture_normal = def.icon if def != null else DEFAULT_ICON
	texture_hover = def.hovered_icon if def != null else DEFAULT_ICON
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	tp_cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pressed.connect(_activate)
	refresh()

func _on_mouse_entered() -> void:
	UiSfx.play("ui_hover")
	animation_player.play("hovered")
	
func _on_mouse_exited() -> void:
	animation_player.play_backwards("hovered")
	
func setup(combat: Duel, definition: TrickDefinition) -> void:
	duel = combat
	def = definition
	refresh()

func _activate() -> void:
	if duel != null and not disabled:
		UiSfx.play("ui_select")
		use_skill(duel, def)

func refresh() -> void:
	if def != null:
		tp_cost = trick_cost(duel, def) if duel != null else def.cost
		var cost_text := ("[color=#9DBE53]Free[/color]" if tp_cost == 0 else "[color=#E1BB62]%d TP[/color]" % tp_cost)
		tooltip_text = "%s - %s\n%s" % [
			def.title,
			cost_text,
			TooltipHelper.colorize(def.description)
		]
	else:
		tooltip_text = ""
	if tp_cost_label != null:
		tp_cost_label.text = str(tp_cost)
	#tooltip_text = TooltipHelper.colorize("%s - %s\n%s" % [def.title, "Free" if tp_cost == 0 else "%d TP" % tp_cost, def.description]) if def != null else ""
	disabled = reloading or duel == null or not can_use(duel, def)
	self_modulate = Color(1.0, 1.0, 1.0, 0.4 if disabled else 1.0)

func _make_custom_tooltip(for_text: String) -> Object:
	return TooltipHelper.make_tooltip(for_text)
	
static func limit_loadout(selection: Array[TrickDefinition], limit: int) -> Array[TrickDefinition]:
	var result: Array[TrickDefinition] = []
	var kinds: Array[int] = []
	for definition in selection:
		if result.size() >= maxi(0, limit):
			break
		if definition == null or definition.kind in kinds:
			continue
		result.append(definition)
		kinds.append(definition.kind)
	return result

static func target_selected(duel: Duel, hand_slot: bool, index: int) -> bool:
	if duel.active_skill == null or duel.first_target != index:
		return false
	return duel.active_skill.kind == (TrickDefinition.Kind.QUICK_LOAD if hand_slot else TrickDefinition.Kind.SWITCHEROO)

static func targeting_hint(duel: Duel) -> String:
	if duel.active_skill == null:
		return ""
	var text := duel.active_skill.description
	match duel.active_skill.targeting_mode:
		0: text = "Select a chamber." if duel.first_target < 0 else "Select an adjacent chamber."
		1: text = "Select a reserve bullet." if duel.first_target < 0 else "Select a destination chamber."
		2: text = "Select a chamber." if duel.active_skill.kind != TrickDefinition.Kind.STEADY_HAND else "Select the chamber the volley starts from."
	return text + "\nEsc or right-click to cancel."

static func can_use(duel: Duel, trick: TrickDefinition) -> bool:
	if trick == null or duel.ammo == null or duel.state != Duel.State.PLAYER_PREPARATION or not limit_loadout(duel.tricks, duel.max_trick).has(trick) or duel.tp < trick_cost(duel, trick):
		return false
	match trick.kind:
		TrickDefinition.Kind.SWITCHEROO:
			return duel.ammo.chambers.size() > 1 and duel.ammo.loaded_count() > 0
		TrickDefinition.Kind.SPEED_LOADER:
			return duel.ammo.hand.count(null) < duel.ammo.hand.size()
		TrickDefinition.Kind.REVERSE_SPIN:
			return true
		TrickDefinition.Kind.FAN_THE_HAMMER:
			return not duel.fan_the_hammer and duel.shots_this_turn() < duel.revolver.chamber_count
		TrickDefinition.Kind.WILD_CARD:
			for chamber in duel.ammo.chambers:
				if chamber.bullet and not chamber.bullet.wild_card and chamber.bullet.definition.category != BulletDefinition.Category.WILD:
					return true
			return false
		TrickDefinition.Kind.STEADY_HAND:
			return not duel.steady_hand_used
		TrickDefinition.Kind.GREASE:
			return duel.ammo.jammed_count() > 0
		TrickDefinition.Kind.CHAMBER_REROLL, TrickDefinition.Kind.LUCK_OF_THE_DRAW:
			return duel.ammo.can_draw()
		TrickDefinition.Kind.QUICK_LOAD:
			return duel.ammo.hand.count(null) < duel.ammo.hand.size()
		TrickDefinition.Kind.EJECT:
			return duel.ammo.loaded_count() > 0
	return duel.ammo.loaded_count() > 0

static func use_skill(duel: Duel, trick: TrickDefinition) -> void:
	if not can_use(duel, trick):
		return
	duel.active_skill = trick
	duel.first_target = -1
	duel.phase(Duel.State.SELECT_SKILL_TARGET)
	if duel.active_skill != trick:
		return
	match trick.kind:
		TrickDefinition.Kind.LUCK_OF_THE_DRAW:
			var loaded := duel.ammo.redraw_cylinder()
			complete_trick(duel)
			duel.automatic_reload.emit(loaded)
		TrickDefinition.Kind.SPEED_LOADER:
			var outgoing := duel.ammo.hand.duplicate()
			duel.ammo.redraw_hand()
			duel.trick_rounds_changed.emit(trick.kind, -1, -1, outgoing, duel.ammo.hand.duplicate())
			complete_trick(duel)
			# Set after paying, so the free Quick Load is not spent on this trick.
			duel.free_quick_load = true
			duel.changed.emit()
		TrickDefinition.Kind.REVERSE_SPIN:
			duel.reverse_spin = not duel.reverse_spin
			complete_trick(duel)
		TrickDefinition.Kind.FAN_THE_HAMMER:
			duel.fan_the_hammer = true
			complete_trick(duel)

static func cancel_target(duel: Duel) -> void:
	if duel.state == Duel.State.SELECT_SKILL_TARGET:
		duel.active_skill = null
		duel.first_target = -1
		duel.phase(Duel.State.PLAYER_PREPARATION)

static func valid_target(duel: Duel, hand_slot: bool, i: int) -> bool:
	if duel.state != Duel.State.SELECT_SKILL_TARGET or duel.active_skill == null or not limit_loadout(duel.tricks, duel.max_trick).has(duel.active_skill) or i < 0:
		return false
	if hand_slot:
		return duel.active_skill.kind == TrickDefinition.Kind.QUICK_LOAD and duel.first_target < 0 and i < duel.ammo.hand.size() and duel.ammo.hand[i] != null
	if i >= duel.ammo.chambers.size():
		return false
	match duel.active_skill.kind:
		TrickDefinition.Kind.QUICK_LOAD:
			return duel.first_target >= 0
		TrickDefinition.Kind.EJECT:
			return duel.ammo.chambers[i].bullet != null
		TrickDefinition.Kind.GREASE:
			return duel.ammo.chambers[i].jammed
		TrickDefinition.Kind.CHAMBER_REROLL:
			return duel.ammo.can_draw()
		TrickDefinition.Kind.SWITCHEROO:
			var chambers := duel.ammo.chambers
			var count := chambers.size()
			if duel.first_target < 0:
				return chambers[i].bullet != null or chambers[posmod(i - 1, count)].bullet != null or chambers[(i + 1) % count].bullet != null
			var distance := absi(i - duel.first_target)
			return (distance == 1 or distance == count - 1) and (chambers[i].bullet != null or chambers[duel.first_target].bullet != null)
		TrickDefinition.Kind.WILD_CARD:
			var round := duel.ammo.chambers[i].bullet
			return round != null and not round.wild_card and round.definition.category != BulletDefinition.Category.WILD
		TrickDefinition.Kind.STEADY_HAND:
			return i < duel.revolver.chamber_count
	return false

static func target(duel: Duel, hand_slot: bool, i: int) -> void:
	if not valid_target(duel, hand_slot, i):
		return
	if hand_slot or (duel.active_skill.kind == TrickDefinition.Kind.SWITCHEROO and duel.first_target < 0):
		duel.first_target = i
		duel.changed.emit()
		return
	var original := duel.ammo.chambers[i].bullet
	match duel.active_skill.kind:
		TrickDefinition.Kind.SWITCHEROO:
			var incoming := duel.ammo.chambers[duel.first_target].bullet
			duel.ammo.chambers[i].bullet = incoming
			duel.ammo.chambers[duel.first_target].bullet = original
			duel.trick_rounds_changed.emit(duel.active_skill.kind, duel.first_target, i, [incoming, original], [original, incoming])
		TrickDefinition.Kind.QUICK_LOAD:
			var incoming := duel.ammo.hand[duel.first_target]
			duel.ammo.chambers[i].bullet = incoming
			duel.ammo.hand[duel.first_target] = original
			duel.trick_rounds_changed.emit(duel.active_skill.kind, duel.first_target, i, [incoming, original], [original, incoming])
		TrickDefinition.Kind.EJECT:
			duel.ammo.eject(i)
		TrickDefinition.Kind.GREASE:
			duel.ammo.chambers[i].jammed = false
			duel.log_event("Grease · chamber #%d unjammed." % (i + 1))
		TrickDefinition.Kind.CHAMBER_REROLL:
			if not duel.ammo.reroll_chamber(i):
				return
			duel.trick_rounds_changed.emit(duel.active_skill.kind, -1, i, [original], [duel.ammo.chambers[i].bullet])
		TrickDefinition.Kind.WILD_CARD:
			duel.ammo.chambers[i].bullet.wild_card = true
			duel.trick_rounds_changed.emit(duel.active_skill.kind, -1, i, [], [duel.ammo.chambers[i].bullet])
			duel.log_event("Wild Chamber · chamber #%d counts as Wild." % (i + 1))
		TrickDefinition.Kind.STEADY_HAND:
			duel.steady_start = i
			duel.steady_hand_used = true
			duel.log_event("Steady Hand · the volley starts at chamber #%d." % (i + 1))
	complete_trick(duel)

enum CostSource { BASE, REVOLVER, COMBO, SPUR, SPEED_LOADER, CASING }

static func cost_source(duel: Duel, trick: TrickDefinition) -> CostSource:
	if trick == null or trick.cost <= 0:
		return CostSource.BASE
	if trick.kind == TrickDefinition.Kind.QUICK_LOAD and duel.free_quick_load:
		return CostSource.SPEED_LOADER
	if trick.kind == TrickDefinition.Kind.QUICK_LOAD and duel.trinkets.available(&"casing", duel.turn):
		return CostSource.CASING
	if trick == duel.revolver.free_trick_each_turn and not duel.revolver_free_trick_used:
		return CostSource.REVOLVER
	if duel.player_status.free_trick:
		return CostSource.COMBO
	if trick.kind == TrickDefinition.Kind.SWITCHEROO and duel.trinkets.available(&"spur", duel.turn):
		return CostSource.SPUR
	return CostSource.BASE

static func trick_cost(duel: Duel, trick: TrickDefinition) -> int:
	return maxi(0, trick.cost) if trick and cost_source(duel, trick) == CostSource.BASE else 0

static func complete_trick(duel: Duel) -> void:
	var source := cost_source(duel, duel.active_skill)
	var cost := 0
	match source:
		CostSource.BASE:
			cost = maxi(0, duel.active_skill.cost)
		CostSource.REVOLVER:
			duel.revolver_free_trick_used = true
		CostSource.COMBO:
			duel.player_status.free_trick = false
		CostSource.SPUR:
			duel.trinkets.trigger(&"spur", duel.turn)
		CostSource.SPEED_LOADER:
			duel.free_quick_load = false
		CostSource.CASING:
			duel.trinkets.trigger(&"casing", duel.turn)
	# These trinkets apply to the first successful use, even when another
	# effect already made that use free.
	if duel.active_skill.kind == TrickDefinition.Kind.QUICK_LOAD and source != CostSource.CASING:
		duel.trinkets.trigger(&"casing", duel.turn)
	if duel.active_skill.kind == TrickDefinition.Kind.SWITCHEROO and source != CostSource.SPUR:
		duel.trinkets.trigger(&"spur", duel.turn)
	duel.tp -= cost
	duel.log_event("Used %s for %d TP." % [duel.active_skill.title, cost])
	duel.trick_completed.emit()
	duel.active_skill = null
	duel.first_target = -1
	duel.phase(Duel.State.PLAYER_PREPARATION)
