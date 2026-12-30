class_name Ammunition
extends RefCounted

const CHAMBER_COUNT := 6
const HAND_SIZE := 3

var chambers: Array[Chamber] = []
var hand: Array[RoundInstance] = []
var draw_pile: Array[RoundInstance] = []
var discard: Array[RoundInstance] = []
var rng: RandomNumberGenerator

func _init(pouch: Array[BulletDefinition], random: RandomNumberGenerator, revolver: RevolverData) -> void:
	rng = random
	for definition in pouch:
		draw_pile.append(RoundInstance.new(definition))
	shuffle_draw()
	for i in revolver.chamber_count:
		var chamber := Chamber.new(i, Chamber.Modifier.GOLDEN if i in revolver.golden_indices else Chamber.Modifier.NORMAL)
		chamber.bullet = draw()
		chambers.append(chamber)
	hand.resize(revolver.reserve_capacity)
	refill_hand()

func shuffle_draw() -> void:
	for i in range(draw_pile.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var bullet := draw_pile[i]
		draw_pile[i] = draw_pile[j]
		draw_pile[j] = bullet

func draw() -> RoundInstance:
	if draw_pile.is_empty():
		draw_pile.assign(discard)
		discard.clear()
		shuffle_draw()
	return null if draw_pile.is_empty() else draw_pile.pop_back()

func refill_hand() -> void:
	for i in hand.size():
		if hand[i] == null:
			hand[i] = draw()

func eject(i: int) -> void:
	var bullet := chambers[i].bullet
	chambers[i].bullet = null
	if bullet and not bullet.temporary:
		discard.append(bullet)

## Speed Loader: discard the reserve and draw a fresh hand.
func redraw_hand() -> void:
	var outgoing := hand.duplicate()
	hand.fill(null)
	# Draw from the existing piles first. Recycle outgoing rounds only if needed.
	refill_hand()
	for round in outgoing:
		if round and not round.temporary:
			discard.append(round)
	refill_hand()

func refill_chambers() -> Array[int]:
	var refilled: Array[int] = []
	for chamber in chambers:
		# Auto reload leaves jammed chambers alone.
		if not chamber.bullet and not chamber.jammed:
			chamber.bullet = draw()
			if chamber.bullet == null:
				break
			refilled.append(chamber.index)
	return refilled

func can_draw() -> bool:
	return not draw_pile.is_empty() or not discard.is_empty()

func reroll_chamber(index: int) -> bool:
	# Draw first so an exhausted pouch cannot immediately return the selected round.
	var replacement := draw()
	if replacement == null:
		return false
	eject(index)
	chambers[index].bullet = replacement
	return true

## Draw the complete cylinder before returning any outgoing rounds to the pile.
## Recycle those rounds only when the pouch runs short. Jams stay on the chambers.
func redraw_cylinder() -> Array[int]:
	var replacements: Array[RoundInstance] = []
	for chamber in chambers:
		replacements.append(draw())
	for chamber in chambers:
		eject(chamber.index)
	var loaded: Array[int] = []
	for chamber in chambers:
		var round := replacements[chamber.index]
		chamber.bullet = round if round else draw()
		if chamber.bullet:
			loaded.append(chamber.index)
	return loaded

func jammed_count() -> int:
	var count := 0
	for chamber in chambers:
		if chamber.jammed:
			count += 1
	return count

func loaded_count() -> int:
	var count := 0
	for chamber in chambers:
		if chamber.bullet:
			count += 1
	return count
