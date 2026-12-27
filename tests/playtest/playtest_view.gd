class_name PlaytestView
extends RefCounted
## Read-only snapshot of what a real player can see on the combat screen.
##
## Bots receive only this object, never the Duel. It deliberately excludes the
## draw-pile ORDER, the RNG state and the upcoming spin. The draw pile's
## composition is included because a player can derive it from the pouch list
## and the rounds they have already seen; it is sorted so order never leaks.

class EnemyInfo:
	var index := 0
	var title := ""
	var hp := 0
	var max_hp := 0
	var block := 0
	var burn := 0
	var poison := 0
	var counter := 0
	var alive := false
	var action := EnemyDefinition.Action.ATTACK
	var amount := 0
	var hits := 1
	## Life drain and the signature hit that combos weaken, as the intent shows them.
	var drain := false
	var combo_weakens := 0

var turn := 0
var hp := 0
var max_hp := 0
var tp := 0
var max_tp := 0
var block := 0
var poison := 0
var burn := 0
var counter := 0
var loaded := 0
var free_trick := false
var volley_size := 3
var reverse_spin := false
## Steady Hand: the chamber the next volley starts from (-1 = random spin).
var steady_start := -1
var chambers: Array[BulletDefinition] = []
## Visible rounds beneath chamber jams, used to evaluate Grease and swaps.
var chamber_rounds: Array[BulletDefinition] = []
var golden: PackedInt32Array = PackedInt32Array()
var golden_multiplier := 1.0
var hand: Array[BulletDefinition] = []
var draw_count := 0
var discard_count := 0
## Rounds that the next draw can produce, as a sorted multiset.
var unseen: Array[BulletDefinition] = []
var previous: BulletDefinition
var enemies: Array[EnemyInfo] = []
var target_index := 0
var awaiting_target := false
var tricks: Array[TrickDefinition] = []
var trick_costs: Dictionary[TrickDefinition, int] = {}
var trick_usable: Dictionary[TrickDefinition, bool] = {}

static func capture(duel: Duel) -> PlaytestView:
	var view := PlaytestView.new()
	view.turn = duel.turn
	view.hp = duel.hp
	view.max_hp = duel.max_hp
	view.tp = duel.tp
	view.max_tp = duel.max_tp
	view.block = duel.block
	view.poison = duel.player_status.poison
	view.burn = duel.player_status.burn
	view.counter = duel.player_status.counter
	view.loaded = duel.player_status.loaded
	view.free_trick = duel.player_status.free_trick
	view.volley_size = duel.shots_this_turn()
	view.reverse_spin = duel.reverse_spin
	view.steady_start = duel.steady_start
	view.golden = duel.revolver.golden_indices
	view.golden_multiplier = duel.golden_multiplier
	view.previous = duel.previous
	# A jam is shown as a marker for firing forecasts, while the underlying
	# round remains visible separately for Grease and chamber manipulation.
	for chamber in duel.ammo.chambers:
		view.chambers.append(duel.preview_definition(chamber))
		view.chamber_rounds.append(duel.wild_variant(chamber.bullet.definition) if chamber.bullet and chamber.bullet.wild_card else (chamber.bullet.definition if chamber.bullet else null))
	for round in duel.ammo.hand:
		view.hand.append(round.definition if round else null)
	view.draw_count = duel.ammo.draw_pile.size()
	view.discard_count = duel.ammo.discard.size()
	# The next draw comes from the draw pile, or from the reshuffled discard.
	var source := duel.ammo.draw_pile if not duel.ammo.draw_pile.is_empty() else duel.ammo.discard
	for round in source:
		view.unseen.append(round.definition)
	view.unseen.sort_custom(func(a: BulletDefinition, b: BulletDefinition) -> bool: return a.id < b.id)
	view.target_index = duel.target_index
	view.awaiting_target = duel.awaiting_target
	# Intent rows are read the same way the UI reads them: per enemy, read-only.
	var previous_inspect := duel.inspect_index
	for foe in duel.enemies:
		var info := EnemyInfo.new()
		info.index = foe.index
		info.title = foe.definition.title
		info.hp = foe.hp
		info.max_hp = foe.definition.max_hp
		info.block = foe.block
		info.burn = foe.status.burn
		info.poison = foe.status.poison
		info.counter = foe.status.counter
		info.alive = foe.alive
		if foe.alive:
			duel.inspect_index = foe.index
			info.action = duel.focus.action() as EnemyDefinition.Action
			info.amount = duel.intent_amount
			info.hits = duel.focus.hit_count()
			if not duel.focus.selected_effects.is_empty():
				info.drain = duel.focus.selected_effects[0].drain
				info.combo_weakens = duel.focus.selected_effects[0].combo_weakens
		view.enemies.append(info)
	duel.inspect_index = previous_inspect
	for trick in Trick.limit_loadout(duel.tricks, duel.max_trick):
		view.tricks.append(trick)
		view.trick_costs[trick] = duel.trick_cost(trick)
		view.trick_usable[trick] = duel.can_use(trick)
	return view

func living() -> Array[EnemyInfo]:
	var result: Array[EnemyInfo] = []
	for info in enemies:
		if info.alive:
			result.append(info)
	return result

## Visible damage heading for the hunter this turn: attack intents of
## enemies that have not acted yet.
func incoming_damage() -> int:
	var total := 0
	for info in living():
		if info.action == EnemyDefinition.Action.ATTACK:
			total += info.amount * info.hits
	return total

func enemy_attacking() -> bool:
	return incoming_damage() > 0

func trick_of(kind: TrickDefinition.Kind) -> TrickDefinition:
	for trick in tricks:
		if trick.kind == kind:
			return trick
	return null
