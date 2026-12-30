class_name EnemyView
extends PanelContainer

## Reusable per-enemy combat panel: portrait, HP, block, statuses and intent.
## Clicking the portrait or the panel requests this enemy as the target.
signal target_requested(index: int)


@onready var title: Label = %Title
@onready var bar: ProgressBar = %Bar
@onready var hp_label: Label = %HP
@onready var block_label: Label = %Block
const StatusEffectsLabel := preload("uid://b0uon62v3ppxm")  # res://ui/status_effects_label.gd
@onready var effects: StatusEffectsLabel = %Effects
@onready var marker: Label = %Marker
@onready var intent: EnemyIntentRow = %Intent

var duel: Duel
var index := -1
var shown_hp := -1
var pulse_tween: Tween
var trail: HealthTrail
## Big red X shown over the panel once this enemy is defeated.
var defeated_mark: DefeatedMark
const DEFEATED_CONTENT := Color(0.32, 0.28, 0.28)

func _ready() -> void:
	defeated_mark = $DefeatedMark
	trail = bar.get_node("Trail")

func unbind() -> void:
	if duel:
		duel.changed.disconnect(refresh)
		intent.bind_duel(null)
		duel = null
		index = -1

func bind(value: Duel, enemy_index: int) -> void:
	duel = value
	index = enemy_index
	intent.enemy_index = enemy_index
	intent.bind_duel(duel)
	duel.changed.connect(refresh)
	shown_hp = -1
	refresh()
	trail.snap()

func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
		request_target()
		accept_event()

func request_target() -> void:
	target_requested.emit(index)

func refresh() -> void:
	if duel == null or not duel.has_enemy(index):
		return
	var foe := duel.enemies[index]
	var selected := index == duel.target_index and foe.alive
	title.text = foe.definition.title
	bar.max_value = foe.definition.max_hp
	bar.value = foe.hp
	trail.show_status_damage(foe.status)
	hp_label.text = "%d/%d" % [foe.hp, foe.definition.max_hp]
	block_label.text = "%d" % foe.block if foe.block else ""
	effects.display_enemy(foe, trail.poison)
	marker.text = "▼ TARGET" if selected else ("CHOOSE" if duel.awaiting_target and foe.alive else "")
	%Rows.modulate = Color.WHITE if foe.alive else DEFEATED_CONTENT
	defeated_mark.visible = not foe.alive
	tooltip_text = "%s · %d/%d HP%s" % [foe.definition.title, foe.hp, foe.definition.max_hp, "" if foe.alive else " · Defeated"]
	shown_hp = foe.hp
