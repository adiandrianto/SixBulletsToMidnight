extends ColorRect

@onready var prompt: String = $Outcome.text

func play(chamber: int, restored: int, duration: float) -> void:
	$Outcome.text = prompt
	$Wheel.rotation = 0.0
	show()
	var tween := create_tween()
	tween.tween_property($Wheel, "rotation", TAU * (3.0 - chamber / 6.0), duration).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	await tween.finished
	$Outcome.text = "Life bullet   +%d HP" % restored if restored else "Empty chamber"
	await get_tree().create_timer(0.85).timeout
	hide()
