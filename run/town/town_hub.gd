class_name TownHub
extends Control

signal contract_selected(contract: BountyData)
signal treatment_requested(treatment: TreatmentData)
signal gunsmith_opened(shop: Gunsmith)
var chosen_contract: BountyData

enum Service { BOARD, DOCTOR, GUNSMITH, LOADOUT }
const SERVICES: Array[PackedScene] = [
	preload("uid://cykjsi76vneyp"),  # res://run/bounty_board.tscn
	preload("uid://dstdqgcqq6v0p"),  # res://run/town/doctor.tscn
	preload("uid://du1ksdu2708e2"),  # res://run/town/gunsmith.tscn
	preload("uid://dqltfy7qxln1d"),  # res://run/town/ammunition_pouch.tscn
	preload("uid://qwf38iva3ym7"),  # res://trinkets/trinket_inventory.tscn
]

@onready var start_hunt: Button = %StartHunt
@onready var navigation: TabBar = %Navigation
@onready var navigation_row: HBoxContainer = $NavigationRow
@onready var hud: RunHUD = %RunHUD
@onready var pages: Control = %Pages
@onready var animation: AnimationPlayer = $AnimationPlayer
var services: Container
var current_page: Control
var outgoing: Control
var slide_direction := 1
var slide_progress: float:
	set(value):
		slide_progress = value
		if outgoing:
			var distance := pages.size.x * slide_direction
			outgoing.position.x = distance * value
			current_page.position.x = distance * (value - 1.0)

func _ready() -> void:
	navigation.tab_changed.connect(open_service)
	start_hunt.pressed.connect(_start_hunt)
	animation.animation_finished.connect(func(_clip: StringName): finish_slide())

var data: RunData
var offers: Array[BountyData]
var leader: BountyData
var can_purchase: Callable

func display(run_data: RunData, available: Array[BountyData], boss: BountyData, treatment_check: Callable) -> void:
	data = run_data
	offers = available
	leader = boss
	can_purchase = treatment_check
	_choose_contract(null)
	hud.display(data)
	open_service(Service.BOARD)

func finish_slide() -> void:
	if outgoing:
		outgoing.hide()
		for child in outgoing.get_children():
			child.get_parent().remove_child(child)
			child.queue_free()
		outgoing = null
	current_page.position.x = 0

func open_service(index: int) -> void:
	if animation.is_playing():
		animation.stop()
		finish_slide()
	outgoing = current_page
	current_page = pages.get_child(index)
	services = current_page
	current_page.show()
	add_service(SERVICES[index])
	if index == Service.LOADOUT:
		add_service(SERVICES[4])
	if outgoing:
		outgoing.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		outgoing.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		current_page.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
		current_page.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
		slide_direction = signi(index - outgoing.get_index()) * -1
		slide_progress = 0
		animation.play(&"slide")

func add_service(scene: PackedScene) -> void:
	var service := scene.instantiate() as Control
	service.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if service is PanelContainer:
		(service as PanelContainer).theme_type_variation = &"Bare"
	services.add_child(service)
	if service is BountyBoard:
		var board := service as BountyBoard
		board.display(data, offers, leader)
		board.contract_selected.connect(_choose_contract)
		if chosen_contract:
			board.preview(chosen_contract)
			board.mark_chosen(chosen_contract)
	elif service is AmmunitionPouch:
		(service as AmmunitionPouch).display(data.pouch)
	elif service is Gunsmith:
		gunsmith_opened.emit(service as Gunsmith)
	elif service is TrinketInventory:
		(service as TrinketInventory).display(data)
	elif service is Doctor:
		var doctor := service as Doctor
		doctor.treatment_requested.connect(treatment_requested.emit)
		doctor.refresh(data, can_purchase)

func _choose_contract(target: BountyData) -> void:
	chosen_contract = target if target and data.can_hunt(target) else null
	start_hunt.disabled = chosen_contract == null
	start_hunt.tooltip_text = "Hunt %s" % data.encounter_enemy(chosen_contract).title if chosen_contract else "Take a contract at the bounty board first."

func _start_hunt() -> void:
	if chosen_contract and data.can_hunt(chosen_contract):
		contract_selected.emit(chosen_contract)
	else:
		_choose_contract(null)

func refresh_stats() -> void:
	hud.display(data)
	var service := services.get_child(0)
	if service is Doctor:
		(service as Doctor).refresh(data, can_purchase)
	elif service is Gunsmith:
		(service as Gunsmith).refresh()
