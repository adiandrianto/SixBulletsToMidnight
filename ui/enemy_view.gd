class_name EnemyView
extends PanelContainer

## Reusable per-enemy combat panel: portrait, HP, block, statuses and intent.
## Clicking the portrait or the panel requests this enemy as the target.
signal target_requested(index: int)

const SELECTED_BORDER := Color("ffd36b")
const IDLE_BORDER := Color("7a5a32")

@onready var title: Label = %Title
@onready var bar: TextureProgressBar = %Bar
@onready var hp_label: Label = %HP
@onready var block_label: Label = %Block
const StatusEffectsLabel := preload("uid://b0uon62v3ppxm")  # res://ui/status_effects_label.gd
@onready var effects: StatusEffectsLabel = %Effects
@onready var marker: Label = %Marker
@onready var intent: EnemyIntentRow = %Intent

var duel: Duel
var index := -1
var shown_hp := -1
var frame: StyleBoxFlat
var pulse_tween: Tween
var trail: HealthTrail
var idle_background: Color
## Big red X shown over the panel once this enemy is defeated.
var defeated_mark: DefeatedMark
const DEFEATED_BACKGROUND := Color(0.06, 0.04, 0.05, 0.96)
const DEFEATED_CONTENT := Color(0.32, 0.28, 0.28)

func _ready() -> void:
	#frame = (get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	#add_theme_stylebox_override("panel", frame)
	#idle_background = frame.bg_color
	defeated_mark = DefeatedMark.new()
	add_child(defeated_mark)
	defeated_mark.hide()
	trail = HealthTrail.attach(bar)

func bind(value: Duel, enemy_index: int) -> void:
	duel = value
	index = enemy_index
	intent.enemy_index = enemy_index
	intent.bind_duel(duel)
	duel.changed.connect(refresh)
	shown_hp = -1
	refresh()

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
	effects.display(foe.status, trail.poison, not foe.alive)
	marker.text = "▼ TARGET" if selected else ("CHOOSE" if duel.awaiting_target and foe.alive else "")
	#frame.border_color = SELECTED_BORDER if selected else IDLE_BORDER
	#var width := 2 if selected else 1
	#frame.border_width_left = width
	#frame.border_width_top = width
	#frame.border_width_right = width
	#frame.border_width_bottom = width
	## Defeated: dark panel, dimmed contents, big red X on top.
	#frame.bg_color = idle_background if foe.alive else DEFEATED_BACKGROUND
	%Rows.modulate = Color.WHITE if foe.alive else DEFEATED_CONTENT
	defeated_mark.visible = not foe.alive
	tooltip_text = "%s · %d/%d HP%s" % [foe.definition.title, foe.hp, foe.definition.max_hp, "" if foe.alive else " · Defeated"]
	shown_hp = foe.hp
