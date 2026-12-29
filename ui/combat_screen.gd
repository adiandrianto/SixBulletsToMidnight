class_name CombatScreen
extends Control

## The combat screen. It owns the scene's nodes, shows the Duel's state, and
## routes input. Presentation work lives in four components:
##   enemy_sprites  CombatEnemySprites     enemy figures, poses, outlines, hit-tests
##   hit_feedback   CombatHitFeedback      shake, flash, numbers, shields, hit-stop
##   volley         CombatVolleyPresenter  spin, shots, revolver, turn hand-off
##   dialogs        CombatDialogs          overlays and the workbench run
## Members those components own are forwarded below so existing callers keep working.

signal hit_feedback_finished
signal combat_finished(won: bool, remaining_hp: int, pouch: Array[BulletDefinition])

const Sfx := preload("uid://mbu8saa7k4j3")  # res://sounds/ui_sfx.gd
const TRICK_PREFAB := preload("uid://d5ffd3mc7w3c")  # res://prefabs/trick_prefab.tscn
const TRINKET_PREFAB := preload("uid://c1oy03ksatflk")  # res://prefabs/trinket_prefab.tscn
const ENEMY_VIEW := preload("uid://bae75p6owu3gy")  # res://ui/enemy_view.tscn
const StatusEffectsLabel := preload("uid://b0uon62v3ppxm")  # res://ui/status_effects_label.gd
const TrickFeedback := preload("uid://clloiqn1ld0po")  # res://ui/trick_round_feedback.gd
const SCENE_TINT := preload("res://ui/scene_tint.gdshader")
const ENEMY_HIT_FLASH := preload("uid://cl6v2i6kt8xlk")  # res://ui/enemy_hit_flash.gdshader
## Rounds marked by Wild Chamber.
const WILD_TINT := BulletPresentation.WILD_TINT
const DAMAGE_FONT := CombatHitFeedback.DAMAGE_FONT
const DAMAGE_FONT_SIZES := CombatHitFeedback.DAMAGE_FONT_SIZES
const DAMAGE_COLORS := CombatHitFeedback.DAMAGE_COLORS
const HIT_STOP_CLIPS := CombatHitFeedback.HIT_STOP_CLIPS
const HIT_CLIPS := CombatHitFeedback.HIT_CLIPS
const DAMAGE_CLIPS := CombatHitFeedback.DAMAGE_CLIPS
const JAMMED_ICON := CombatHitFeedback.JAMMED_ICON
const ENEMY_SPRITE_MATERIAL := CombatEnemySprites.ENEMY_SPRITE_MATERIAL
const ENEMY_HURT_TEXTURE := CombatEnemySprites.ENEMY_HURT_TEXTURE
const ENEMY_SHOOT_TEXTURE := CombatEnemySprites.ENEMY_SHOOT_TEXTURE
const REVOLVER_SHOOT_TEXTURE := CombatVolleyPresenter.REVOLVER_SHOOT_TEXTURE
const REVOLVER_FLASH_TEXTURE := CombatVolleyPresenter.REVOLVER_FLASH_TEXTURE
const ATTACK_UI_ANIMATION := CombatVolleyPresenter.ATTACK_UI_ANIMATION
const PLAYER_ACTION_STATES: Array[Duel.State] = [Duel.State.PLAYER_PREPARATION, Duel.State.SELECT_SKILL_TARGET, Duel.State.DEFEAT, Duel.State.VICTORY]

## The chapter's colour mood, set by RunManager (ChapterData.scene_tint).
var scene_tint := Color(0.5, 0.5, 0.5, 0.0)
@export_range(0.0, 2.0, 0.05) var spin_seconds := CombatMotion.length(&"wheel_spin")
@export_range(0.05, 0.5, 0.01) var chamber_step_seconds := CombatMotion.length(&"chamber_step")
## Minimum hold after a round applies Burn or Poison to a surviving enemy.
@export_range(0.0, 2.0, 0.05, "suffix:s") var status_shot_hold_seconds := CombatMotion.length(&"status_shot_hold")
@export_range(0.0, 1.0, 0.05) var shake_strength := 1.0
@export_range(0.0, 1.0, 0.05) var hit_tint_strength := 1.0
## Minimum pose times, including the initial impact. Longer combo clips play in full.
@export_range(0.0, 2.0, 0.05, "suffix:s") var enemy_hurt_seconds := 0.40
@export_range(0.0, 2.0, 0.05, "suffix:s") var enemy_attack_seconds := 0.50
@export_range(0.0, 5.0, 0.1) var enemy_reload_delay := CombatMotion.length(&"enemy_reload_wait")
@export_range(0.0, 3.0, 0.05) var turn_banner_seconds := CombatMotion.length(&"turn_banner")
## Where extra enemies of a group stand, relative to the main enemy sprite.
## Two enemies use the first offset; three use both.
@export var flank_offsets: Array[Vector2] = [Vector2(-104, 14), Vector2(104, 14)]
@export_range(0.3, 1.0, 0.05) var flank_scale := 0.8
## Seconds a defeated enemy's sprite takes to fade away in group fights.
@export_range(0.0, 2.0, 0.05, "suffix:s") var defeated_fade_seconds := CombatMotion.length(&"enemy_defeat")
## Outline the targeted enemy in single-enemy fights too (it is always the target).
@export var outline_target_in_solo := false
## Extra pause after a combo before the next shot or the enemy turn.
@export_range(0.0, 2.0, 0.05, "suffix:s") var combo_follow_up_seconds := CombatMotion.length(&"combo_follow_up")
## Hunter HP for fights launched straight from this scene (the workbench).
## Bounty fights use the run's HP instead.
@export var workbench_max_hp := 25

@export_group("Result screen")
@export_range(0.0, 5.0, 0.05, "suffix:s") var result_delay_seconds := 1.0
@export var wait_for_sounds := true
@export_range(0.0, 10.0, 0.1, "suffix:s") var max_result_wait_seconds := 3.0
@export var music_with_result := true
@export_group("")

@export var combat_cues: CombatCueSet = preload("uid://cjq78xxlpf4ym")  # res://ui/combat_cues.tres
## Category look and sound of each ammunition activation, status and Block hit.
@export var ammo_feedback_set: AmmoFeedbackSet = preload("uid://bbc1pllf1tcpo")  # res://ui/combat_feedback/ammo_feedback.tres

var enemy_views: Array[EnemyView] = []
var trinket_slots: Array[CombatTrinket] = []
var tricks: Array[Trick] = []
var result_pending := false
var result_revealed := false
var result_id := 0
var current_seed: int
var start_health: int
var contract_enemy: EnemyDefinition
## Every enemy of a configured encounter; contract_enemy is the first of them.
var contract_enemies: Array[EnemyDefinition] = []
var contract_max_hp: int
var cylinder_spin_count := 1
var completion_reported := false
## Set by the run manager; absent in standalone workbench fights.
var campaign: CampaignManager
## A practice wrapper owns completion and navigation instead of bounty results.
var practice_mode := false
var handoff_music_to_result := false
var practice_gate: Callable
var run := BountyRun.new()
var seed_source := RandomNumberGenerator.new()
var cue_feedback: CombatCueFeedback
var ammo_feedback: AmmoFeedback
var player_trail: HealthTrail
var enemy_trail: HealthTrail

var enemy_sprites := CombatEnemySprites.new(self)
var hit_feedback := CombatHitFeedback.new(self)
var opening_dialogue: ChapterIntro
var volley := CombatVolleyPresenter.new(self)
var dialogs := CombatDialogs.new(self)

@onready var turn_label: PanelContainer = %TurnLabelContainer
@onready var enemy_art: TextureRect = $Enemy
@onready var duel: Duel = $Duel
@onready var wheel: Control = %Wheel
@onready var cylinder_art: Sprite2D = %CylinderArt
@onready var first_shot_marker: AnimatedSprite2D = %FirstShotMarker
@onready var revolver_panel: TextureRect = $RevolverPanel/Visual
@onready var hud: Label = %Hud
@onready var enemy_hud: Label = %EnemyHud
@onready var player_block: Label = %PlayerBlock
@onready var enemy_block: Label = %EnemyBlock
@onready var intent: EnemyIntentRow = %Intent
@onready var enemy_status: Control = $MarginContainer/EnemyStatus
@onready var enemy_roster: HBoxContainer = %EnemyRoster
@onready var turn_count_label: Label = %TurnCount
@onready var tp_bars: Label = %TPBars
@onready var wallet: Label = %Wallet
@onready var preview: Label = %Preview
@onready var volley_hud: VolleyHud = %VolleyHud
@onready var combo_list_button: Button = %ComboList
## Pops, bursts and rings when the golden chamber fires.
var golden_feedback: GoldenShotFeedback
@onready var hint: Label = %Hint
@onready var banner: Label = %Banner
@onready var pointer: Label = %Pointer
@onready var player_effects: StatusEffectsLabel = %PlayerEffects
@onready var enemy_effects: StatusEffectsLabel = %EnemyEffects
@onready var chamber_odds: Label = %ChamberOdds
@onready var player_bar: TextureProgressBar = %PlayerBar
@onready var enemy_bar: TextureProgressBar = %EnemyBar
@onready var fire: Button = %Fire
## Last turn that opened with the bell (see toll_when_due).
var tolled_turn := -1
@onready var weapon_sfx: Node = (UiSfx as Sfx).create_weapon_players(self)
@onready var spin_sfx: AudioStreamPlayer = weapon_sfx.get_node("SpinSfx")
@onready var hand_animation: AnimationPlayer = $AnimationPlayer
@onready var spinning_hand: TextureRect = %LeftHand
@onready var shot_sfx: AudioStreamPlayer = weapon_sfx.get_node("ShotSfx")
@onready var ricochet_sfx: AudioStreamPlayer = weapon_sfx.get_node("RicochetSfx")
@onready var combo_sfx: AudioStreamPlayer = weapon_sfx.get_node("ComboSfx")
@onready var misfire_sfx: AudioStreamPlayer = weapon_sfx.get_node("MisfireSfx")
@onready var reload_sfx: AudioStreamPlayer = weapon_sfx.get_node("ReloadSfx")
@onready var enemy_shot: AudioStreamPlayer = weapon_sfx.get_node("EnemyShot")
@onready var bullet_hovered_sfx: AudioStreamPlayer = weapon_sfx.get_node("BulletHoveredSfx")
@onready var bullet_inserted_sfx: AudioStreamPlayer = weapon_sfx.get_node("BulletInsertedSfx")
@onready var chambers: Array[TextureButton] = [%Chamber1, %Chamber2, %Chamber3, %Chamber4, %Chamber5, %Chamber6]
@onready var hand: Array[Reserve] = [%Reserve1, %Reserve2, %Reserve3, %Reserve4]
@onready var trinket_container: HBoxContainer = %TrinketSlot
@onready var trick_slots: Container = %TrickSlots
@onready var toolbar: Array[Button] = [%Pouch, %Restart, %Debug, %SequenceOdds]
@onready var trick_feedback: TrickFeedback = $TrickFeedback

# --- Forwarded component state (kept for existing callers and tests) ----------

var enemy_arts: Array[TextureRect]:
	get: return enemy_sprites.arts
var enemy_rests: Array[Vector2]:
	get: return enemy_sprites.rests
var enemy_materials: Array[ShaderMaterial]:
	get: return enemy_sprites.materials
var enemy_status_particles: Array:
	get: return enemy_sprites.status_particles
var enemy_rest_position: Vector2:
	get: return enemy_sprites.rest_position
	set(value): enemy_sprites.rest_position = value
var enemy_idle_texture: Texture2D:
	get: return enemy_sprites.idle_texture
	set(value): enemy_sprites.idle_texture = value
var enemy_hit_material: ShaderMaterial:
	get: return enemy_sprites.hit_material
var hit_feedback_tween: Tween:
	get: return hit_feedback.tween
	set(value): hit_feedback.tween = value
var pending_hit_feedback: Array[Dictionary]:
	get: return hit_feedback.pending
var pending_shot_damage: Array[Dictionary]:
	get: return hit_feedback.pending_shot_damage
var damage_numbers: Array[Label]:
	get: return hit_feedback.damage_numbers
var hit_stop_active: bool:
	get: return hit_feedback.hit_stop_active
	set(value): hit_feedback.hit_stop_active = value
var hit_stop_until: int:
	get: return hit_feedback.hit_stop_until
	set(value): hit_feedback.hit_stop_until = value
var screen_rest_position: Vector2:
	get: return hit_feedback.rest_position
	set(value): hit_feedback.rest_position = value
var screen_rest_modulate: Color:
	get: return hit_feedback.rest_modulate
	set(value): hit_feedback.rest_modulate = value
var player_block_feedback: Control:
	get: return hit_feedback.player_block_feedback
var enemy_block_feedback: Control:
	get: return hit_feedback.enemy_block_feedback
var blood: BloodSplatter:
	get: return hit_feedback.blood
var spin_tween: Tween:
	get: return volley.spin_tween
	set(value): volley.spin_tween = value
var reload_tween: Tween:
	get: return volley.reload_tween
	set(value): volley.reload_tween = value
var turn_sequence_id: int:
	get: return volley.turn_sequence_id
	set(value): volley.turn_sequence_id = value
var volley_hold_id: int:
	get: return volley.volley_hold_id
	set(value): volley.volley_hold_id = value
var attack_presentation_active: bool:
	get: return volley.attack_presentation_active
var attack_ui_returning: bool:
	get: return volley.attack_ui_returning
var revolver_style: StyleBoxTexture:
	get: return volley.revolver_style
var revolver_idle_texture: Texture2D:
	get: return volley.revolver_idle_texture
	set(value): volley.revolver_idle_texture = value
var revolver_rest_position: Vector2:
	get: return volley.revolver_rest_position
	set(value): volley.revolver_rest_position = value
var revolver_flash_tween: Tween:
	get: return volley.revolver_flash_tween
var revolver_firing: bool:
	get: return volley.revolver_firing
	set(value): volley.revolver_firing = value
var dialog: DuelDialog:
	get: return dialogs.dialog
var blocked_focus: Array[Control]:
	get: return dialogs.blocked_focus
var debug: DuelDebugPanel:
	get: return dialogs.debug


# Standalone combat defaults. Campaign encounters supply their own trinkets.
func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED and not BuildConfig.is_demo:
		var controller := $Duel as Duel
		controller.starting_trinkets.push_front(TrinketManager.ITEMS[&"bandolier"])
		controller.tricks.append(DuelCatalog.GREASE)


func _init() -> void:
	for component: Node in [enemy_sprites, hit_feedback, volley, dialogs]:
		add_child(component, false, Node.INTERNAL_MODE_FRONT)


## Colours the scenery, fog and enemies for the hour. The HUD keeps its own colours.
func apply_scene_tint() -> void:
	var backdrop := $Background as TextureRect
	if backdrop.material == null and scene_tint.a > 0.0:
		backdrop.material = ShaderMaterial.new()
		backdrop.material.shader = SCENE_TINT
	var tinted: Array = enemy_sprites.materials + [backdrop.material, $CombatFog.material]
	for item: ShaderMaterial in tinted:
		if item:
			item.set_shader_parameter(&"scene_tint", scene_tint)


func _ready() -> void:
	$FeedbackPreview.hide()
	trick_feedback.player = create_playback(&"tricks")
	volley.revolver_flash_player = create_playback(&"weapon")
	volley.revolver_flash_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	create_playback(&"atmosphere", &"fog_drift")
	create_playback(&"atmosphere", &"first_shot_marker")
	hand_animation.animation_finished.connect(volley.on_attack_ui_animation_finished)
	hand_animation.animation_finished.connect(volley.on_cylinder_spin_finished)
	refresh_trinket_slots()
	duel.trinkets.activated.connect(func(item: TrinketData) -> void:
		if duel.resolved_combo == null:
			banner.text = item.title
		duel.log_event(item.title + " activated."))
	hit_feedback.setup()
	player_trail = HealthTrail.attach(player_bar)
	enemy_trail = HealthTrail.attach(enemy_bar)
	cue_feedback = CombatCueFeedback.new()
	add_child(cue_feedback)
	cue_feedback.bind(self, combat_cues)
	ammo_feedback = AmmoFeedback.new()
	add_child(ammo_feedback)
	ammo_feedback.bind(self, ammo_feedback_set, cue_feedback)
	enemy_sprites.setup()
	hit_feedback.capture_rest()
	volley.setup()
	for i in chambers.size():
		chambers[i].pressed.connect(duel.target.bind(false, i))
		chambers[i].mouse_entered.connect(on_chamber_mouse_entered.bind(i))
		chambers[i].mouse_exited.connect(on_chamber_mouse_exited.bind(i))
	for i in hand.size():
		hand[i].bind_slot(duel, i)
	fire.pressed.connect(duel.spin)
	combo_list_button.pressed.connect(show_combo_list)
	%Pouch.pressed.connect(show_pouch)
	%Restart.pressed.connect(request_restart)
	%Debug.pressed.connect(show_debug)
	%SequenceOdds.pressed.connect(show_sequence_odds)
	if is_instance_valid(campaign):
		duel.combo_resolved.connect(campaign.record_combo)
	duel.combo_resolved.connect(volley.show_combo)
	duel.second_chance_spun.connect(show_second_chance)
	duel.changed.connect(refresh)
	trick_feedback.finished.connect(refresh)
	duel.trick_rounds_changed.connect(show_trick_rounds)
	duel.trick_completed.connect(bullet_inserted_sfx.play)
	intent.bind_duel(duel)
	volley_hud.bind_duel(duel)
	duel.state_changed.connect(update_combat_music)
	duel.state_changed.connect(volley.update_attack_presentation)
	duel.shot_selected.connect(volley.animate_spin)
	duel.shot_resolved.connect(volley.show_shot)
	golden_feedback = GoldenShotFeedback.new()
	golden_feedback.name = "GoldenShotFeedback"
	add_child(golden_feedback)
	golden_feedback.setup(self)
	duel.damage_resolved.connect(hit_feedback.show_damage)
	duel.damage_resolved.connect(flash_post_fx)
	duel.status_damage_resolved.connect(flash_post_fx_status)
	duel.automatic_reload.connect(volley.show_automatic_reload)
	duel.target_required.connect(volley.pause_for_target)
	# A boss rising into its next phase takes that phase's look at once.
	duel.enemy_phase_changed.connect(enemy_sprites.reset)
	# Midnight's bell: once when the blow is due this turn, again when it lands.
	duel.state_changed.connect(toll_when_due)
	duel.named_move_resolved.connect(func(_title: String) -> void: UiSfx.play(&"midnight_bell"))
	seed_source.randomize()
	if contract_enemy:
		duel.max_hp = contract_max_hp
		duel.pouch = run.pouch
		# Bounty contracts cannot be reset mid-duel; Restart is a workbench tool.
		%Debug.hide()
		%Restart.hide()
		launch_group(contract_enemies, start_health, current_seed)
	else:
		duel.max_hp = workbench_max_hp
		initialize_run()


## Keep the duel visible and suspend its controls while the exchange plays.
func show_boss_dialogue(story: ChapterIntro) -> ChapterIntroScreen:
	var overlay := preload("res://campaign/story/chapter_intro_screen.tscn").instantiate() as ChapterIntroScreen
	overlay.intro = story
	overlay.process_mode = Node.PROCESS_MODE_PAUSABLE
	var previous_mode := process_mode
	process_mode = Node.PROCESS_MODE_DISABLED
	overlay.finished.connect(func() -> void:
		remove_child(overlay)
		overlay.queue_free()
		process_mode = previous_mode, CONNECT_ONE_SHOT)
	add_child(overlay)
	return overlay


func _exit_tree() -> void:
	trick_feedback.clear()
	if post_fx:
		post_fx.clear_vitals()
	if not handoff_music_to_result:
		Music.stop_combat(self)
	volley.turn_sequence_id += 1
	hit_feedback.reset()
	spin_sfx.stop()
	shot_sfx.stop()
	misfire_sfx.stop()
	combo_sfx.stop()
	reload_sfx.stop()


## Concurrent effects use the same library resources as the editor's AnimationPlayer.
func create_playback(library: StringName, autoplay: StringName = &"") -> AnimationPlayer:
	var playback := AnimationPlayer.new()
	playback.add_animation_library(&"", hand_animation.get_animation_library(library))
	playback.autoplay = autoplay
	add_child(playback, false, Node.INTERNAL_MODE_BACK)
	return playback

## Roots whose input is suppressed while the attack layout is shown.
func attack_input_roots() -> Array[Control]:
	return [
		%Intent,
		%RightPanel,
		$MarginContainer/LeftPanel/TurnPanel,
		$MarginContainer/LeftPanel/TPHBoxContainer,
		$MarginContainer/LeftPanel/TricksPanelContainer,
		%ReserveTitle,
		$MarginContainer/LeftPanel/ReservePanelContainer,
		%TrinketContainer,
	]


# --- Encounter setup ----------------------------------------------------------------

## Called before this scene enters the tree. Combat works on its own pouch
## until RunManager accepts the terminal result.
func configure_encounter(enemy: EnemyDefinition, health: int, maximum: int,
		pouch: Array[BulletDefinition], seed_value: int) -> void:
	configure_group([enemy], health, maximum, pouch, seed_value)


## Multi-enemy form of configure_encounter: one to three enemies in action order.
func configure_group(enemies: Array[EnemyDefinition], health: int, maximum: int,
		pouch: Array[BulletDefinition], seed_value: int) -> void:
	contract_enemies = enemies.duplicate()
	contract_enemy = enemies[0]
	contract_max_hp = maximum
	start_health = health
	current_seed = seed_value
	run.pouch = pouch.duplicate()

func initialize_run() -> void:
	run = BountyRun.new()
	duel.pouch = run.pouch
	## TEst Vane
	#launch(preload("res://data/bosses/final_undertaker/final_undertaker.tres"), duel.max_hp, seed_source.randi())
	launch(DuelCatalog.ENEMIES[0], duel.max_hp, seed_source.randi())

func launch(enemy: EnemyDefinition, health: int, seed_value: int) -> void:
	launch_group([enemy], health, seed_value)

func launch_group(enemies: Array[EnemyDefinition], health: int, seed_value: int) -> void:
	cylinder_art.texture = duel.revolver.cylinder_art if duel.revolver.cylinder_art else preload("res://assets/cylinder_only.png")
	trick_feedback.clear()
	result_id += 1
	tolled_turn = -1
	result_pending = false
	result_revealed = false
	Music.start_combat(self)
	volley.reset_for_launch()
	close_dialog()
	hit_feedback.reset()
	run.reset_rewards()
	banner.text = ""
	current_seed = seed_value
	start_health = health
	cue_feedback.reset()
	ammo_feedback.reset()
	duel.start_group(enemies, health, seed_value, true)
	refresh_trinket_slots()
	build_enemy_roster()
	refresh()
	player_trail.snap()
	enemy_trail.snap()
	var names := PackedStringArray()
	for foe in enemies:
		names.append(foe.title)
	duel.log_event("Duel begins against %s." % ", ".join(names))
	if opening_dialogue:
		var exchange := show_boss_dialogue(opening_dialogue)
		opening_dialogue = null
		exchange.finished.connect(volley.announce_player_turn, CONNECT_ONE_SHOT)
	else:
		volley.announce_player_turn()

func request_restart() -> void:
	if contract_enemy:
		return
	restart()

func restart() -> void:
	var group: Array[EnemyDefinition] = []
	for foe in duel.enemies:
		group.append(foe.definition)
	launch_group(group, start_health, current_seed)

## Single-enemy fights keep the original status panel. Groups replace it with
## one reusable EnemyView per enemy, each clickable to choose the target.
func build_enemy_roster() -> void:
	for view in enemy_views:
		# Free now so stale views stop listening to the restarted duel.
		view.free()
	enemy_views.clear()
	enemy_sprites.build()
	var group := duel.enemies.size() > 1
	# Leave room for the leftmost target in the three-enemy roster.
	%ObjectiveSlot.offset_right = 86 if duel.enemies.size() >= 3 else 129
	enemy_roster.visible = group
	enemy_status.visible = not group
	# Group fights show each intent on that enemy's own panel; the shared row
	# would only repeat whichever enemy currently has focus.
	intent.visible = not group
	if not group:
		return
	for foe in duel.enemies:
		var view := ENEMY_VIEW.instantiate() as EnemyView
		enemy_roster.add_child(view)
		view.bind(duel, foe.index)
		view.target_requested.connect(request_target)
		enemy_views.append(view)
	# Panels read left to right in the same order the sprites stand.
	var order := range(enemy_views.size())
	order.sort_custom(func(a: int, b: int) -> bool: return enemy_point(a, Vector2.ONE * 0.5).x < enemy_point(b, Vector2.ONE * 0.5).x)
	for slot in order.size():
		enemy_roster.move_child(enemy_views[order[slot]], slot)

# --- Input -------------------------------------------------------------------------

## Clicks that no panel or button took land here; pick the enemy drawn there.
func _gui_input(event: InputEvent) -> void:
	if duel.enemies.size() < 2:
		return
	var point := get_global_transform() * (event as InputEventMouse).position if event is InputEventMouse else Vector2.ZERO
	if event is InputEventMouseMotion:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enemy_at(point) >= 0 else Control.CURSOR_ARROW
		return
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		var index := enemy_at(point)
		if index >= 0 and request_target(index):
			accept_event()

func _input(event: InputEvent) -> void:
	if reload_tween:
		return
	if not dialog and duel.state == Duel.State.SELECT_SKILL_TARGET:
		var right_click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
		if event.is_action_pressed("ui_cancel") or right_click:
			duel.cancel_target()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("open_debug") and duel.state == Duel.State.PLAYER_PREPARATION:
		if dialog:
			close_dialog()
		else:
			show_debug()
		return
	if dialog:
		if event.is_action_pressed("ui_cancel") and duel.state in [Duel.State.SELECT_SKILL_TARGET, Duel.State.PLAYER_PREPARATION]:
			close_dialog()
		return

func request_target(index: int) -> bool:
	if dialogs.is_open() or reload_tween:
		return false
	var resume := duel.awaiting_target
	if not duel.select_enemy(index):
		return false
	if resume:
		volley.resume_volley()
	return true

func on_chamber_mouse_entered(index: int) -> void:
	if duel.state != Duel.State.SELECT_SKILL_TARGET or not duel.valid_target(false, index):
		return
	if duel.ammo.chambers[index].bullet == null:
		return
	set_chamber_bullet_outline(index, true)
	bullet_hovered_sfx.play()

func on_chamber_mouse_exited(index: int) -> void:
	set_chamber_bullet_outline(index, false)

func set_chamber_bullet_outline(index: int, hovered: bool) -> void:
	var bullet_art: Bullet = chambers[index].get_node("BulletArt")
	(bullet_art.material as ShaderMaterial).set_shader_parameter(&"hovered", hovered)

# --- Display ---------------------------------------------------------------------

func refresh() -> void:
	var reloading := reload_tween != null
	var ammo_busy := reloading or trick_feedback.playing
	refresh_vitals()
	refresh_tp_bars()
	wallet.text = "Draw %d·Discard %d" % [duel.ammo.draw_pile.size(), duel.ammo.discard.size()]
	var firing := duel.state == Duel.State.SHOT_RESOLUTION
	pointer.visible = not revolver_firing and (duel.state == Duel.State.SPINNING or firing)
	var odds := refresh_chambers(ammo_busy)
	for reserve in hand:
		reserve.visible = reserve.slot_index < duel.ammo.hand.size()
		reserve.refresh(ammo_busy)
	refresh_tricks(ammo_busy)
	fire.disabled = ammo_busy or duel.state != Duel.State.PLAYER_PREPARATION or duel.awaiting_target or not duel.target_alive()
	volley_hud.display(duel)
	if duel.state == Duel.State.TURN_START:
		banner.text = ""
	var fired := PackedStringArray()
	for shot in duel.combos.recent:
		fired.append("#%d %s" % [shot.chamber_index + 1, BulletDefinition.Category.keys()[shot.category].capitalize()])
	var chance_per_chamber := 100.0 if duel.valid_chamber(duel.steady_start) else 100.0 / chambers.size()
	preview.text = "%s  %s\nCombo  %.1f%%     Any misfire  %.1f%%" % [
		"Firing" if firing else "Last turn",
		" → ".join(fired) if not fired.is_empty() else "—",
		odds.qualifying * chance_per_chamber, odds.misfires * chance_per_chamber,
	]
	preview.tooltip_text = chamber_odds.tooltip_text
	if duel.valid_chamber(duel.steady_start):
		preview.tooltip_text = describe_sequence(duel.preview_sequence(duel.steady_start)) + "\n" + preview.tooltip_text
	%Direction.visible = duel.state in [Duel.State.PLAYER_PREPARATION, Duel.State.SELECT_SKILL_TARGET]
	%Direction.scale.x = -1.0 if duel.reverse_spin else 1.0
	fire.text = ("REVERSE ×%d" if duel.reverse_spin else "SPIN & FIRE ×%d") % duel.shots_this_turn()
	refresh_result()
	for b in toolbar:
		b.disabled = reloading or duel.state not in PLAYER_ACTION_STATES
	combo_list_button.disabled = reloading or duel.state not in PLAYER_ACTION_STATES
	if practice_gate.is_valid():
		practice_gate.call()

func refresh_vitals() -> void:
	hud.text = str(duel.hp)
	enemy_hud.text = str(duel.enemy_hp)
	hud.tooltip_text = "%d / %d HP" % [duel.hp, duel.max_hp]
	enemy_hud.tooltip_text = "%s: %d / %d HP" % [duel.enemy.title, duel.enemy_hp, duel.enemy.max_hp]
	%EnemyName.text = duel.enemy.title
	player_block.text = str(duel.block)
	enemy_block.text = str(duel.enemy_block)
	player_bar.max_value = duel.max_hp
	player_bar.value = duel.hp
	enemy_bar.max_value = duel.enemy.max_hp
	enemy_bar.value = duel.enemy_hp
	player_trail.show_status_damage(duel.player_status)
	enemy_trail.show_status_damage(duel.foe_status)
	player_effects.display(duel.player_status, player_trail.poison, duel.hp <= 0)
	enemy_effects.display_enemy(duel.focus, enemy_trail.poison)
	if post_fx:
		post_fx.show_vitals(duel.hp, duel.max_hp, duel.player_status)


## The noir grade autoload, when the game runs with it (tests may not).
var post_fx: NoirPostProcess:
	get: return get_node_or_null(^"/root/PostFX") as NoirPostProcess


func flash_post_fx(player_target: bool, _absorbed: int, loss: int) -> void:
	if player_target and post_fx:
		post_fx.flash_hurt(loss, duel.max_hp)

func toll_when_due(_state: Duel.State = Duel.State.PLAYER_PREPARATION) -> void:
	if duel.state != Duel.State.PLAYER_PREPARATION or duel.turn == tolled_turn or duel.focus == null or duel.focus.turns_to_named_move() != 0:
		return
	tolled_turn = duel.turn
	UiSfx.play(&"midnight_bell")

## Status ticks emit damage_resolved first; this recolours that flash.
func flash_post_fx_status(player_target: bool, status: StringName, loss: int) -> void:
	if player_target and post_fx:
		post_fx.flash_hurt(loss, duel.max_hp, status)

## Updates every chamber button and the combo odds line. Returns the summed
## per-start odds as {qualifying, misfires}.
func refresh_chambers(ammo_busy: bool) -> Dictionary:
	var qualifying := 0.0
	var misfires := 0.0
	var wins: Dictionary[ComboDefinition, float] = {}
	for i in chambers.size():
		var slot := duel.ammo.chambers[i]
		var golden := slot.modifier == Chamber.Modifier.GOLDEN
		var valid := duel.valid_target(false, i)
		var b := chambers[i]
		var chosen := Trick.target_selected(duel, false, i)
		var caption: Label = b.get_node("Caption")
		var bullet_art: Bullet = b.get_node("BulletArt")
		var jam_overlay: TextureRect = b.get_node("JamOverlay")
		b.get_node("TargetFrame").visible = valid or chosen
		b.get_node("GoldenFrame").visible = golden
		b.get_node("GoldenGlow").visible = golden and slot.bullet != null and not slot.jammed
		b.get_node("GoldenFrame/GoldenBadge").text = GoldenShotFeedback.times(duel.golden_multiplier)
		bullet_art.amount_scale = duel.golden_multiplier if golden else 1.0
		b.disabled = ammo_busy or not valid
		caption.text = "Jammed" if slot.jammed else "Empty"
		bullet_art.setup(slot.bullet.definition if slot.bullet else null)
		if not slot.bullet:
			bullet_art.texture = null
		var tint := WILD_TINT if slot.bullet and slot.bullet.wild_card else Color.WHITE
		bullet_art.modulate = Color(tint, bullet_art.modulate.a)
		BulletPresentation.show_wild(bullet_art, slot.bullet, golden)
		var hovered := get_viewport().gui_get_hovered_control()
		set_chamber_bullet_outline(i, slot.bullet != null and duel.state == Duel.State.SELECT_SKILL_TARGET
			and valid and (hovered == b or hovered == bullet_art))
		jam_overlay.visible = slot.jammed
		if slot.bullet and not slot.jammed:
			caption.text = slot.bullet.definition.title.trim_suffix(" Round")
		if duel.valid_chamber(duel.steady_start) and duel.steady_start != i:
			continue
		var sequence := duel.preview_sequence(i)
		misfires += sequence.misfire_chance
		qualifying += sequence.any_combo_chance
		for combo in sequence.combo_chances:
			wins[combo] = wins.get(combo, 0.0) + sequence.combo_chances[combo]

	var odds := PackedStringArray()
	var details := PackedStringArray()
	var chance_per_chamber := 100.0 if duel.valid_chamber(duel.steady_start) else 100.0 / chambers.size()
	for combo in duel.combos.definitions:
		if wins.has(combo):
			var chance := wins[combo] * chance_per_chamber
			odds.append("%s %.1f%%" % [visible_combo_title(combo), chance])
			details.append("%s %.1f%%\n%s" % [visible_combo_title(combo), chance, combo.description if combo_discovered(combo) else "Undiscovered combo"])
	chamber_odds.text = " · ".join(odds) if not odds.is_empty() else "No combos available"
	chamber_odds.tooltip_text = "\n\n".join(details)
	return {"qualifying": qualifying, "misfires": misfires}

## Reveals the outcome once the result delay has passed, then either reports
## it to the run (bounty fights) or opens the workbench result dialogs.
var spinning_for_life := false


func show_second_chance(chamber: int, restored: int) -> void:
	spinning_for_life = true
	var overlay := preload("res://ui/second_chance_spin.gd").new()
	var previous_mode := process_mode
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(overlay)
	process_mode = Node.PROCESS_MODE_DISABLED
	if spin_seconds > 0:
		spin_sfx.play()
	await overlay.play(chamber, restored, 1.25 if spin_seconds > 0 else 0.0)
	overlay.queue_free()
	process_mode = previous_mode
	spinning_for_life = false
	refresh()

func refresh_result() -> void:
	if spinning_for_life:
		return
	if practice_mode or not duel.is_finished():
		return
	if not result_revealed:
		if not result_pending:
			reveal_result()
		return
	if duel.resolved_combo == null:
		banner.text = Duel.State.keys()[duel.state].capitalize()
	if contract_enemy:
		if not completion_reported:
			completion_reported = true
			combat_finished.emit(duel.state == Duel.State.VICTORY, duel.hp, duel.pouch)
	elif duel.state == Duel.State.VICTORY and not run.claimed:
		run.open_rewards(duel)
		dialogs.show_rewards()
	elif duel.state == Duel.State.DEFEAT and not dialog:
		dialogs.show_defeat()

func refresh_trinket_slots() -> void:
	while trinket_container.get_child_count() > duel.max_trinket:
		var extra := trinket_container.get_child(trinket_container.get_child_count() - 1)
		trinket_container.remove_child(extra)
		extra.queue_free()
	while trinket_container.get_child_count() < duel.max_trinket:
		trinket_container.add_child(TRINKET_PREFAB.instantiate())
	%TrinketContainer.visible = duel.max_trinket > 0 and not duel.trinkets.equipped.is_empty()
	trinket_slots.clear()
	for child in trinket_container.get_children():
		trinket_slots.append(child as CombatTrinket)
	for index in trinket_slots.size():
		var item: TrinketData
		if index < duel.trinkets.equipped.size():
			item = TrinketManager.ITEMS.get(duel.trinkets.equipped[index])
		trinket_slots[index].display(item)

func refresh_tp_bars() -> void:
	tp_bars.text = "%d/%d TP" % [duel.tp, duel.max_tp]

func refresh_tricks(reloading: bool) -> void:
	var equipped := Trick.limit_loadout(duel.tricks, duel.max_trick)
	var rebuild := tricks.size() != equipped.size()
	if not rebuild:
		for i in tricks.size():
			if tricks[i].def != equipped[i]:
				rebuild = true
				break
	if rebuild:
		for trick in tricks:
			trick_slots.remove_child(trick)
			trick.queue_free()
		tricks.clear()
		for definition in equipped:
			var trick := TRICK_PREFAB.instantiate() as Trick
			trick.reloading = reloading
			trick.setup(duel, definition)
			trick_slots.add_child(trick)
			trick.custom_minimum_size = Vector2.ONE * (19 if equipped.size() > 4 else 23)
			trick.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
			trick.tp_cost_label.add_theme_font_override("font", tp_bars.get_theme_font("font"))
			trick.tp_cost_label.add_theme_font_size_override("font_size", 9)
			tricks.append(trick)
			dialogs.block_focus(trick)
	for trick in tricks:
		trick.reloading = reloading
		trick.refresh()


func show_trick_rounds(kind: TrickDefinition.Kind, first: int, destination: int, before: Array, after: Array) -> void:
	if kind == TrickDefinition.Kind.WILD_CARD:
		var chamber := chambers[destination]
		BulletPresentation.show_wild(chamber.get_node("BulletArt"), after[0],
			chamber.get_node("GoldenFrame").visible, spin_seconds > 0 and shake_strength > 0)
		return
	var affected: Array[Control] = []
	match kind:
		TrickDefinition.Kind.SPEED_LOADER:
			for i in before.size():
				affected.append(hand[i])
		TrickDefinition.Kind.SWITCHEROO:
			affected.append(chambers[first].get_node("BulletArt"))
		TrickDefinition.Kind.QUICK_LOAD:
			affected.append(hand[first])
	if destination >= 0:
		affected.append(chambers[destination].get_node("BulletArt"))
	trick_feedback.play(kind, affected, before, after)


func combo_discovered(combo: ComboDefinition) -> bool:
	return is_instance_valid(campaign) and campaign.data != null and String(combo.id) in campaign.data.profile.discovered_combo_ids


func visible_combo_title(combo: ComboDefinition) -> String:
	return combo.title if combo_discovered(combo) else "???"


func discovered_combo_count() -> int:
	var count := 0
	for combo: ComboDefinition in ComboResolver.ACTIVE_COMBOS.combos:
		count += int(combo_discovered(combo))
	return count


func describe_sequence(sequence: Duel.SequencePreview) -> String:
	var steps := PackedStringArray()
	for i in sequence.chambers.size():
		var category: String = "Jammed" if duel.ammo.chambers[sequence.chambers[i]].jammed else BulletDefinition.Category.keys()[sequence.categories[i]].capitalize()
		steps.append("#%d %s" % [sequence.chambers[i] + 1, category])
	return " → ".join(steps)


func describe_outcomes(sequence: Duel.SequencePreview) -> String:
	var outcomes := PackedStringArray()
	var total := sequence.any_combo_chance
	for combo in duel.combos.definitions:
		if sequence.combo_chances.has(combo):
			var chance := sequence.combo_chances[combo]
			var title := visible_combo_title(combo)
			outcomes.append(title if is_equal_approx(chance, 1.0) else "%s %.1f%%" % [title, chance * 100.0])
	if total < 0.99999:
		outcomes.append("No combo" if is_zero_approx(total) else "No combo %.1f%%" % [(1.0 - total) * 100.0])
	return ", ".join(outcomes)


# --- Result and music ----------------------------------------------------------------

func update_combat_music(state: Duel.State) -> void:
	if state in [Duel.State.VICTORY, Duel.State.DEFEAT] and not music_with_result and not contract_enemy:
		Music.finish_combat(self, state == Duel.State.VICTORY)


func reveal_result() -> void:
	result_pending = true
	var id := result_id
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < result_delay_seconds * 1000.0:
		await get_tree().process_frame
	while wait_for_sounds and combat_sound_playing() and Time.get_ticks_msec() - started < max_result_wait_seconds * 1000.0:
		await get_tree().process_frame
	if id != result_id or not is_inside_tree():
		return
	result_pending = false
	result_revealed = true
	if music_with_result and not contract_enemy:
		Music.finish_combat(self, duel.state == Duel.State.VICTORY)
	refresh()


func combat_sound_playing() -> bool:
	var sources: Array[AudioStreamPlayer] = [combo_sfx, shot_sfx, ricochet_sfx, misfire_sfx, enemy_shot]
	if cue_feedback:
		sources.append_array(cue_feedback.players)
	for player in sources:
		if is_instance_valid(player) and player.playing:
			return true
	return false


# --- Forwarded component behaviour ----------------------------------------------------

func enemy_pose(index: int, pose: StringName) -> Texture2D:
	return enemy_sprites.pose(index, pose)


func enemy_point(index: int, spot: Vector2) -> Vector2:
	return enemy_sprites.point(index, spot)


func enemy_at(global_point: Vector2) -> int:
	return enemy_sprites.enemy_at(global_point)


func refresh_enemy_sprites() -> void:
	enemy_sprites.refresh()


func enemy_take_hit(amount: int, tier: int, enemy_index := 0, shot: ShotRecord = null) -> void:
	hit_feedback.enemy_take_hit(amount, tier, enemy_index, shot)


func hit_feedback_duration(tier: int) -> float:
	return hit_feedback.duration(tier)


func start_hit_stop(duration: float) -> void:
	hit_feedback.start_hit_stop(duration)


func reset_hit_feedback() -> void:
	hit_feedback.reset()


func wait_for_hit_feedback() -> void:
	await hit_feedback.wait()


func show_damage(player: bool, absorbed: int, amount: int) -> void:
	hit_feedback.show_damage(player, absorbed, amount)


func animate_spin(index: int) -> void:
	volley.animate_spin(index)


## Called by a Call Method key in the cylinder_spin animation.
func start_cylinder_spin() -> void:
	volley.start_cylinder_spin()


## Called by a Call Method key in the shoot animation.
func equip_shooting_revolver() -> void:
	volley.equip_shooting_revolver()


func show_shot(shot: ShotRecord, candidate: ComboDefinition) -> void:
	volley.show_shot(shot, candidate)


func show_revolver_shot(misfire: bool, flash_override: Texture2D = null) -> void:
	volley.show_revolver_shot(misfire, flash_override)


func reset_revolver() -> void:
	volley.reset_revolver()


func set_attack_presentation(active: bool, immediate := false) -> void:
	volley.set_attack_presentation(active, immediate)


func show_automatic_reload(indices: Array[int]) -> void:
	volley.show_automatic_reload(indices)


func open_dialog(title: String) -> DuelDialog:
	return dialogs.open(title)


func close_dialog() -> void:
	dialogs.close()


func show_combo_list() -> void:
	if combo_list_button.disabled:
		return
	dialogs.show_combo_list()


func show_sequence_odds() -> void:
	dialogs.show_sequence_odds()


func show_pouch() -> void:
	dialogs.show_pouch()


func show_debug() -> void:
	dialogs.show_debug()


func claim_reward(i: int) -> void:
	dialogs.claim_reward(i)


func advance() -> void:
	dialogs.advance()
