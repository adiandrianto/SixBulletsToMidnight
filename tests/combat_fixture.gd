extends RefCounted
## Shared test setup for CombatScreen.
##
## The screen launches a duel in _ready and normally waits for the "PLAYER TURN"
## banner before entering PLAYER_PREPARATION. Tests that act on the next frame
## must disable the banner before the screen enters the tree.

const SCENE := preload("uid://7vp1qae610lr")  # res://ui/combat_screen.tscn

## Returns a CombatScreen already in PLAYER_PREPARATION. With instant = true the
## spin animation is skipped too, so spin() resolves the whole volley at once.
static func create(root: Node, instant := true) -> CombatScreen:
	var screen := SCENE.instantiate() as CombatScreen
	screen.turn_banner_seconds = 0.0
	if instant:
		screen.spin_seconds = 0.0
	root.add_child(screen)
	return screen
