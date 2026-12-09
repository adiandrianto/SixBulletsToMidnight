class_name EnemyIntentStyle
extends Resource

@export var fallback_icon: Texture2D = preload("uid://cprthihay58e2")  # res://ui/action_icons/attack_action.png
@export var icons: Dictionary[int, Texture2D] = {
	EnemyIntentData.Category.ATTACK: preload("uid://cprthihay58e2"),  # res://ui/action_icons/attack_action.png
	EnemyIntentData.Category.MULTI_ATTACK: preload("uid://cprthihay58e2"),  # res://ui/action_icons/attack_action.png
	EnemyIntentData.Category.BLOCK: preload("uid://dyv2d0ri3trxo"),  # res://ui/action_icons/block_action.png
	EnemyIntentData.Category.COUNTER: preload("uid://8jm8vphfl2ha"),  # res://ui/action_icons/counter_action.png
	EnemyIntentData.Category.HEAL: preload("uid://ir00scwj5p7l"),  # res://ui/action_icons/heal_action.png
	EnemyIntentData.Category.POISON: preload("uid://v14yvvocudrj"),  # res://ui/action_icons/poison_action.png
	EnemyIntentData.Category.BURN: preload("uid://dofa06hmoiav6"),  # res://ui/action_icons/burn_action.png
	EnemyIntentData.Category.BUFF: preload("uid://bhq58cp6f3bld"),  # res://ui/action_icons/buff_action.png
	EnemyIntentData.Category.DISRUPTION: preload("uid://cjlq5ym7wlllp"),  # res://ui/action_icons/disruption_action.png
	EnemyIntentData.Category.JAM: preload("uid://cd1kf26tyuo8x")  # res://ui/action_icons/jam_action.png
}
