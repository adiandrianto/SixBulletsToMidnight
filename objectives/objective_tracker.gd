extends MarginContainer

const Hud := preload("res://ui/combat/duel_hud.gd")
const Status := ObjectiveProgress.Status
const Metric := BountyObjectiveData.Metric
const COMPLETE := Color("8bd9ad")
const FAILED := Color("ff8476")

var state: ObjectiveProgress
var accent := Hud.GOLD

# RunManager binds the contract before the combat screen enters the tree.
func display(progress: ObjectiveProgress) -> void:
	state = progress
	state.changed.connect(refresh)
	$Content/Title.text = state.objective.title
	$Content/Description.text = state.objective.description
	refresh()

func _ready() -> void:
	$Content/Footer/Meter.draw.connect(draw_meter)

func refresh() -> void:
	var objective := state.objective
	var detail := "%d / %d" % [state.progress, objective.target]
	var reward := "+$%d" % objective.bonus_money
	accent = Hud.GOLD
	match state.status:
		Status.COMPLETE:
			detail = "COMPLETE"
			accent = COMPLETE
		Status.FAILED:
			detail = "FAILED"
			accent = FAILED
			reward = "$0"
		Status.ACTIVE:
			if objective.metric == Metric.HP_LOSS:
				detail = "ON TRACK"
			elif objective.metric == Metric.TURNS:
				detail = "LAST TURN" if state.progress == objective.target else "TURN " + detail
	$Content/Header/Reward.text = reward
	$Content/Header/Reward.add_theme_color_override("font_color", Color("ffcc61") if state.status == Status.ACTIVE else accent)
	$Content/Footer/Status.text = detail
	$Content/Footer/Status.add_theme_color_override("font_color", accent)
	$Content/Footer/Meter.queue_redraw()
	queue_redraw()

func _draw() -> void:
	Hud.plate(self, Rect2(Vector2.ZERO, size), Hud.INK, accent)

func draw_meter() -> void:
	var meter: Control = $Content/Footer/Meter
	var width := floori(meter.size.x)
	var y := floori(meter.size.y / 2) - 2
	var target := state.objective.target
	if state.status != Status.ACTIVE or target == 0:
		meter.draw_rect(Rect2(0, y + 2, width, 1), accent)
		return
	# For deadlines the lit segments represent playable turns, including this one.
	var filled := state.progress
	if state.objective.metric == Metric.TURNS:
		filled = target - maxi(state.progress - 1, 0)
	for i in target:
		var start := floori(float(width + 1) * i / target)
		var end := floori(float(width + 1) * (i + 1) / target)
		meter.draw_rect(Rect2(start, y, end - start - 1, 4), accent if i < filled else Color("594937"))
