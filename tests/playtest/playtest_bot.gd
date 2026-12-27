class_name PlaytestBot
extends RefCounted
## A simulated player. Skill decides how much of the visible information the
## bot uses and how often it errs; personality decides what it values.
##
## The bot only reads a PlaytestView. Combo odds come from the production
## Duel.forecast_combos(), called on a private Duel that never starts, so the
## bot uses real combo rules without touching the live encounter.

const E := BulletDefinition.Effect
const R := ComboDefinition.Reward
const K := TrickDefinition.Kind
const Skill := PlaytestProfile.Skill
const Personality := PlaytestProfile.Personality

class Weights:
	var damage := 1.0
	var block := 1.0
	var heal := 1.0
	var tp := 1.0
	var status := 0.8
	var combo_mult := 1.0
	var combo_flat := 0.0
	var kill_bonus := 0.0
	var noise := 0.0
	var max_tricks := 0
	## Expected-value gain required per TP spent before a Trick is worth it.
	var tp_price := 1.5
	var sees_golden := true
	var sees_combos := true
	var sees_intent := true
	var smart_target := true

class Context:
	var golden: Array[bool] = []
	var golden_multiplier := 1.0
	var loaded := 0
	var previous: BulletDefinition
	var shots := 3
	var step := 1
	var target_effective := 1
	var total_effective := 1
	var incoming := 0
	## The incoming hit heals the enemy, so each point of Block counts twice.
	var drained := false
	## Damage each combo takes off the incoming hit (Midnight).
	var combo_relief := 0
	var missing_hp := 0
	var tp_room := 0
	## Steady Hand already chose the volley's first chamber (-1 = random spin).
	var fixed_start := -1
	## Fan the Hammer: block from this volley is lost before enemies act.
	var block_lost := false
	## Distinguishes cached volley values computed under different rules.
	var tag := ""

	func copy() -> Context:
		var other := Context.new()
		for property in ["golden", "golden_multiplier", "loaded", "previous", "shots", "step", "target_effective", "total_effective",
				"incoming", "drained", "combo_relief", "missing_hp", "tp_room", "fixed_start", "block_lost", "tag"]:
			other.set(property, get(property))
		return other

var profile: PlaytestProfile
var weights := Weights.new()
var rng := RandomNumberGenerator.new()
var forecaster := Duel.new()
var turn_seen := -1
var tricks_this_turn := 0
var decisions := 0
var volley_cache: Dictionary[String, float] = {}
var combo_cache: Dictionary[String, Array] = {}

func _init(player: PlaytestProfile, seed_value: int) -> void:
	profile = player
	rng.seed = seed_value
	configure()

## Frees the private forecasting Duel.
func dispose() -> void:
	if is_instance_valid(forecaster):
		forecaster.free()

func configure() -> void:
	var w := weights
	match profile.personality:
		Personality.AGGRESSIVE:
			w.damage = 1.4; w.block = 0.5; w.heal = 0.5; w.tp = 0.8; w.status = 1.0
		Personality.DEFENSIVE:
			w.damage = 0.8; w.block = 1.5; w.heal = 1.5; w.tp = 0.8; w.status = 0.6
		Personality.COMBO:
			w.combo_mult = 2.0; w.combo_flat = 3.0; w.tp = 1.0
		Personality.BALANCED:
			w.tp = 1.2
	match profile.skill:
		Skill.BEGINNER:
			w.sees_golden = false
			w.sees_intent = false
			w.smart_target = false
			# A beginner chases combos only when that is their whole personality.
			w.sees_combos = profile.personality == Personality.COMBO
			if not w.sees_combos:
				w.combo_mult = 0.0
				w.combo_flat = 0.0
			w.noise = 3.0
			w.max_tricks = 1
			w.tp_price = 0.8
		Skill.INTERMEDIATE:
			w.noise = 0.75
			w.max_tricks = 2
			w.tp_price = 1.5
		Skill.EXPERT:
			w.noise = 0.0
			w.max_tricks = 3
			w.tp_price = 2.0
			w.kill_bonus = 12.0
	if not profile.use_tricks:
		w.max_tricks = 0

# --- Decisions --------------------------------------------------------------

func decide(view: PlaytestView) -> PlaytestAction:
	decisions += 1
	if view.turn != turn_seen:
		turn_seen = view.turn
		tricks_this_turn = 0
	volley_cache.clear()
	var living := view.living()
	if living.is_empty():
		return PlaytestAction.spin()
	var wanted := choose_target(view)
	if wanted != view.target_index and (view.awaiting_target or living.size() > 1):
		return PlaytestAction.select(wanted)
	if view.awaiting_target:
		return PlaytestAction.select(wanted)
	if profile.skill == Skill.RANDOM:
		return decide_random(view)
	if tricks_this_turn < weights.max_tricks:
		var plan := best_trick(view)
		if plan:
			tricks_this_turn += 1
			return plan
	return PlaytestAction.spin()

func choose_target(view: PlaytestView) -> int:
	var living := view.living()
	if living.size() == 1:
		return living[0].index
	if profile.skill == Skill.RANDOM:
		if view.awaiting_target or rng.randf() < 0.3:
			return living[rng.randi_range(0, living.size() - 1)].index
		return view.target_index if view.enemies[view.target_index].alive else living[0].index
	if not weights.smart_target:
		return living[0].index
	var best := living[0]
	var best_score := -INF
	for info in living:
		var effective := float(info.hp + info.block)
		var threat := float(info.amount * info.hits) if info.action == EnemyDefinition.Action.ATTACK else 3.0
		var score := 0.0
		match profile.personality:
			Personality.AGGRESSIVE:
				score = -effective
			Personality.DEFENSIVE:
				score = threat * 10.0 - effective * 0.1
			_:
				score = (threat + 4.0) / maxf(1.0, effective)
		if score > best_score:
			best_score = score
			best = info
	return best.index

func decide_random(view: PlaytestView) -> PlaytestAction:
	if not profile.use_tricks or tricks_this_turn >= 3 or rng.randf() >= 0.5:
		return PlaytestAction.spin()
	var usable: Array[TrickDefinition] = []
	for trick in view.tricks:
		if view.trick_usable.get(trick, false):
			usable.append(trick)
	if usable.is_empty():
		return PlaytestAction.spin()
	tricks_this_turn += 1
	var trick := usable[rng.randi_range(0, usable.size() - 1)]
	var n := view.chambers.size()
	var loaded_slots: Array[int] = []
	var round_slots: Array[int] = []
	for i in n:
		if view.chambers[i]:
			if view.chamber_rounds[i]:
				loaded_slots.append(i)
			if view.chambers[i] != Duel.JAMMED_ROUND:
				round_slots.append(i)
	var picks: Array[Vector2i] = []
	match trick.kind:
		K.SWITCHEROO:
			if round_slots.is_empty():
				return PlaytestAction.spin()
			var a := round_slots[rng.randi_range(0, round_slots.size() - 1)]
			var b := posmod(a + (1 if rng.randi_range(0, 1) == 0 else -1), n)
			picks.assign([Vector2i(0, a), Vector2i(0, b)])
		K.QUICK_LOAD:
			var slots: Array[int] = []
			for h in view.hand.size():
				if view.hand[h]:
					slots.append(h)
			picks.assign([Vector2i(1, slots[rng.randi_range(0, slots.size() - 1)]), Vector2i(0, rng.randi_range(0, n - 1))])
		K.EJECT:
			if loaded_slots.is_empty():
				return PlaytestAction.spin()
			picks.assign([Vector2i(0, loaded_slots[rng.randi_range(0, loaded_slots.size() - 1)])])
		K.GREASE:
			var jams: Array[int] = []
			for i in n:
				if view.chambers[i] == Duel.JAMMED_ROUND:
					jams.append(i)
			if jams.is_empty():
				return PlaytestAction.spin()
			picks.assign([Vector2i(0, jams[rng.randi_range(0, jams.size() - 1)])])
		K.CHAMBER_REROLL:
			picks.assign([Vector2i(0, rng.randi_range(0, n - 1))])
		K.WILD_CARD:
			var candidates: Array[int] = []
			for i in round_slots:
				if view.chambers[i].category != BulletDefinition.Category.WILD:
					candidates.append(i)
			if candidates.is_empty():
				return PlaytestAction.spin()
			picks.assign([Vector2i(0, candidates[rng.randi_range(0, candidates.size() - 1)])])
		K.STEADY_HAND:
			picks.assign([Vector2i(0, rng.randi_range(0, n - 1))])
	return PlaytestAction.use(trick, picks)

## Select between hunts from the visible contract and packed ammunition.
static func equip_for_contract(data: RunData, career: HunterProfile, contract: BountyData) -> void:
	var jams := false
	for enemy in contract.group():
		for slot in enemy.actions:
			for move in slot.options:
				for effect in move.effects():
					if effect.action_type == EnemyDefinition.Action.JAM:
						jams = true
	var high_hits := 0
	var wilds := 0
	var attacks := 0
	for b in data.loadout_rounds():
		if b.category == BulletDefinition.Category.WILD:
			wilds += 1
		if b.category == BulletDefinition.Category.ATTACK:
			attacks += 1
			high_hits += int(b.amount >= 5)
	var scores := {
		K.SWITCHEROO: 8 + int(&"spur" in data.equipped_trinkets) * 3,
		K.CHAMBER_REROLL: 5,
		K.SPEED_LOADER: 7,
		K.WILD_CARD: 10 - mini(wilds, 3),
		K.FAN_THE_HAMMER: 9 if data.hp * 2 > data.max_hp else 6,
		K.GREASE: 12 if jams else 0,
		K.EJECT: 9 if high_hits >= 2 and attacks >= 7 else 4,
		K.REVERSE_SPIN: 9 if attacks >= 6 else 7,
		K.STEADY_HAND: 11,
	}
	var options := DuelCatalog.all_tricks().filter(func(t: TrickDefinition) -> bool:
		return t.kind != K.QUICK_LOAD and t.get_id() in career.unlocked_trick_ids)
	options.sort_custom(func(a: TrickDefinition, b: TrickDefinition) -> bool:
		return scores[a.kind] > scores[b.kind] if scores[a.kind] != scores[b.kind] else a.kind < b.kind)
	var chosen := options.slice(0, DuelCatalog.MAX_TRICKS - 1)
	# Keep the original order for the starter kit so identical seeds break ties alike.
	var ids := PackedStringArray()
	for t in DuelCatalog.all_tricks():
		if t in chosen:
			ids.append(t.get_id())
	if ids.size() < 3:
		return
	ids.insert(DuelCatalog.RELOAD_SLOT, "quick_load")
	var validated := StartingLoadout.resolve_tricks(ids, career)
	if not validated.is_empty():
		data.starting_tricks = validated

# --- Trick planning -----------------------------------------------------------

func best_trick(view: PlaytestView) -> PlaytestAction:
	var ctx := context(view)
	var base := cylinder_value(view.chambers, ctx)
	var best: PlaytestAction
	var best_gain := 0.25
	# TP that would overflow at the next regeneration is nearly free to spend.
	var overflow := 0.3 if view.tp >= view.max_tp - 1 and weights.sees_intent else 1.0
	for trick in view.tricks:
		if not view.trick_usable.get(trick, false):
			continue
		var price := float(view.trick_costs.get(trick, trick.cost)) * weights.tp_price * overflow
		for option in options_for(trick, view, ctx):
			var gain: float = option[1] - base - price
			if weights.noise > 0.0:
				gain += rng.randfn(0.0, weights.noise)
			if gain > best_gain:
				best_gain = gain
				best = PlaytestAction.use(trick, option[0])
	return best

## Every legal target choice for a Trick with the expected cylinder value after it.
func options_for(trick: TrickDefinition, view: PlaytestView, ctx: Context) -> Array:
	var out := []
	var chambers := view.chambers
	var n := chambers.size()
	match trick.kind:
		K.SWITCHEROO:
			for a in n:
				var b := (a + 1) % n
				if chambers[a] == chambers[b]:
					continue
				var swapped := swap(chambers, view.chamber_rounds, a, b)
				if swapped.is_empty():
					continue
				out.append([[Vector2i(0, a), Vector2i(0, b)] as Array[Vector2i], cylinder_value(swapped, ctx)])
		K.QUICK_LOAD:
			for h in view.hand.size():
				if view.hand[h] == null:
					continue
				for c in n:
					if chambers[c] == view.hand[h]:
						continue
					var loaded := chambers.duplicate()
					if chambers[c] != Duel.JAMMED_ROUND:
						loaded[c] = view.hand[h]
					out.append([[Vector2i(1, h), Vector2i(0, c)] as Array[Vector2i], cylinder_value(loaded, ctx)])
		K.EJECT:
			for c in n:
				if view.chamber_rounds[c]:
					var emptied := chambers.duplicate()
					if chambers[c] != Duel.JAMMED_ROUND:
						emptied[c] = null
					out.append([[Vector2i(0, c)] as Array[Vector2i], cylinder_value(emptied, ctx)])
		K.GREASE:
			for c in n:
				if chambers[c] == Duel.JAMMED_ROUND:
					var greased := chambers.duplicate()
					greased[c] = view.chamber_rounds[c]
					out.append([[Vector2i(0, c)] as Array[Vector2i], cylinder_value(greased, ctx)])
		K.SPEED_LOADER:
			var gain := mulligan_gain(view, ctx)
			if gain > 0.0:
				out.append([[] as Array[Vector2i], cylinder_value(chambers, ctx) + gain])
		K.REVERSE_SPIN:
			var flipped := ctx.copy()
			flipped.step *= -1
			out.append([[] as Array[Vector2i], cylinder_value(chambers, flipped)])
		K.FAN_THE_HAMMER:
			# One more shot, but this volley's block and the current block are lost.
			var fan := ctx.copy()
			fan.shots = mini(ctx.shots + 1, n)
			fan.block_lost = true
			fan.incoming = view.incoming_damage()
			fan.tag = "fan:"
			var lost_block := weights.block * minf(view.block, view.incoming_damage()) if weights.sees_intent else view.block * 0.6
			out.append([[] as Array[Vector2i], cylinder_value(chambers, fan) - lost_block])
		K.WILD_CARD:
			for c in n:
				var bullet := chambers[c]
				if bullet == null or bullet == Duel.JAMMED_ROUND or bullet.category == BulletDefinition.Category.WILD:
					continue
				var wild := chambers.duplicate()
				wild[c] = Duel.wild_variant(bullet)
				out.append([[Vector2i(0, c)] as Array[Vector2i], cylinder_value(wild, ctx)])
		K.STEADY_HAND:
			if ctx.fixed_start >= 0:
				return out
			for start in n:
				out.append([[Vector2i(0, start)] as Array[Vector2i], volley_at(chambers, ctx, start)])
		K.CHAMBER_REROLL:
			if view.unseen.is_empty():
				return out
			var counts: Dictionary[BulletDefinition, int] = {}
			for bullet in view.unseen:
				counts[bullet] = counts.get(bullet, 0) + 1
			for c in n:
				var expected := 0.0
				for bullet in counts:
					var rolled := chambers.duplicate()
					if chambers[c] != Duel.JAMMED_ROUND:
						rolled[c] = bullet
					expected += cylinder_value(rolled, ctx) * counts[bullet]
				out.append([[Vector2i(0, c)] as Array[Vector2i], expected / view.unseen.size()])
	return out

## Switcheroo result: rounds trade places while jams remain at their positions.
static func swap(chambers: Array[BulletDefinition], rounds: Array[BulletDefinition], a: int, b: int) -> Array[BulletDefinition]:
	var jam := Duel.JAMMED_ROUND
	var round_a: BulletDefinition = rounds[a]
	var round_b: BulletDefinition = rounds[b]
	if round_a == null and round_b == null:
		return []
	var swapped := chambers.duplicate()
	swapped[a] = jam if chambers[a] == jam else round_b
	swapped[b] = jam if chambers[b] == jam else round_a
	return swapped

## Expected improvement of the best Quick Load after a Speed Loader (the
## follow-up Quick Load is free). Sampled from the rounds the player knows are left (the
## draw-pile composition), never from the actual draw order.
func mulligan_gain(view: PlaytestView, ctx: Context) -> float:
	var quick_load := view.trick_of(K.QUICK_LOAD)
	if quick_load == null or view.unseen.size() < 2 or tricks_this_turn + 2 > weights.max_tricks:
		return 0.0
	var base := cylinder_value(view.chambers, ctx)
	var hand_size := view.hand.size()
	var current := best_quick_load(view.hand, view.chambers, ctx, base)
	var total := 0.0
	var samples := 6
	for s in samples:
		var pool := view.unseen.duplicate()
		var hand: Array[BulletDefinition] = []
		for i in mini(hand_size, pool.size()):
			hand.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
		total += best_quick_load(hand, view.chambers, ctx, base)
	# Speed Loader makes the follow-up Quick Load free.
	return total / samples - current

func best_quick_load(hand: Array[BulletDefinition], chambers: Array[BulletDefinition], ctx: Context, base: float) -> float:
	var best := 0.0
	for bullet in hand:
		if bullet == null:
			continue
		for c in chambers.size():
			if chambers[c] == bullet:
				continue
			var loaded := chambers.duplicate()
			if chambers[c] != Duel.JAMMED_ROUND:
				loaded[c] = bullet
			best = maxf(best, cylinder_value(loaded, ctx) - base)
	return best

func context(view: PlaytestView) -> Context:
	var ctx := Context.new()
	for i in view.chambers.size():
		ctx.golden.append(weights.sees_golden and i in view.golden)
	ctx.golden_multiplier = view.golden_multiplier
	ctx.loaded = view.loaded
	ctx.previous = view.previous
	ctx.shots = view.volley_size
	ctx.step = -1 if view.reverse_spin else 1
	ctx.block_lost = view.volley_size > 3
	var target := view.enemies[view.target_index] if view.target_index in range(view.enemies.size()) else null
	ctx.target_effective = target.hp + target.block if target and target.alive else 1
	ctx.total_effective = 0
	for info in view.living():
		ctx.total_effective += info.hp + info.block
	ctx.incoming = maxi(0, view.incoming_damage() - view.block)
	for info in view.living():
		if info.action == EnemyDefinition.Action.ATTACK:
			ctx.drained = ctx.drained or info.drain
			ctx.combo_relief = maxi(ctx.combo_relief, info.combo_weakens)
	ctx.missing_hp = view.max_hp - view.hp
	ctx.tp_room = view.max_tp - view.tp
	ctx.fixed_start = view.steady_start
	return ctx

# --- Evaluation ---------------------------------------------------------------

## Average volley value over the equally likely spin results.
## Value of the volley the game fires from start: start, start+1, ...
func volley_at(chambers: Array[BulletDefinition], ctx: Context, start: int) -> float:
	var n := chambers.size()
	var fired: Array[BulletDefinition] = []
	var golden: Array[bool] = []
	for offset in ctx.shots:
		var index := posmod(start + offset * ctx.step, n)
		fired.append(chambers[index])
		golden.append(ctx.golden[index])
	return volley_value(fired, golden, ctx)

func cylinder_value(chambers: Array[BulletDefinition], ctx: Context) -> float:
	if ctx.fixed_start >= 0:
		return volley_at(chambers, ctx, ctx.fixed_start)
	var n := chambers.size()
	var total := 0.0
	for start in n:
		var fired: Array[BulletDefinition] = []
		var golden: Array[bool] = []
		for offset in ctx.shots:
			var index := posmod(start + offset * ctx.step + 1, n)
			fired.append(chambers[index])
			golden.append(ctx.golden[index])
		total += volley_value(fired, golden, ctx)
	return total / n

func volley_value(fired: Array[BulletDefinition], golden: Array[bool], ctx: Context) -> float:
	var key := ctx.tag
	for i in fired.size():
		key += "%s%s," % ["j" if fired[i] == Duel.JAMMED_ROUND else ("%d/%d" % [fired[i].id, fired[i].category] if fired[i] else "0"), "g" if golden[i] else ""]
	if volley_cache.has(key):
		return volley_cache[key]
	var damage := 0.0
	var block := 0.0
	var heal := 0.0
	var tp := 0.0
	var status := 0.0
	var last_direct := 0.0
	var loaded := ctx.loaded
	var prior := ctx.previous
	for i in fired.size():
		var bullet := fired[i]
		if bullet == null or bullet == Duel.JAMMED_ROUND:
			continue
		var scale := (ctx.golden_multiplier if golden[i] else 1.0) * (1.0 + loaded / 100.0)
		loaded = 0
		var source := bullet
		if bullet.effect == E.COPY:
			if prior == null or prior.effect == E.COPY:
				continue
			source = prior
			scale = 1.0
		else:
			prior = bullet
		var direct := 0.0
		match source.effect:
			E.DAMAGE, E.JACKPOT:
				direct = source.amount * scale
			E.LUCKY:
				direct = (source.amount + source.secondary) * 0.5 * scale
			E.DOUBLE_HIT:
				direct = source.amount * scale * source.secondary
			E.BURN:
				status += DuelStatuses.burn_potential(roundi(source.amount * scale))
			E.POISON:
				status += DuelStatuses.poison_potential(roundi(source.amount * scale))
			E.BLOCK:
				block += source.amount * scale
			E.COUNTER:
				block += source.amount * scale
				if ctx.incoming > 0 or not weights.sees_intent:
					direct += source.secondary * scale
			E.HEAL, E.CLEANSE:
				heal += source.amount * scale
			E.TP:
				tp += source.amount
			E.RANDOM_TP:
				tp += (source.amount + source.secondary) * 0.5
			E.LOAD:
				loaded = source.amount
			E.TRANSMUTE:
				status += 2.0
		damage += direct
		if direct > 0.0:
			last_direct = direct
	var combo_value := 0.0
	var combo_count := 0
	if weights.sees_combos:
		for combo: ComboDefinition in forecast(fired, ctx.previous):
			combo_count += 1
			var c_damage := 0.0
			var c_block := float(combo.bonus_block)
			var c_heal := 0.0
			var c_tp := float(combo.bonus_tp)
			var c_status := 0.0
			match combo.reward:
				R.FINAL_DAMAGE: c_damage = last_direct * (combo.amount if combo.amount > 0 else 100) / 100.0
				R.DAMAGE, R.REPEAT_STATUS: c_damage = combo.amount
				R.BLOCK: c_block += combo.amount
				R.HEAL, R.CLEANSE: c_heal = combo.amount
				R.TP: c_tp += combo.amount
				R.FREE_TRICK: c_tp += 1.0
				R.PERCENTAGE_REPEAT: c_damage = last_direct * combo.amount / 100.0
				R.POISON: c_status = DuelStatuses.poison_potential(combo.amount)
				R.COUNTER:
					if ctx.incoming > 0 or not weights.sees_intent:
						c_damage = combo.amount
				R.BURN: c_status = DuelStatuses.burn_potential(combo.amount)
			combo_value += score(c_damage, c_block, c_heal, c_tp, c_status, ctx, false)
	if weights.sees_intent and ctx.combo_relief > 0:
		combo_value += weights.block * minf(combo_count * ctx.combo_relief, ctx.incoming)
	var total_damage := damage
	if ctx.block_lost:
		block = 0.0
	var value := score(damage, block, heal, tp, status, ctx, true)
	value += combo_value * weights.combo_mult + combo_count * weights.combo_flat
	if weights.kill_bonus > 0.0 and total_damage >= ctx.target_effective:
		value += weights.kill_bonus
	volley_cache[key] = value
	return value

func score(damage: float, block: float, heal: float, tp: float, status: float, ctx: Context, cap: bool) -> float:
	var w := weights
	var useful_damage := minf(damage, ctx.total_effective) if cap else damage
	var useful_block := minf(block, ctx.incoming) if w.sees_intent else block * 0.6
	var useful_heal := minf(heal, ctx.missing_hp) if w.sees_intent else heal * 0.7
	var useful_tp := minf(tp, ctx.tp_room)
	if w.sees_intent and ctx.drained:
		useful_block *= 2.0
	return w.damage * useful_damage + w.block * useful_block + 0.05 * (block - useful_block) \
		+ w.heal * useful_heal + w.tp * 2.0 * useful_tp + w.status * 0.7 * status

## Combos activated by these shots, using the production resolver rules.
func forecast(fired: Array[BulletDefinition], previous: BulletDefinition) -> Array:
	var prior := previous
	var key := ""
	for bullet in fired:
		key += "j," if bullet == Duel.JAMMED_ROUND else "%d," % Duel.combo_category(bullet, prior)
		if bullet and bullet != Duel.JAMMED_ROUND and bullet.effect != E.COPY:
			prior = bullet
	if not combo_cache.has(key):
		forecaster.previous = previous
		combo_cache[key] = forecaster.forecast_combos(fired)
	return combo_cache[key]
