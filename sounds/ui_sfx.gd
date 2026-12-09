extends Node

## Sound effects for combat and menus (autoload "UiSfx").
## Edit cue streams and weapon players in res://sounds/sfx.tscn.
##
## Generic sounds are automatic: any Button, TabBar or ItemList inside a node in
## the "ui_sfx_scope" group plays hover/click/tab/select. A button can choose its
## own cue with set_meta("sfx", &"cue_name"), or stay silent with
## set_meta("sfx", &"") when game code plays a more specific cue instead.
## Game code plays semantic cues with UiSfx.play(&"purchase").

const SCOPE := &"ui_sfx_scope"
const VOICES := 6

@export var cues: Dictionary[StringName, UiSfxCue] = {}
@export var combat_cues: Dictionary[StringName, UiSfxCue] = {}
@export var bus := &"SFX"

var players: Array[AudioStreamPlayer] = []
var last_played: Dictionary[StringName, int] = {}
var rng := RandomNumberGenerator.new()
var next_voice := 0

func _ready() -> void:
	rng.randomize()
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = bus
		add_child(player)
		players.append(player)
	get_tree().node_added.connect(_on_node_added)

## Plays a cue by name. Unknown or unassigned cues are ignored silently.
func play(cue_name: StringName) -> void:
	if cue_name.is_empty() or not cues.has(cue_name):
		return
	var cue := cues[cue_name]
	if cue == null or cue.stream == null:
		return
	var now := Time.get_ticks_msec()
	if now - last_played.get(cue_name, -100000) < int(cue.cooldown * 1000.0):
		return
	last_played[cue_name] = now
	var player := players[next_voice]
	next_voice = (next_voice + 1) % players.size()
	cue.play_on(player, rng)

## Give each encounter its own players so pitch, polyphony and stops are local.
func create_weapon_players(context: Node) -> Node:
	var weapons := $Weapons.duplicate(0)
	context.add_child(weapons)
	return weapons

func _on_node_added(node: Node) -> void:
	if node is BaseButton or node is TabBar or node is ItemList:
		_wire.call_deferred(node as Object)

func _in_scope(node: Node) -> bool:
	var current := node
	while current:
		if current.is_in_group(SCOPE):
			return true
		current = current.get_parent()
	return false

# Untyped: the node may already be freed when this deferred call runs.
func _wire(target: Variant) -> void:
	if not is_instance_valid(target):
		return
	var node := target as Node
	if not node.is_inside_tree() or node.has_meta(&"_ui_sfx_wired") or not _in_scope(node):
		return
	node.set_meta(&"_ui_sfx_wired", true)
	if node is BaseButton:
		var button := node as BaseButton
		button.pressed.connect(func() -> void: play(button.get_meta(&"sfx", &"ui_click")))
		button.mouse_entered.connect(func() -> void:
			if not button.disabled:
				play(&"ui_hover"))
		# Clicking something unavailable answers with a dry click.
		button.gui_input.connect(func(event: InputEvent) -> void:
			var click := event as InputEventMouseButton
			if button.disabled and click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
				play(&"ui_denied"))
	elif node is TabBar:
		(node as TabBar).tab_clicked.connect(func(_tab: int) -> void: play(&"ui_tab"))
		(node as TabBar).tab_hovered.connect(func(_tab: int) -> void: play(&"ui_hover"))
	elif node is ItemList:
		(node as ItemList).item_clicked.connect(func(_i: int, _p: Vector2, _b: int) -> void: play(&"ui_select"))

## Convenience for scripts without the autoload in scope (tests, tools).
static func cue(context: Node, cue_name: StringName) -> void:
	if context and context.is_inside_tree():
		var sfx := context.get_tree().root.get_node_or_null(^"UiSfx")
		if sfx:
			sfx.play(cue_name)
