class_name CampaignTutorial
extends CanvasLayer
## Chapter 1 tutorial, taught inside the real Campaign: Drifter, then Rustler,
## then the lieutenant Quickdraw, with short notes on the reward screen and in
## town. Snakebite teaches a separate status lesson in Chapter 2.
##
## Lessons (tutorial_lesson.gd) run in order per fight. Only lessons with
## Continue lock the fight's controls, and only during preparation; the rest
## are notes that close on their own. Two spins are staged, using rounds the
## player actually packed: Fight 1 opens on three Standard Rounds (Critical Shot)
## and Fight 2 opens on Wild + Guard + Guard (Iron Fortress).

signal skip_requested

## Profile milestone set when the tutorial is finished or skipped.
const SKIPPED := "tutorial_skipped"
const COMPLETE := "tutorial_complete"
const STATUS_COMPLETE := "tutorial_status_complete"
const STATUS_FIGHT := &"snakebite"
const HELP_NOTE := &"doctor_help"
## Prefix of the per-lesson milestones, so a retried chapter skips seen lessons.
const SEEN := "tutorial/"
## Contract IDs of the three tutorial fights, in order.
const FIGHTS: Array[StringName] = [&"drifter", &"rustler", &"quickdraw"]

const Category := BulletDefinition.Category
const Intent := EnemyIntentData.Category

@onready var prompt: PanelContainer = %Prompt
@onready var prompt_text: Label = %PromptText
@onready var continue_button: Button = %Continue
@onready var skip_button: Button = %Skip
@onready var focus: TutorialFocus = %Focus

var profile: HunterProfile
var combat: CombatScreen
var lessons: Array[TutorialLesson] = []
var hints: Array[TutorialLesson] = []
var active_hint: TutorialLesson
var current: TutorialLesson
## Set when a lesson shows: notes close once the duel moves past that turn.
var current_turn := 0
var combos_seen := {}
var burn_ticked := false
## Set when the player opens the combo list during a lesson's fight.
var combo_list_opened := false
var _evaluating := false
var _skip_armed := false
var _poll := 0.0


func _process(_delta: float) -> void:
	# Some moments (a reload animation ending) emit no duel signal; re-check
	# a few times a second while lessons are waiting.
	if not is_instance_valid(combat) or (current and current.needs_continue):
		return
	if current or active_hint or not hints.is_empty() or not lessons.is_empty():
		_poll += _delta
		if _poll >= 0.2:
			_poll = 0.0
			_queue_evaluate()


func _ready() -> void:
	layer = 50  # Above the screens, below the PostFX grade (layer 100).
	continue_button.pressed.connect(_on_continue)
	skip_button.pressed.connect(_on_skip)
	%Dismiss.pressed.connect(_dismiss_hint)
	_hide_prompt()


## True when the profile has finished or skipped the tutorial.
static func is_complete(career: HunterProfile) -> bool:
	return career != null and COMPLETE in career.completed_onboarding_milestones


static func mark_complete(career: HunterProfile) -> void:
	if career and COMPLETE not in career.completed_onboarding_milestones:
		career.completed_onboarding_milestones.append(COMPLETE)


## Tutorial bandolier: only Common rounds Chapter 1 allows, plus one Wild Round.
## Everything else stays owned but waits in town; the Loadout can pack it.
static func pack_starting_bandolier(run: RunData) -> void:
	var seen := {}
	for bullet in run.pouch:
		if seen.has(bullet.id):
			continue
		seen[bullet.id] = true
		var packed := 0
		if bullet.category == Category.WILD:
			packed = 1
		elif bullet.rarity == BulletDefinition.Rarity.COMMON and run.chapter.allows_ammunition(bullet):
			packed = run.copies_of(bullet)
		run.set_packed_quantity(bullet, packed)


# --- Fights -----------------------------------------------------------------------

## Scripted lessons are opt-in per fight. Context hints can appear throughout a campaign.
func attach_combat(screen: CombatScreen, contract_id: StringName, guided := true) -> void:
	detach()
	if profile and SKIPPED in profile.completed_onboarding_milestones:
		return
	combat = screen
	combos_seen.clear()
	burn_ticked = false
	combo_list_opened = false
	combat.combo_list_button.pressed.connect(_on_combo_list)
	if guided:
		lessons.assign(_lessons_for(contract_id).filter(func(lesson: TutorialLesson) -> bool: return not _seen(lesson.id)))
	hints.assign(_combat_hints().filter(func(hint: TutorialLesson) -> bool: return not _seen(hint.id)))
	var duel := combat.duel
	duel.changed.connect(_queue_evaluate)
	duel.state_changed.connect(_on_state)
	duel.combo_resolved.connect(func(combo: ComboDefinition) -> void:
		combos_seen[combo.title] = true
		_queue_evaluate())
	duel.status_damage_resolved.connect(func(on_player: bool, status: StringName, _loss: int) -> void:
		if on_player and status == &"burn":
			burn_ticked = true
		_queue_evaluate())
	combat.practice_gate = _apply_gate
	combat.tree_exiting.connect(detach, CONNECT_ONE_SHOT)
	_queue_evaluate()


func detach() -> void:
	if is_instance_valid(combat):
		var duel := combat.duel
		for connection in duel.changed.get_connections() + duel.state_changed.get_connections() \
				+ duel.combo_resolved.get_connections() + duel.status_damage_resolved.get_connections():
			if connection.callable.get_object() == self:
				connection.signal.disconnect(connection.callable)
		if combat.practice_gate == Callable(self, &"_apply_gate"):
			combat.practice_gate = Callable()
		if combat.tree_exiting.is_connected(detach):
			combat.tree_exiting.disconnect(detach)
		if combat.combo_list_button.pressed.is_connected(_on_combo_list):
			combat.combo_list_button.pressed.disconnect(_on_combo_list)
	combat = null
	lessons.clear()
	hints.clear()
	active_hint = null
	current = null
	_hide_prompt()


func _lessons_for(contract_id: StringName) -> Array[TutorialLesson]:
	match contract_id:
		&"drifter": return _drifter_lessons()
		&"rustler": return _rustler_lessons()
		&"quickdraw": return _quickdraw_lessons()
		STATUS_FIGHT: return _status_lessons()
	return []


## Fight 1: intent, the three-shot spin, a first combo, Guard, TP and Quick Load.
func _drifter_lessons() -> Array[TutorialLesson]:
	var standard := func(bullet: BulletDefinition) -> bool: return bullet.category == Category.ATTACK and bullet.rarity == BulletDefinition.Rarity.COMMON
	return [
		TutorialLesson.make(&"intent", "Every turn starts with the enemy's intent: what they will do after you fire. Here Drifter plans to shoot you. Hover an intent for details.", _turn_prep.bind(1), true) \
			.pointing(func() -> Control: return combat.intent) \
			.then(_stage.bind([standard, standard, standard])),
		TutorialLesson.make(&"golden", "This is the golden chamber. A round fired from it counts %s: damage, Block, healing, all of it. Your first spin starts here." % _golden_word(), _turn_prep.bind(1), true) \
			.pointing(func() -> Control: return _chamber_control(_golden_index())) \
			.unless(func() -> bool: return _golden_index() < 0),
		TutorialLesson.make(&"spin", "A normal spin starts at random and fires 3 chambers clockwise. Order matters for combos. Press SPIN & FIRE.", _turn_prep.bind(1)) \
			.pointing(func() -> Control: return combat.fire) \
			.until(func() -> bool: return not _prep()),
		TutorialLesson.make(&"critical_shot", "Two Attack rounds in a row give a small bonus. A third triggers Critical Shot: the final shot deals triple damage. Follow the shots on the volley tracker.", func() -> bool: return combos_seen.has("Critical Shot")) \
			.pointing(func() -> Control: return combat.volley_hud) \
			.until(_next_turn) \
			.unless(_next_turn),
		TutorialLesson.make(&"combo_list", "Read each combo from left to right in firing order. Open the combo list to see the recipes.", func() -> bool: return _settled() and _turn() >= 2) \
			.pointing(func() -> Control: return combat.combo_list_button) \
			.until(func() -> bool: return combo_list_opened or not _prep()),
		TutorialLesson.make(&"guard", "Drifter will shoot again. A Guard Round gives Block, and Block soaks damage before your HP. Fire one before he shoots.", func() -> bool: return _prep() and _turn() >= 2 and _intent() in [Intent.ATTACK, Intent.MULTI_ATTACK] and _loaded_index(Category.GUARD) >= 0, true) \
			.when_available() \
			.pointing(func() -> Control: return _chamber_control(_loaded_index(Category.GUARD))),
		TutorialLesson.make(&"quick_load", "You regain 1 TP each turn. Quick Load costs 1 TP. Try it, then select a reserve round and a chamber to swap them.", func() -> bool: return _prep() and _turn() >= 2 and combat.duel.tp >= 1 and _trick(&"quick_load") != null and _first_reserve() != null, true) \
			.when_available() \
			.pointing(func() -> Control: return _trick(&"quick_load")),
	]


## Fight 2: the Wild Round, multi-hit intents, Switcheroo, enemy Block and Focus.
func _rustler_lessons() -> Array[TutorialLesson]:
	var wild := func(bullet: BulletDefinition) -> bool: return bullet.category == Category.WILD
	var guard := func(bullet: BulletDefinition) -> bool: return bullet.category == Category.GUARD
	return [
		TutorialLesson.make(&"wild", "Wild can replace a round, never an Empty. Wild followed by two Guards triggers Iron Fortress for 8 extra Block.", _turn_prep.bind(1), true) \
			.pointing(func() -> Control: return _chamber_control(0)) \
			.then(_stage.bind([wild, guard, guard])),
		TutorialLesson.make(&"multi_hit", "3×2 means two hits of 3. Block soaks each hit until it runs out.", func() -> bool: return _prep() and _intent() == Intent.MULTI_ATTACK, true) \
			.pointing(func() -> Control: return combat.intent),
		TutorialLesson.make(&"switcheroo", "Switcheroo (1 TP) swaps two neighbouring chambers. Use it to line up matching rounds before you spin.", func() -> bool: return _prep() and _turn() >= 2 and combat.duel.tp >= 1 and _trick(&"switcheroo") != null, true) \
			.when_available() \
			.pointing(func() -> Control: return _trick(&"switcheroo")),
		TutorialLesson.make(&"enemy_block", "Rustler is raising Block. Your shots hit his Block first, so combo bonus damage helps you punch through.", func() -> bool: return _prep() and _intent() == Intent.BLOCK, true) \
			.when_available() \
			.pointing(func() -> Control: return combat.intent),
		TutorialLesson.make(&"focus", "Focus Rounds give back 1 TP. Three in a row trigger Perfect Focus, refill TP and make your next Trick free.", func() -> bool: return _prep() and _loaded_index(Category.FOCUS) >= 0) \
			.when_available() \
			.pointing(func() -> Control: return _chamber_control(_loaded_index(Category.FOCUS))) \
			.until(_next_turn),
	]


## Fight 3 introduces elite bounties.
func _quickdraw_lessons() -> Array[TutorialLesson]:
	return [
		TutorialLesson.make(&"lieutenant", "Beat Lieutenant Quickdraw to reach the boss. Try Breath Hold. An Empty chamber followed by Attack doubles that hit.", _turn_prep.bind(1), true) \
			.pointing(func() -> Control: return combat.get_node_or_null("%EnemyName") as Control),
	]


func _status_lessons() -> Array[TutorialLesson]:
	return [
		TutorialLesson.make(&"poison_intent", "Snakebite opens with Poison. At the start of your turn it damages HP through Block, then loses one stack. Three stacks deal 3, then 2, then 1.", _turn_prep.bind(1), true) \
			.pointing(func() -> Control: return combat.intent),
		TutorialLesson.make(&"burn_intent", "Snakebite can also inflict Burn. It ticks before Poison, hits Block first and halves each turn, rounding down. Three stacks deal 3, then 1.", _turn_prep.bind(1), true) \
			.pointing(func() -> Control: return combat.player_bar),
		TutorialLesson.make(&"burn_tick", "You're burning: the ember glow at the screen's edge and the orange part of your health bar show what Burn will take. Three Recovery rounds in a row trigger Miracle Cure, restoring 6 HP and clearing all negative statuses.", func() -> bool: return _prep() and burn_ticked, true) \
			.pointing(func() -> Control: return combat.player_bar),
		TutorialLesson.make(&"fire_round", "Your Fire Round burns the enemy the same way. A Focus Round followed by two Fire Rounds triggers Ignition for 4 extra Burn.", func() -> bool: return _prep() and _loaded_index(Category.BURN) >= 0) \
			.when_available() \
			.pointing(func() -> Control: return _chamber_control(_loaded_index(Category.BURN))) \
			.until(_next_turn),
	]


# Context hints use the live cylinder, so an absent Trick or round never stalls a lesson.
func _combat_hints() -> Array[TutorialLesson]:
	return [
		TutorialLesson.make(&"reserve_swap", "Quick Load\nSelect a reserve round, then choose a chamber to exchange them.", _choosing_reserve) \
			.pointing(_first_reserve),
		TutorialLesson.make(&"group_target", "Choose your target\nSelect an enemy or HP panel. You can switch between shots.", func() -> bool: return combat.duel.living_enemies().size() > 1) \
			.pointing(func() -> Control: return combat.enemy_views[combat.duel.target_index]),
		TutorialLesson.make(&"reverse", "Reverse Spin\nFire counterclockwise this turn. Use the Trick again to switch back.", func() -> bool: return combat.duel.reverse_spin) \
			.pointing(func() -> Control: return combat.fire),
		TutorialLesson.make(&"wild_chamber", "Wild Chamber\nThe marked round fires once as a Wild Round, dealing 3 damage in place of its usual effect. It matches any ammo category for combos.", func() -> bool: return _special_slot(&"wild") != null) \
			.pointing(_special_slot.bind(&"wild")),
		TutorialLesson.make(&"jam", "Jammed\nFiring clears the jam but keeps the round. A jam breaks your combo chain.", func() -> bool: return _special_slot(&"jam") != null) \
			.pointing(_special_slot.bind(&"jam")),
		TutorialLesson.make(&"empty", "Empty chamber\nAn Empty uses a shot. Follow it with Attack for Breath Hold and double damage.", func() -> bool: return _special_slot(&"empty") != null) \
			.pointing(_special_slot.bind(&"empty")),
	]


func _first_reserve() -> Control:
	for i in combat.duel.ammo.hand.size():
		if combat.duel.ammo.hand[i] and i < combat.hand.size():
			return combat.hand[i]
	return null


func _choosing_reserve() -> bool:
	var duel := combat.duel
	return duel.state == Duel.State.SELECT_SKILL_TARGET and duel.active_skill != null \
		and duel.active_skill.kind == TrickDefinition.Kind.QUICK_LOAD \
		and duel.first_target < 0 and _first_reserve() != null


func _special_slot(kind: StringName) -> Control:
	for chamber in combat.duel.ammo.chambers:
		if (kind == &"empty" and not chamber.bullet and not chamber.jammed) \
				or (kind == &"jam" and chamber.jammed) \
				or (kind == &"wild" and chamber.bullet and chamber.bullet.wild_card):
			return _chamber_control(chamber.index)
	return null


func _dismiss_hint() -> void:
	active_hint = null
	%Hint.hide()
	focus.point_to(null)
	_queue_evaluate()


func _hint_ready(hint: TutorialLesson) -> bool:
	return (hint.id == &"reserve_swap" or _settled()) and hint.show_when.call()


func _update_hints() -> void:
	if active_hint and not _hint_ready(active_hint):
		_dismiss_hint()
	if not active_hint:
		for i in hints.size():
			var hint := hints[i]
			if _hint_ready(hint):
				active_hint = hint
				hints.remove_at(i)
				_mark_seen(hint.id)
				%HintText.text = hint.text
				%Hint.show()
				break
	if active_hint:
		focus.point_to(active_hint.focus.call())


# --- Town and rewards --------------------------------------------------------------

## A note on the reward screen after the first tutorial fight.
func reward_note(wins: int) -> void:
	detach()
	if wins == 1:
		_note(&"reward", "Each bounty pays Money. Pick one round for your pouch, or skip. It's packed for the next fight if your bandolier has room.")


func trick_unlock_note() -> void:
	detach()
	_note(&"trick_unlock", "New Trick unlocked! Open Loadout > Tricks to swap abilities. Quick Load always stays equipped.")


## The Doctor's help after several defeats. Shown even with the tutorial skipped.
func doctor_help_note(max_hp: int) -> void:
	detach()
	_present(TutorialLesson.make(HELP_NOTE, "The Doctor: \"You keep crawling back in here. Take this, on the house.\" +%d Max HP until this chapter's boss falls." % max_hp, func() -> bool: return true, true))


## A note in town, by tutorial progress: wins so far, and whether it is done.
func town_note(wins: int, done: bool) -> void:
	detach()
	if done:
		_note(&"done", "The basics are complete! The rounds you didn't start with are waiting in the Loadout. Good hunting.")
	elif wins == 0:
		_note(&"town", "This is town. Take a bounty from the Bounty Board to start your first fight. Your first bounty: Drifter.")
	elif wins == 1:
		_note(&"town_2", "Between fights: the Doctor heals, the Gunsmith sells rounds, and the Loadout picks what you carry. Next bounty: Rustler.")
	else:
		_note(&"town_3", "The lieutenant, Quickdraw, is on the Bounty Board. Beat him to unlock the showdown.")


## A town or reward note: Continue just closes it; nothing is locked.
func _note(note_id: StringName, message: String) -> void:
	if _seen(note_id):
		return
	var lesson := TutorialLesson.make(note_id, message, func() -> bool: return true, true)
	_present(lesson)


# --- Lesson flow -------------------------------------------------------------------

func _on_state(state: Duel.State) -> void:
	if state in [Duel.State.VICTORY, Duel.State.DEFEAT]:
		lessons.clear()
		hints.clear()
		active_hint = null
		current = null
		_hide_prompt()
		return
	_queue_evaluate()


func _queue_evaluate() -> void:
	if not _evaluating:
		_evaluating = true
		_evaluate.call_deferred()


func _evaluate() -> void:
	_evaluating = false
	if not is_instance_valid(combat):
		return
	if current:
		if current.needs_continue:
			_point(current)
			return
		if current.done_when.is_valid() and not current.done_when.call():
			_point(current)
			return
		_close_current()
	if combat.dialog or combat.trick_feedback.playing:
		if active_hint:
			_dismiss_hint()
		return
	# Critical Shot is shown during the volley. Preparation prompts wait for reload.
	if _prep() and not _settled():
		return
	while not lessons.is_empty():
		var next: TutorialLesson = lessons[0]
		if next.skip_when.is_valid() and next.skip_when.call():
			lessons.pop_front()
			_mark_seen(next.id)
			continue
		if next.show_when.call():
			lessons.pop_front()
			_present(next)
			return
		# Keep the staged opening in order, but let later situational lessons pass.
		for i in range(1, lessons.size()):
			var candidate := lessons[i]
			if candidate.independent and candidate.show_when.call():
				lessons.remove_at(i)
				_present(candidate)
				return
		break
	_update_hints()


func _present(lesson: TutorialLesson) -> void:
	active_hint = null
	%Hint.hide()
	current = lesson
	current_turn = _turn() if is_instance_valid(combat) else 0
	if lesson.on_show.is_valid():
		lesson.on_show.call()
	prompt_text.text = lesson.text
	continue_button.visible = lesson.needs_continue
	continue_button.text = "Got it" if combat == null else "Continue"
	prompt.show()
	_skip_armed = false
	skip_button.text = "Skip tutorial"
	skip_button.visible = lesson.id not in [&"done", HELP_NOTE]
	_point(lesson)
	if is_instance_valid(combat):
		combat.refresh()
	if lesson.needs_continue:
		continue_button.grab_focus()


func _point(lesson: TutorialLesson) -> void:
	var target: Control = lesson.focus.call() if lesson.focus.is_valid() else null
	focus.point_to(target)
	_place_prompt(target)


## Keeps the prompt clear of what it points at: bottom when the target is in
## the top half, otherwise top.
func _place_prompt(target: Control) -> void:
	var view := get_viewport().get_visible_rect().size
	var at_bottom := target != null and is_instance_valid(target) and target.get_global_rect().get_center().y < view.y * 0.5
	prompt.anchor_top = 1.0 if at_bottom else 0.0
	prompt.anchor_bottom = prompt.anchor_top
	prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN if at_bottom else Control.GROW_DIRECTION_END
	prompt.offset_top = -6.0 if at_bottom else 6.0
	prompt.offset_bottom = prompt.offset_top


func _on_continue() -> void:
	_close_current()
	if is_instance_valid(combat):
		combat.refresh()
		_queue_evaluate()


func _close_current() -> void:
	if current:
		_mark_seen(current.id)
	current = null
	_hide_prompt()


func _hide_prompt() -> void:
	if not is_node_ready():
		return
	%Hint.hide()
	prompt.hide()
	focus.point_to(null)


func _on_skip() -> void:
	if not _skip_armed:
		_skip_armed = true
		skip_button.text = "Skip? Click again"
		return
	var screen := combat
	detach()
	if is_instance_valid(screen):
		screen.refresh()
	skip_requested.emit()


## Locks the fight's controls while a lesson waits for Continue.
func _apply_gate() -> void:
	if current == null or not current.needs_continue or not is_instance_valid(combat):
		return
	combat.fire.disabled = true
	for trick in combat.tricks:
		trick.disabled = true
	for chamber in combat.chambers:
		chamber.disabled = true
	for reserve in combat.hand:
		reserve.disabled = true


func _seen(lesson_id: StringName) -> bool:
	return profile != null and (SEEN + lesson_id) in profile.completed_onboarding_milestones


func _mark_seen(lesson_id: StringName) -> void:
	if profile and not _seen(lesson_id):
		profile.completed_onboarding_milestones.append(SEEN + lesson_id)


# --- Duel reads and staging -----------------------------------------------------------

func _on_combo_list() -> void:
	combo_list_opened = true
	_queue_evaluate()


## The first golden chamber, or -1 when this revolver has none.
func _golden_index() -> int:
	for chamber in combat.duel.ammo.chambers:
		if chamber.modifier == Chamber.Modifier.GOLDEN:
			return chamber.index
	return -1


func _golden_word() -> String:
	var times := combat.duel.golden_multiplier
	return "double" if is_equal_approx(times, 2.0) else "×%s" % String.num(times)


## Preparation with the cylinder's reload animation finished, so every
## control the lesson points at can be used.
func _settled() -> bool:
	return _prep() and combat.reload_tween == null


func _prep() -> bool:
	return is_instance_valid(combat) and combat.duel.state == Duel.State.PLAYER_PREPARATION


func _turn() -> int:
	return combat.duel.turn


func _turn_prep(turn: int) -> bool:
	return _prep() and _turn() == turn


## True once preparation of a later turn than the current lesson's has begun.
func _next_turn() -> bool:
	return _prep() and _turn() > current_turn


func _intent() -> int:
	var foe := combat.duel.focus
	return EnemyIntentData.category_for(foe.action(), foe.hit_count()) if foe else -1


## First chamber holding a round of this category, or -1.
func _loaded_index(category: Category) -> int:
	for chamber in combat.duel.ammo.chambers:
		if chamber.bullet and not chamber.jammed and chamber.bullet.definition.category == category:
			return chamber.index
	return -1


func _chamber_control(index: int) -> Control:
	return combat.chambers[index] if index >= 0 and index < combat.chambers.size() else null


func _trick(trick_id: StringName) -> Trick:
	for trick in combat.tricks:
		if trick.def and trick.def.get_id() == trick_id:
			return trick
	return null


## Arranges the first chambers to hold rounds matching `wanted`, in order, and
## starts the next spin on chamber 1. Only rounds the player owns this fight
## (cylinder, reserve, draw pile) move; nothing is created. A round that can't
## be found leaves that chamber as it was.
func _stage(wanted: Array) -> void:
	var ammo := combat.duel.ammo
	for index in wanted.size():
		var matches: Callable = wanted[index]
		var target := ammo.chambers[index]
		if target.bullet and matches.call(target.bullet.definition):
			continue
		var moved := false
		for chamber in ammo.chambers:
			if chamber.index > index and chamber.bullet and not chamber.jammed and matches.call(chamber.bullet.definition):
				var held := target.bullet
				target.bullet = chamber.bullet
				chamber.bullet = held
				moved = true
				break
		for i in ammo.hand.size() if not moved else 0:
			if ammo.hand[i] and matches.call(ammo.hand[i].definition):
				var held := target.bullet
				target.bullet = ammo.hand[i]
				ammo.hand[i] = held
				moved = true
				break
		for i in ammo.draw_pile.size() if not moved else 0:
			if matches.call(ammo.draw_pile[i].definition):
				var held := target.bullet
				target.bullet = ammo.draw_pile[i]
				if held:
					ammo.draw_pile[i] = held
				else:
					ammo.draw_pile.remove_at(i)
				break
	combat.duel.practice_next_chamber = 0
	combat.duel.changed.emit()
