extends Button

const E := BulletDefinition.Effect
const ATTRIBUTES := {
	E.DAMAGE: "Attack", E.BLOCK: "Guard", E.HEAL: "Recovery", E.DOUBLE_HIT: "Double hit",
	E.LUCKY: "Damage range", E.COUNTER: "Block / Counter", E.LOAD: "Next shot boost",
	E.COPY: "Copied effect bonus", E.POISON: "Poison stacks", E.BURN: "Burn stacks",
}

static func groups(pouch: Array[BulletDefinition]) -> Array[Dictionary]:
	var seen := {}
	var result: Array[Dictionary] = []
	for slot in pouch.size():
		var bullet := pouch[slot]
		if not RunData.supports_engraving(bullet):
			continue
		var key := Vector2i(bullet.id, RunData.engraving(bullet))
		if not seen.has(key):
			seen[key] = {"slot": slot, "count": 0}
			result.append(seen[key])
		seen[key].count += 1
	return result

func display(bullet: BulletDefinition, count: int, reward := false) -> void:
	var level := RunData.engraving(bullet)
	disabled = not RunData.can_engrave(bullet)
	toggle_mode = not reward
	$Title.text = bullet.title.trim_suffix(" Round")
	$Count.text = "×%d" % count
	$Icon.texture = BulletPresentation.side_art(bullet)
	$Rarity.text = BulletPresentation.rarity(bullet).to_upper()
	$Attribute.text = ATTRIBUTES[bullet.effect]
	$Progress.text = "%s   Level %d/2" % [["◇ ◇", "◆ ◇", "◆ ◆"][level], level]
	$Before.text = value(bullet)
	$After.text = value(RunData.boosted_round(bullet, 1)) if not disabled else "MAX"
	$Action.text = "MAX LEVEL" if disabled else ("ENGRAVE" if reward else "SELECT")
	$Strip.visible = not disabled
	$MaxStrip.visible = disabled
	tooltip_text = "%s · %d owned at level %d" % [bullet.title, count, level]
	if bullet.effect == E.COPY:
		tooltip_text += "\nBoosts copied non-Focus effects. Loaded gains 25 percentage points per level."

func value(bullet: BulletDefinition) -> String:
	return "+%d" % bullet.amount if bullet.effect == E.COPY else BulletPresentation.effect_values(bullet)

func select(active: bool) -> void:
	if not disabled:
		set_pressed_no_signal(active)
		$Action.text = "✓ SELECTED" if active else "SELECT"
