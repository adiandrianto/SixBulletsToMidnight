extends PanelContainer

const Status := ObjectiveProgress.Status
const Metric := BountyObjectiveData.Metric
@export var complete_color := Color("8bd9ad")
@export var failed_color := Color("ff8476")

var state: ObjectiveProgress
@export var empty_color := Color("594937")

@onready var reward_label: Label = %Reward
@onready var status_label: Label = %Status

# RunManager binds the contract before the combat screen enters the tree.
func display(progress: ObjectiveProgress) -> void:
	await _ready()
	state = progress
	state.changed.connect(refresh)
	%Title.text = state.objective.title
	%Description.text = state.objective.description
	refresh()

func _ready() -> void:
	visible = state != null

func refresh() -> void:
	var objective := state.objective
	var detail := "%d / %d" % [state.progress, objective.target]
	var reward := "+$%d" % objective.bonus_money
	var segment: ColorRect = %Segment
	var accent: Color = %Category.get_theme_color("font_color")
	match state.status:
		Status.COMPLETE:
			detail = "COMPLETE"
			accent = complete_color
		Status.FAILED:
			detail = "FAILED"
			accent = failed_color
			reward = "$0"
		Status.ACTIVE:
			if objective.metric == Metric.HP_LOSS:
				detail = "ON TRACK"
			elif objective.metric == Metric.TURNS:
				detail = "LAST TURN" if state.progress == objective.target else "TURN " + detail
	reward_label.text = reward
	reward_label.add_theme_color_override("font_color", Color("ffcc61") if state.status == Status.ACTIVE else accent)
	status_label.text = detail
	status_label.add_theme_color_override("font_color", accent)

	var meter := segment.get_parent()
	var active := state.status == Status.ACTIVE and objective.target > 0
	var count := objective.target if active else 1
	while meter.get_child_count() < count:
		meter.add_child(segment.duplicate())
	var filled := state.progress
	if objective.metric == Metric.TURNS:
		filled = count - maxi(state.progress - 1, 0)
	for bar: ColorRect in meter.get_children():
		bar.visible = bar.get_index() < count
		bar.color = accent if not active or bar.get_index() < filled else empty_color
