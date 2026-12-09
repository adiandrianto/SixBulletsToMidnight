class_name PlaytestAction
extends RefCounted
## A command a real player could issue. The driver validates every action
## with the same checks the UI uses before applying it to the Duel.

enum Kind { SPIN, SELECT_ENEMY, TRICK }

var kind := Kind.SPIN
var enemy_index := -1
var trick: TrickDefinition
## Each target is (1 for a reserve slot / 0 for a chamber, index).
var targets: Array[Vector2i] = []

static func spin() -> PlaytestAction:
	return PlaytestAction.new()

static func select(index: int) -> PlaytestAction:
	var action := PlaytestAction.new()
	action.kind = Kind.SELECT_ENEMY
	action.enemy_index = index
	return action

static func use(definition: TrickDefinition, picks: Array[Vector2i]) -> PlaytestAction:
	var action := PlaytestAction.new()
	action.kind = Kind.TRICK
	action.trick = definition
	action.targets = picks
	return action

func describe() -> String:
	match kind:
		Kind.SELECT_ENEMY:
			return "target %d" % enemy_index
		Kind.TRICK:
			return "%s %s" % [trick.title, str(targets)]
	return "spin"
