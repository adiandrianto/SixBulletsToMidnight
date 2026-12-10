class_name CampaignState
extends Resource

@export var selected_chapter_id: StringName
## Entry snapshot of the current town, encounter, or pending reward.
@export var checkpoint: Dictionary = {}
## Earliest recoverable checkpoint in this chapter, kept while the current fight advances.
@export var chapter_checkpoint: Dictionary = {}
## Hideout selections for the next Campaign attempt. Active equipment is in the checkpoint.
@export var starting_loadout: Dictionary[String, PackedStringArray] = {}
