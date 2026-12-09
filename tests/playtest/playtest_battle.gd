class_name PlaytestBattle
extends RefCounted
## Everything measured in one encounter, gathered from Duel signals only.

const S := Duel.State

var mode := "duel"
var profile: PlaytestProfile
var encounter := ""
var seed_value := 0
var index := 0
var won := false
var timeout := false
var stuck := false
var turns := 0
var hp_start := 0
var hp_end := 0
var max_hp := 0
var damage_dealt := 0
var damage_received := 0
var damage_from_attacks := 0
var damage_from_counter := 0
var damage_from_poison := 0
var damage_from_burn := 0
var player_blocked := 0
var enemy_blocked := 0
var healed := 0
var tp_regen := 0
var tp_volley := 0
var tp_spent := 0
var shots := 0
var misfires := 0
var jams := 0
var golden_shots := 0
var tricks_used := 0
var invalid_actions := 0
var terminal_events := 0
var death_cause := ""
var combos: Dictionary[StringName, int] = {}
var trick_counts: Dictionary[String, int] = {}
## bullet id -> [fired, golden, damage, block, healing, tp, burn+poison]
var bullets: Dictionary[int, PackedInt32Array] = {}
var invariant_failures := PackedStringArray()
var turn_log := PackedStringArray()
var duel_log := PackedStringArray()

var _duel: Duel
var _last_tp := 0
var _last_hp := 0
var _last_state := S.COMBAT_START

func attach(duel: Duel) -> void:
	_duel = duel
	hp_start = duel.hp
	max_hp = duel.max_hp
	_last_tp = duel.tp
	_last_hp = duel.hp
	_last_state = duel.state
	duel.state_changed.connect(_on_state)
	duel.changed.connect(_sample)
	duel.damage_resolved.connect(_on_damage)
	duel.status_damage_resolved.connect(_on_status_damage)
	duel.shot_resolved.connect(_on_shot)
	duel.combo_resolved.connect(_on_combo)
	duel.trick_completed.connect(_on_trick)

func detach() -> void:
	if not is_instance_valid(_duel):
		return
	for pair: Array in [[_duel.state_changed, _on_state], [_duel.changed, _sample], [_duel.damage_resolved, _on_damage],
			[_duel.status_damage_resolved, _on_status_damage],
			[_duel.shot_resolved, _on_shot], [_duel.combo_resolved, _on_combo], [_duel.trick_completed, _on_trick]]:
		var sig: Signal = pair[0]
		if sig.is_connected(pair[1]):
			sig.disconnect(pair[1])

func finish(duel: Duel) -> void:
	_sample()
	won = duel.state == S.VICTORY
	turns = duel.turn
	hp_end = duel.hp
	duel_log = PackedStringArray(duel.logs)
	if not won and death_cause.is_empty():
		death_cause = "timeout" if timeout else ("stuck" if stuck else "unknown")
	detach()

func combo_total() -> int:
	var total := 0
	for id in combos:
		total += combos[id]
	return total

# --- Signal handlers ----------------------------------------------------------

func _sample() -> void:
	var tp_delta := _duel.tp - _last_tp
	if tp_delta > 0:
		if _last_state == S.TURN_START:
			tp_regen += tp_delta
		else:
			tp_volley += tp_delta
	elif tp_delta < 0:
		tp_spent -= tp_delta
	_last_tp = _duel.tp
	var hp_delta := _duel.hp - _last_hp
	if hp_delta > 0:
		healed += hp_delta
	_last_hp = _duel.hp

func _on_state(state: Duel.State) -> void:
	_sample()
	if state in [S.VICTORY, S.DEFEAT]:
		terminal_events += 1
	_last_state = state

func _on_damage(player_target: bool, absorbed: int, loss: int) -> void:
	if not player_target:
		damage_dealt += loss
		enemy_blocked += absorbed
		return
	damage_received += loss
	player_blocked += absorbed
	_last_hp = _duel.hp
	var source := "attack"
	match _duel.state:
		S.TURN_START:
			# The status signal supplies the exact damage source.
			return
		S.SHOT_RESOLUTION, S.COMBO_RESOLUTION:
			source = "counter"
			damage_from_counter += loss
		_:
			damage_from_attacks += loss
	_record_death(source, loss)

func _on_status_damage(player_target: bool, status: StringName, loss: int) -> void:
	if not player_target:
		return
	match status:
		&"poison": damage_from_poison += loss
		&"burn": damage_from_burn += loss
	_record_death(str(status), loss)

func _record_death(source: String, loss: int) -> void:
	if _duel.hp == 0 and loss > 0 and death_cause.is_empty():
		var foe := _duel.enemy.title if _duel.enemy else "?"
		death_cause = "%s: %s" % [source, foe]

func _on_shot(shot: ShotRecord, _candidate: ComboDefinition) -> void:
	shots += 1
	if shot.misfire:
		misfires += 1
		jams += int(shot.jammed)
		return
	if shot.golden:
		golden_shots += 1
	var stats: PackedInt32Array = bullets.get(shot.bullet_id, PackedInt32Array([0, 0, 0, 0, 0, 0, 0]))
	stats[0] += 1
	stats[1] += int(shot.golden)
	stats[2] += shot.values.get("damage", 0)
	stats[3] += shot.values.get("block", 0)
	stats[4] += shot.values.get("healing", 0)
	stats[5] += shot.values.get("tp", 0)
	stats[6] += shot.statuses.get("burn", 0) + shot.statuses.get("poison", 0)
	bullets[shot.bullet_id] = stats

func _on_combo(combo: ComboDefinition) -> void:
	combos[combo.id] = combos.get(combo.id, 0) + 1

func _on_trick() -> void:
	tricks_used += 1
	var title := _duel.active_skill.title if _duel.active_skill else "?"
	trick_counts[title] = trick_counts.get(title, 0) + 1
