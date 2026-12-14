class_name RewardChoice
extends RefCounted
## One card on the reward screen: a round, a heal, a trinket or an engraving.
## Saved in a pending reward as a short string (see save() and parse()); a bare
## round id is a round, so older saves still load.

enum Kind { AMMO, HEAL, TRINKET, ENGRAVE }

var kind := Kind.AMMO
var bullet: BulletDefinition
var trinket: TrinketData
## HP restored by a HEAL card.
var amount := 0

static func ammo(definition: BulletDefinition) -> RewardChoice:
	var choice := RewardChoice.new()
	choice.bullet = definition
	return choice

static func heal(hp: int) -> RewardChoice:
	var choice := RewardChoice.new()
	choice.kind = Kind.HEAL
	choice.amount = hp
	return choice

static func item(data: TrinketData) -> RewardChoice:
	var choice := RewardChoice.new()
	choice.kind = Kind.TRINKET
	choice.trinket = data
	return choice

static func engrave() -> RewardChoice:
	var choice := RewardChoice.new()
	choice.kind = Kind.ENGRAVE
	return choice

static func from_bullets(bullets: Array[BulletDefinition]) -> Array[RewardChoice]:
	var choices: Array[RewardChoice] = []
	for b in bullets:
		choices.append(ammo(b))
	return choices

func save() -> String:
	match kind:
		Kind.HEAL:
			return "heal:%d" % amount
		Kind.TRINKET:
			return "trinket:%s" % trinket.id
		Kind.ENGRAVE:
			return "engrave"
	return str(bullet.id)

## Null when the saved card no longer exists (a removed round or trinket).
static func parse(text: String) -> RewardChoice:
	if text == "engrave":
		return engrave()
	if text.begins_with("heal:"):
		return heal(int(text.trim_prefix("heal:")))
	if text.begins_with("trinket:"):
		var data: TrinketData = TrinketManager.ITEMS.get(StringName(text.trim_prefix("trinket:")))
		return item(data) if data else null
	var definition := DuelCatalog.bullet_by_id(text)
	return ammo(definition) if definition else null
