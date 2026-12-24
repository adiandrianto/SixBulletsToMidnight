extends Node2D

signal finished

const CHAMBER_ART := preload("uid://behqemxiy7867")  # res://prefabs/bullet_sprite.tscn
const CLIPS := {
	TrickDefinition.Kind.SWITCHEROO: &"switcheroo",
	TrickDefinition.Kind.CHAMBER_REROLL: &"chamber_reroll",
	TrickDefinition.Kind.QUICK_LOAD: &"quick_load",
	TrickDefinition.Kind.SPEED_LOADER: &"speed_loader",
}

var artwork_nodes: Array[Node2D] = []
@onready var swap_span: Vector2 = $switcheroo/Slot2.position - $switcheroo/Slot1.position
var player: AnimationPlayer
var rig: Node2D
var slots: Array[Control] = []
var playing: bool:
	get: return rig != null

func _ready() -> void:
	for scene: Node2D in get_children():
		scene.hide()

func clear() -> void:
	if rig:
		player.stop()
		rig.hide()
		if player.animation_finished.is_connected(_on_finished):
			player.animation_finished.disconnect(_on_finished)
		for artwork in artwork_nodes:
			artwork.free()
		artwork_nodes.clear()
		rig = null
	for slot in slots:
		if slot is Reserve:
			slot.modulate.a = 1.0
		else:
			slot.show()
	slots.clear()

func play(kind: TrickDefinition.Kind, affected: Array[Control], before: Array, after: Array) -> void:
	clear()
	slots.assign(affected)
	rig = get_node(NodePath(CLIPS[kind]))
	rig.transform = Transform2D.IDENTITY
	rig.show()
	if kind == TrickDefinition.Kind.SWITCHEROO:
		# Map the authored swap distance onto the two chosen chamber centers.
		var axis := (center(slots[1]) - center(slots[0])) / swap_span.x
		rig.transform = Transform2D(axis, axis.normalized().orthogonal(), Vector2.ZERO)
	for lane in rig.get_children():
		if not lane is Node2D:
			continue
		var index := lane.get_index()
		if index >= slots.size():
			lane.hide()
			continue
		lane.show()
		var slot := slots[index]
		lane.global_position = slot.get_global_transform() * (slot.size * 0.5)
		bind_art(lane.get_node("Outgoing"), slot, before[index])
		if lane.has_node("Incoming"):
			bind_art(lane.get_node("Incoming"), slot, after[index])
		if slot is Reserve:
			slot.modulate.a = 0.0
		else:
			slot.hide()
	player.animation_finished.connect(_on_finished, CONNECT_ONE_SHOT)
	player.play(CLIPS[kind])
	player.advance(0.0)

func _on_finished(_clip: StringName) -> void:
	clear()
	finished.emit()

func center(slot: Control) -> Vector2:
	return to_local(slot.get_global_transform() * (slot.size * 0.5))

func bind_art(actor: Node2D, slot: Control, round: RoundInstance) -> void:
	actor.get_node("Preview").hide()
	if round == null:
		return
	var art: TextureRect
	if slot is Reserve:
		art = TextureRect.new()
		art.texture = BulletPresentation.side_art(round.definition)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = (slot as Reserve).stretch_mode as TextureRect.StretchMode
	else:
		var bullet := CHAMBER_ART.instantiate() as Bullet
		bullet.setup(round.definition)
		bullet.stretch_mode = (slot as TextureRect).stretch_mode
		art = bullet
	# The swap path can stretch or rotate. Match live art independently of that path.
	var artwork := Node2D.new()
	actor.add_child(artwork)
	artwork_nodes.append(artwork)
	artwork.transform = rig.transform.affine_inverse()
	artwork.add_child(art)
	art.name = "RoundArt"
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var relative := global_transform.affine_inverse() * slot.get_global_transform()
	art.size = slot.size * relative.get_scale().abs()
	art.position = -art.size * 0.5
	art.modulate = BulletPresentation.WILD_TINT if round.wild_card else Color.WHITE
	BulletPresentation.show_wild(art, round)
