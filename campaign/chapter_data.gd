class_name ChapterData
extends Resource

@export var id: StringName
@export var display_name: String
## Name of the town where this chapter's run is based.
@export var town_name := "Dustwater"
@export_multiline var description: String
@export var artwork: Texture2D
@export var gang_leader: BountyData
@export var contract_pool: Array[BountyData] = []
@export var lieutenant_pool: Array[BountyData] = []
# Preparation hunts that are dedicated lieutenant encounters, in order: the
# first lists the lower-threat lieutenant, the last the higher-threat one.
# Other hunts are regular.
@export var lieutenant_hunt_stages: Array[int] = [3, 6]
## Applied to the lieutenant of the last lieutenant hunt, in that hunt only.
## Leave empty to field every lieutenant at base stats.
@export var veteran_variant: VeteranVariantData
@export var next_chapter_id: StringName
@export_range(0, 100, 1, "or_greater") var total_hunt_stages := 6
# Early, middle and late stage difficulty weights. Zero excludes a difficulty.
@export var difficulty_weights: Array[Dictionary] = [
	{"Easy": 5.0, "Medium": 4.0, "Hard": 1.0},
	{"Easy": 1.0, "Medium": 1.0, "Hard": 1.0},
	{"Easy": 1.0, "Medium": 4.0, "Hard": 5.0},
]

## The Gang Leader's midnight clock (see MidnightClockData). Leave empty to
## turn the clock off for this chapter.
@export var midnight_clock: MidnightClockData


func has_midnight_clock() -> bool:
	return midnight_clock != null and not midnight_clock.hours.is_empty()


## Modifiers the Gang Leader carries after the given number of completed hunts.
func midnight_modifiers_at(hours: int) -> Array[BossModifierData]:
	if not has_midnight_clock():
		var none: Array[BossModifierData] = []
		return none
	return midnight_clock.modifiers_at(hours)


## The modifier the next completed hunt would add, or null.
func next_midnight_modifier(hours: int) -> BossModifierData:
	return midnight_clock.next_modifier(hours) if has_midnight_clock() else null
