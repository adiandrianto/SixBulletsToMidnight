class_name BountyCard
extends PanelContainer

const DIFFICULTY_COLORS := {
	"Easy": Color("#7FC97F"),
	"Medium": Color("#E9C46A"),
	"Hard": Color("#EE6A3F"),
}

signal selected(contract: BountyData)

@export var bounty: BountyData

@onready var portrait: TextureRect = %Portrait
@onready var name_label: Label = %NameLabel
@onready var difficulty_label: Label = %DifficultyLabel
@onready var health_point_label: Label = %HealthPointLabel
@onready var reward_money_label: Label = %RewardMoneyLabel
@onready var prize_label: Label = %PrizeLabel
@onready var details_label: Label = %DetailsLabel
@onready var difficulty_panel: PanelContainer = %DifficultyPanel
@onready var accept_button: Button = %AcceptButton

var _lock_threshold := 0
var _unowned_available := true
var _reward := 0
var _enemy: EnemyDefinition
var _difficulty := ""
var _run: RunData

func _ready() -> void:
	accept_button.pressed.connect(_on_accept_pressed)
	# Starting combat plays the encounter cue from RunManager.
	accept_button.set_meta(&"sfx", &"ui_select")
	accept_button.disabled = true
	if bounty:
		display(bounty, _lock_threshold, _unowned_available, _reward, _enemy, _difficulty, _run)

func _apply_difficulty(difficulty: String) -> void:
	var base := difficulty_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if base == null:
		push_warning("DifficultyPanel needs a StyleBoxFlat 'panel' style")
		return
	var style := base.duplicate() as StyleBoxFlat
	style.bg_color = DIFFICULTY_COLORS.get(difficulty, Color("#B9A584"))
	difficulty_panel.add_theme_stylebox_override("panel", style)
	
## enemy and difficulty describe the encounter actually fought (e.g. a Veteran
## lieutenant); they default to the contract's own enemy and label.
func display(contract: BountyData, lock_threshold: int = 0, unowned_available := true, reward := 0,
		enemy: EnemyDefinition = null, difficulty := "", run: RunData = null) -> void:
	bounty = contract
	_run = run
	_reward = reward
	_enemy = enemy if enemy else contract.enemy
	_difficulty = difficulty if not difficulty.is_empty() else contract.difficulty
	_lock_threshold = lock_threshold
	_unowned_available = unowned_available
	if not is_node_ready():
		return

	portrait.texture = _enemy.portrait
	name_label.text = _enemy.title
	difficulty_label.text = " %s " % _difficulty
	_apply_difficulty(_difficulty)

	health_point_label.text = "HP %d" % _enemy.max_hp
	reward_money_label.text = str(reward)
	reward_money_label.visible = reward > 0
	reward_money_label.get_node("../Money").visible = reward > 0
	prize_label.text = " + ".join(prizes_for(contract, run, unowned_available))
	details_label.text = ""
	details_label.hide()
	%DetailScroll.scroll_vertical = 0
	set_status("Complete %d hunts" % lock_threshold if lock_threshold > 0 else "")
	tooltip_text = "%s\n%s\nHP %d\nReward: $%d%s" % [
		_enemy.title, _difficulty, _enemy.max_hp,
		reward, " + " + prize_label.text if not prize_label.text.is_empty() else ""]
	if contract.reward_profile:
		tooltip_text += "\nReward rarity weights (Common / Uncommon / Rare): %s\nCategory weights: %s" % [
			str(contract.reward_profile.rarity_weights), str(contract.reward_profile.category_weights)]
	if accept_button.disabled:
		tooltip_text += "\nComplete %d hunts" % lock_threshold

func add_detail(detail: String) -> void:
	if not details_label.text.is_empty():
		details_label.text += "\n"
	details_label.text += detail
	tooltip_text += "\n" + detail
	details_label.show()

func set_status(reason: String) -> void:
	%Status.text = reason
	%Status.visible = not reason.is_empty()
	accept_button.disabled = not reason.is_empty()

static func prizes_for(contract: BountyData, run: RunData = null, unowned_available := true) -> PackedStringArray:
	var ammo := contract.awards_ammunition()
	var trinket := contract.awards_trinket()
	var possible_trinket := false
	if run and run.stand:
		var config := run.stand.config
		ammo = run.stand.awards_ammunition(contract)
		match contract.contract_type:
			BountyData.ContractType.BOSS: trinket = config.trinket_after_boss
			BountyData.ContractType.LIEUTENANT: trinket = config.trinket_after_elite
			_:
				trinket = config.regular_trinket_chance >= 1.0
				possible_trinket = config.regular_trinket_chance > 0.0 and not trinket
	var prizes := PackedStringArray()
	if ammo:
		prizes.append("Ammo Pack")
	if trinket and unowned_available:
		prizes.append("Trinket")
	elif possible_trinket and unowned_available:
		prizes.append("Trinket chance")
	return prizes

func _on_accept_pressed() -> void:
	if bounty and not accept_button.disabled:
		selected.emit(bounty)
