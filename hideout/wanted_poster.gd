class_name WantedPoster
extends Button

## A gang leader on the cabin wall. Who comes next stays a silhouette until the
## chapter is unlocked.
enum State { LOCKED, OPEN, PAID }

@export var locked_paper: Texture2D
@export var paid_paper: Texture2D
@export var chosen_paid_paper: Texture2D
@export var hunted_pin: Texture2D
@onready var open_paper: Texture2D = %Paper.texture
@onready var normal_pin: Texture2D = %Pin.texture

const FACE := 48
const RYE := preload("res://ui/font/Rye-Regular.ttf")
const BOLD := preload("res://ui/font/static/Bitter-Bold.ttf")
const INK := Color("4a3524")
const INK_LOCKED := Color("241a11")

var chapter: ChapterData
var state := State.LOCKED
## The poster whose notes are open below the wall.
var chosen := false:
	set(value):
		chosen = value
		update_paper()


func _ready() -> void:
	for signal_: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		signal_.connect(update_paper)


func show_chapter(data: ChapterData, number: int, status: State, hunted: bool) -> void:
	chapter = data
	state = status
	var known := state != State.LOCKED
	var enemy := data.gang_leader.enemy if data.gang_leader else null
	%Heading.text = "WANTED" if known else "CHAPTER %d" % number
	%Heading.add_theme_font_override("font", RYE if known else BOLD)
	%Heading.add_theme_font_size_override("font_size", 11 if known else 8)
	for label: Label in [%Heading, %Place]:
		label.add_theme_color_override("font_color", INK if known else INK_LOCKED)
	%Portrait.texture = face(enemy)
	%Portrait.self_modulate = Color.WHITE if known else Color.BLACK
	%Frame.self_modulate = Color.WHITE if known else Color(0.7, 0.67, 0.64)
	%Leader.text = short_name(data) if known else "???"
	%Place.text = data.town_name if known else "Locked"
	%Stamp.visible = state == State.PAID and not hunted
	%Pin.texture = hunted_pin if hunted else normal_pin
	update_paper()


static func leader_name(data: ChapterData) -> String:
	return data.gang_leader.display_name.get_slice(",", 0) if data.gang_leader else "Unknown"


## Two words fit on the paper: "Marshal Ezekiel Ash" is posted as "Ezekiel Ash".
static func short_name(data: ChapterData) -> String:
	return " ".join(leader_name(data).split(" ", false).slice(-2))


## Head and shoulders, cut from the leader's standing sprite.
static func face(enemy: EnemyDefinition) -> Texture2D:
	if not enemy or not enemy.pose_idle:
		return null
	var cut := AtlasTexture.new()
	cut.atlas = enemy.pose_idle
	cut.region = Rect2(floorf((enemy.pose_idle.get_width() - FACE) / 2.0), 3, FACE, FACE)
	return cut


func update_paper() -> void:
	if not is_node_ready():
		return
	%Highlight.visible = chosen or is_hovered() or has_focus()
	match state:
		State.LOCKED: %Paper.texture = locked_paper
		State.OPEN: %Paper.texture = open_paper
		State.PAID: %Paper.texture = chosen_paid_paper if chosen else paid_paper
