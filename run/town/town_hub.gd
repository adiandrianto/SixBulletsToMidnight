class_name TownHub
extends Control

signal contract_selected(contract: BountyData)
signal treatment_requested(treatment: TreatmentData)
signal gunsmith_opened(shop: Gunsmith)
## Save the town and go back to the Hideout; Continue Campaign resumes here.
signal menu_requested

enum Service { BOARD, DOCTOR, GUNSMITH, POUCH, TRINKETS }
const SERVICES: Array[PackedScene] = [
	preload("uid://cykjsi76vneyp"),  # res://run/bounty_board.tscn
	preload("uid://dstdqgcqq6v0p"),  # res://run/town/doctor.tscn
	preload("uid://du1ksdu2708e2"),  # res://run/town/gunsmith.tscn
	preload("uid://dqltfy7qxln1d"),  # res://run/town/ammunition_pouch.tscn
	preload("uid://qwf38iva3ym7"),  # res://trinkets/trinket_inventory.tscn
]

@onready var navigation: TabBar = %Navigation
@onready var services: Container = %ServiceContainer
@onready var hud: RunHUD = %RunHUD

var data: RunData
var offers: Array[BountyData]
var leader: BountyData
var can_purchase: Callable

func display(run_data: RunData, available: Array[BountyData], boss: BountyData, treatment_check: Callable) -> void:
	data = run_data
	offers = available
	leader = boss
	can_purchase = treatment_check
	hud.display(data)
	if not has_node("%MenuButton"):
		add_menu_button()
	open_service(Service.BOARD)
	navigation.tab_changed.connect(open_service)

## "Hideout" at the end of the service tabs, on the same row so the layout
## keeps its height.
func add_menu_button() -> void:
	var row := HBoxContainer.new()
	row.name = "NavigationRow"
	navigation.add_sibling(row)
	row.owner = self
	navigation.reparent(row, false)
	navigation.owner = self
	navigation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var menu := Button.new()
	menu.name = "MenuButton"
	menu.text = "Hideout"
	menu.tooltip_text = "Save and return to the Hideout. Continue Campaign resumes here."
	menu.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(menu)
	menu.owner = self
	menu.unique_name_in_owner = true
	menu.pressed.connect(menu_requested.emit)

func open_service(index: int) -> void:
	if services.get_child_count():
		var previous := services.get_child(0)
		if previous is BountyBoard:
			(previous as BountyBoard).contract_selected.disconnect(contract_selected.emit)
		elif previous is Doctor:
			(previous as Doctor).treatment_requested.disconnect(treatment_requested.emit)
		services.remove_child(previous)
		previous.queue_free()
	var service := SERVICES[index].instantiate()
	# The service panel already draws the frame; services sit flush inside it.
	if service is PanelContainer:
		(service as PanelContainer).theme_type_variation = &"Bare"
	services.add_child(service)
	if service is BountyBoard:
		var board := service as BountyBoard
		board.display(data, offers, leader)
		board.contract_selected.connect(contract_selected.emit)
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

func refresh_stats() -> void:
	hud.display(data)
	var service := services.get_child(0)
	if service is Doctor:
		(service as Doctor).refresh(data, can_purchase)
	elif service is Gunsmith:
		(service as Gunsmith).refresh()
