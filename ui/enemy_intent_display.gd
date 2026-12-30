class_name EnemyIntentDisplay
extends PanelContainer

@export var block_style: StyleBoxFlat
@onready var default_style := get_theme_stylebox("panel")
@export var style: EnemyIntentStyle = EnemyIntentStyle.new()
@export_range(0.0, 1.0) var feedback_seconds := CombatMotion.length(&"intent_pulse")
@onready var icon: TextureRect = $Content/Value/Icon
@onready var value: Label = $Content/Value/Amount
@onready var action: Label = $Content/Value/Action
@onready var note: Label = $Content/Note
@onready var focus_tooltip: PopupPanel = $FocusTooltip
@onready var focus_details: Label = $FocusTooltip/Details
var data: EnemyIntentData
var feedback: Tween
var signature := ""

func _ready() -> void:
	focus_entered.connect(show_focus_tooltip)
	focus_exited.connect(focus_tooltip.hide)

func display(item: EnemyIntentData) -> void:
	data = item
	if block_style:
		var panel := block_style if item.category == EnemyIntentData.Category.BLOCK else default_style
		add_theme_stylebox_override("panel", panel)
		$TipAnchor/Tip.color = panel.border_color
	icon.texture = style.icons.get(item.category, style.fallback_icon)

	value.text = item.value_text()
	action.text = item.title().to_upper()
	note.text = item.note
	note.visible = not item.note.is_empty()
	tooltip_text = "%s %s - %s\n%s" % [item.title(), value.text, item.timing_text(), item.details]
	focus_details.text = tooltip_text
	var next := "%d:%d:%d:%d" % [item.category, item.amount, item.hits, item.timing]
	if signature != next:
		signature = next
		queue_redraw()
		pulse(false)

func pulse(executed: bool) -> void:
	if feedback:
		feedback.kill()
	var alpha := 1.0 if data.timing in [EnemyIntentData.Timing.PENDING, EnemyIntentData.Timing.ACTIVE] else 0.65
	modulate = Color(1.4, 1.25, 1.0, 1.0) if executed else Color(1.15, 1.15, 1.15, 0.75)
	feedback = create_tween().set_ignore_time_scale(true)
	var initial := modulate
	CombatMotion.append(feedback, self, &"intent_pulse", func(p: Node2D) -> void:
		modulate = Color(1, 1, 1, alpha).lerp(initial, p.modulate.a), feedback_seconds / CombatMotion.length(&"intent_pulse"))

func show_focus_tooltip() -> void:
	if not tooltip_text.is_empty():
		var viewport_rect := get_viewport_rect()
		var tooltip_position := global_position + Vector2(0.0, size.y)
		tooltip_position.x = clampf(tooltip_position.x, viewport_rect.position.x, viewport_rect.end.x - 220.0)
		focus_tooltip.popup(Rect2i(Vector2i(tooltip_position), Vector2i(220, 0)))

func _exit_tree() -> void:
	if feedback:
		feedback.kill()
