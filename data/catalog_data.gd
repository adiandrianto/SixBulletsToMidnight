class_name CatalogData
extends Resource

## Everything the game can offer, edited in the Inspector (data/catalog.tres).
## DuelCatalog exposes it to code. Adding a bullet, trick, revolver or enemy
## means adding it here; no script changes are needed.

@export var revolvers: Array[RevolverData] = []
## Bullets the shop, rewards and unlocks draw from, in display order.
@export var bullets: Array[BulletDefinition] = []
## The four Tricks every hunter starts with, in slot order.
@export var starting_tricks: Array[TrickDefinition] = []
## Tricks unlocked by beating chapter bosses.
@export var unlockable_tricks: Array[TrickDefinition] = []
## Workbench encounter order.
@export var enemies: Array[EnemyDefinition] = []
@export var starting_pouch: PouchDefinition

@export_group("Named tricks")
## Referenced by rules and the tutorial.
@export var speed_loader: TrickDefinition
@export var fan_the_hammer: TrickDefinition
@export var wild_card: TrickDefinition
@export var steady_hand: TrickDefinition
@export var grease: TrickDefinition
@export_group("")


## Problems that would make lookups ambiguous or empty. Empty when valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if revolvers.is_empty():
		problems.append("no revolvers")
	if starting_pouch == null:
		problems.append("no starting pouch")
	var seen := {}
	for revolver in revolvers:
		if revolver == null:
			problems.append("empty revolver slot")
		elif seen.has(revolver.id):
			problems.append("duplicate revolver id %s" % revolver.id)
		else:
			seen[revolver.id] = true
	seen.clear()
	for bullet in bullets:
		if bullet == null:
			problems.append("empty bullet slot")
		elif seen.has(bullet.id):
			problems.append("duplicate bullet id %d" % bullet.id)
		else:
			seen[bullet.id] = true
	seen.clear()
	for trick in starting_tricks:
		if trick == null:
			problems.append("empty starting trick slot")
		elif seen.has(trick.get_id()):
			problems.append("duplicate starting trick %s" % trick.get_id())
		else:
			seen[trick.get_id()] = true
	for enemy in enemies:
		if enemy == null:
			problems.append("empty enemy slot")
		else:
			for problem in enemy.validate():
				problems.append("%s: %s" % [enemy.title, problem])
	return problems
