class_name Duel
extends Node

## One combat encounter: the hunter against one to three enemies.
##
## Rules code always names the enemy it works on (an EnemyCombatant). The
## "focus" accessors at the bottom (enemy, enemy_hp, foe_status, intent...)
## are presentation and test conveniences that resolve to the enemy currently
## inspected, acting or targeted; game rules never read them.

signal changed
signal state_changed(state: State)
signal message(line: String)
signal shot_selected(index: int)
signal shot_resolved(shot: ShotRecord, candidate: ComboDefinition)
signal damage_taken(by_player: bool, amount: int)
signal damage_resolved(by_player: bool, absorbed: int, hp_damage: int)
signal status_damage_resolved(by_player: bool, status: StringName, hp_damage: int)
signal counter_triggered
signal combo_triggered(title: String)
signal second_chance_spun(chamber: int, restored: int)
signal combo_resolved(combo: ComboDefinition)
signal trick_completed
## Slots are ordered first selection, then destination. Speed Loader uses hand order.
signal trick_rounds_changed(kind: TrickDefinition.Kind, first: int, destination: int, before: Array, after: Array)
signal automatic_reload(indices: Array[int])
## Chambers an enemy just jammed; their rounds remain in place.
signal chambers_jammed(indices: Array[int])
## Presentation notification, emitted only after an action actually executes.
signal enemy_action_resolved(action: int, amount: int, hits: int, source: BossModifierData)
## Multi-enemy targeting. target_required fires when the selected enemy falls
## while living enemies remain and the volley has shots left to fire.
signal target_changed(index: int)
signal target_required
## A boss with a next phase fell and rose again as a new definition.
signal enemy_phase_changed(index: int)

enum State { COMBAT_START, TURN_START, PLAYER_PREPARATION, SELECT_SKILL_TARGET, SPINNING, SHOT_RESOLUTION, COMBO_RESOLUTION, ENEMY_TURN, TURN_END, VICTORY, DEFEAT }

class SequencePreview:
	var chambers: Array[int] = []
	var categories: Array[int] = []
	var combo_chances: Dictionary[ComboDefinition, float] = {}
	var misfire_chance := 0.0
	var any_combo_chance := 0.0

class ForecastBranch:
	var remaining: Array[BulletDefinition] = []
	var fired: Array[BulletDefinition] = []
	var prior: BulletDefinition
	var probability := 1.0

const COMBO_EFFECTS := preload("uid://b0yj4q21anf4p")  # res://combat/combo_effects.gd

## Stands for a jammed chamber in previews and forecasts (category MISFIRE).
static var JAMMED_ROUND: BulletDefinition = _jammed_round()
## Combo-category stand-ins for Wild Card rounds in previews and forecasts.
## Cleared at every encounter start so edited definitions never go stale.
static var _wild_variants: Dictionary[BulletDefinition, BulletDefinition] = {}

## Shared rules (HP, TP, slots). Assigning a config copies its
## values into the fields below; tests and the workbench may still override them.
@export var config: DuelConfig = DuelConfig.default_config():
	set(value):
		config = value
		apply_config()
@export var revolver: RevolverData = DuelCatalog.DEFAULT_REVOLVER
## Trinkets to use when launching this scene directly from the editor.
@export var starting_trinkets: Array[TrinketData] = []
@export var tricks: Array[TrickDefinition] = DuelCatalog.STARTING_TRICKS.duplicate():
	set(value):
		tricks = Trick.limit_loadout(value, max_trick)
		if active_skill != null and not tricks.has(active_skill):
			cancel_target()
		if ammo != null:
			changed.emit()

var max_hp := 30
var starting_tp := 3
var tp_regen := 1
var victory_recovery := 5
var max_trinket := TrinketManager.MAX_EQUIPPED
var max_trick := 4:
	set(value):
		max_trick = maxi(0, value)
		if tricks != null:
			tricks = tricks

var max_tp: int:
	get: return revolver.max_tp
var golden_multiplier: float:
	get: return revolver.golden_multiplier

var state := State.COMBAT_START
var rng := RandomNumberGenerator.new()
var ammo: Ammunition
var pouch: Array[BulletDefinition] = []
var hp: int
var tp: int
var block: int
var turn: int
var logs: Array[String] = []
var horseshoe_combos := 0
var trinkets := TrinketManager.new()
var boss_modifiers: Array[BossModifierData] = []
var player_status := DuelStatuses.new()

## Every opponent in this encounter, in deterministic action order.
var enemies: Array[EnemyCombatant] = []
## Player-selected enemy that receives targeted damage, statuses and combos.
var target_index := 0
## Enemy currently resolving its own action or status tick, else -1.
## Presentation reads this to know who is acting; rules pass the enemy explicitly.
var acting_index := -1
## Read-only presentation override used to describe a specific enemy, else -1.
var inspect_index := -1
## True while a volley is paused because its selected enemy fell.
var awaiting_target := false

var selected := -1
var next_shot_id := 1
var pending_chambers: Array[int] = []
var best_match := ComboResolver.MatchResult.new()
var combos := ComboResolver.new()
var resolved_combo: ComboDefinition
var resolving_shot := false
var previous: BulletDefinition
var debug_next_chamber := -1
## Set only by the Campaign tutorial to stage a spin. Consumed by the next spin.
var practice_next_chamber := -1
## Fan the Hammer is active this turn: one extra shot, block lost before enemies act.
var fan_the_hammer := false
## Steady Hand: the chamber the next spin starts from (-1 = random).
var steady_start := -1
## Steady Hand works once per fight.
var steady_hand_used := false
## Speed Loader: the next Quick Load this turn costs 0 TP.
var free_quick_load := false
var revolver_free_trick_used := false
var trick_loadout_locked := false
var active_skill: TrickDefinition
var first_target := -1

# --- Focus accessors (presentation and tests) ---------------------------------
# These resolve to the enemy being inspected, else the one acting, else the
# target. Rules code never reads them.

var focus_index: int:
	get:
		if inspect_index >= 0:
			return inspect_index
		return acting_index if acting_index >= 0 else target_index
var focus: EnemyCombatant:
	get: return enemies[focus_index] if has_enemy(focus_index) else null
var enemy: EnemyDefinition:
	get: return focus.definition if focus else null
var enemy_hp: int:
	get: return focus.hp if focus else 0
	set(value):
		if focus:
			focus.hp = value
var enemy_block: int:
	get: return focus.block if focus else 0
	set(value):
		if focus:
			focus.block = value
var foe_status: DuelStatuses:
	get: return focus.status if focus else null
	set(value):
		if focus:
			focus.status = value
var intent: int:
	get: return focus.intent if focus else 0
	set(value):
		if focus:
			focus.intent = value
var resolved_intent_turn: int:
	get: return focus.resolved_intent_turn if focus else 0
	set(value):
		if focus:
			focus.resolved_intent_turn = value
var intent_amount: int:
	get: return intent_amount_for(focus)
var attack_bonus: int:
	get: return attack_bonus_for(focus)


func _init() -> void:
	apply_config()


static func _jammed_round() -> BulletDefinition:
	var marker := BulletDefinition.new()
	marker.title = "Jammed"
	marker.category = BulletDefinition.Category.MISFIRE
	return marker


## A copy of the definition that counts as Wild for combos (same effect).
static func wild_variant(definition: BulletDefinition) -> BulletDefinition:
	if definition == null or definition.category == BulletDefinition.Category.WILD:
		return definition
	if not _wild_variants.has(definition):
		var variant := definition.duplicate() as BulletDefinition
		variant.category = BulletDefinition.Category.WILD
		_wild_variants[definition] = variant
	return _wild_variants[definition]


static func clear_wild_variants() -> void:
	_wild_variants.clear()


func apply_config() -> void:
	if config == null:
		return
	max_hp = config.max_hp
	starting_tp = config.starting_tp
	tp_regen = config.tp_regen
	victory_recovery = config.victory_recovery
	max_trinket = config.max_trinket
	max_trick = config.max_trick


func modifier_amount(effect: BossModifierData.Effect) -> int:
	var total := 0
	for modifier in boss_modifiers:
		if modifier.effect == effect:
			total += modifier.amount
	return total


## What a chamber contributes to previews: its round (Wild if wild-carded),
## the jam marker, or null when empty.
func preview_definition(chamber: Chamber) -> BulletDefinition:
	if chamber.jammed:
		return JAMMED_ROUND
	if chamber.bullet == null:
		return null
	return wild_variant(chamber.bullet.definition) if chamber.bullet.wild_card else chamber.bullet.definition


## Each spin fires three chambers. Fan the Hammer adds one for this turn.
func shots_this_turn() -> int:
	return mini(3 + int(fan_the_hammer), revolver.chamber_count)


func is_finished() -> bool:
	return state == State.VICTORY or state == State.DEFEAT


func phase(value: State) -> void:
	if value in [State.TURN_END, State.VICTORY, State.DEFEAT]:
		combos.clear_turn()
		player_status.free_trick = false
	state = value
	state_changed.emit(state)
	changed.emit()


func log_event(line: String) -> void:
	logs.append(line)
	message.emit(line)


# --- Encounter lifecycle --------------------------------------------------------

func start(opponent: EnemyDefinition, health: int, combat_seed: int, defer_preparation := false) -> void:
	start_group([opponent], health, combat_seed, defer_preparation)


## Starts an encounter against one to three enemies. Each owns its own HP,
## block, statuses, counter, intent and action cycle.
func start_group(opponents: Array[EnemyDefinition], health: int, combat_seed: int, defer_preparation := false) -> void:
	assert(opponents.size() >= 1 and opponents.size() <= 3, "An encounter has one to three enemies.")
	if trinkets.equipped.size() > max_trinket:
		trinkets.equipped.resize(max_trinket)
	if trinkets.equipped.is_empty():
		for item in starting_trinkets:
			if item and item.id in TrinketManager.ITEMS and item.id not in trinkets.equipped and trinkets.equipped.size() < max_trinket:
				trinkets.equipped.append(item.id)
	enemies.clear()
	for opponent in opponents:
		enemies.append(EnemyCombatant.new(opponent, enemies.size()))
	target_index = 0
	acting_index = -1
	inspect_index = -1
	awaiting_target = false
	rng.seed = combat_seed
	hp = clampi(health, 1, max_hp)
	tp = clampi(starting_tp, 0, max_tp)
	block = 0
	enemies[0].block = modifier_amount(BossModifierData.Effect.START_BLOCK)
	selected = -1
	turn = 1
	logs.clear()
	ammo = Ammunition.new(pouch, rng, revolver)
	reset_encounter()
	tp = mini(max_tp, tp + trinkets.trigger(&"watch", turn))
	if trinkets.available(&"bandolier", turn):
		ammo.hand.resize(ammo.hand.size() + trinkets.trigger(&"bandolier", turn))
		ammo.refill_hand()
	phase(State.COMBAT_START)
	begin_turn(defer_preparation)


func reset_encounter() -> void:
	clear_wild_variants()
	resolving_shot = false
	next_shot_id = 1
	trinkets.used.clear()
	horseshoe_combos = 0
	combos = ComboResolver.new()
	pending_chambers.clear()
	best_match = ComboResolver.MatchResult.new()
	resolved_combo = null
	player_status = DuelStatuses.new()
	for foe in enemies:
		foe.status = DuelStatuses.new()
		foe.intent = 0
		foe.selected_turn = -1
		foe.resolved_intent_turn = 0
	previous = null
	debug_next_chamber = -1
	practice_next_chamber = -1
	fan_the_hammer = false
	steady_start = -1
	steady_hand_used = false
	free_quick_load = false
	awaiting_target = false
	active_skill = null
	first_target = -1


func begin_turn(defer_preparation := false) -> void:
	if is_finished():
		return
	combos.clear_turn()
	resolved_combo = null
	best_match = ComboResolver.MatchResult.new()
	revolver_free_trick_used = false
	fan_the_hammer = false
	free_quick_load = false
	player_status.insurance = false
	phase(State.TURN_START)
	if not defer_preparation:
		prepare_turn()


func prepare_turn() -> void:
	if state != State.TURN_START:
		return
	tick_player_status()
	if hp <= 0:
		phase(State.DEFEAT)
		return
	if turn > 1:
		tp = mini(max_tp, tp + tp_regen)
	var refilled := ammo.refill_chambers()
	ammo.refill_hand()
	if not refilled.is_empty():
		log_event("Auto reload · %d chamber%s refilled." % [refilled.size(), "" if refilled.size() == 1 else "s"])
		automatic_reload.emit(refilled)
	# Defensive actions resolve now, for every living enemy in roster order.
	for foe in living_enemies():
		# Keep the chosen intent until the next turn or a phase change.
		foe.select_action(turn, rng)
		acting_index = foe.index
		resolve_enemy_actions(foe, true)
		acting_index = -1
	# Boss modifiers that jam or arm a Counter act now, before the volley.
	var leader := first_living_enemy()
	if leader and hp > 0:
		acting_index = leader.index
		for modifier in boss_modifiers:
			if modifier.due(turn) and modifier.acts_in_preparation():
				apply_boss_modifier(modifier, leader)
		acting_index = -1
	# A target lost outside a volley must be replaced before the next spin.
	if not target_alive() and not all_defeated():
		require_retarget()
	phase(State.PLAYER_PREPARATION)


func complete_turn(defer_preparation := false) -> void:
	if state != State.TURN_END:
		return
	block = 0
	turn += 1
	begin_turn(defer_preparation)


# --- Damage and statuses -----------------------------------------------------------

func hurt_player(amount: int, pierce := false, status: StringName = &"") -> int:
	var absorbed := 0 if pierce else mini(amount, block)
	var loss := mini(amount - absorbed, hp)
	block -= absorbed
	hp = maxi(0, hp - loss)
	if hp == 0 and loss > 0 and trinkets.trigger(&"second_chance", turn):
		var chamber := rng.randi_range(0, 5)
		if chamber == 0:
			hp = ceili(max_hp * 0.5)
		log_event("Second Chance restored %d HP." % hp if hp else "Second Chance landed on an empty chamber.")
		second_chance_spun.emit(chamber, hp)
	damage_resolved.emit(true, absorbed, loss)
	damage_taken.emit(true, loss)
	if status != &"":
		status_damage_resolved.emit(true, status, loss)
	return loss


## Damages one enemy. A direct (non-status) hit during the player's volley
## triggers that enemy's armed Counter once.
func hurt_enemy(foe: EnemyCombatant, amount: int, pierce := false, status: StringName = &"") -> int:
	var shield := foe.block if foe else 0
	var absorbed := 0 if pierce else mini(amount, shield)
	var loss := mini(amount - absorbed, foe.hp if foe else 0)
	if foe:
		foe.block -= absorbed
		foe.hp = maxi(0, foe.hp - loss)
	damage_resolved.emit(false, absorbed, loss)
	damage_taken.emit(false, loss)
	if status != &"":
		status_damage_resolved.emit(false, status, loss)
	if foe and foe.hp == 0 and foe.definition.next_phase:
		advance_phase(foe)
	if foe and status == &"" and amount > 0 and foe.hp > 0 and foe.status.counter > 0 and state in [State.SHOT_RESOLUTION, State.COMBO_RESOLUTION]:
		var retaliation := foe.status.counter
		foe.status.counter = 0
		counter_triggered.emit()
		hurt_player(retaliation)
	return loss


## Compatibility form: the enemy side resolves to the focused enemy.
func hurt(player: bool, amount: int, pierce := false, status: StringName = &"") -> int:
	return hurt_player(amount, pierce, status) if player else hurt_enemy(focus, amount, pierce, status)


## The hunter's direct damage always lands on the selected target.
func player_attack(amount: int, is_shot := true) -> int:
	var foe := targeted_enemy()
	if foe == null or foe.hp <= 0:
		return 0
	if amount > foe.block:
		if is_shot and hp * 2 <= max_hp:
			amount += trinkets.trigger(&"coin", turn)
		if is_shot and foe.definition.tier in [EnemyDefinition.Tier.ELITE, EnemyDefinition.Tier.BOSS]:
			amount += trinkets.trigger(&"ledger", turn)
	return hurt_enemy(foe, amount)


func convert_excess_healing(excess: int) -> void:
	if excess > 0 and trinkets.available(&"medal", turn):
		block += excess
		trinkets.trigger(&"medal", turn)


## Poison on an enemy (the target unless one is given). Fang adds to it.
## Returns the stacks that landed (Poison stops at DuelStatuses.POISON_CAP).
func apply_poison(amount: int, foe: EnemyCombatant = null) -> int:
	foe = foe if foe else targeted_enemy()
	if amount <= 0 or foe == null:
		return 0
	return foe.status.add_poison(amount + trinkets.trigger(&"fang", turn))


## Burn on an enemy (the target unless one is given). Returns the stacks that
## landed (Burn stops at DuelStatuses.BURN_CAP).
func apply_burn(amount: int, foe: EnemyCombatant = null) -> int:
	foe = foe if foe else targeted_enemy()
	if amount <= 0 or foe == null:
		return 0
	return foe.status.add_burn(amount)


func tick_player_status() -> void:
	if hp <= 0:
		return
	var status := player_status
	if status.burn > 0:
		hurt_player(status.burn, false, &"burn")
		status.burn = DuelStatuses.burn_after_tick(status.burn)
		if hp <= 0:
			return
	if status.poison > 0:
		hurt_player(status.poison, true, &"poison")
		status.poison -= 1


func tick_enemy_status(foe: EnemyCombatant) -> void:
	if foe == null or foe.hp <= 0:
		return
	var status := foe.status
	if status.burn > 0:
		hurt_enemy(foe, status.burn, false, &"burn")
		status.burn = DuelStatuses.burn_after_tick(status.burn)
		if foe.hp <= 0:
			return
	if status.poison > 0:
		hurt_enemy(foe, status.poison, true, &"poison")
		status.poison -= 1


## Compatibility form: the enemy side resolves to the focused enemy.
func tick_status(player: bool) -> void:
	if player:
		tick_player_status()
	else:
		tick_enemy_status(focus)


# --- Volley ---------------------------------------------------------------------------

func spin() -> bool:
	if state != State.PLAYER_PREPARATION or awaiting_target or not target_alive():
		return false
	selected = rng.randi_range(0, revolver.chamber_count - 1)
	if valid_chamber(steady_start):
		selected = steady_start
		steady_start = -1
	if valid_chamber(practice_next_chamber):
		selected = practice_next_chamber
		practice_next_chamber = -1
	if valid_chamber(debug_next_chamber):
		selected = debug_next_chamber
		debug_next_chamber = -1
	phase(State.SPINNING)
	shot_selected.emit(selected)
	return true


func valid_chamber(index: int) -> bool:
	return index >= 0 and index < revolver.chamber_count


func resolve_spin() -> void:
	if not begin_shot_sequence():
		return
	continue_volley()


## Fires the remaining volley synchronously. Stops while a retarget is pending;
## call again after select_enemy() to finish the volley.
func continue_volley() -> void:
	while state == State.SHOT_RESOLUTION and not pending_chambers.is_empty() and not awaiting_target:
		fire_next_shot()
	if not awaiting_target:
		finish_shot_sequence()


func begin_shot_sequence() -> bool:
	if state != State.SPINNING:
		return false
	combos.clear_turn()
	combos.recent.clear()
	pending_chambers = clockwise_chambers(selected)
	best_match = ComboResolver.MatchResult.new()
	phase(State.SHOT_RESOLUTION)
	return true


func fire_next_shot() -> ShotRecord:
	if resolving_shot or state != State.SHOT_RESOLUTION or pending_chambers.is_empty():
		return null
	if awaiting_target or not target_alive():
		return null
	resolving_shot = true
	var index: int = pending_chambers.pop_front()
	var shot := fire_chamber(index)
	if shot.golden and not shot.misfire:
		tp = mini(max_tp, tp + trinkets.trigger(&"ace", turn))
	var candidate := combos.record_candidate(shot)
	best_match = candidate
	shot_resolved.emit(shot, candidate.combo)
	activate_combo(candidate)
	# A lethal shot ends the volley once it and its combo have resolved:
	# no later shot touches a defeated enemy, and a downed hunter stays down.
	if hp == 0 or all_defeated():
		pending_chambers.clear()
	elif not target_alive() and not pending_chambers.is_empty():
		require_retarget()
	changed.emit()
	resolving_shot = false
	return shot


func activate_combo(candidate: ComboResolver.MatchResult) -> void:
	if not resolving_shot or state != State.SHOT_RESOLUTION or not combos.claim(candidate):
		return
	phase(State.COMBO_RESOLUTION)
	resolved_combo = candidate.combo
	COMBO_EFFECTS.apply(self, candidate.combo, candidate.shot, candidate.middle)
	if candidate.combo.id == &"C15":
		block += trinkets.trigger(&"resolve", turn)
	pay_contributing_jackpots(candidate)
	if trinkets.available(&"horseshoe", turn):
		horseshoe_combos += 1
		if horseshoe_combos == 3:
			horseshoe_combos = 0
			tp = mini(max_tp, tp + trinkets.trigger(&"horseshoe", turn))
	log_combo(candidate.combo, candidate.shot)
	phase(State.SHOT_RESOLUTION)


## Every Jackpot that is part of the resolved pattern pays once per turn,
## whether it is the final shot or an earlier contributor.
func pay_contributing_jackpots(candidate: ComboResolver.MatchResult) -> void:
	for contributor in candidate.contributors:
		var bonus: int = contributor.values.get("conditional_tp", 0)
		if bonus > 0 and not contributor.jackpot_paid:
			contributor.jackpot_paid = true
			tp = mini(max_tp, tp + bonus)


func finish_shot_sequence(defer_enemy_turn := false) -> void:
	if resolving_shot or awaiting_target or state != State.SHOT_RESOLUTION or not pending_chambers.is_empty():
		return
	phase(State.COMBO_RESOLUTION)
	log_volley()
	changed.emit()
	var expired := false
	for foe in enemies:
		if foe.block or foe.status.counter:
			foe.block = 0
			foe.status.counter = 0
			expired = true
	if expired:
		changed.emit()
	if not defer_enemy_turn or all_defeated() or hp == 0:
		resolve_enemy_turn()


func clockwise_chambers(start_index: int) -> Array[int]:
	var indices: Array[int] = []
	for offset in shots_this_turn():
		indices.append((start_index + offset) % revolver.chamber_count)
	return indices


func fire_chamber(index: int) -> ShotRecord:
	var chamber := ammo.chambers[index]
	var shot := ShotRecord.new()
	shot.shot_id = next_shot_id
	next_shot_id += 1
	shot.turn_number = turn
	shot.chamber_index = index
	shot.golden = chamber.modifier == Chamber.Modifier.GOLDEN
	if chamber.jammed:
		# The round stays in the chamber; firing clears only the jam.
		shot.jammed = true
		chamber.jammed = false
		log_event("Turn %d · #%d jammed!" % [turn, index + 1])
	elif chamber.bullet:
		var definition := chamber.bullet.definition
		shot.bullet_id = definition.id
		shot.category = BulletDefinition.Category.WILD if chamber.bullet.wild_card else definition.category
		chamber.bullet.wild_card = false
		shot.misfire = false
		var scale := (golden_multiplier if shot.golden else 1.0) * (1.0 + player_status.loaded / 100.0)
		player_status.loaded = 0
		EffectResolver.apply(self, definition, shot, scale)
		# Phantom only ever looks back to the latest non-Phantom bullet.
		if definition.effect != BulletDefinition.Effect.COPY:
			previous = definition
		ammo.eject(index)
		var effects := PackedStringArray()
		for key in shot.values:
			effects.append("%s %d" % [key.replace("_", " "), shot.values[key]])
		log_event("T%d · #%d %s — %s" % [turn, index + 1, definition.title, ", ".join(effects) if effects else "no effect"])
	else:
		log_event("Turn %d · #%d misfire." % [turn, index + 1])
	return shot


# --- Enemy turn ------------------------------------------------------------------------

## Marks up to count loaded chambers as jammed, leaving their rounds in place. Uses the
## duel RNG, so a seed reproduces the same jams. Returns the jammed indices.
func jam_chambers(count: int, source: EnemyCombatant = null) -> Array[int]:
	source = source if source else focus
	var candidates: Array[int] = []
	for chamber in ammo.chambers:
		if chamber.bullet and not chamber.jammed:
			candidates.append(chamber.index)
	var jammed: Array[int] = []
	for i in mini(count, candidates.size()):
		var pick: int = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		ammo.chambers[pick].jammed = true
		jammed.append(pick)
	jammed.sort()
	if not jammed.is_empty():
		var title := source.definition.title if source else "Enemy"
		log_event("%s jams chamber%s %s." % [title, "" if jammed.size() == 1 else "s", ", ".join(jammed.map(func(i: int) -> String: return "#%d" % (i + 1)))])
		chambers_jammed.emit(jammed)
		changed.emit()
	return jammed


func resolve_enemy_turn(defer_next_turn := false) -> void:
	if resolving_shot or state != State.COMBO_RESOLUTION:
		return
	if finish_if_decided():
		return
	phase(State.ENEMY_TURN)
	if fan_the_hammer and block > 0:
		log_event("Fan the Hammer · block %d lost." % block)
		block = 0
		changed.emit()
	for foe in living_enemies():
		acting_index = foe.index
		tick_enemy_status(foe)
	acting_index = -1
	if all_defeated():
		phase(State.VICTORY)
		return
	# Offensive actions resolve in roster order. Dead enemies never act and a
	# downed hunter ends the encounter before any later enemy acts.
	for foe in living_enemies():
		if hp == 0:
			break
		acting_index = foe.index
		resolve_enemy_actions(foe, false)
		# Boss modifiers act once per turn, through the first living enemy.
		if foe.hp > 0 and hp > 0 and foe.index == first_living_index():
			for modifier in boss_modifiers:
				if modifier.due(turn) and not modifier.acts_in_preparation():
					apply_boss_modifier(modifier, foe)
		acting_index = -1
	player_status.counter = 0
	if finish_if_decided():
		return
	phase(State.TURN_END)
	if not defer_next_turn:
		complete_turn()


## Enters DEFEAT or VICTORY when the encounter is decided. Returns true if it did.
func finish_if_decided() -> bool:
	if hp == 0:
		phase(State.DEFEAT)
		return true
	if all_defeated():
		phase(State.VICTORY)
		return true
	return false


func resolve_enemy_actions(foe: EnemyCombatant, preparation: bool) -> void:
	for effect_index in foe.selected_effects.size():
		if hp <= 0 or foe.hp <= 0:
			break
		if foe.acts_in_preparation(effect_index) == preparation:
			resolve_enemy_intent(foe, effect_index)


func resolve_enemy_intent(foe: EnemyCombatant, effect_index: int = 0) -> void:
	if foe == null:
		return
	if foe.resolved_effects.has(effect_index):
		return
	foe.resolved_effects[effect_index] = true
	if foe.resolved_effects.size() == foe.selected_effects.size():
		foe.resolved_intent_turn = turn
	var action := foe.action(effect_index)
	var amount := intent_amount_for(foe, effect_index)
	var hits := foe.hit_count(effect_index)
	log_event("%s · %s %d × %d" % [foe.definition.title, EnemyDefinition.Action.keys()[action].capitalize(), amount, hits])
	match action:
		EnemyDefinition.Action.BLOCK:
			foe.block += amount
		EnemyDefinition.Action.COUNTER:
			foe.status.counter = amount
			foe.block += foe.definition.counter_block
		EnemyDefinition.Action.POISON, EnemyDefinition.Action.BURN, EnemyDefinition.Action.HEAL:
			apply_enemy_support(action, amount, foe)
		EnemyDefinition.Action.JAM:
			jam_chambers(amount, foe)
		EnemyDefinition.Action.ATTACK:
			for hit in hits:
				hurt_player(amount)
				if player_status.counter:
					counter_triggered.emit()
					hurt_enemy(foe, player_status.counter)
					player_status.counter = 0
				if hp == 0 or foe.hp == 0:
					break
	enemy_action_resolved.emit(action, amount, hits, null)


## Compatibility form for the focused enemy.
func resolve_intent() -> void:
	resolve_enemy_intent(focus)


## Enemy Poison and Burn land on the hunter; Heal restores the given enemy (focus if none).
func apply_enemy_support(action: EnemyDefinition.Action, amount: int, foe: EnemyCombatant = null) -> void:
	if action == EnemyDefinition.Action.POISON:
		player_status.add_poison(amount)
	elif action == EnemyDefinition.Action.BURN:
		player_status.add_burn(amount)
	elif action == EnemyDefinition.Action.HEAL:
		foe = foe if foe else focus
		if foe:
			foe.hp = mini(foe.definition.max_hp, foe.hp + amount)


## Fires one periodic boss modifier through the given enemy.
func apply_boss_modifier(modifier: BossModifierData, foe: EnemyCombatant) -> void:
	match modifier.effect:
		BossModifierData.Effect.POISON:
			player_status.add_poison(modifier.amount)
		BossModifierData.Effect.BURN:
			player_status.add_burn(modifier.amount)
		BossModifierData.Effect.HEAL:
			apply_enemy_support(EnemyDefinition.Action.HEAL, modifier.amount, foe)
		BossModifierData.Effect.JAM:
			jam_chambers(modifier.amount, foe)
		BossModifierData.Effect.COUNTER:
			foe.status.counter += modifier.amount
		_:
			return
	log_event("%s · %s %d" % [foe.definition.title, modifier.title, modifier.amount])
	enemy_action_resolved.emit(modifier.as_action(), modifier.amount, 1, modifier)


## A fallen boss with a next phase rises again: full HP of the new phase,
## no Block or statuses carried over, and a fresh action list from this turn.
func advance_phase(foe: EnemyCombatant) -> void:
	var previous := foe.definition
	var next := previous.next_phase
	foe.definition = next
	foe.selected_turn = -1
	foe.hp = next.max_hp
	foe.block = 0
	foe.status = DuelStatuses.new()
	foe.select_action(turn, rng)
	foe.resolved_intent_turn = 0
	log_event(next.phase_line if not next.phase_line.is_empty() else "%s rises again as %s." % [previous.title, next.title])
	enemy_phase_changed.emit(foe.index)


func attack_bonus_for(foe: EnemyCombatant, effect_index: int = 0) -> int:
	if foe == null or foe.action(effect_index) != EnemyDefinition.Action.ATTACK:
		return 0
	var bonus := modifier_amount(BossModifierData.Effect.ATTACK_BONUS)
	return bonus + (foe.definition.low_health_attack_bonus if foe.hp * 2 < foe.definition.max_hp else 0)


func intent_amount_for(foe: EnemyCombatant, effect_index: int = 0) -> int:
	return foe.base_amount(effect_index) + attack_bonus_for(foe, effect_index) if foe else 0


# --- Tricks ------------------------------------------------------------------------------
# Trick rules live with the reusable trick prefab; these methods expose combat commands.

func can_use(trick: TrickDefinition) -> bool:
	return Trick.can_use(self, trick)


func use_skill(trick: TrickDefinition) -> void:
	Trick.use_skill(self, trick)


func cancel_target() -> void:
	Trick.cancel_target(self)


func valid_target(hand_slot: bool, i: int) -> bool:
	return Trick.valid_target(self, hand_slot, i)


func target(hand_slot: bool, i: int) -> void:
	Trick.target(self, hand_slot, i)


func trick_cost(trick: TrickDefinition) -> int:
	return Trick.trick_cost(self, trick)


func assign_tricks(selection: Array[TrickDefinition]) -> bool:
	if trick_loadout_locked or state not in [State.COMBAT_START, State.PLAYER_PREPARATION, State.SELECT_SKILL_TARGET, State.VICTORY, State.DEFEAT]:
		return false
	var limited := Trick.limit_loadout(selection, max_trick)
	if limited.size() != selection.size():
		return false
	cancel_target()
	tricks = limited
	return true


# --- Forecasts ---------------------------------------------------------------------------

func preview_sequence(start_index: int) -> SequencePreview:
	var preview := SequencePreview.new()
	preview.chambers = clockwise_chambers(start_index)
	var initial := ForecastBranch.new()
	initial.prior = previous
	for chamber in ammo.chambers:
		initial.remaining.append(preview_definition(chamber))
	var branches: Array[ForecastBranch] = [initial]
	for index in preview.chambers:
		var original := initial.remaining[index]
		preview.categories.append(original.category if original else BulletDefinition.Category.MISFIRE)
		var next_branches: Array[ForecastBranch] = []
		for branch in branches:
			next_branches.append_array(forecast_shot(branch, index))
		branches = next_branches
	for branch in branches:
		var activations := forecast_combos(branch.fired)
		if not activations.is_empty():
			preview.any_combo_chance += branch.probability
		for combo in activations:
			preview.combo_chances[combo] = preview.combo_chances.get(combo, 0.0) + branch.probability
		if null in branch.fired or JAMMED_ROUND in branch.fired:
			preview.misfire_chance += branch.probability
	return preview


## A transmutation can change a later shot. Enumerate its equally likely targets
## without drawing from the duel RNG or executing damage and other effects.
func forecast_shot(branch: ForecastBranch, index: int) -> Array[ForecastBranch]:
	var next := ForecastBranch.new()
	next.remaining.assign(branch.remaining)
	next.fired.assign(branch.fired)
	next.probability = branch.probability
	var bullet := next.remaining[index]
	next.remaining[index] = null
	next.fired.append(bullet)
	if bullet == JAMMED_ROUND:
		next.prior = branch.prior
		return [next]
	next.prior = bullet if bullet and bullet.effect != BulletDefinition.Effect.COPY else branch.prior
	var source := bullet
	if bullet and bullet.effect == BulletDefinition.Effect.COPY:
		source = branch.prior
	if source == null or source.effect != BulletDefinition.Effect.TRANSMUTE:
		return [next]
	var targets: Array[int] = []
	for slot in next.remaining.size():
		if next.remaining[slot] and next.remaining[slot] != JAMMED_ROUND:
			targets.append(slot)
	if targets.is_empty():
		return [next]
	var outcomes: Array[ForecastBranch] = []
	for slot in targets:
		var outcome := ForecastBranch.new()
		outcome.remaining.assign(next.remaining)
		outcome.remaining[slot] = EffectResolver.WILD
		outcome.fired.assign(next.fired)
		outcome.prior = next.prior
		outcome.probability = next.probability / targets.size()
		outcomes.append(outcome)
	return outcomes


func forecast_combos(fired: Array[BulletDefinition]) -> Array[ComboDefinition]:
	var activations: Array[ComboDefinition] = []
	var forecast := ComboResolver.new()
	forecast.definitions = combos.definitions
	for i in fired.size():
		var bullet := fired[i]
		var shot := ShotRecord.new()
		shot.shot_id = i + 1
		shot.misfire = bullet == null or bullet == JAMMED_ROUND
		shot.jammed = bullet == JAMMED_ROUND
		shot.category = BulletDefinition.Category.MISFIRE if shot.misfire else bullet.category
		var candidate := forecast.record_candidate(shot)
		if forecast.claim(candidate):
			activations.append(candidate.combo)
	return activations


# --- Logging -----------------------------------------------------------------------------

func log_combo(combo: ComboDefinition, shot: ShotRecord) -> void:
	combo_resolved.emit(combo)
	combo_triggered.emit(combo.title)
	var record_names := PackedStringArray()
	for category in shot.matched_categories:
		record_names.append("Empty" if category == BulletDefinition.Category.MISFIRE else BulletDefinition.Category.keys()[category].capitalize())
	log_event("T%d shot %d | %s | %s. %s" % [turn, shot.shot_id, combo.title, " -> ".join(record_names), combo.description])


func log_volley() -> void:
	var categories := PackedStringArray()
	for shot in combos.recent:
		categories.append(("Jam" if shot.jammed else "Dry fire") if shot.misfire else BulletDefinition.Category.keys()[shot.category].capitalize())
	var activations := PackedStringArray()
	for shot in combos.recent:
		if shot.combo:
			activations.append(shot.combo.title)
	log_event("T%d | Volley [%s] | %s" % [turn, " -> ".join(categories), ", ".join(activations) if activations else "No combo"])


# --- Multi-enemy targeting -------------------------------------------------------------

func living_enemies() -> Array[EnemyCombatant]:
	var living: Array[EnemyCombatant] = []
	for foe in enemies:
		if foe.alive:
			living.append(foe)
	return living


func all_defeated() -> bool:
	for foe in enemies:
		if foe.alive:
			return false
	return true


func first_living_enemy() -> EnemyCombatant:
	for foe in enemies:
		if foe.alive:
			return foe
	return null


func first_living_index() -> int:
	for foe in enemies:
		if foe.alive:
			return foe.index
	return -1


func has_enemy(index: int) -> bool:
	return index >= 0 and index < enemies.size()


func target_alive() -> bool:
	return has_enemy(target_index) and enemies[target_index].alive


func targeted_enemy() -> EnemyCombatant:
	return enemies[target_index] if has_enemy(target_index) else null


## Targets may change before any shot: during preparation, while choosing a
## Trick target, before the volley starts, and between shots of a volley.
func can_select_enemy(index: int) -> bool:
	if not has_enemy(index) or not enemies[index].alive or resolving_shot:
		return false
	return state in [State.PLAYER_PREPARATION, State.SELECT_SKILL_TARGET, State.SPINNING, State.SHOT_RESOLUTION]


func select_enemy(index: int) -> bool:
	if not can_select_enemy(index):
		return false
	var changed_target := index != target_index
	target_index = index
	awaiting_target = false
	if changed_target:
		log_event("Target · %s" % enemies[index].definition.title)
	target_changed.emit(index)
	changed.emit()
	return true


## The selected enemy fell with shots left. A single survivor is the only legal
## target, so it is selected automatically; otherwise the volley pauses.
func require_retarget() -> void:
	var living := living_enemies()
	if living.size() == 1:
		target_index = living[0].index
		target_changed.emit(target_index)
		return
	awaiting_target = true
	target_required.emit()


## Reads the intent presentation of a specific enemy without changing combat.
func describe_enemy(index: int, executed: Dictionary[StringName, bool]) -> Array[EnemyIntentData]:
	return EnemyIntentData.from_enemy(self, enemies[index] if has_enemy(index) else null, executed)
