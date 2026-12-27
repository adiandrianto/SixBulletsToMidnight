extends RefCounted
## The bust shown on a bounty poster, cut from the enemy's combat sprite.
## An enemy whose own `portrait` is set (anything but the shared silhouette)
## keeps it, so custom poster art can be added per enemy at any time.

const RegularArt := preload("res://ui/combat/regular_enemy_art.gd")
const SILHOUETTE := preload("uid://drg1mkpdwkm52")  # res://assets/icons/bounty_portrait_01.png
## The gunslinger every elite uses in combat until elites get their own sprites.
const ELITE_ART := preload("uid://co4g25d6r10hx")
## Poster cut-out in sprite pixels: head and shoulders, centred on the figure.
const BUST_SIZE := 52
const BUST_TOP := 2


static func for_contract(contract: BountyData, enemy: EnemyDefinition, run: RunData) -> Texture2D:
	if enemy.portrait != SILHOUETTE or run == null:
		return enemy.portrait
	var sprite := enemy.pose_idle
	if sprite == null and enemy.tier == EnemyDefinition.Tier.NORMAL:
		var poses: Dictionary = RegularArt.for_encounter(run, contract).get(0, {})
		sprite = poses.get(&"idle")
	elif sprite == null and enemy.tier == EnemyDefinition.Tier.ELITE:
		sprite = ELITE_ART
	if sprite == null:
		return enemy.portrait
	var bust := AtlasTexture.new()
	bust.atlas = sprite
	bust.region = Rect2(floorf((sprite.get_width() - BUST_SIZE) * 0.5), BUST_TOP, BUST_SIZE, BUST_SIZE)
	return bust
