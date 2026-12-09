class_name MidnightClockData
extends Resource

## A Gang Leader's midnight clock. Every completed hunt is one hour: after N
## hunts the Gang Leader enters the showdown with the first N hours below.
## Winning the showdown before midnight pays a bonus per hour still left.
## A chapter turns the clock on by pointing ChapterData.midnight_clock here.

## One modifier per hour, in order. Usually six, one for each hunt.
@export var hours: Array[BossModifierData] = []
## Paid into savings on a showdown victory, per hour left before midnight.
@export_range(0, 1000, 1, "or_greater") var early_money_per_hour := 0
## Hunter XP on a showdown victory, per hour left before midnight.
@export_range(0, 1000, 1, "or_greater") var early_xp_per_hour := 0


func modifiers_at(passed: int) -> Array[BossModifierData]:
	var active: Array[BossModifierData] = []
	for i in mini(passed, hours.size()):
		if hours[i]:
			active.append(hours[i])
	return active


func next_modifier(passed: int) -> BossModifierData:
	return hours[passed] if passed >= 0 and passed < hours.size() else null


## x = money, y = XP.
func early_bonus_per_hour() -> Vector2i:
	return Vector2i(early_money_per_hour, early_xp_per_hour)
