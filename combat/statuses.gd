class_name DuelStatuses
extends RefCounted

# Each combatant owns a separate instance. Dispatch at its turn boundary.
const BURN_RULE := "Burn deals damage equal to its stacks, consuming Block first. Stacks halve, rounded down, even if Block absorbs all damage."
const POISON_RULE := "Poison deals HP damage equal to its stacks, ignoring and preserving Block. Then it loses 1 stack."
const TOOLTIP := "Statuses tick at the start of the hunter's turn or before enemies act. Burn resolves first.\n" + BURN_RULE + "\n" + POISON_RULE + "\nCounter retaliates once when attacked and expires after the opposing attack window. Loaded boosts the next bullet. Insurance requires redesign and has no active effect. Free Trick waives the cost of the next completed Trick."

var burn := 0
var poison := 0
var counter := 0
var loaded := 0
var insurance := false
var free_trick := false

func labels(include_poison := true, include_burn := true) -> PackedStringArray:
	var active := PackedStringArray()
	if burn and include_burn:
		active.append("Burn %d" % burn)
	if poison and include_poison:
		active.append("Poison %d" % poison)
	if counter:
		active.append("Counter %d" % counter)
	if loaded:
		active.append("Loaded +%d%%" % loaded)
	if insurance:
		active.append("Insured")
	if free_trick:
		active.append("Free Trick")
	# One blank entry keeps the label's line height when nothing is active;
	# it is never mixed with real entries, so joins never start with a separator.
	if active.is_empty():
		active.append("")
	return active

static func burn_after_tick(stacks: int) -> int:
	return stacks >> 1

## Total damage potential before Block or a target's death.
static func burn_potential(stacks: int) -> int:
	var total := 0
	while stacks > 0:
		total += stacks
		stacks = burn_after_tick(stacks)
	return total

static func poison_potential(stacks: int) -> int:
	return (stacks * (stacks + 1)) >> 1
