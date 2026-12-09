class_name TutorialScreen
extends Control

signal exit_requested

const COMBAT_SCENE := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn
const ATTACK := preload("uid://cp2yt4niei8so")  # res://data/bullets/attack.tres
const GUARD := preload("uid://dgpjgsuru7s6h")  # res://data/bullets/guard.tres
const RECOVERY := preload("uid://dmkn6jutc5r02")  # res://data/bullets/recovery.tres
const FOCUS := preload("uid://c2yhi5ia40w3f")  # res://data/bullets/focus.tres
const QUICK_LOAD := preload("uid://c8f0xa0an3xxw")  # res://data/tricks/quick_load.tres
const SWITCHEROO := preload("uid://dca6hn2e6ba88")  # res://data/tricks/switcheroo.tres

enum Step { INTRO, GOLDEN_CHAMBER, ENEMY_INTENT, FIRST_READY, FIRST_FIRING, FIRST_PAUSE, BETWEEN, TP_EXPLAIN, SWITCH_TRICK, SWITCH_FIRST, SWITCH_SECOND, SWITCH_RESULT, LOAD_TRICK, LOAD_RESERVE, LOAD_CHAMBER, SECOND_READY, SECOND_FIRING, SECOND_PAUSE, SECOND_FINISHING, FREE_PLAY, DONE }

@onready var prompt_text: Label = %PromptText
@onready var prompt: PanelContainer = %Prompt
@onready var pattern_icons: ComboIconRow = %PatternIcons
@onready var continue_button: Button = %Continue
@onready var replay_button: Button = %Replay
@onready var exit_button: Button = %Exit
@onready var focus: TutorialFocus = %Focus

var combat: CombatScreen
var campaign: CampaignManager
var step := Step.INTRO
var volley := 0

func _ready() -> void:
	continue_button.pressed.connect(_on_continue)
	replay_button.pressed.connect(restart_practice)
	exit_button.pressed.connect(exit_requested.emit)
	restart_practice()

func restart_practice() -> void:
	if combat:
		remove_child(combat)
		combat.queue_free()
	step = Step.INTRO
	volley = 0
	var dummy := EnemyDefinition.new()
	dummy.title = "Practice Target"
	dummy.max_hp = 30
	dummy.actions = [EnemyActionSlot.new([preload("res://data/enemy_actions/attack_0.tres")])]
	var pouch: Array[BulletDefinition] = [
		ATTACK, GUARD, RECOVERY, RECOVERY, FOCUS, GUARD,
		ATTACK, GUARD, RECOVERY, ATTACK, GUARD, ATTACK,
	]
	combat = COMBAT_SCENE.instantiate() as CombatScreen
	combat.campaign = campaign
	combat.practice_mode = true
	combat.turn_banner_seconds = 0.15
	combat.enemy_reload_delay = 0.05
	var practice_duel := combat.get_node("Duel") as Duel
	practice_duel.tricks = [SWITCHEROO, QUICK_LOAD]
	practice_duel.starting_trinkets.clear()
	combat.configure_encounter(dummy, 40, 40, pouch, 1)
	add_child(combat)
	move_child(combat, 0)
	combat.practice_gate = _apply_gate
	_stage_ammunition()
	combat.duel.practice_next_chamber = 0
	combat.duel.shot_selected.connect(_on_spin)
	combat.duel.shot_resolved.connect(_on_shot)
	combat.duel.combo_resolved.connect(_on_combo)
	combat.duel.trick_completed.connect(_on_trick_completed)
	combat.duel.state_changed.connect(_on_phase)
	combat.duel.changed.connect(_on_changed)
	_show("The normal spin chooses 1 of 6 starting chambers, then fires 3 clockwise. These practice spins land on chamber #1 so you can follow each shot.", true)

func _stage_ammunition() -> void:
	# One instance per pouch round. The draw pile's tail is drawn first on turn 2.
	var cylinder: Array[BulletDefinition] = [ATTACK, GUARD, RECOVERY, RECOVERY, FOCUS, GUARD]
	var reserve: Array[BulletDefinition] = [ATTACK, GUARD, RECOVERY]
	var draw_order: Array[BulletDefinition] = [ATTACK, GUARD, ATTACK]
	var ammo := combat.duel.ammo
	for i in cylinder.size():
		ammo.chambers[i].bullet = RoundInstance.new(cylinder[i])
		ammo.chambers[i].jammed = false
	for i in reserve.size():
		ammo.hand[i] = RoundInstance.new(reserve[i])
	ammo.draw_pile.clear()
	for definition in draw_order:
		ammo.draw_pile.append(RoundInstance.new(definition))
	ammo.discard.clear()
	combat.refresh()

func _show(message: String, can_continue: bool = false) -> void:
	prompt_text.text = message
	# Keep the intent row clear while explaining it.
	prompt.anchor_top = 1.0 if step == Step.ENEMY_INTENT else 0.0
	prompt.anchor_bottom = prompt.anchor_top
	prompt.offset_top = -92.0 if step == Step.ENEMY_INTENT else 5.0
	prompt.offset_bottom = -6.0 if step == Step.ENEMY_INTENT else 5.0
	_refresh_pattern_icons()
	continue_button.visible = can_continue
	replay_button.visible = step == Step.DONE
	exit_button.visible = step == Step.DONE
	if combat:
		combat.refresh()
		_apply_gate()
		focus.point_to(_focus_target())

func _refresh_pattern_icons() -> void:
	var attack := BulletDefinition.Category.ATTACK
	var guard := BulletDefinition.Category.GUARD
	var recovery := BulletDefinition.Category.RECOVERY
	var pattern: Array = []
	match step:
		Step.FIRST_PAUSE, Step.SECOND_PAUSE:
			var count := combat.duel.combos.recent.size()
			if volley == 1:
				pattern = [attack] if count == 1 else [attack, guard]
			else:
				pattern = [attack] if count == 1 else [attack, attack]
		Step.BETWEEN:
			pattern = [attack, guard, recovery]
		Step.SWITCH_RESULT:
			pattern = [attack, attack]
		Step.SECOND_READY, Step.SECOND_FINISHING, Step.DONE:
			pattern = [attack, attack, attack]
	pattern_icons.set_pattern(pattern)

func _focus_target() -> Control:
	match step:
		Step.INTRO:
			return combat.wheel
		Step.GOLDEN_CHAMBER:
			return combat.chambers[0]
		Step.ENEMY_INTENT:
			return combat.intent
		Step.FIRST_READY, Step.SECOND_READY, Step.FREE_PLAY:
			return combat.fire
		Step.FIRST_FIRING, Step.BETWEEN, Step.SECOND_FIRING, Step.SECOND_FINISHING:
			return combat.volley_hud
		Step.FIRST_PAUSE, Step.SECOND_PAUSE:
			var shot_index := combat.duel.combos.recent.size() - 1
			var tiles := combat.volley_hud.tiles()
			return tiles[shot_index] if shot_index >= 0 and shot_index < tiles.size() else combat.volley_hud
		Step.TP_EXPLAIN, Step.SWITCH_RESULT:
			return combat.tp_bars
		Step.SWITCH_TRICK:
			return combat.tricks[0]
		Step.SWITCH_FIRST:
			return combat.chambers[1]
		Step.SWITCH_SECOND, Step.LOAD_CHAMBER:
			return combat.chambers[2]
		Step.LOAD_TRICK:
			return combat.tricks[1]
		Step.LOAD_RESERVE:
			return combat.hand[0]
		Step.DONE:
			return combat.combo_list_button
	return null

func _on_continue() -> void:
	match step:
		Step.INTRO:
			step = Step.GOLDEN_CHAMBER
			_show("See the gold ring on chamber #1? This Golden Chamber doubles damage, Block, and healing on the practice revolver. Its Attack round will deal %d damage instead of %d." % [roundi(ATTACK.amount * combat.duel.golden_multiplier), ATTACK.amount], true)
		Step.GOLDEN_CHAMBER:
			step = Step.ENEMY_INTENT
			_show("Enemy intent shows what the foe plans to do. The icon names the action and its number shows its strength; hover it for details. This Practice Target plans 0 damage. Check intent before you fire. Some defenses, such as Block and Counter, are already active during preparation.", true)
		Step.ENEMY_INTENT:
			step = Step.FIRST_READY
			_show("Chamber #1 is the practice start. Press SPIN & FIRE and watch chambers #1, #2, and #3 fire in order.")
		Step.TP_EXPLAIN:
			step = Step.SWITCH_TRICK
			_show("Switcheroo costs 1 TP and swaps the contents of two adjacent chambers. Click Switcheroo to put two Attacks together.")
		Step.SWITCH_RESULT:
			step = Step.LOAD_TRICK
			_show("Now use Quick Load. It also costs 1 TP and exchanges a reserve round with a chamber round.")
		Step.FIRST_PAUSE, Step.SECOND_PAUSE:
			step = Step.FIRST_FIRING if volley == 1 else Step.SECOND_FIRING
			_show("Watch the next clockwise chamber fire.")
			if combat.spin_tween and combat.spin_tween.is_valid():
				combat.spin_tween.play()

func _on_spin(_index: int) -> void:
	volley += 1
	if step == Step.FREE_PLAY:
		focus.point_to(combat.volley_hud)
		return
	step = Step.FIRST_FIRING if volley == 1 else Step.SECOND_FIRING
	_show("The fixed practice start is chamber #1. Follow the shots around the cylinder.")

func _on_shot(_shot: ShotRecord, _candidate: ComboDefinition) -> void:
	var count := combat.duel.combos.recent.size()
	if volley == 1:
		if count < 3:
			step = Step.FIRST_PAUSE
			var messages := [
				"Shot 1: Attack. The volley tracker shows its icon. Press Continue for the next clockwise chamber.",
				"Shot 2: Guard. These two icons do not match a combo. Press Continue for chamber #3.",
			]
			_pause(messages[count - 1])
		else:
			step = Step.BETWEEN
			_show("Shot 3: Recovery. This three shot sequence has no matching combo. Watch the cylinder reload for the next turn.")
	elif volley == 2:
		if count < 3:
			step = Step.SECOND_PAUSE
			_pause("Shot 1: Attack. Press Continue to fire the next Attack." if count == 1 else "Two consecutive Attacks activate Double Tap. Press Continue for the third shot.")
		else:
			step = Step.SECOND_FINISHING
			_show("Three Attacks in order activate Critical Shot. The final bullet gains its combo damage.")

func _pause(message: String) -> void:
	if combat.spin_tween and combat.spin_tween.is_valid():
		combat.spin_tween.pause()
	_show(message, true)

func _on_combo(combo: ComboDefinition) -> void:
	# The combat screen has its own short combo pause; the tutorial's Continue owns it.
	if step == Step.SECOND_PAUSE:
		combat.volley_hold_id += 1
		if combo.id == &"AA":
			_show("Double Tap! Two Attacks in a row added 3 damage. Both volley tiles flash together.", true)

func _on_trick_completed() -> void:
	if step == Step.SWITCH_SECOND:
		step = Step.SWITCH_RESULT
		_show("Switcheroo spent 1 TP: 4 → 3. Two Attacks are now together, and normal-spin combo odds rose from 0% to 33.3%. Press Continue.", true)
	elif step == Step.LOAD_CHAMBER:
		step = Step.SECOND_READY
		combat.duel.practice_next_chamber = 0
		_show("Quick Load spent 1 TP: 3 → 2. Chambers #1–#3 hold Attacks; normal-spin combo odds rose to 50%. This practice spin starts at #1. Press SPIN & FIRE.")

func _on_phase(state: Duel.State) -> void:
	if state == Duel.State.PLAYER_PREPARATION:
		if step == Step.BETWEEN and combat.duel.turn == 2:
			step = Step.TP_EXPLAIN
			_show("TP powers Tricks. You started with 3/5 TP; the new turn restored 1, so you now have 4/5. TP cannot exceed the revolver's limit. Press Continue.", true)
		elif step == Step.SECOND_FINISHING and combat.duel.turn == 3:
			step = Step.FREE_PLAY
			_show("Now finish the Practice Target! Spin normally, use your reserve rounds and Tricks if useful, and watch for more combos. Defeat it to complete the tutorial.")
		elif step == Step.FREE_PLAY:
			focus.point_to(combat.fire)
		elif step in [Step.SWITCH_FIRST, Step.SWITCH_SECOND] and combat.duel.active_skill == null:
			step = Step.SWITCH_TRICK
			_show("Click Switcheroo to swap chambers #2 and #3.")
		elif step in [Step.LOAD_RESERVE, Step.LOAD_CHAMBER] and combat.duel.active_skill == null:
			step = Step.LOAD_TRICK
			_show("Click Quick Load to exchange the reserve Attack with chamber #3.")
	elif state == Duel.State.SELECT_SKILL_TARGET:
		if step == Step.SWITCH_TRICK:
			step = Step.SWITCH_FIRST
			_show("Select chamber #2, which holds Guard. Switcheroo will exchange it with a neighboring chamber. Right-click to cancel an active Trick.")
		elif step == Step.LOAD_TRICK:
			step = Step.LOAD_RESERVE
			_show("Select the Attack round in reserve slot #1. Right-click to cancel an active Trick.")
	elif state == Duel.State.VICTORY and step != Step.DONE:
		step = Step.DONE
		_show("Practice complete! You defeated the target with the revolver. Open Combos to inspect your discoveries, then replay or return to the Hideout.")

func _on_changed() -> void:
	if step == Step.SWITCH_FIRST and combat.duel.first_target == 1:
		step = Step.SWITCH_SECOND
		_show("Now select chamber #3, which holds Attack. It will trade places with Guard in chamber #2.")
	elif step == Step.LOAD_RESERVE and combat.duel.first_target == 0:
		step = Step.LOAD_CHAMBER
		_show("Now click chamber #3 to replace Guard with Attack. The Guard goes into the reserve.")
	else:
		_apply_gate()

func _apply_gate() -> void:
	if not combat or not combat.is_node_ready():
		return
	if step == Step.FREE_PLAY:
		return
	for button in combat.toolbar:
		button.disabled = true
	combat.combo_list_button.disabled = combat.combo_list_button.disabled or step != Step.DONE
	combat.fire.disabled = combat.fire.disabled or step not in [Step.FIRST_READY, Step.SECOND_READY]
	for i in combat.chambers.size():
		var allowed := (step == Step.SWITCH_FIRST and i == 1) or (step in [Step.SWITCH_SECOND, Step.LOAD_CHAMBER] and i == 2)
		combat.chambers[i].disabled = combat.chambers[i].disabled or not allowed
	for i in combat.hand.size():
		combat.hand[i].disabled = combat.hand[i].disabled or step != Step.LOAD_RESERVE or i != 0
	for trick in combat.tricks:
		trick.disabled = trick.disabled or not ((step == Step.SWITCH_TRICK and trick.def == SWITCHEROO) or (step == Step.LOAD_TRICK and trick.def == QUICK_LOAD))
