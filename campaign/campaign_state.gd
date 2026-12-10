class_name CampaignState
extends Resource

@export var selected_chapter_id: StringName
## Entry snapshot of the current town, encounter, or pending reward.
@export var checkpoint: Dictionary = {}
## Taken when each chapter begins. Defeat keeps it so the chapter can be retried;
## restoring it restores that moment's Money, HP, inventory and progress.
@export var chapter_checkpoint: Dictionary = {}
## Campaign encounters ("chapter_id:ordinal") already paid Hunt XP in this
## Campaign. Kept outside the checkpoints, so retrying a chapter from its
## checkpoint never pays the same encounter twice. Cleared by a new Campaign.
@export var xp_claimed_encounters := PackedStringArray()
## Hideout selections for the next Campaign attempt. Active equipment is in the checkpoint.
@export var starting_loadout: Dictionary[String, PackedStringArray] = {}
