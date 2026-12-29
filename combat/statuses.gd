class_name DuelStatuses
extends RefCounted

# Each combatant owns a separate instance. Dispatch at its turn boundary.
## Most stacks a combatant can carry. More Poison or Burn tops it back up to
## the cap instead of adding past it (Poison's damage grows with the square of
## its stacks, so unlimited stacking snowballed).
const POISON_CAP := 7
const BURN_CAP := 10
const BURN_RULE := "Burn deals damage equal to its stacks, consuming Block first. Stacks halve, rounded down, even if Block absorbs all damage. Up to %d stacks." % BURN_CAP
const POISON_RULE := "Poison deals HP damage equal to its stacks, ignoring and preserving Block. Then it loses 1 stack. Up to %d stacks." % POISON_CAP
const TOOLTIP := "Statuses tick at the start of the hunter's turn or before enemies act. Burn resolves first.\n" + BURN_RULE + "\n" + POISON_RULE + "\nCounter retaliates once when attacked and expires after the opposing attack window. Loaded boosts the next bullet. Insurance requires redesign and has no active effect. Free Trick waives the cost of the next completed Trick."

var burn := 0
var poison := 0
var counter := 0
var loaded := 0
var insurance := false
var free_trick := false

## Adds Poison up to POISON_CAP; returns the stacks actually added.
func add_poison(amount: int) -> int:
	var before := poison
	poison = clampi(poison + maxi(amount, 0), 0, maxi(POISON_CAP, before))
	return poison - before

## Adds Burn up to BURN_CAP; returns the stacks actually added.
func add_burn(amount: int) -> int:
	var before := burn
	burn = clampi(burn + maxi(amount, 0), 0, maxi(BURN_CAP, before))
	return burn - before

func labels(include_poison := true, include_burn := true, include_counter := true) -> PackedStringArray:
	var active := PackedStringArray()
	if burn and include_burn:
		active.append("Burn %d" % burn + (" (max)" if burn >= BURN_CAP else ""))
	if poison and include_poison:
		active.append("Poison %d" % poison + (" (max)" if poison >= POISON_CAP else ""))
	if counter and include_counter:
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
