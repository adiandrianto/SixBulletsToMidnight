class_name TownHub
extends Control

signal contract_selected(contract: BountyData)
signal treatment_requested(treatment: TreatmentData)
signal loadout_changed
signal gunsmith_opened(shop: Gunsmith)
var chosen_contract: BountyData

const Loadout := preload("res://run/town/loadout.gd")
const TOWN_INTRO := preload("uid://dyfnmgitfhw34") # res://sounds/music/hideout_intro.ogg
const TOWN_LOOP := preload("uid://bw4gs8u4qmfn5")  # res://sounds/music/hideout_loop.ogg

enum Service { BOARD, DOCTOR, GUNSMITH, LOADOUT }
const SERVICES: Array[PackedScene] = [
	preload("uid://cykjsi76vneyp"),  # res://run/bounty_board.tscn
	preload("uid://dstdqgcqq6v0p"),  # res://run/town/doctor.tscn
	preload("uid://du1ksdu2708e2"),  # res://run/town/gunsmith.tscn
	preload("res://run/town/loadout.tscn"),
]

@onready var start_hunt: Button = %StartHunt
@onready var navigation: TabBar = %Navigation
@onready var navigation_row: HBoxContainer = $NavigationRow
@onready var hud: RunHUD = %RunHUD
@onready var pages: Control = %Pages
@onready var animation: AnimationPlayer = $AnimationPlayer
@onready var audio_player: AudioStreamPlayer = %AudioPlayer

var services: Container
var current_page: Control
var current_service: int:
	get: return current_page.get_index() if current_page else -1
var _service_tabs: Array[int] = []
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
	audio_player.stream = make_town_hub_music()
	audio_player.play()
	
	for tab in navigation.tab_count:
		if not navigation.is_tab_disabled(tab):
			_service_tabs.append(tab)
	navigation.tab_changed.connect(_on_navigation_tab_changed)
	start_hunt.pressed.connect(_start_hunt)
	animation.animation_finished.connect(func(_clip: StringName): finish_slide())

var trick_collection: Collection
var data: RunData
var offers: Array[BountyData]
var leader: BountyData
var can_purchase: Callable

func make_town_hub_music() -> AudioStreamInteractive:
	var intro := TOWN_INTRO.duplicate() as AudioStreamOggVorbis
	var main_loop := TOWN_LOOP.duplicate() as AudioStreamOggVorbis
	intro.loop = false
	main_loop.loop = true
	main_loop.loop_offset = 0.0
	var music := AudioStreamInteractive.new()
	music.clip_count = 2
	music.set_clip_name(0, &"Intro")
	music.set_clip_name(1, &"Loop")
	music.set_clip_stream(0, intro)
	music.set_clip_stream(1, main_loop)
	music.set_clip_auto_advance(0, AudioStreamInteractive.AUTO_ADVANCE_ENABLED)
	music.set_clip_auto_advance_next_clip(0, 1)
	music.add_transition(0, 1, AudioStreamInteractive.TRANSITION_FROM_TIME_END,
		AudioStreamInteractive.TRANSITION_TO_TIME_START, AudioStreamInteractive.FADE_DISABLED, 0.0)
	return music
	
func display(run_data: RunData, available: Array[BountyData], boss: BountyData, treatment_check: Callable) -> void:
	data = run_data
	offers = available
	leader = boss
	can_purchase = treatment_check
	_choose_contract(null)
	hud.display(data)
	select_service(Service.BOARD)

func select_service(service: int) -> void:
	if service < 0 or service >= _service_tabs.size():
		return
	var tab := _service_tabs[service]
	if navigation.current_tab == tab:
		_on_navigation_tab_changed(tab)
	else:
		navigation.current_tab = tab

func _on_navigation_tab_changed(tab: int) -> void:
	var service := _service_tabs.find(tab)
	if data and service >= 0 and service < pages.get_child_count() and service != current_service:
		open_service(service)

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
		elif board.card.bounty:
			# Opening the board picks the first huntable contract it shows.
			board.select(board.card.bounty)
	elif service is Loadout:
		service.display(data, trick_collection)
		service.changed.connect(_loadout_changed)
	elif service is Gunsmith:
		gunsmith_opened.emit(service as Gunsmith)
	elif service is Doctor:
		var doctor := service as Doctor
		doctor.treatment_requested.connect(treatment_requested.emit)
		doctor.refresh(data, can_purchase)

func _choose_contract(target: BountyData) -> void:
	chosen_contract = target if target and data.can_hunt(target) else null
	var needs_ammo_change := not data.has_valid_ammo_count()
	start_hunt.text = "Pack ammo" if needs_ammo_change else "Start Hunt"
	start_hunt.disabled = chosen_contract == null or needs_ammo_change
	if needs_ammo_change:
		start_hunt.tooltip_text = "Pack %d to %d rounds in the Bandolier to start a hunt." % [BountyRun.MIN_POUCH, data.pouch_capacity]
		return
	start_hunt.tooltip_text = "Hunt %s" % data.encounter_name(chosen_contract) if chosen_contract else "Take a contract at the bounty board first."

func _loadout_changed() -> void:
	_choose_contract(chosen_contract)
	loadout_changed.emit()

func _start_hunt() -> void:
	if chosen_contract and data.can_hunt(chosen_contract) and data.has_valid_ammo_count():
		contract_selected.emit(chosen_contract)
	else:
		_choose_contract(null)

func refresh_stats() -> void:
	_choose_contract(chosen_contract)
	hud.display(data)
	var service := services.get_child(0)
	if service is Doctor:
		(service as Doctor).refresh(data, can_purchase)
	elif service is Gunsmith:
		(service as Gunsmith).refresh()
