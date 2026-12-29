@tool
class_name VolleyHud
extends VBoxContainer
## Compact volley tracker: one square category tile per shot, plus a log of
## the combos resolved this turn. Presentation only; combo matching and
## rewards come from Duel's own resolution (combo_resolved + best_match).

const EMPTY_TEXTURE: Texture2D = null
const Reward := ComboDefinition.Reward

@export_group("Layout")
## Edge length of each square shot tile.
@export_range(8, 48, 1, "suffix:px") var tile_size := 18:
	set(value):
		tile_size = value
		_apply_layout()
## Gap between shot tiles.
@export_range(0, 16, 1, "suffix:px") var tile_spacing := 2:
	set(value):
		tile_spacing = value
		_apply_layout()
## Combo label lines kept reserved under the tiles so the tracker never jumps.
@export_range(0, 4, 1) var reserved_combo_lines := 2:
	set(value):
		reserved_combo_lines = value
		_apply_layout()

@export_group("Colors (Fading 16)")
@export var placeholder_border := Color("645355")
@export var tile_border := Color("846d59")
@export var current_border := Color("ddcf99")
## Opacity of upcoming shots after the spin lands.
@export_range(0.0, 1.0, 0.05) var upcoming_alpha := 0.35
@export var combo_color := Color("cca87b")
@export var advanced_combo_color := Color("ddcf99")

@export_group("Combo Feedback")
## Tile scale peak for two-shot combos.
@export_range(1.0, 2.0, 0.05) var basic_punch := 1.15
## Tile scale peak for advanced (three-shot) combos.
@export_range(1.0, 2.0, 0.05) var advanced_punch := 1.35
@export_range(0.05, 1.0, 0.05, "suffix:s") var flash_seconds := CombatMotion.length(&"volley_tile")
@export_range(0.0, 1.0, 0.05) var flash_strength := 0.6

@onready var slots: Control = $Slots
@onready var combo_log: VBoxContainer = $ComboLog

var duel: Duel
var tile_styles: Array[StyleBoxFlat] = []
var tile_tweens: Dictionary[int, Tween] = {}
# Keys of combo activations already logged this turn: turn:shot_id:combo_id.
var logged: Dictionary[String, bool] = {}
# Last contributor flash, for tests and debugging: {indices, scale}.
var last_flash := {}
# Last round highlight, for tests: {index, color}.
var last_highlight := {}

func _ready() -> void:
	_apply_layout()
	hide()
	if Engine.is_editor_hint():
		return
	for slot in tiles():
		var style := (slot.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
		slot.add_theme_stylebox_override("panel", style)
		tile_styles.append(style)

func tiles() -> Array[PanelContainer]:
	var result: Array[PanelContainer] = []
	if slots:
		for child in slots.get_children():
			if child is PanelContainer:
				result.append(child)
	return result

func _apply_layout() -> void:
	if not is_node_ready():
		return
	slots.add_theme_constant_override("separation", tile_spacing)
	for slot in tiles():
		slot.custom_minimum_size = Vector2(tile_size, tile_size)
	var line := 0.0
	if reserved_combo_lines > 0:
		var sample := make_label("Ag", combo_color)
		line = sample.get_minimum_size().y
		sample.free()
	custom_minimum_size.y = tile_size + get_theme_constant("separation") + line * reserved_combo_lines

# Connects the combo and turn events this HUD reacts to. Call once.
func bind_duel(source: Duel) -> void:
	duel = source
	duel.combo_resolved.connect(_on_combo_resolved)
	duel.state_changed.connect(_on_state_changed)

func _on_state_changed(state: Duel.State) -> void:
	# Labels from the last volley stay up through the enemy turn.
	if state in [Duel.State.COMBAT_START, Duel.State.TURN_START]:
		clear_combos()

func clear_combos() -> void:
	logged.clear()
	for label in combo_log.get_children():
		combo_log.remove_child(label)
		label.queue_free()

func display(source: Duel) -> void:
	var state := source.state
	var revealed := state in [Duel.State.SHOT_RESOLUTION, Duel.State.COMBO_RESOLUTION, Duel.State.ENEMY_TURN, Duel.State.TURN_END, Duel.State.VICTORY, Duel.State.DEFEAT]
	var recent := source.combos.recent
	# The shot still resolving keeps the highlight until the volley closes.
	var current := recent.size() - 1 if state == Duel.State.SHOT_RESOLUTION or source.resolving_shot else -1
	var slot_list := tiles()
	for index in slot_list.size():
		var slot := slot_list[index]
		slot.visible = index < source.shots_this_turn()
		if not revealed:
			show_tile(index, null, false, false, false, "Available shot")
		elif index < recent.size():
			var shot := recent[index]
			show_tile(index, shot, shot.golden, true, index == current, category_name(shot.category, shot.misfire))
		else:
			var queued := index - recent.size()
			if queued < source.pending_chambers.size():
				var chamber := source.ammo.chambers[source.pending_chambers[queued]]
				var shot := ShotRecord.new()
				shot.misfire = chamber.bullet == null
				if chamber.bullet:
					var round_def := Duel.wild_variant(chamber.bullet.definition) if chamber.bullet.wild_card else chamber.bullet.definition
					shot.bullet_id = round_def.id
					shot.category = round_def.category
				show_tile(index, shot, chamber.modifier == Chamber.Modifier.GOLDEN, false, false, "Upcoming: " + category_name(shot.category, shot.misfire))
			else:
				show_tile(index, null, false, false, false, "Not fired")

func show_tile(index: int, shot: ShotRecord, golden: bool, fired: bool, current: bool, tip: String) -> void:
	var slot := tiles()[index]
	var icon := slot.get_node("Icon") as TextureRect
	var dash := slot.get_node("Dash") as Label
	var empty := shot != null and shot.misfire
	icon.texture = Bullet.shot_art(shot) if shot and not empty else EMPTY_TEXTURE
	dash.visible = empty
	var alpha := 1.0 if fired or shot == null else upcoming_alpha
	icon.modulate.a = alpha
	dash.modulate.a = alpha
	slot.get_node("GoldenFrame").visible = golden
	if index < tile_styles.size():
		tile_styles[index].border_color = current_border if current else (placeholder_border if shot == null else tile_border)
	slot.tooltip_text = tip

static func category_name(category: BulletDefinition.Category, misfire: bool) -> String:
	return "Empty" if misfire else BulletDefinition.Category.keys()[category].capitalize()

func _on_combo_resolved(combo: ComboDefinition) -> void:
	# Duel sets best_match to the claimed candidate before applying it.
	var result := duel.best_match
	if result == null or result.combo != combo or result.shot == null:
		return
	var key := "%d:%d:%s" % [duel.turn, result.shot.shot_id, combo.id]
	if logged.has(key):
		return
	logged[key] = true
	var advanced := combo.pattern.size() >= 3
	var label := make_label("%s %s" % [combo.title, bonus_text(combo, result.shot)], advanced_combo_color if advanced else combo_color)
	label.tooltip_text = combo.description
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	combo_log.add_child(label)
	var indices: Array[int] = []
	for contributor in result.contributors:
		var index := duel.combos.recent.find(contributor)
		if index >= 0:
			indices.append(index)
	flash_tiles(indices, advanced_punch if advanced else basic_punch)

func make_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_color", color)
	return label

func flash_tiles(indices: Array[int], punch: float) -> void:
	last_flash = {"indices": indices.duplicate(), "scale": punch}
	var slot_list := tiles()
	for index in indices:
		if index >= slot_list.size():
			continue
		var slot := slot_list[index]
		var flash := slot.get_node("Flash") as CanvasItem
		if tile_tweens.has(index) and tile_tweens[index].is_valid():
			tile_tweens[index].kill()
		slot.pivot_offset = slot.size * 0.5
		slot.scale = Vector2.ONE
		flash.self_modulate = Color.WHITE
		flash.modulate.a = flash_strength
		var tween := slot.create_tween().set_ignore_time_scale(true)
		CombatMotion.append(tween, slot, &"volley_tile", func(p: Node2D) -> void:
			slot.scale = Vector2.ONE + (p.scale - Vector2.ONE) * ((punch - 1.0) / 0.35)
			flash.modulate.a = flash_strength * p.modulate.a, flash_seconds / CombatMotion.length(&"volley_tile"))
		tile_tweens[index] = tween

## Short mechanical bonus from the combo's own reward data, e.g. "+3 DMG".
## Critical-style rewards read the resolved shot's direct damage.
static func bonus_text(combo: ComboDefinition, shot: ShotRecord) -> String:
	var parts := PackedStringArray()
	match combo.reward:
		Reward.FINAL_DAMAGE:
			var percent := combo.amount if combo.amount > 0 else 100
			parts.append("+%d DMG" % Duel.COMBO_EFFECTS.fraction(shot.direct_damage if shot else 0, percent))
		Reward.DAMAGE:
			parts.append("+%d DMG" % combo.amount)
		Reward.BLOCK:
			parts.append("+%d BLK" % combo.amount)
		Reward.HEAL:
			parts.append("+%d HP" % combo.amount)
		Reward.TP:
			parts.append("+%d TP" % combo.amount)
		Reward.CLEANSE:
			parts.append("+%d HP CLEANSE" % combo.amount)
		Reward.FREE_TRICK:
			parts.append("FREE TRICK")
		Reward.REPEAT_STATUS:
			parts.append("+%d DMG STATUS" % combo.amount)
		Reward.PERCENTAGE_REPEAT:
			parts.append("%d%% REPEAT" % combo.amount)
		Reward.POISON:
			parts.append("+%d POISON" % combo.amount)
		Reward.COUNTER:
			parts.append("+%d COUNTER" % combo.amount)
		Reward.BURN:
			parts.append("+%d BURN" % combo.amount)
	if combo.bonus_block:
		parts.append("+%d BLK" % combo.bonus_block)
	if combo.bonus_tp:
		parts.append("+%d TP" % combo.bonus_tp)
	return " ".join(parts)

## Glows the tile of the round now resolving in its category colour, with a
## small punch. A combo flash on the same tile replaces it.
func highlight_tile(index: int, color: Color, seconds: float, punch: float) -> void:
	var slot_list := tiles()
	if index < 0 or index >= slot_list.size():
		return
	var slot := slot_list[index]
	var flash := slot.get_node("Flash") as CanvasItem
	if tile_tweens.has(index) and tile_tweens[index].is_valid():
		tile_tweens[index].kill()
	slot.pivot_offset = slot.size * 0.5
	flash.self_modulate = color.lightened(0.25)
	flash.modulate.a = flash_strength
	last_highlight = {"index": index, "color": color}
	var tween := slot.create_tween().set_ignore_time_scale(true)
	tween.tween_method(func(t: float) -> void:
		slot.scale = Vector2.ONE * lerpf(punch, 1.0, t)
		flash.modulate.a = flash_strength * (1.0 - t), 0.0, 1.0, seconds)
	tween.tween_callback(func() -> void: flash.self_modulate = Color.WHITE)
	tile_tweens[index] = tween
