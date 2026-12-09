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
@onready var reward_favor_label: Label = %RewardFavorLabel
@onready var reward_money_label: Label = %RewardMoneyLabel
@onready var prize_label: Label = %PrizeLabel
@onready var details_label: Label = %DetailsLabel
@onready var difficulty_panel: PanelContainer = %DifficultyPanel
@onready var accept_button: Button = %AcceptButton

var _lock_threshold := 0
var _unowned_available := true
var _reward := Vector2i.ZERO
var _enemy: EnemyDefinition
var _difficulty := ""

func _ready() -> void:
	accept_button.pressed.connect(_on_accept_pressed)
	# Accepting plays "contract_accepted" from RunManager.
	accept_button.set_meta(&"sfx", &"")
	accept_button.disabled = true
	if bounty:
		display(bounty, _lock_threshold, _unowned_available, _reward, _enemy, _difficulty)

func _apply_difficulty(difficulty: String) -> void:
	var base := difficulty_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if base == null:
		push_warning("DifficultyPanel needs a StyleBoxFlat 'panel' style")
		return
	var style := base.duplicate() as StyleBoxFlat
	style.bg_color = DIFFICULTY_COLORS.get(difficulty, Color("#B9A584"))
	difficulty_panel.add_theme_stylebox_override("panel", style)
	
## reward: x = Favors, y = money, from the run economy.
## enemy and difficulty describe the encounter actually fought (e.g. a Veteran
## lieutenant); they default to the contract's own enemy and label.
func display(contract: BountyData, lock_threshold: int = 0, unowned_available := true, reward := Vector2i.ZERO,
		enemy: EnemyDefinition = null, difficulty := "") -> void:
	bounty = contract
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
	reward_favor_label.text = str(reward.x)
	reward_money_label.text = str(reward.y)
	reward_money_label.visible = reward.y > 0
	reward_money_label.get_node("../Money").visible = reward.y > 0
	prize_label.text = "Ammo Pack" if contract.awards_ammunition() else ""
	if contract.awards_trinket() and unowned_available:
		prize_label.text += " + Trinket"
	details_label.text = ""
	details_label.hide()
	accept_button.disabled = lock_threshold > 0
	accept_button.text = "COMPLETE %d HUNTS" % lock_threshold if accept_button.disabled else "TAKE CONTRACT"
	tooltip_text = "%s\n%s\nHP %d\nReward: %d Favors + $%d + %s" % [
		_enemy.title, _difficulty, _enemy.max_hp,
		reward.x, reward.y, prize_label.text]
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

func _on_accept_pressed() -> void:
	if bounty and not accept_button.disabled:
		selected.emit(bounty)
