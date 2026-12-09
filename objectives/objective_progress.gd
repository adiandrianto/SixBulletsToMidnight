class_name ObjectiveProgress
extends RefCounted

signal changed
enum Status { ACTIVE, COMPLETE, FAILED }
var objective: BountyObjectiveData
var progress := 0
var status := Status.ACTIVE
var seen_combos: Dictionary[StringName, bool] = {}

func track(definition: BountyObjectiveData, duel: Duel) -> void:
	objective = definition
	duel.state_changed.connect(on_phase.bind(duel))
	match objective.metric:
		BountyObjectiveData.Metric.COMBOS, BountyObjectiveData.Metric.DISTINCT_COMBOS:
			duel.combo_resolved.connect(on_combo_resolved)
		BountyObjectiveData.Metric.BLOCK, BountyObjectiveData.Metric.HP_LOSS:
			duel.damage_resolved.connect(on_damage)
		BountyObjectiveData.Metric.GOLDEN:
			duel.shot_resolved.connect(on_shot)
		BountyObjectiveData.Metric.TRICKS:
			duel.trick_completed.connect(advance.bind(1))

func on_phase(phase: Duel.State, duel: Duel) -> void:
	if phase == Duel.State.COMBAT_START:
		progress = 0
		status = Status.ACTIVE
		seen_combos.clear()
	elif phase == Duel.State.TURN_START and objective.metric == BountyObjectiveData.Metric.TURNS:
		progress = duel.turn
		if progress > objective.target:
			status = Status.FAILED
	elif phase == Duel.State.VICTORY or phase == Duel.State.DEFEAT:
		finish(phase == Duel.State.VICTORY)
	changed.emit()

func finish(won: bool) -> void:
	if not won:
		status = Status.FAILED
	elif status == Status.ACTIVE:
		if objective.metric in [BountyObjectiveData.Metric.TURNS, BountyObjectiveData.Metric.HP_LOSS]:
			status = Status.COMPLETE
		else:
			status = Status.FAILED
	changed.emit()

func advance(amount: int) -> void:
	if status != Status.ACTIVE or amount <= 0:
		return
	progress += amount
	if objective.target == 0:
		status = Status.FAILED
	elif progress >= objective.target:
		progress = objective.target
		status = Status.COMPLETE
	changed.emit()

func on_combo_resolved(combo: ComboDefinition) -> void:
	if objective.metric == BountyObjectiveData.Metric.DISTINCT_COMBOS:
		# Only the first activation of each combo type counts toward the target.
		if not seen_combos.has(combo.id):
			seen_combos[combo.id] = true
			advance(1)
		return
	on_combo(combo.title)

func on_combo(title: String) -> void:
	if objective.metric == BountyObjectiveData.Metric.COMBOS:
		advance(1)

func on_damage(player: bool, absorbed: int, loss: int) -> void:
	if player:
		advance(absorbed if objective.metric == BountyObjectiveData.Metric.BLOCK else loss)

func on_shot(shot: ShotRecord, _candidate: ComboDefinition) -> void:
	if shot.golden and not shot.misfire:
		advance(1)
