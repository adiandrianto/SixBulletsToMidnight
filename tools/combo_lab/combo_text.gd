class_name ComboText
extends RefCounted
## Converts ComboDefinition fields to and from the table notation used by the
## Combo Lab:  Sequence "A → G → A"   Effect "+8 block +2 TP".
##
## Sequence letters: A Attack · G Guard · R Recovery · F Focus · S Special · W Wild · P Poison · B Burn · D Disruption · E Empty.
##   A Wild shot fills any non-E slot. Only a real empty fills E; jams break the sequence.
##   Separators are optional: "A → G", "A->G", "A > G", "A G", "A, G" and "AG" are the same.
## Effects: "+N damage", "+N block", "+N heal", "+N TP", "+final shot damage" (or
##   "+200% final shot damage": bonus = 200% of the final shot, so it hits 3× in total),
##   "+N heal & cleanse", "free trick", "+N damage & repeat status", "percentage repeat N%".
##   Extra "+N block" / "+N TP" terms become bonus block / bonus TP.

const Cat := BulletDefinition.Category
const Mode := ComboDefinition.MatchMode
const Reward := ComboDefinition.Reward
const ARROW := " → "
const LETTERS := {"A": Cat.ATTACK, "G": Cat.GUARD, "R": Cat.RECOVERY, "F": Cat.FOCUS, "S": Cat.SPECIAL, "W": Cat.WILD, "E": Cat.MISFIRE, "P": Cat.POISON, "B": Cat.BURN, "D": Cat.DISRUPTION}
const WORDS := {"ATTACK": "A", "GUARD": "G", "RECOVERY": "R", "FOCUS": "F", "SPECIAL": "S", "WILD": "W", "EMPTY": "E", "POISON": "P", "BURN": "B", "DISRUPTION": "D"}

# --- Sequence ------------------------------------------------------------------

static func sequence_of(combo: ComboDefinition) -> String:
	var parts := PackedStringArray()
	for slot in combo.pattern:
		parts.append(LETTERS.find_key(int(slot)))
	return ARROW.join(parts)

## Display text for a parse_sequence() result.
static func sequence_of_pattern(parsed: Dictionary) -> String:
	var combo := ComboDefinition.new()
	combo.pattern.assign(parsed.pattern)
	combo.match_mode = parsed.mode
	return sequence_of(combo)

## {ok, pattern: Array[int], mode, error}
static func parse_sequence(text: String) -> Dictionary:
	var source := text.strip_edges().to_upper()
	# "(exact)" from older lists is accepted and ignored: Wild now counts everywhere.
	source = source.replace("(EXACT)", "")
	for separator in ["→", "->", ">", ",", "-", "+"]:
		source = source.replace(separator, " ")
	var tokens := PackedStringArray()
	for token in source.split(" ", false):
		token = WORDS.get(token, token)
		# "AGA" typed without separators: one shot per letter.
		if token.length() > 1 and not WORDS.has(token) and token.is_valid_identifier() and token.length() <= 3:
			for letter in token:
				tokens.append(letter)
		else:
			tokens.append(token)
	if tokens.size() < 2 or tokens.size() > 3:
		return {"ok": false, "error": "Use 2 or 3 shots, e.g. A → A or A → G → A"}
	var pattern: Array[int] = []
	for token in tokens:
		if LETTERS.has(token):
			pattern.append(LETTERS[token])
		else:
			return {"ok": false, "error": "Unknown shot \"%s\". Use A G R F S W P B D E" % token}
	return {"ok": true, "pattern": pattern, "mode": Mode.ORDERED}

# --- Effect --------------------------------------------------------------------

static func effect_of(combo: ComboDefinition) -> String:
	var main := ""
	match combo.reward:
		Reward.FINAL_DAMAGE: main = "+final shot damage" if combo.amount in [0, 100] else "+%d%% final shot damage" % combo.amount
		Reward.DAMAGE: main = "+%d damage" % combo.amount
		Reward.BLOCK: main = "+%d block" % combo.amount
		Reward.HEAL: main = "+%d heal" % combo.amount
		Reward.TP: main = "+%d TP" % combo.amount
		Reward.POISON: main = "+%d Poison" % combo.amount
		Reward.COUNTER: main = "+%d Counter" % combo.amount
		Reward.BURN: main = "+%d Burn" % combo.amount
		Reward.CLEANSE: main = "+%d heal & cleanse" % combo.amount
		Reward.FREE_TRICK: main = "free trick"
		Reward.REPEAT_STATUS: main = "+%d damage & repeat status" % combo.amount
		Reward.PERCENTAGE_REPEAT: main = "percentage repeat %d%%" % combo.amount
	if combo.bonus_block:
		main += " +%d block" % combo.bonus_block
	if combo.bonus_tp:
		main += " +%d TP" % combo.bonus_tp
	return main

## {ok, reward, amount, bonus_block, bonus_tp, error}
static func parse_effect(text: String) -> Dictionary:
	var source := text.strip_edges().to_lower().replace("&", "+").replace(",", "+").replace(" and ", " + ")
	var terms := PackedStringArray()
	for term in source.split("+", false):
		if not term.strip_edges().is_empty():
			terms.append(term.strip_edges())
	if terms.is_empty():
		return {"ok": false, "error": "Describe the effect, e.g. +4 damage"}
	var number := RegEx.create_from_string("(\\d+)")
	var out := {"ok": true, "reward": -1, "amount": 0, "bonus_block": 0, "bonus_tp": 0, "error": ""}
	var cleanse := false
	var repeat_status := false
	var heal := -1
	var damage := -1
	var status_reward := -1
	var status_amount := 0
	var kinds: Array[String] = []
	for term in terms:
		var found := number.search(term)
		var n := int(found.get_string(1)) if found else -1
		var kind := ""
		if term.contains("final shot damage") or term == "final damage":
			kind = "final"
		elif term.contains("percentage repeat") or term.contains("repeat final shot"):
			kind = "percentage_repeat"
		elif term.contains("repeat status"):
			kind = "repeat_status"
		elif term.contains("cleanse"):
			kind = "cleanse"
		elif term.contains("free trick"):
			kind = "free_trick"
		elif term.contains("damage") or term.contains("dmg"):
			kind = "damage"
		elif term.contains("block") or term.contains("guard"):
			kind = "block"
		elif term.contains("heal") or term.contains("hp"):
			kind = "heal"
		elif term.ends_with("poison"):
			kind = "poison"
		elif term.ends_with("counter"):
			kind = "counter"
		elif term.ends_with("burn"):
			kind = "burn"
		elif term.contains("tp"):
			kind = "tp"
		else:
			return {"ok": false, "error": "Unknown effect \"%s\"" % term}
		if kind in ["damage", "block", "heal", "tp", "percentage_repeat", "poison", "burn", "counter"] and n < 0:
			return {"ok": false, "error": "\"%s\" needs a number" % term}
		kinds.append(kind)
		match kind:
			"cleanse": cleanse = true
			"repeat_status": repeat_status = true
			"poison", "burn", "counter":
				if status_reward != -1:
					return {"ok": false, "error": "Choose one status reward"}
				status_reward = {"poison": Reward.POISON, "burn": Reward.BURN, "counter": Reward.COUNTER}[kind]
				status_amount = n
			"heal":
				if heal >= 0:
					return {"ok": false, "error": "Only one heal amount"}
				heal = n
			"damage":
				if damage >= 0:
					return {"ok": false, "error": "Only one damage amount"}
				damage = n
			"block":
				if out.reward == -1 and kinds.size() == 1:
					out.reward = Reward.BLOCK
					out.amount = n
				else:
					out.bonus_block += n
			"tp":
				if out.reward == -1 and kinds.size() == 1:
					out.reward = Reward.TP
					out.amount = n
				else:
					out.bonus_tp += n
			"final":
				out.reward = Reward.FINAL_DAMAGE
				out.amount = n if n > 0 else 0
			"percentage_repeat":
				out.reward = Reward.PERCENTAGE_REPEAT
				out.amount = n
			"free_trick": out.reward = Reward.FREE_TRICK
	if status_reward != -1:
		for kind in kinds:
			if kind not in ["poison", "burn", "counter", "block", "tp"]:
				return {"ok": false, "error": "A status reward can only include block and TP bonuses"}
		if out.reward == Reward.BLOCK:
			out.bonus_block += out.amount
		elif out.reward == Reward.TP:
			out.bonus_tp += out.amount
		out.reward = status_reward
		out.amount = status_amount
	elif cleanse:
		out.reward = Reward.CLEANSE
		out.amount = maxi(heal, 0)
	elif repeat_status:
		out.reward = Reward.REPEAT_STATUS
		out.amount = maxi(damage, 0)
	elif heal >= 0 or damage >= 0:
		if out.reward in [Reward.BLOCK, Reward.TP]:
			# "+6 block +3 heal": damage/heal becomes the main effect, block/TP the bonus.
			if out.reward == Reward.BLOCK:
				out.bonus_block += out.amount
			else:
				out.bonus_tp += out.amount
			out.reward = -1
		if heal >= 0 and damage >= 0:
			return {"ok": false, "error": "A combo can deal damage or heal, not both"}
		if out.reward != -1:
			return {"ok": false, "error": "Too many main effects"}
		out.reward = Reward.HEAL if heal >= 0 else Reward.DAMAGE
		out.amount = heal if heal >= 0 else damage
	if out.reward == -1:
		return {"ok": false, "error": "Could not find a main effect"}
	return out

## In-game description generated from the effect.
static func describe(combo: ComboDefinition) -> String:
	var text := ""
	match combo.reward:
		Reward.FINAL_DAMAGE:
			if combo.amount in [0, 100]:
				text = "Bonus damage equal to the final matching shot's direct damage before block."
			else:
				text = "Bonus damage equal to %d%% of the final matching shot's direct damage before block (the shot deals %s its damage in total)." % [combo.amount, "%s×" % String.num(1.0 + combo.amount / 100.0, 2)]
		Reward.DAMAGE: text = "Deal %d bonus damage." % combo.amount
		Reward.BLOCK: text = "Gain %d block." % combo.amount
		Reward.HEAL: text = "Heal %d HP." % combo.amount
		Reward.TP: text = "Gain %d TP." % combo.amount
		Reward.POISON: text = "Apply %d Poison. %s" % [combo.amount, DuelStatuses.POISON_RULE]
		Reward.COUNTER: text = "Gain %d Counter. Strike back once on the next attack this turn, even if blocked." % combo.amount
		Reward.BURN: text = "Apply %d Burn. %s" % [combo.amount, DuelStatuses.BURN_RULE]
		Reward.CLEANSE: text = "Heal %d HP and cleanse all negative statuses." % combo.amount
		Reward.FREE_TRICK: text = "Your next Trick is free."
		Reward.REPEAT_STATUS: text = "Deal %d damage and repeat the middle shot's status application." % combo.amount
		Reward.PERCENTAGE_REPEAT: text = "Repeat %d%% of the final shot's damage, block, healing and statuses." % combo.amount
	var extras := PackedStringArray()
	if combo.bonus_block:
		extras.append("%d block" % combo.bonus_block)
	if combo.bonus_tp:
		extras.append("%d TP" % combo.bonus_tp)
	if not extras.is_empty():
		text += " Also gain %s." % " and ".join(extras)
	return text

## Applies sequence and effect text to a combo. Returns "" or an error message.
static func apply(combo: ComboDefinition, sequence: String, effect: String) -> String:
	var seq := parse_sequence(sequence)
	if not seq.ok:
		return "Sequence: " + seq.error
	var eff := parse_effect(effect)
	if not eff.ok:
		return "Effect: " + eff.error
	combo.pattern.assign(seq.pattern)
	combo.match_mode = seq.mode
	combo.reward = eff.reward
	combo.amount = eff.amount
	combo.bonus_block = eff.bonus_block
	combo.bonus_tp = eff.bonus_tp
	combo.description = describe(combo)
	return ""

## Rows of a pasted table: "Sequence<TAB>Combo<TAB>Effect" (tabs, | or 2+
## spaces). A header row is skipped. Returns [{sequence, title, effect}].
static func parse_table(text: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var splitter := RegEx.create_from_string("\\t+|\\s*\\|\\s*|\\s{2,}")
	for raw in text.split("\n", false):
		var line := raw.strip_edges().trim_prefix("|").trim_suffix("|").strip_edges()
		if line.is_empty() or line.begins_with("---") or line.to_lower().begins_with("sequence"):
			continue
		var cells := PackedStringArray()
		var last := 0
		for found in splitter.search_all(line):
			cells.append(line.substr(last, found.get_start() - last).strip_edges())
			last = found.get_end()
		cells.append(line.substr(last).strip_edges())
		if cells.size() >= 3:
			rows.append({"sequence": cells[0], "title": cells[1], "effect": " ".join(cells.slice(2))})
		else:
			rows.append({"sequence": line, "title": "", "effect": "", "error": "Expected 3 columns: Sequence, Combo, Effect"})
	return rows
